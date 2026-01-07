---
-- last_vsplit.nvim
--
-- A small Neovim plugin that remembers the last file edited in a vertical
-- split and reopens it when you trigger a configurable key mapping.  The
-- plugin stores the window ID of the split it creates and watches
-- `BufEnter` events to update its record of the last file visited in that
-- window.  It gracefully handles the case where the split is closed and
-- will reopen it with the remembered file on demand.

local M = {}

-- List of marked file paths for the floating window.  When you mark a file
-- via the mark key inside the float, it is added to this list.  The list
-- preserves the order in which marks were added so that the selection
-- window presents files consistently.  The associated set provides fast
-- membership checks.
M._marks_list = {}
M._marks_set = {}

-- ID and buffer of the floating selection window used to choose among
-- marked files.  These are nil when no selection window is displayed.
M._marks_win_id = nil
M._marks_buf_id = nil

-- Helper function to create a shortened, relative display name for a file.
-- It attempts to strip the current working directory from the front of
-- the absolute file path and then only keeps the last three path
-- components (two directories plus the file name) to avoid overly long
-- titles.  If the file is not within the current working directory, it
-- still shortens the path to the last three segments.  When no file
-- name is provided, it returns an empty string.
local function _format_title(file)
  if not file or file == '' then
    return ''
  end
  local cwd = vim.loop and vim.loop.cwd and vim.loop.cwd() or vim.fn.getcwd()
  local rel = file
  -- Try to make the path relative to the current working directory.
  if cwd and file:sub(1, #cwd) == cwd then
    -- Remove the trailing path separator as well.
    local offset = #cwd + 1
    if file:sub(offset, offset) == '/' or file:sub(offset, offset) == '\\' then
      offset = offset + 1
    end
    rel = file:sub(offset)
  end
  -- Split the relative path into components.  Use a plain split on '/' since
  -- Neovim normalises path separators on all platforms.  Empty segments are
  -- filtered out to avoid issues with leading separators.
  local parts = {}
  for segment in string.gmatch(rel, "[^/]+") do
    table.insert(parts, segment)
  end
  -- If there are more than three segments, keep only the last three.  This
  -- ensures that at most two directories plus the filename are shown.
  if #parts > 3 then
    parts = { parts[#parts-2], parts[#parts-1], parts[#parts] }
  end
  return table.concat(parts, '/')
end

-- Helper function to create a shortened display name for a marked file.  The
-- marks menu should remain compact, so this routine keeps at most one
-- directory component plus the file name.  Paths are made relative to
-- the current working directory when possible.  When the file is not
-- within the working directory, the absolute path is taken and truncated
-- to the last two path segments.
local function _format_mark(file)
  if not file or file == '' then
    return ''
  end
  -- Compute a relative path if the file lives inside the current working
  -- directory.  Paths returned from Neovim always use forward slashes.
  local cwd = vim.loop and vim.loop.cwd and vim.loop.cwd() or vim.fn.getcwd()
  local rel = file
  if cwd and file:sub(1, #cwd) == cwd then
    local offset = #cwd + 1
    if file:sub(offset, offset) == '/' or file:sub(offset, offset) == '\\' then
      offset = offset + 1
    end
    rel = file:sub(offset)
  end
  -- Split the relative path and retain only the last two segments (one
  -- directory plus the file name).  Filter out empty segments to guard
  -- against leading separators.
  local parts = {}
  for segment in string.gmatch(rel, "[^/]+") do
    table.insert(parts, segment)
  end
  if #parts > 2 then
    parts = { parts[#parts-1], parts[#parts] }
  end
  return table.concat(parts, '/')
end

--- ID of the window created by the plugin.  When `nil` the split is not
--- currently open.
M._split_win_id = nil

--- File name (full path) of the last file visited inside the split window.
M._last_file = nil

-- ID of the floating window created by the plugin.  When `nil` the float is
-- not currently open.
M._float_win_id = nil

M._float_file = nil

--- Autocommand group used to attach events.  Reused to avoid creating
--- duplicate autocommands when reloading the plugin.
M._augroup = nil

--- Validate whether a window ID is still valid.
-- @param win integer|nil window ID to check
-- @return boolean true if the window exists and is valid
local function valid_win(win)
  return win ~= nil and vim.api.nvim_win_is_valid(win)
end

--- Record the last file visited within the split window.  This callback is
-- invoked on `BufEnter` for every buffer.  It only updates the stored
-- file when the current window matches the plugin’s recorded split window.
local function record_last_file()
  -- Check and clear invalid split window IDs
  if M._split_win_id ~= nil and not valid_win(M._split_win_id) then
    M._split_win_id = nil
  end
  -- Check and clear invalid float window IDs
  if M._float_win_id ~= nil and not valid_win(M._float_win_id) then
    M._float_win_id = nil
    -- When the floating window disappears, close any marks menu tied to it
    M.close_marks_menu()
  end

  -- Clear invalid marks selection window IDs.  When the menu is closed
  -- externally (e.g. by :q), ensure our record is updated.
  if M._marks_win_id ~= nil and not valid_win(M._marks_win_id) then
    M._marks_win_id = nil
    M._marks_buf_id = nil
  end

  local current_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  if name == nil or name == '' then
    return
  end

  -- Update the last file for split
  if current_win == M._split_win_id then
    M._last_file = name
    return
  end
  -- Update the last file for float
  if current_win == M._float_win_id then
    M._float_file = name
    -- Update the floating window title immediately when a new buffer
    -- is entered.  This ensures that after selecting a file via
    -- an external picker like fzf-lua, the float’s title reflects
    -- the current file instead of the previous one.  Use
    -- win_get_config to fetch the existing configuration and
    -- preserve all other geometry settings.  When there is no
    -- filename, clear the title and title_pos to remove stale
    -- information.
    if valid_win(M._float_win_id) then
      local cfg = vim.api.nvim_win_get_config(M._float_win_id)
      local title = _format_title(name)
      if title ~= '' then
        cfg.title = title
        cfg.title_pos = cfg.title_pos or 'left'
      else
        cfg.title = nil
        cfg.title_pos = nil
      end
      -- Use pcall to avoid throwing errors if the window is no longer
      -- valid by the time we set the config (e.g. if it is closed).  The
      -- pcall wrapper silences any errors and allows the event handler
      -- to continue gracefully.
      pcall(vim.api.nvim_win_set_config, M._float_win_id, cfg)
    end
    return
  end
end

--- Close the marks selection window if it exists.  This helper is used
-- internally when the float closes or after a selection is made.
function M.close_marks_menu()
  if M._marks_win_id ~= nil and valid_win(M._marks_win_id) then
    vim.api.nvim_win_close(M._marks_win_id, true)
  end
  M._marks_win_id = nil
  M._marks_buf_id = nil
end

--- Internal callback executed when the user selects a marked file from the
-- selection menu.  It closes the menu and loads the chosen file in the
-- floating window, updating the stored last file and the floating
-- window’s title.  The currently selected line (1-indexed) in the marks
-- buffer determines which file to load.
function M._select_mark()
  -- Ensure the marks window is valid
  if not (M._marks_win_id and valid_win(M._marks_win_id)) then
    return
  end
  local buf = M._marks_buf_id
  if not buf or not vim.api.nvim_buf_is_valid(buf) then
    M.close_marks_menu()
    return
  end
  -- Determine which line the cursor is on (1-indexed)
  local row = vim.api.nvim_win_get_cursor(M._marks_win_id)[1]
  local file = M._marks_list[row]
  M.close_marks_menu()
  if file and valid_win(M._float_win_id) then
    -- Jump back to the floating window and load the file
    vim.api.nvim_set_current_win(M._float_win_id)
    vim.cmd('edit ' .. vim.fn.fnameescape(file))
    M._float_file = file
    -- Update the floating window title
    local title = _format_title(file)
    local cfg = vim.api.nvim_win_get_config(M._float_win_id)
    if title ~= '' then
      cfg.title = title
      -- Preserve title_pos from the original configuration if available
      cfg.title_pos = cfg.title_pos or 'left'
    else
      cfg.title = nil
      cfg.title_pos = nil
    end
    pcall(vim.api.nvim_win_set_config, M._float_win_id, cfg)
  end
end

--- Build and display a square floating menu listing all marked files for
-- the current floating window.  The menu appears centred over the
-- floating window.  Each line corresponds to one marked file; pressing
-- <Enter> loads the selected file in the float, and pressing `q` or
-- `<Esc>` closes the menu without making a selection.  The window is
-- anchored to the parent floating window so that it moves with it.
function M.open_marks_menu()
  -- Do nothing if there is no floating window or no marks
  if not (valid_win(M._float_win_id) and #M._marks_list > 0) then
    return
  end
  -- Close any existing marks menu before opening a new one
  M.close_marks_menu()
  local parent_win = M._float_win_id
  -- Determine the available size of the parent float.  Use win_get_config
  -- when available to obtain accurate width/height values for floating
  -- windows.  Fallback to win_get_width/height for normal windows.
  local pconf = vim.api.nvim_win_get_config(parent_win)
  local parent_width = pconf.width or vim.api.nvim_win_get_width(parent_win)
  local parent_height = pconf.height or vim.api.nvim_win_get_height(parent_win)
  -- Build the list of display lines and compute the maximum line length
  local lines = {}
  local maxlen = 0
  for i, file in ipairs(M._marks_list) do
    local short = _format_mark(file)
    local line = string.format('%d. %s', i, short)
    table.insert(lines, line)
    if #line > maxlen then
      maxlen = #line
    end
  end
  -- Height of the menu equals the number of marks
  local h = #lines
  -- Width of the menu equals the longest line
  local w = maxlen
  -- Create a square by choosing the larger of the width and height
  local size = w
  if h > size then
    size = h
  end
  w = size
  h = size
  -- Clamp dimensions so the menu fits inside the parent window
  if w > parent_width - 2 then
    w = parent_width - 2
  end
  if h > parent_height - 2 then
    h = parent_height - 2
  end
  -- Centre the menu within the parent window
  local row = math.floor((parent_height - h) / 2)
  local col = math.floor((parent_width - w) / 2)
  -- Create a scratch buffer for the menu and populate it
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  -- Make the buffer read-only
  vim.api.nvim_buf_set_option(buf, 'modifiable', false)
  -- Open the menu window relative to the parent float
  local opts = {
    relative = 'win',
    win = parent_win,
    width = w,
    height = h,
    row = row,
    col = col,
    anchor = 'NW',
    style = 'minimal',
    border = 'single',
    focusable = true,
  }
  local win = vim.api.nvim_open_win(buf, true, opts)
  M._marks_win_id = win
  M._marks_buf_id = buf
  -- Define mappings for selection and closing.  These mappings are local
  -- to the menu buffer so they do not interfere elsewhere.
  local function close_menu()
    M.close_marks_menu()
  end
  vim.keymap.set('n', '<CR>', function()
    M._select_mark()
  end, { buffer = buf, silent = true, noremap = true })
  vim.keymap.set('n', 'q', close_menu, { buffer = buf, silent = true, noremap = true })
  vim.keymap.set('n', '<Esc>', close_menu, { buffer = buf, silent = true, noremap = true })
end

--- Handle marking of the current file or opening the mark selection menu.  When
-- called inside the floating window, it checks whether the current file
-- has already been marked.  If not, the file is added to the marks
-- list.  If the file is already present, it opens the mark selector to
-- choose among all marked files.  This function is intended to be
-- invoked via a buffer-local key mapping inside the float.
function M.toggle_mark()
  -- Only operate when the floating window exists and is current
  if not valid_win(M._float_win_id) then
    return
  end
  local cur = vim.api.nvim_get_current_win()
  if cur ~= M._float_win_id then
    return
  end
  -- Close any open marks menu before proceeding
  M.close_marks_menu()
  -- Identify the current file
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if not file or file == '' then
    return
  end
  -- If the file is not yet marked, add it; otherwise remove it
  if not M._marks_set[file] then
    table.insert(M._marks_list, file)
    M._marks_set[file] = true
  else
    -- Remove from list
    for i, f in ipairs(M._marks_list) do
      if f == file then
        table.remove(M._marks_list, i)
        break
      end
    end
    M._marks_set[file] = nil
  end
end

--- Ensure the autocommand group is defined and attach the BufEnter event.
local function ensure_autocmd()
  if M._augroup == nil then
    M._augroup = vim.api.nvim_create_augroup('LastVsplitTracker', { clear = true })
    vim.api.nvim_create_autocmd('BufEnter', {
      group = M._augroup,
      callback = record_last_file,
    })
  end
end

--- Open or focus the plugin’s vertical split.  If the split exists, the
-- function jumps to it and edits the last recorded file.  If the split is
-- closed, it is reopened.  When there is no remembered file, a blank
-- split is created and the user may select a file manually.
function M.open_split()
  ensure_autocmd()

  local fname_escape = vim.fn.fnameescape

  if valid_win(M._split_win_id) then
    -- The split window is already open.  Jump to it and edit the last file.
    vim.api.nvim_set_current_win(M._split_win_id)
    if M._last_file and M._last_file ~= '' then
      -- Use :edit so that filetype and buffer options are re‑initialised.
      vim.cmd('edit ' .. fname_escape(M._last_file))
    end
    return
  end

  -- The split is not open.  Create a new one.
  if M._last_file and M._last_file ~= '' then
    -- If we know the file, open it directly in a new vertical split.
    vim.cmd('vsplit ' .. fname_escape(M._last_file))
  else
    -- Otherwise just split and leave it empty for the user to choose a file.
    vim.cmd('vsplit')
  end

  -- Record the window ID of the new split.
  M._split_win_id = vim.api.nvim_get_current_win()

  -- When a split is created, the alternate file for the original window is
  -- set automatically by Neovim, as documented in the `:vsplit` help
  -- section【718494099046564†L155-L166】.  We simply rely on this behaviour.
end

--- Open a floating window showing the last file for the float.  If the float
-- already exists it simply edits the last recorded file in that window and
-- focuses it.
--
-- The float is configured to appear on the right side of the editor.  By
-- default it occupies 30% of the editor width and the full height.  You may
-- customise this behaviour by passing `float_opts` to the `setup()`
-- function.
--
-- @param float_opts table|nil optional table of configuration values:
--   - width (integer): desired width of the floating window in columns.
--   - height (integer): desired height of the floating window in lines.
--   - border (string|string[]): border style passed to nvim_open_win.
--   - style (string): style passed to nvim_open_win.  Defaults to 'minimal'.
function M.open_float(float_opts)
  ensure_autocmd()
  float_opts = float_opts or {}

  -- If the float is already open, just focus it, update the title and edit
  -- the last file.  When focusing an existing float we also update its
  -- configuration so that the title reflects the current file.  If the
  -- floating window is open but not the current window, this ensures that
  -- pressing the float key again will jump back to it instead of
  -- destroying and recreating the window.
  if valid_win(M._float_win_id) then
    vim.api.nvim_set_current_win(M._float_win_id)
    if M._float_file and M._float_file ~= '' then
      vim.cmd('edit ' .. vim.fn.fnameescape(M._float_file))
    end
    -- Update the title to reflect the current file.  The title is left
    -- aligned by default.  Use win_get_config and win_set_config so that
    -- only the title changes and other geometry values remain intact.
    local title = _format_title(M._float_file)
    local cfg = vim.api.nvim_win_get_config(M._float_win_id)
    if title ~= '' then
      cfg.title = title
      cfg.title_pos = (float_opts and float_opts.title_pos) or 'left'
    else
      -- Remove the title when there is no file.
      cfg.title = nil
      cfg.title_pos = nil
    end
    pcall(vim.api.nvim_win_set_config, M._float_win_id, cfg)
    return
  end

  -- Determine dimensions.  Use provided width/height or fall back to
  -- percentages of the editor size.
  local total_cols = vim.o.columns
  local total_lines = vim.o.lines
  local width = float_opts.width
  if not width then
    width = math.floor(total_cols * 0.3)
  end
  local height = float_opts.height
  if not height then
    -- Use full height minus space for command line
    height = total_lines - 2
  end

  -- Position the window to the right.  Anchor NW at the top left of
  -- the floating window; col should place it flush with the right edge.
  local col = total_cols - width
  if col < 0 then col = 0 end
  local row = 0

  -- Compute a title for the floating window based on the last visited file.
  -- Only assign a title if one exists; otherwise leave it nil so that
  -- Neovim does not require a title_pos.
  local initial_title
  do
    local f = M._float_file or M._last_file
    local t = _format_title(f)
    if t ~= '' then
      initial_title = t
    end
  end
  local config = {
    relative = 'editor',
    width = width,
    height = height,
    col = col,
    row = row,
    anchor = 'NW',
    style = float_opts.style or 'minimal',
    border = float_opts.border or 'single',
    focusable = true,
  }
  -- Assign title and title_pos only when a title exists.
  if initial_title then
    config.title = initial_title
    config.title_pos = (float_opts.title_pos) or 'left'
  end

  -- Create an empty buffer for the floating window.  Do not list it in the
  -- buffer list so it disappears when closed unless a file is edited.
  local buf = vim.api.nvim_create_buf(false, true)
  -- Open the window and enter it
  local win = vim.api.nvim_open_win(buf, true, config)
  M._float_win_id = win

  -- Buffer‑local key mappings for marking and marks menu are no longer set here.
  -- These mappings are defined globally in `setup()` and rely on the
  -- implementation of `toggle_mark()` and `open_marks_menu()` to check
  -- whether the current window is the floating window.  Removing the
  -- buffer‑specific mappings avoids losing the mapping when a new file
  -- buffer is loaded in the floating window.

  -- Load the last file if one exists
  if M._float_file and M._float_file ~= '' then
    vim.cmd('edit ' .. vim.fn.fnameescape(M._float_file))
  end
end

--- Toggle the floating window.  If it is open, close it; otherwise open it.
--
-- @param float_opts table|nil optional configuration table passed to
-- `open_float()` when creating the window.
function M.toggle_float(float_opts)
  ensure_autocmd()
  if valid_win(M._float_win_id) then
    -- If the floating window already exists, decide whether to focus it or
    -- close it.  When the current window is not the float, focus it and
    -- reload the stored file via open_float().  When already inside the
    -- floating window, close it to toggle it off.
    local cur = vim.api.nvim_get_current_win()
    if cur == M._float_win_id then
      -- Close the floating window.  Force close = true to avoid prompts.
      vim.api.nvim_win_close(M._float_win_id, true)
      -- Close any marks menu associated with this floating window
      M.close_marks_menu()
      M._float_win_id = nil
    else
      -- Focus the existing float and refresh its contents
      M.open_float(float_opts)
    end
  else
    -- No float exists; open a new one
    M.open_float(float_opts)
  end
end

--- Default key mapping used by the plugin for the vertical split.  The
-- default is `<C-V>`, but terminal users may wish to remap this to
-- something else.  See |termkey| for details on available mappings.
-- The mapping only applies to normal mode.
local default_vsplit_key = '<C-V>'

--- Default key used to toggle the floating window.  The default is
-- `<C-,>` which is unlikely to conflict with other mappings.  Users
-- may override this via the `float_key` option to `setup()`.
local default_float_key = '<C-,>'

--- Default key used to mark files or open the mark selector in the floating
-- window.  The mark key is only mapped within the floating window’s buffer
-- so that it has no effect elsewhere.  Pressing this key on a file that
-- has not yet been marked adds it to the mark list; pressing it again
-- when the current file is already marked opens the selection menu to
-- choose another marked file.
local default_marks_key = '<C-m>'

-- Default key used to open the marks selection window within the floating
-- window.  When pressed inside the floating window, it displays a centred
-- square floating menu listing all marked files for quick selection.  This
-- mapping is defined only within the floating buffer.  Users can override
-- it via the `marks_menu_key` option passed to `setup()`.
local default_marks_menu_key = '<C-;>'

--- Set up the plugin.  You should call this from your configuration file
-- if you want to override the default mapping or adjust behaviour.
--
-- Example:
-- ```lua
-- require('last_vsplit').setup({
--   key = '<Leader>v',
-- })
-- ```
--
-- @param opts table|nil configuration options
function M.setup(opts)
  opts = opts or {}
  -- Determine the keys used for the vertical split and the floating window.
  -- For backwards compatibility, `opts.key` still overrides the vsplit
  -- mapping.
  local vs_key = opts.key or opts.vsplit_key or default_vsplit_key
  local float_key = opts.float_key or default_float_key
  local float_opts = opts.float_opts or {}

  -- Keys used for marking/unmarking files and opening the marks menu within
  -- the floating window.  These mappings apply only inside the floating
  -- buffer.  `marks_key` toggles the mark on the current file.  `marks_menu_key`
  -- opens a selection menu listing all marked files.
  M._marks_key = opts.marks_key or default_marks_key
  M._marks_menu_key = opts.marks_menu_key or default_marks_menu_key

  ensure_autocmd()
  -- Mapping for the vertical split.  The buffer and description are
  -- left global since this is a global command.  If you wish to scope
  -- the mapping to certain buffers, set `opts.buffer` when calling
  -- setup().
  vim.keymap.set('n', vs_key, function()
    M.open_split()
  end, {
    desc = 'Open a vertical split and restore the last file from that split',
    silent = true,
    noremap = true,
    nowait = true,
  })

  -- Mapping for toggling the floating window.  It will open the float
  -- on the right side or close it if it already exists.  Users can
  -- override the default float size and border via `float_opts`.
  vim.keymap.set('n', float_key, function()
    M.toggle_float(float_opts)
  end, {
    desc = 'Toggle a floating window showing the last file from that window',
    silent = true,
    noremap = true,
    nowait = true,
  })

  -- Global mappings for mark toggling and the marks menu.  These are
  -- defined without the `buffer` option so that they persist across
  -- buffer changes inside the floating window.  The handler functions
  -- check whether the current window is the floating window and return
  -- immediately when invoked elsewhere, so they do not interfere with
  -- normal editing in other windows.  Users can override these keys via
  -- `marks_key` and `marks_menu_key`.
  if M._marks_key then
    vim.keymap.set('n', M._marks_key, function()
      M.toggle_mark()
    end, {
      desc = 'Toggle mark on the current file in the floating window',
      silent = true,
      noremap = true,
      nowait = true,
    })
  end
  if M._marks_menu_key then
    vim.keymap.set('n', M._marks_menu_key, function()
      M.open_marks_menu()
    end, {
      desc = 'Open marked files selection menu',
      silent = true,
      noremap = true,
      nowait = true,
    })
  end
end

-- If the module is loaded from the `plugin/` directory, automatically
-- initialise the plugin with default settings.  This is optional; users
-- can call `setup()` manually instead.  Check whether `vim` exists in
-- case the file is loaded in a non‑Neovim environment.
if vim and vim.api then
  -- Attempt to detect whether we are running in the plugin context by
  -- checking package.loaded.  If this file is loaded from `plugin/*`, we
  -- won't have called setup yet.  In this case use the defaults.
  local ok, _ = pcall(function() return package.loaded['last_vsplit'] end)
  if not ok then
    M.setup()
  end
end

return M
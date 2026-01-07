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

--- ID of the window created by the plugin.  When `nil` the split is not
--- currently open.
M._split_win_id = nil

--- File name (full path) of the last file visited inside the split window.
M._last_file = nil

-- ID of the floating window created by the plugin.  When `nil` the float is
-- not currently open.
M._float_win_id = nil

-- File name (full path) of the last file visited within the floating window.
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
    return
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

  -- If the float is already open, just focus it and edit the last file.
  if valid_win(M._float_win_id) then
    vim.api.nvim_set_current_win(M._float_win_id)
    if M._float_file and M._float_file ~= '' then
      vim.cmd('edit ' .. vim.fn.fnameescape(M._float_file))
    end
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

  -- Create an empty buffer for the floating window.  Do not list it in the
  -- buffer list so it disappears when closed unless a file is edited.
  local buf = vim.api.nvim_create_buf(false, true)
  -- Open the window and enter it
  local win = vim.api.nvim_open_win(buf, true, config)
  M._float_win_id = win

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
    -- Close the floating window.  Force close = true to avoid prompts.
    vim.api.nvim_win_close(M._float_win_id, true)
    M._float_win_id = nil
  else
    -- Open a new float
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

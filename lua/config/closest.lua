--[[
  custom_fzf_closest_files.lua

  This module extends the behaviour of the `fzf-lua` plugin by providing
  a custom file picker that prioritises files located in the same
  directory as the currently open buffer.  When invoked, the picker
  collects all files from the current working directory (or a user
  supplied `cwd`), groups those that reside inside the directory of
  the active buffer and displays at most five of them at the top of
  the list.  All other files are appended afterwards.  Entries retain
  their relative paths which keeps the output friendly for fuzzy
  matching while still preserving the original hierarchy.

  The picker exposes a single function, `closest_files(opts)`, which
  can be called directly from Lua or bound to a Vim command or key
  mapping.  It forwards most options to `fzf-lua` so users may
  customise prompts, previewers, actions, window options and more.

  Example usage in your Neovim configuration:

    local closest = require('custom_fzf_closest_files')
    vim.keymap.set('n', '<leader>ff', function()
      closest.closest_files()
    end, { desc = 'Find files (prioritise current dir)' })

  You may also override the default working directory via the
  `opts.cwd` parameter:

    closest.closest_files({ cwd = '/path/to/project/root' })

  This implementation attempts to use `fd` or `ripgrep` for quick
  file discovery if available on your system.  Falling back to a
  portable `find` invocation ensures reasonable behaviour on systems
  without either tool.

  Note: This module requires the `fzf-lua` plugin to be installed and
  available on your Lua path.  It does not register any commands on
  its own.
--]]

local M = {}

---Gather a list of files from the provided directory.  The function
---attempts to prefer `fd` or `ripgrep` if installed for performance
---reasons.  The returned paths are relative to the supplied root.
---@param root string
---@return table
local function get_files(root)
  -- Ensure we have an absolute path to work with
  root = vim.fn.fnamemodify(root, ':p')
  -- Determine which external program to use
  local use_fd = vim.fn.executable('fd') == 1
  local use_fdfind = not use_fd and vim.fn.executable('fdfind') == 1
  local use_rg = vim.fn.executable('rg') == 1
  local cmd
  if use_fd then
    -- `fd` is fast and honours .gitignore by default.  We ask it to
    -- include hidden files and follow symlinks and exclude the .git
    -- directory explicitly.  The trailing '.' restricts search to
    -- root.
    cmd = string.format('cd %s && fd --type f --hidden --follow --exclude .git .', vim.fn.shellescape(root))
  elseif use_fdfind then
    -- Some systems install `fd` as `fdfind` (e.g. Debian based).  Use
    -- the same arguments.
    cmd = string.format('cd %s && fdfind --type f --hidden --follow --exclude .git .', vim.fn.shellescape(root))
  elseif use_rg then
    -- `ripgrep` can list files via `--files`.  We include hidden
    -- files and follow symlinks.  Ripgrep always respects
    -- `.gitignore` rules by default.
    cmd = string.format('cd %s && rg --files --hidden --follow', vim.fn.shellescape(root))
  else
    -- Fallback to POSIX find.  Exclude the .git directory and print
    -- paths relative to the root.  Not as fast as fd/rg but works
    -- everywhere.  The `find` invocation prints file paths starting
    -- with `./` relative to the current directory; we later strip
    -- this prefix.
    cmd = string.format('cd %s && find . -type f -not -path "./.git/*"', vim.fn.shellescape(root))
  end
  local ok, result = pcall(vim.fn.systemlist, cmd)
  if not ok then
    return {}
  end
  local files = {}
  for _, line in ipairs(result) do
    -- Remove a leading './' if present and ignore empty lines
    local rel = line:gsub('^%./', '')
    if rel ~= '' then
      table.insert(files, rel)
    end
  end
  return files
end

---Compute a relative "closeness" score for a file based upon its
---relationship to the current buffer's directory.  Files located in
---the same directory or one of its subdirectories will return a
---finite score based upon their depth.  All other files return
---math.huge to indicate they are not in the vicinity.
---@param abs_path string absolute path of the file
---@param cur_dir string absolute path of the buffer directory
---@return integer score
local function closeness_score(abs_path, cur_dir)
  -- Ensure directory ends with a path separator for prefix matching
  if not cur_dir:match('/$') then
    cur_dir = cur_dir .. '/'
  end
  if abs_path:sub(1, #cur_dir) == cur_dir then
    -- Drop the directory prefix and compute how many subdirectory
    -- separators remain.  Depth zero means file is in the same
    -- directory, depth one means it's in a child directory, etc.
    local subpath = abs_path:sub(#cur_dir + 1)
    local depth = 0
    for _ in subpath:gmatch('/') do
      depth = depth + 1
    end
    return depth
  end
  return math.huge
end

---Create a sorted list of files prioritising those within the
---current buffer's directory.  At most `limit` files from the
---`within` category will be placed at the top.  Remaining files
---(including additional `within` entries beyond the limit) are
---appended afterwards.  Sorting within each group preserves the
---underlying discovery order by default.  If `order_within` is
---provided, it must be a comparator accepting two entries and
---returning boolean for sorting the `within` group.
---@param files table list of relative file paths
---@param cwd string absolute current working directory
---@param cur_dir string absolute directory of current buffer
---@param limit integer maximum number of `within` files to prioritise
---@param order_within function? optional comparator for within files
---@return table sorted list
local function sort_by_closeness(files, cwd, cur_dir, limit, order_within)
  local within = {}
  local others = {}
  for _, rel in ipairs(files) do
    -- Resolve the absolute path for scoring
    local abs = vim.fn.resolve(cwd .. '/' .. rel):gsub('//+', '/')
    local score = closeness_score(abs, cur_dir)
    local entry = { rel = rel, score = score }
    if score < math.huge then
      table.insert(within, entry)
    else
      table.insert(others, entry)
    end
  end
  -- Optionally sort the within group using the supplied comparator.  If
  -- none is provided we sort by ascending score then lexicographically.
  if order_within then
    table.sort(within, order_within)
  else
    table.sort(within, function(a, b)
      if a.score == b.score then
        return a.rel < b.rel
      end
      return a.score < b.score
    end)
  end
  -- Build the final list with up to `limit` `within` entries at the top.
  local result = {}
  local count = 0
  for _, entry in ipairs(within) do
    if count < limit then
      table.insert(result, entry.rel)
      count = count + 1
    else
      -- Additional within entries will be appended with the rest
      table.insert(others, entry)
    end
  end
  for _, entry in ipairs(others) do
    table.insert(result, entry.rel)
  end
  return result
end

---Main entry point.  Launch an FZF picker listing files with those
---closest to the current buffer's directory appearing first.  It
---honours `fzf-lua` configuration and forwards most options as-is to
---the underlying call.  Additional `opts` may include:
---  • `cwd`: override the base directory used to search for files
---  • `limit`: override how many files from `cur_dir` to prioritise
---  • `order_within`: comparator for sorting within-group entries
---  • Any other options recognised by `fzf-lua`
---@param opts table
function M.closest_files(opts)
  opts = opts or {}
  -- Lazily load fzf-lua so the user isn't penalised on startup if
  -- they aren't using this picker.
  local ok_fzf, fzf = pcall(require, 'fzf-lua')
  if not ok_fzf then
    vim.notify('fzf-lua is not installed.  closest_files picker unavailable.', vim.log.levels.ERROR)
    return
  end
  local actions = require('fzf-lua.actions')
  -- Determine the working directory and current buffer directory
  local cwd = opts.cwd or vim.loop.cwd()
  cwd = vim.fn.fnamemodify(cwd, ':p')
  local cur_dir = vim.fn.expand('%:p:h')
  cur_dir = vim.fn.fnamemodify(cur_dir, ':p')
  -- Gather files relative to cwd
  local file_list = get_files(cwd)
  -- How many close files to prioritise (default 5)
  local limit = opts.limit or 5
  -- Sort file list by closeness.  Provide a comparator on the within
  -- group if the caller supplied one in opts.order_within
  local sorted = sort_by_closeness(file_list, cwd, cur_dir, limit, opts.order_within)
  -- Compose default options for fzf-lua.  We specify actions to
  -- emulate the behaviour of the built-in files picker.  Use
  -- tiebreak=index so fzf preserves our supplied order as much as
  -- possible when ranking results.
  local default_opts = {
    cwd = cwd,
    prompt = 'Files❯ ',
    actions = {
      ['default'] = actions.file_edit,
      ['ctrl-s'] = actions.file_split,
      ['ctrl-v'] = actions.file_vsplit,
      ['ctrl-t'] = actions.file_tabedit,
      ['alt-q'] = actions.file_sel_to_qf,
      ['alt-Q'] = actions.file_sel_to_ll,
      ['alt-i'] = actions.toggle_ignore,
      ['alt-h'] = actions.toggle_hidden,
      ['alt-f'] = actions.toggle_follow,
    },
    fzf_opts = {
      ['--tiebreak'] = 'index',
    },
    -- Use the builtin previewer if available so users can glance at
    -- file contents.  It can be overridden by passing
    -- `previewer=false` or another previewer in opts.
    previewer = 'builtin',
  }
  -- Merge user supplied options, favouring values in opts.  We don't
  -- merge `opts.limit` or `opts.order_within` since those are used
  -- internally.  The remainder of opts are forwarded to fzf-lua.
  local call_opts = vim.tbl_deep_extend('force', default_opts, opts)
  call_opts.limit = nil
  call_opts.order_within = nil
  -- Execute the picker.  Pass a table of strings to fzf_exec.  This
  -- will spawn fzf with our customised list and options.
  fzf.fzf_exec(sorted, call_opts)
end

return M

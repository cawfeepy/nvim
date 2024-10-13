local M = {}
local telescope = require('telescope')
local finders = require('telescope.finders')
local pickers = require('telescope.pickers')
local sorters = require('telescope.sorters')
local actions = require('telescope.actions')
local action_state = require('telescope.actions.state')
local Path = require('plenary.path')
local devicons = require('nvim-web-devicons')

M.custom_find_files = function()
  -- Get the current buffer's directory
  local current_buffer = vim.api.nvim_get_current_buf()
  local current_file = vim.api.nvim_buf_get_name(current_buffer)
  local current_dir = vim.fn.fnamemodify(current_file, ":p:h")

  -- Function to get files from a directory
  local function get_files_from_dir(dir)
    local command = {'rg', '--files', '--hidden', '--glob', '!.git/*', dir}
    local handle = io.popen(table.concat(command, ' '))
    local result = handle:read("*a")
    handle:close()
    return vim.split(result, '\n', { trimempty = true })
  end

  -- Get files from the current directory
  local current_dir_files = get_files_from_dir(current_dir)

  -- Get files from the project root (or current working directory)
  local project_files = get_files_from_dir(vim.loop.cwd())

  -- Remove duplicates from project_files that are already in current_dir_files
  local seen = {}
  for _, file in ipairs(current_dir_files) do
    seen[file] = true
  end

  local unique_project_files = {}
  for _, file in ipairs(project_files) do
    if not seen[file] then
      table.insert(unique_project_files, file)
    end
  end

  -- Combine the lists
  local all_files = vim.list_extend(current_dir_files, unique_project_files)

  local max_results = 30
  if #all_files > max_results then
    all_files = { unpack(all_files, 1, max_results) }
  end

  -- Create a custom finder
  local finder = finders.new_table {
    results = all_files,
    entry_maker = function(entry)
      local filename = Path:new(entry):make_relative(vim.loop.cwd())
      local icon, icon_highlight = devicons.get_icon(filename, nil, { default = true })
      return {
        value = entry,
        display = icon .. ' ' .. filename,
        ordinal = entry,
        icon_highlight = icon_highlight,
      }
    end,
  }

  -- Use the custom finder in a picker
  pickers.new({}, {
    prompt_title = "Find Files (Current Dir First)",
    finder = finder,
    sorter = sorters.get_fuzzy_file(),
    attach_mappings = function(prompt_bufnr, map)
      actions.select_default:replace(function()
        actions.close(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if selection then
          vim.cmd('edit ' .. selection.value)
        end
      end)
      return true
    end,
  }):find()
end

return M

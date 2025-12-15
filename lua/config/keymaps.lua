-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
vim.o.timeoutlen = 625
local keymap = vim.keymap.set
local silent = { silent = true }
local silent_opts = { silent = true, noremap = true }

keymap("i", "kj", "<ESC>", silent)
vim.api.nvim_set_keymap('i', '<C-l>', '<C-o>A', { noremap = true, silent = true })

keymap("n", "<C-8>", ":split<CR>", silent_opts)
keymap("n", "<C-9>", ":vsplit<CR>", silent_opts)
keymap("n", "<C-0>", ":close<CR>", silent_opts)
keymap("n", "<leader>q", ":q<CR>")
keymap("n", "<esc>", ":noh<cr>", silent_opts)
keymap("n", "gp", "<cmd>lua require('goto-preview').goto_preview_definition()<CR>", silent_opts)
keymap("n", "q", "<cmd>lua require('goto-preview').close_all_win()<CR>", silent_opts)
keymap("n", "<leader>ta", ":$tabnew<CR>", silent_opts)
keymap("n", "<leader>tc", ":tabclose<CR>", silent_opts)
keymap("n", "<leader>to", ":tabonly<CR>", silent_opts)
keymap("n", "<leader>tn", ":tabn<CR>", silent_opts)
keymap("n", "<leader>tp", ":tabp<CR>", silent_opts)
-- move current tab to previous position
keymap("n", "<leader>tmp", ":-tabmove<CR>", silent_opts)
-- move current tab to next position
keymap("n", "<leader>tmn", ":+tabmove<CR>", silent_opts)
-- keymap("n", "<leader><leader>", "<cmd>TelescopeCurDirSorted<CR>", silent_opts)

keymap("n", "<leader>j", "^", silent_opts)
keymap("n", "<leader>k", "$", silent_opts)

-- local builtin = require("telescope.builtin")
-- keymap('n', '<leader>fs', builtin.lsp_dynamic_workspace_symbols, { desc = 'Telescope dynamic workspace' })
keymap("i", "<C-U>", "<C-O>gUiw<Esc>ea", { noremap = true, silent = true })



--To make the resizing more intuitive, you can determine the behavior of the resize keys based on which side of the window you're currently in. This can be achieved by dynamically checking the position of the window and applying the appropriate resize logic.
local function adjust_window(direction, delta)
  -- direction: width is "x" and height is "y"
  -- delta: whether to "increase" or "decrease"

  local win_pos = vim.fn.winnr()
  local position
  if direction == "x" then
    position = "vertical"
  elseif direction == "y" then
    position = "horizontal"
  end

  local resize = position.." resize "
  if delta == "increase" then
    vim.cmd((win_pos == vim.fn.winnr("$") and resize.."-3") or resize.."+3")
  elseif delta == "decrease" then
    vim.cmd((win_pos == vim.fn.winnr("$") and resize.."+3") or resize.."-3")
  end
end

-- Increase/decrease window width
keymap('n', '<leader>\'',
  function() adjust_window("x", "increase") end,
  silent_opts)
keymap('n', '<leader>;',
  function() adjust_window("x", "decrease") end,
  silent_opts)
-- Increase/decrease window height remains the same
keymap('n', '<c-]>',
  function() adjust_window("y", "increase") end,
  silent_opts)
keymap('n', '<c-[>',
  function() adjust_window("y", "decrease") end,
  silent_opts)

-- Store the original diagnostics handler
local diagnostics_active = true
local original_publish_diagnostics = vim.lsp.handlers["textDocument/publishDiagnostics"]

local diagnostics_active = true

function ToggleDiagnostics()
  diagnostics_active = not diagnostics_active
  if diagnostics_active then
    vim.diagnostic.enable(true)
    print("Diagnostics enabled")
  else
    vim.diagnostic.enable(false)
    print("Diagnostics disabled")
  end
end

-- Map the toggle function to a key (e.g., <leader>d)
vim.api.nvim_set_keymap('n', '<leader>dd', ':lua ToggleDiagnostics()<CR>', { noremap = true, silent = true })

--
--local lazyMapping = { silent = true, noremap = false  }
--keymap("n", "<leader>ll", ":Lazy<CR>", lazyMapping)
--keymap("n", "<leader>lg", ":LazyGit<CR>", silent_opts)

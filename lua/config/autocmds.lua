-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here

vim.api.nvim_create_autocmd("BufWritePre", {
  pattern = "*",
  callback = function()
    local pos = vim.api.nvim_win_get_cursor(0)
    vim.cmd([[%s/\s\+$//e]])
    vim.api.nvim_win_set_cursor(0, pos)
  end,
})

-- local sorter = require("config.telescope-sort")
-- vim.api.nvim_create_user_command('TelescopeCurDirSorted', sorter.custom_find_files, {})
-- vim.api.nvim_create_autocmd("FileType", {
--   pattern = "TelescopePrompt",
--   callback = function()
--     require('cmp').setup.buffer({
--       completion = {
--         autocomplete = false
--       }
--     })
--   end,
-- })

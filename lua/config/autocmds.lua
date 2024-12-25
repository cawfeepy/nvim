-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
-- Add any additional autocmds here
local sorter = require("config.telescope-sort")
vim.api.nvim_create_user_command('TelescopeCurDirSorted', sorter.custom_find_files, {})
vim.api.nvim_create_autocmd("FileType", {
  pattern = "TelescopePrompt",
  callback = function()
    require('cmp').setup.buffer({
      completion = {
        autocomplete = false
      }
    })
  end,
})

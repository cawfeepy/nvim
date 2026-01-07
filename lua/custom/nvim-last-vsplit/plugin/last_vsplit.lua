-- plugin/last_vsplit.lua
-- This file is loaded automatically by Neovim when the plugin is installed in
-- a `plugin/` directory.  It simply requires the main module and calls
-- `setup()` with no arguments, which uses the default key mapping.

if vim and vim.api then
  local ok, last_vsplit = pcall(require, 'last_vsplit')
  if ok and type(last_vsplit.setup) == 'function' then
    last_vsplit.setup()
  end
end
-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")
vim.api.nvim_create_autocmd({"VimEnter"}, { command = "clearjumps" })
vim.diagnostic.config({
  float = { border = "rounded" },
  virtual_text = false,
})

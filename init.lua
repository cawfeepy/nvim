-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")
vim.api.nvim_create_autocmd({"VimEnter"}, { command = "clearjumps" })
vim.diagnostic.config({
  float = { border = "rounded" },
  virtual_text = false,
})


if vim.g.neovide then
    vim.g.neovide_cursor_animation_length = 0.03  -- snappy cursor
    vim.g.neovide_cursor_trail_length = 0.2  -- try 0.05–0.1 for a short drag
    vim.g.neovide_scroll_animation_length = 0
end



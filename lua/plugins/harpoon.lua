return {
  "ThePrimeagen/harpoon",
  config = function()
    local keymap = vim.keymap.set
    local silent_opts = { silent = true, noremap = true }
    require("harpoon").setup{}
    keymap("n", "<leader>hh", ':lua require("harpoon.ui").toggle_quick_menu()<CR>', silent_opts)
    keymap("n", "<leader>ha", ':lua require("harpoon.mark").add_file()<CR>', silent_opts)
    keymap("n", "<leader>hn", ':lua require("harpoon.ui").nav_next()<CR>', silent_opts)
    keymap("n", "<leader>hp", ':lua require("harpoon.ui").nav_prev()<CR>', silent_opts)
  end
}

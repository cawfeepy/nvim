return {
  "yorickpeterse/nvim-window",
  keys = {
    { "<leader><leader>", "<cmd>lua require('nvim-window').pick()<cr>", desc = "nvim-window: Jump to window" },
  },
  config = function ()
    require('nvim-window').setup({
      chars = {
        'a', 's', 'd', 'f', 'h', 'j', 'k', 'l', ';'
      }
    })
  end,
}


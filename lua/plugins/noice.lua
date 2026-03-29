return {
  "folke/noice.nvim",
  commit = "d9328ef",
  config = function(_, opts)
    require("noice").setup(opts)
  end,
  opts = {
    lsp = {
      signature = {
        enabled = false,
        auto_open = {
          enabled = false,
        },
      },
    },
  },
}

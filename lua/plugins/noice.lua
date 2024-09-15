return {
  "folke/noice.nvim",
  commit = "d9328ef",
  config = function (_, opts)
    require("noice").setup(opts)

  end,
  opts = {
    lsp = {
      signature = {
        auto_open = {
          enabled = false
        }
      }
    }
  }
}

return {
  "mason-org/mason-lspconfig.nvim",
  dependencies = {
      "mason-org/mason-lspconfig.nvim",
  },
  config = function()
    require("mason").setup()
    local mason_lspconfig = require("mason-lspconfig")
    mason_lspconfig.setup({
      ensured_installed = {
        "lua_ls",
        "pyright",
        "somesass_ls",
        "tailwindcss",
        "ts_ls"
      }
    })
  end
}

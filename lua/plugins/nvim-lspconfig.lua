local lsp_capabilities = require("cmp_nvim_lsp").default_capabilities()
return {
  "neovim/nvim-lspconfig",
  ginit = {
    vim.keymap.set("n", "<leader>ih", function()
      if vim.version().minor >= 10 then
        vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
      end
    end, { desc = "LSP | Toggle Inlay Hints", silent = true }),
  },
  config = function(_, opts)
    require("lspconfig")
    inlay_hints = { enabled = true }
  end,
}

local lsp_capabilities = require("cmp_nvim_lsp").default_capabilities()
return {
  "neovim/nvim-lspconfig",
  -- dependencies = {"mason-lspconfig.nvim"},
  ginit = {
    vim.keymap.set("n", "<leader>ih", function()
      if vim.version().minor >= 10 then
        vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
      end
    end, { desc = "LSP | Toggle Inlay Hints", silent = true }),
  },
  config = function(_, opts)
    local lspconfig = require("lspconfig")
    inlay_hints = { enabled = true }
    --lspconfig["lua_ls"].setup({})
    --   lspconfig.tsserver.setup({
    --     capabilities = lsp_capabilities,
    --     handlers = {
    --       ["textDocument/definition"] = require("plugins.lsp.filters.ts-filters").documentHandler
    --     },
    --     on_attach = function (_, bufnr)
    --     end
    --   })
  end,
  --setup = {},

  -- opts = {
  --   ---@type lspconfig.options
  --   servers = {
  --     cssls = {},
  --     pyright = {},
  --     html = {},
  --     yamlls = {
  --       settings = {
  --         yaml = {
  --           keyOrdering = false,
  --         },
  --       },
  --     },
  --   },
  -- },
}

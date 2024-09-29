local on_attach = require("plugins.lsp.opts").on_attach
local capabilities = require("plugins.lsp.opts").capabilities

local server = {
  handlers = {
    ["textDocument/definition"] = require("plugins.lsp.filters.ts-filters").documentHandler
  },
  single_file_support = false,
  capabilities = capabilities,
  --capabilities = capabilities,
  settings = {
    -- specify some or all of the following settings if you want to adjust the default behavior
    javascript = {
      inlayHints = {
        includeInlayEnumMemberValueHints = true,
        includeInlayFunctionLikeReturnTypeHints = false,
        includeInlayFunctionParameterTypeHints = false,
        includeInlayParameterNameHints = "all", -- 'none' | 'literals' | 'all';
        includeInlayParameterNameHintsWhenArgumentMatchesName = true,
        includeInlayPropertyDeclarationTypeHints = false,
        includeInlayVariableTypeHints = true,
      },
    },
    typescript = {
      inlayHints = {
          includeInlayEnumMemberValueHints = true,
          includeInlayFunctionLikeReturnTypeHints = false,
          includeInlayFunctionParameterTypeHints = false,
          includeInlayParameterNameHints = "all", -- 'none' | 'literals' | 'all';
          includeInlayParameterNameHintsWhenArgumentMatchesName = true,
          includeInlayPropertyDeclarationTypeHints = false,
          includeInlayVariableTypeHints = true,
      },
    },
  },
}

return {
  "jose-elias-alvarez/typescript.nvim",
  init = function()
    require("lazyvim.util").lsp.on_attach(function(_, buffer)
      -- stylua: ignore
      vim.keymap.set( "n", "<leader>co", "TypescriptOrganizeImports", { buffer = buffer, desc = "Organize Imports" })
      vim.keymap.set("n", "<leader>cR", "TypescriptRenameFile", { desc = "Rename File", buffer = buffer })
    end)
  end,
  config = function()
    require("typescript").setup({
      server = server,
      go_to_source_definition = {
          fallback = true, -- fall back to standard LSP definition on failure
      },
    })
    require("null-ls").setup({
      sources = {
        require("typescript.extensions.null-ls.code-actions"),
      },
    })
  end,
}

return {
  handlers = {
    ['textDocument/definition'] = require("plugins.lsp.filters.ts-filters").documentHandler
  },
  --single_file_support = false,
  settings = {
    typescript = {
      plugins = {
        {
          name = "typescript-plugin-css-modules"
        }
      },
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

local on_attach = require("plugins.lsp.opts").on_attach
-- local capabilities = require("plugins.lsp.opts").capabilities
local lcall = require("plugins.lsp.opts").lcall
local make_lsp_keymaps = require("plugins.lsp.opts").make_lsp_keymaps


local get_tsc_keymaps = function()
  local buffer_mappings = {
    normal_mode = {
      ["go"] = {":TypescriptOrganizeImports<CR>", "[TSC] Organize Imports"},
      ["gd"] = {":TypescriptGoToSourceDefinition<CR>", "[TSC] Goto Source Definition"},
      ["gm"] = {":TypescriptAddMissingImports<CR>", "[TSC] Add Missing Imports"},
      ["gR"] = {lcall("vim.lsp.buf.rename()"), "[TSC] Rename variable"},
      ["]d"] = { lcall("vim.diagnostic.goto_next()"), "Next diagnostic" },
      ["[d"] = { lcall("vim.diagnostic.goto_prev()"), "Previous diagnostic" },  -- Fixed typo: should be `goto_prev()` for previous diagnostic
      ["gl"] = { lcall("vim.diagnostic.open_float()"), "Expand error" },
      ["gi"] = { lcall("vim.lsp.buf.implementation()"), "Goto Implementation" },
      ["K"] = { lcall("vim.lsp.buf.hover()"), "Show hover" },
      ["gD"] = { lcall("vim.lsp.buf.declaration()"), "Goto Declaration!" },
    },
    visual_mode = {},
    insert_mode = {}
  }
  return buffer_mappings
end

local server = {
  handlers = {
    ["textDocument/definition"] = require("plugins.lsp.filters.ts-filters").documentHandler
  },
  capabilities = vim.lsp.protocol.make_client_capabilities(),
  on_attach = on_attach,
  single_file_support = false,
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

return {
  -- "jose-elias-alvarez/typescript.nvim",
  -- init = function()
  --   require("lazyvim.util").lsp.on_attach(function(_, buffer)
  --     -- stylua: ignore
  --     make_lsp_keymaps(buffer, get_tsc_keymaps())
  --   end)
  -- end,
  -- config = function ()
  --   require("typescript").setup({
  --     server = server,
  --     handlers = {
  --       ["textDocument/definition"] = require("plugins.lsp.filters.ts-filters").documentHandler
  --     },
  --   })
  -- end
}

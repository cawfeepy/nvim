local lsp_capabilities = require("cmp_nvim_lsp").default_capabilities()
local on_attach = require("plugins.lsp.opts").on_attach

local function filter(arr, fn)
  if type(arr) ~= "table" then
    return arr
  end

  local filtered = {}
  for k, v in pairs(arr) do
    if fn(v, k, arr) then
      table.insert(filtered, v)
    end
  end

  return filtered
end

local function filterReactDTS(value)
  return string.match(value.targetUri, '%.d.ts') == nil
end

local make_lsp_keymaps = require("plugins.lsp.opts").make_lsp_keymaps
local lcall = require("plugins.lsp.opts").lcall


local get_tsc_keymaps = function()
  local buffer_mappings = {
    normal_mode = {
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

return
  {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile" },
    dependencies = {
      'nvim-lua/plenary.nvim'
    },
    config = function ()
      local mason_lspconfig = require('mason-lspconfig')
      local lspconfig = require("lspconfig")
      local on_attach = require("plugins.lsp.opts").on_attach
      local capabilities = require("plugins.lsp.opts").capabilities

      mason_lspconfig.setup_handlers({
        function(server_name)
          local opts = {
            on_attach = on_attach,
            capabilities = capabilities,
          }

          local require_ok, server = pcall(require, "plugins.lsp.servers." .. server_name)
          if require_ok then
            opts = vim.tbl_deep_extend("force", server, opts)
          end
          lspconfig[server_name].setup(opts)
        end
      })
    end
    -- config = function()
    --   local lspconfig = require('lspconfig')
    --   require("lazyvim.util").lsp.on_attach(function (_, buffer)
    --     make_lsp_keymaps(buffer, get_tsc_keymaps())
    --   end)
    --   lspconfig.ts_ls.setup{
    --     capabilities = lsp_capabilities,
    --     --on_attach = on_attach,
    --     handlers = {
    --      ['textDocument/definition'] = require("plugins.lsp.filters.ts-filters").documentHandler
    --     },
    --     single_file_support = false,
    --     settings = {
    --       typescript = {
    --         plugins = {
    --           {
    --             name = "typescript-plugin-css-modules"
    --           }
    --         },
    --         inlayHints = {
    --             includeInlayEnumMemberValueHints = true,
    --             includeInlayFunctionLikeReturnTypeHints = false,
    --             includeInlayFunctionParameterTypeHints = false,
    --             includeInlayParameterNameHints = "all", -- 'none' | 'literals' | 'all';
    --             includeInlayParameterNameHintsWhenArgumentMatchesName = true,
    --             includeInlayPropertyDeclarationTypeHints = false,
    --             includeInlayVariableTypeHints = true,
    --         },
    --       },
    --     },
    --   }
    -- end
  }

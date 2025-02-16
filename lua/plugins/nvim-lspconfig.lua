-- local lsp_capabilities = require("cmp_nvim_lsp").default_capabilities()
-- local on_attach = require("plugins.lsp.opts").on_attach

-- local capabilities = vim.tbl_deep_extend(
--   "force",
--   vim.lsp.protocol.make_client_capabilities(),
--   require("cmp_nvim_lsp").default_capabilities()
-- )

local make_lsp_keymaps = require("plugins.lsp.opts").make_lsp_keymaps
local lcall = require("plugins.lsp.opts").lcall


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
      -- local capabilities = lsp_capabilities

      mason_lspconfig.setup_handlers({
        function(server_name)
          local opts = {
            -- on_attach = on_attach,
            -- capabilities = capabilities,
          }

          local require_ok, server = pcall(require, "plugins.lsp.servers." .. server_name)
          if require_ok then
            opts = vim.tbl_deep_extend("force", server, opts)
          end
          lspconfig[server_name].setup(opts)
        end
      })
    end
  }

return {
  'saghen/blink.cmp',
  dependencies = {
    'rafamadriz/friendly-snippets',
    {
      'L3MON4D3/LuaSnip',
      config = function()
        local ls = require('luasnip')
        ls.setup({
          region_check_events = "CursorMoved,InsertEnter,CursorHold",
        })
        require("luasnip.loaders.from_lua").load({
            paths = { vim.fn.stdpath("config") .. "/lua/config/snippets" }
        })

        require("luasnip.loaders.from_vscode").lazy_load({})
        ls.filetype_extend("typescriptreact", { "html" })
        ls.filetype_extend("javascriptreact", { "html" })
      end,
    },
  },
  enabled = true,
  -- version = '1.*',

  ---@module 'blink.cmp'
  ---@type blink.cmp.Config
  opts = {
    enabled = function()
      local ft = vim.bo.filetype
      return ft ~= 'markdown' and ft ~= 'text'
    end,
    snippets = { preset = 'luasnip' },
    completion = {
      documentation = {
        auto_show = true,
      },
    },
    sources = {
      default = { 'lsp', 'path', 'buffer', 'snippets' },
      providers = {
        lsp = {
          name = 'Lsp',
          enabled = true,
          module = 'blink.cmp.sources.lsp',
          kind = 'LSP',
        },
        snippets = {
          name = 'Snippets',
          module = 'blink.cmp.sources.snippets',
          min_keyword_length = 0, -- Allow short triggers like "cn" or "ch"
        },
      },
    },
    signature = { enabled = true },
  },

  -- opts_extend = { 'sources.default' },
}

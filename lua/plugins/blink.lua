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
    keymap = {
      preset = 'none',
      ['<C-/>'] = { 'show', 'hide' },
      ['<CR>'] = { 'select_and_accept', 'fallback' },
      ['<Tab>'] = { 'snippet_forward', 'fallback' },
      ['<S-Tab>'] = { 'snippet_backward', 'fallback' },
      ['<C-n>'] = { function(cmp) return cmp.select_next({ on_ghost_text = true }) end, 'fallback' },
      ['<C-p>'] = { function(cmp) return cmp.select_prev({ on_ghost_text = true }) end, 'fallback' },
      ['<C-e>'] = { 'cancel', 'fallback' },
      ['<C-b>'] = { 'scroll_documentation_up', 'fallback' },
      ['<C-f>'] = { 'scroll_documentation_down', 'fallback' },
    },
    completion = {
      list = {
        max_items = 10,
      },
      trigger = {
        show_in_snippet = false,
      },
      menu = {
        auto_show = false,
        border = 'rounded',
      },
      documentation = {
        auto_show = true,
        window = { border = 'rounded' },
      },
      ghost_text = {
        enabled = true,
        show_without_selection = true,
        show_with_menu = false,
      },
    },
    sources = {
      default = { 'lsp', 'path', 'buffer', 'snippets' },
      providers = {
        lsp = {
          name = 'LSP',
          enabled = true,
          module = 'blink.cmp.sources.lsp',
          async = true,
          timeout_ms = 500,
          score_offset = 5,
        },
        snippets = {
          name = 'Snippets',
          module = 'blink.cmp.sources.snippets',
          min_keyword_length = 0,
          score_offset = 10,
          opts = {
            use_show_condition = false,
          },
        },
        buffer = {
          name = 'Buffer',
          module = 'blink.cmp.sources.buffer',
          min_keyword_length = 4,
          score_offset = -3,
        },
      },
    },
    signature = { enabled = false },
  },

  -- opts_extend = { 'sources.default' },
}

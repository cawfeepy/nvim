local function in_comment()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local ok, parser = pcall(vim.treesitter.get_parser, 0)
  if not ok or not parser then return false end
  parser:parse()
  local node = vim.treesitter.get_node({ pos = { row - 1, math.max(0, col - 1) } })
  if not node then return false end
  while node do
    if node:type() == 'comment' then return true end
    node = node:parent()
  end
  return false
end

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
      if ft == 'markdown' or ft == 'text' then return false end
      return not in_comment()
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
        enabled = function() return not in_comment() end,
        show_without_selection = true,
        show_with_menu = false,
      },
    },
    fuzzy = {
      max_typos = 0,
    },
    sources = {
      default = { 'lsp', 'path', 'buffer', 'snippets' },
      transform_items = function(ctx, items)
        local keyword = ctx.get_keyword():lower()
        if keyword == '' then return items end
        return vim.tbl_filter(function(item)
          local text = (item.filterText or item.label):lower()
          return vim.startswith(text, keyword)
        end, items)
      end,
      providers = {
        lsp = {
          name = 'LSP',
          enabled = true,
          module = 'blink.cmp.sources.lsp',
          async = true,
          timeout_ms = 500,
          score_offset = 5,
          min_keyword_length = 2,
          transform_items = function(_, items)
            return vim.tbl_filter(function(item)
              return item.kind ~= require('blink.cmp.types').CompletionItemKind.Text
            end, items)
          end,
        },
        snippets = {
          name = 'Snippets',
          module = 'blink.cmp.sources.snippets',
          min_keyword_length = 0,
          score_offset = 10,
          enabled = function()
            local ok, node = pcall(vim.treesitter.get_node)
            if not ok or not node then return true end
            local suppress = {
              'arguments', 'formal_parameters',
              'string', 'string_fragment', 'template_string',
              'comment', 'import_statement', 'jsx_attribute',
            }
            local current = node
            while current do
              local t = current:type()
              for _, s in ipairs(suppress) do
                if t == s then return false end
              end
              current = current:parent()
            end
            return true
          end,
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

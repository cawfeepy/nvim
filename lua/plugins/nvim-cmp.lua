return {
  "hrsh7th/nvim-cmp",
  -- commit = "ae644feb7",
  -- event = "InsertEnter",
  enabled=true,
  --
  dependencies = {
    'hrsh7th/cmp-nvim-lsp',
    'hrsh7th/cmp-nvim-lsp-signature-help',
    "hrsh7th/cmp-path",
    "hrsh7th/cmp-buffer",
    "L3MON4D3/LuaSnip",
    "saadparwaiz1/cmp_luasnip",
    "rafamadriz/friendly-snippets",
    "mlaursen/vim-react-snippets",
  },


  config = function()

    local status_cmp_ok, cmp_types = pcall(require, "cmp.types.cmp")
    if not status_cmp_ok then
      return
    end

    local cmp = require("cmp")
    local luasnip = require("luasnip")

    local ConfirmBehavior = cmp_types.ConfirmBehavior

    -- require("luasnip.loaders.from_vscode").load()
    -- require("vim-react-snippets").load()
    cmp.setup({
      enabled = function()
        local context = require('cmp.config.context')

        local buftype = vim.api.nvim_buf_get_option(0, 'buftype')
        local filetype = vim.api.nvim_buf_get_option(0, 'filetype')


        -- if vim.api.nvim_get_mode().mode == 'c' then
        --   return false 
        -- end
        --
        -- if not context.in_treesitter_capture("comment")
        --     and not context.in_syntax_group("Comment") then
        --   return false
        -- end

        if filetype == 'text' then
          return false
        end

        if buftype == "prompt" then
          return false
        end

        -- if context.in_treesitter_capture('string') or context.in_treesitter_capture('comment') then
        --  return false
        -- end

        if context.in_treesitter_capture('comment') then
          return false
        end

        return true

      end,
      mapping = {
        ['<C-E>'] = cmp.mapping.complete(),   -- ← pick any key Neovim can see
        ["<CR>"] = cmp.mapping(

          cmp.mapping.confirm({
            select = true,
            behavior = cmp.ConfirmBehavior.Insert,
          }),
          { "i", "c" }
        ),
        ["<C-n>"] = cmp.mapping.select_next_item({
          behavior = cmp.ConfirmBehavior.Insert,
        }),
        ["<C-p>"] = cmp.mapping.select_prev_item({
          behavior = cmp.ConfirmBehavior.Insert,
        }),
        ["<C-b>"] = cmp.mapping.scroll_docs(-5),
        ["<C-f>"] = cmp.mapping.scroll_docs(5),
        ["<C-q>"] = cmp.mapping.abort(),

        ["<Tab>"] = cmp.mapping(function(fallback)
          if luasnip.expand_or_jumpable() then
            luasnip.expand_or_jump()
          else
            fallback()
          end
        end, { "i", "s" }),

        ["<S-Tab>"] = cmp.mapping(function(fallback)
          if luasnip.jumpable(-1) then
            luasnip.jump(-1)
          else
            fallback()
          end
        end, { "i", "s" }),
      },


      window = {
        -- documentation = cmp.config.disable,
        documentation = {
          border = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" },
        },
        completion = cmp.config.window.bordered({
          winhighlight = 'Normal:CmpPmenu,CursorLine:PmenuSel,Search:None'
        }),

        max_height = 30,  -- Adjust this value as needed
      },
      -- on_config_done = nil,

      completion = {
        keyword_length = 1,
        completeopt = "menu,menuone,noinsert",
        autocomplete = false,
      },

      snippet = {
        expand = function(args)
          require("luasnip").lsp_expand(args.body) -- For `luasnip` users.
        end
      },

    -- confirm_opts = {
    --   behavior = ConfirmBehavior.Replace,
    --   select = false,
    -- },

    -- experimental = {
    --   ghost_text = true,
    --   native_menu = false,
    -- },

      sources = {
        {
          name = "path",
          option = {
            trailing_slash = true,
            label_trailing_slash = true,
          },
        },

        { name = 'nvim_lsp_signature_help' },
        {
          name = "nvim_lsp",
          max_item_count = 14,
        },
        {
          name = 'luasnip',
          option = { show_autosnippets = true }
        },
        {
          name = "nvim_lua",
        },
        {
          name = "treesitter",
          keyword_length = 4,
        },
        {
          name = "buffer",
          keyword_length = 1,
          option = {
            get_bufnrs = function()
              local bufs = {}
              for _, win in ipairs(vim.api.nvim_list_wins()) do
                bufs[vim.api.nvim_win_get_buf(win)] = true
              end
              return vim.tbl_keys(bufs)
            end,
          },
        },
      },
      formatting = {
        fields = { "kind", "abbr", "menu" },
        max_width = 0,
        -- kind_icons = lvim.icons.kind,
        source_names = {
          nvim_lsp = "(LSP)",
          emoji = "(Emoji)",
          path = "(Path)",
          calc = "(Calc)",
          cmp_tabnine = "(Tabnine)",
          vsnip = "(Snippet)",
          luasnip = "(Snippet)",
          buffer = "(Buffer)",
          tmux = "(TMUX)",
          copilot = "(Copilot)",
          treesitter = "(TreeSitter)",
        },
        duplicates = {
          buffer = 1,
          path = 1,
          nvim_lsp = 0,
          luasnip = 1,
        },
      },
  })
  end,
}

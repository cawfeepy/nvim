local TERM_PROGRAM = os.getenv("TERM_PROGRAM")
local isWezOrAlacrittyTerm = TERM_PROGRAM ~= "iTerm.app"

return {
  {
    "LazyVim/LazyVim",
  },
  {
    "ibhagwan/fzf-lua",
    opts = {
      fzf_binds = {
        ["<C-j>"] = "preview-page-down",
        ["<C-k>"]   = "preview-page-up",
      },
      fzf_args = "--no-header",   -- hides the :: <alt-h> … line

      fzf_opts = {
        ["--layout"] = "reverse-list",
        ['--keep-right'] = '',
      },
      files = {
        cwd = vim.fn.getcwd()
      },
      oldfiles = {
        -- In Telescope, when I used <leader>fr, it would load old buffers.
        -- fzf lua does the same, but by default buffers visited in the current
        -- session are not included. I use <leader>fr all the time to switch
        -- back to buffers I was just in. If you missed this from Telescope,
        -- give it a try.
        include_current_session = false,
        cwd_only = true,
      },
      previewers = {
        builtin = {
          -- fzf-lua is very fast, but it really struggled to preview a couple files
          -- in a repo. Those files were very big JavaScript files (1MB, minified, all on a single line).
          -- It turns out it was Treesitter having trouble parsing the files.
          -- With this change, the previewer will not add syntax highlighting to files larger than 100KB
          -- (Yes, I know you shouldn't have 100KB minified files in source control.)
          syntax_limit_b = 1024 * 100, -- 100KB
        },
      },
      grep = {
        -- One thing I missed from Telescope was the ability to live_grep and the
        -- run a filter on the filenames.
        -- Ex: Find all occurrences of "enable" but only in the "plugins" directory.
        -- With this change, I can sort of get the same behaviour in live_grep.
        -- ex: > enable --*/plugins/*
        -- I still find this a bit cumbersome. There's probably a better way of doing this.
        rg_glob = true, -- enable glob parsing
        glob_flag = "--iglob", -- case insensitive globs
        glob_separator = "%s%-%-", -- query separator pattern (lua): ' --'
      },
    },
  },
  -- {
  --   "Saghen/blink.cmp",
  --   enabled = false
  -- },
  {
    "pynappo/tabnames.nvim",
    config = function ()
      require("tabnames").setup()
    end
  },
  {
    "chentoast/marks.nvim",
    event = "VeryLazy",
    opts = {},
  },
  {
     "tiagovla/tokyodark.nvim",
      opts = {
          -- custom options here
      },
      config = function(_, opts)
          require("tokyodark").setup()
          vim.cmd [[colorscheme tokyodark]]
      end,
  },
  { "bluz71/vim-moonfly-colors", name = "moonfly", lazy = false, priority = 1000 },
  {
    "nvim-lua/plenary.nvim",
    lazy = false,
  },
  {
    "tpope/vim-repeat",
    enabled = true
  },
  {
    "folke/trouble.nvim",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = { use_diagnostic_signs = true },
  },
  -- {
  --   "hrsh7th/cmp-buffer",
  --   lazy = true
  -- },
  -- {
  --   "hrsh7th/cmp-path",
  --   dependencies = { 'nvim-cmp' }
  -- },
  -- {
  --   "hrsh7th/cmp-buffer",
  --   dependencies = { 'nvim-cmp' }
  -- },
  {
    "nvim-tree/nvim-web-devicons",
    enabled = true,
    lazy = true,
  },
  {
    "nvim-notify",
    enabled = false
  },
  { 
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    opts = {
			color_overrides = {
				mocha = {
					base = "#000000",
					mantle = "#000000",
					crust = "#000000",
				},
			},
    }
  },
  {
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    after = "Catppuccino.nvim", -- important
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, "😄")

    end,
  },

  -- {
  --   "nvim-lualine/lualine.nvim",
  --   event = "VeryLazy",
  --   opts = function()
  --     return {
  --       --[[add your custom lualine config here]]
  --     }
  --   end,
  -- },


}

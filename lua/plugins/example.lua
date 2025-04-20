local TERM_PROGRAM = os.getenv("TERM_PROGRAM")
local isWezOrAlacrittyTerm = TERM_PROGRAM ~= "iTerm.app"

return {
  {
    "LazyVim/LazyVim",
  },
  {
    "Saghen/blink.cmp",
    enabled = false
  },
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
  {
    "hrsh7th/cmp-buffer",
    lazy = true
  },
  {
    "hrsh7th/cmp-path",
    dependencies = { 'nvim-cmp' }
  },
  {
    "hrsh7th/cmp-buffer",
    dependencies = { 'nvim-cmp' }
  },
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

local TERM_PROGRAM = os.getenv("TERM_PROGRAM")
local isWezOrAlacrittyTerm = TERM_PROGRAM ~= "iTerm.app"

return {
  -- {
  --   "LazyVim/LazyVim",
  --   opts = {
  --     colorscheme = function()
  --       -- require("catppuccin").load()
  --     end,
  --   },
  -- },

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
    lazy = true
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
    "nvim-lualine/lualine.nvim",
    event = "VeryLazy",
    after = "Catppuccino.nvim", -- important
    opts = function(_, opts)
      table.insert(opts.sections.lualine_x, "😄")
    end,
  },
  -- { import = "lazyvim.plugins.extras.ui.mini-starter" },
  --
  -- { import = "lazyvim.plugins.extras.lang.json" },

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

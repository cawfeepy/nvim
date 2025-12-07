return {
  "nvim-treesitter/nvim-treesitter-textobjects",
  enabled = false,
  lazy = true,
  config = function ()
    require("nvim-treesitter.configs").setup {
      -- make sure the parsers you use are installed
      ensure_installed = { "javascript", "typescript", "tsx", "lua" },

      highlight = { enable = true },

      textobjects = {
        move = {
          enable     = true,
          set_jumps  = true,      -- record motion in the jumplist
          goto_next_start =  { ["]f"] = "@function.outer" },  -- → next function start
          goto_previous_start = { ["[f"] = "@function.outer" }, -- ← previous function start
          goto_next_end   = { ["]F"] = "@function.outer" },  -- → next function end
          goto_previous_end = { ["[F"] = "@function.outer" }, -- ← previous function end
        },
      },
    }
  end
}



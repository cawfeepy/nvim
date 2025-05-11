return {
  "hedyhli/outline.nvim",
  lazy = true,
  cmd = {"Outline", "OutlineOpen"},
  keys = { -- Example mapping to toggle outline
    { "<leader>O", "<cmd>Outline<CR>", desc = "Toggle outline" },
  },
  config = function()
    local symbols = require("outline").setup({
      outline_window = {
        width = 20
      }
    })
  end,
}


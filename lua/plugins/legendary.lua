return {
  "mrjones2014/legendary.nvim",
  cmd = {"Legendary"},
  keys = { -- Example mapping to toggle outline
    { "<leader>fl", "<cmd>Legendary<CR>", desc = "Toggle Legendary" },
  },
  config = function ()
    require("legendary").setup({
      keymaps = {
        extensions = {
          lazy_nvim = true,
        }
      }
    })
  end
}

return {
  "rmagatti/goto-preview",
  dependencies = { "rmagatti/logger.nvim" },
  event = "BufEnter",
  config = function ()
    require('goto-preview').setup {
      width = 100, -- Width of the floating window
      height = 35, -- Height of the floating window
    }
  end
}

return {
    "zaldih/themery.nvim",
    lazy = false,
    config = function()
      require("themery").setup({
        themes = {
        "tokyodark",
        "catppuccin-mocha",
        "moonfly",
        "catppuccin-latte",
        "rose-pine-dawn",
        "github_dark_high_contrast",
        "noctishc",
      },
        livePreview = true, -- Apply theme while picking. Default to true.
      })
    end
  }

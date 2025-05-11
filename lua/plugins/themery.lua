return {
    "zaldih/themery.nvim",
    lazy = false,
    config = function()
      require("themery").setup({
        themes = {
        "emperor",
        "github_dark_high_contrast",
        "noctishc",
        "tokyodark",
        "tomorrow-night-deepblue",
        "catppuccin-latte",
        "rose-pine-dawn",
        "github_light_default",
      },
        livePreview = true,
      })
    end
  }

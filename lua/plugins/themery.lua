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
        {
          name = "codered",
          colorscheme = "codered",
          after = [[
            -- Lighten near-black text that's unreadable on dark red backgrounds
            local overrides = {
              FoldColumn   = { bg = "#270002", fg = "#a26363" },
              ColorColumn  = { bg = "#490000", fg = "#a26363" },
              Constant     = { fg = "#cc7777" },
              Number       = { fg = "#cc7777" },
              Boolean      = { fg = "#cc7777" },
              Float        = { fg = "#cc7777" },
            }
            for group, attrs in pairs(overrides) do
              vim.api.nvim_set_hl(0, group, attrs)
            end
          ]],
        },
      },
        livePreview = true,
      })
    end
  }

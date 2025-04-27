-- lua/plugins/null-ls-mypy.lua
return {
  {
    "nvimtools/none-ls.nvim",
    event = { "BufReadPre", "BufNewFile" },
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
    config = function()
      local null_ls = require("null-ls")

      null_ls.setup({
        debounce = 250,
        default_timeout = 3000,
        sources = {
          -- mypy diagnostics
          null_ls.builtins.diagnostics.mypy.with({
            extra_args = {
              "--ignore-missing-imports",
              "--strict",
            },
            -- if needed, override the binary path:
            command = vim.fn.expand("~/.pyenv/shims/mypy"),
          }),
        },
        -- optionally tweak how diagnostics are displayed:
        -- diagnostics_format = "[#{c}] {m} ({s})",
      })
    end,
  },
}

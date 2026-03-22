return {
  "stevearc/conform.nvim",
  event = "BufWritePre",
  keys = {
    { "<leader>cf", function() require("conform").format({ async = true }) end, desc = "Format buffer" },
  },
  opts = {
    formatters_by_ft = {
      python = { "ruff_format" },
    },
    format_on_save = function(bufnr)
      if vim.bo[bufnr].filetype == "python" then
        return { timeout_ms = 3000 }
      end
    end,
  },
}

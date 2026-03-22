return {
  "nvim-treesitter/nvim-treesitter",
  build = ":TSUpdate",
  lazy = false,
  dependencies = {
    "nvim-treesitter/nvim-treesitter-textobjects",
  },
  config = function()
    local ts = require("nvim-treesitter")
    ts.setup()

    -- Install parsers (replaces the old ensure_installed)
    ts.install({
      "tsx",
      "toml",
      "fish",
      "php",
      "json",
      "yaml",
      -- "swift", -- fails to compile with current tree-sitter CLI
      "css",
      "scss",
      "html",
      "lua",
      "python",
      "typescript",
      "javascript",
      "markdown",
      "markdown_inline",
      "regex",
    })

    -- Enable treesitter indentation and incremental selection per filetype
    vim.api.nvim_create_autocmd("FileType", {
      callback = function()
        -- Enable treesitter-based indentation
        vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
      end,
    })
  end,
}

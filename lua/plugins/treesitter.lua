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

    -- Hybrid indent for TSX/JSX: treesitter for JSX tags, built-in for parens/braces
    local function tsx_indentexpr()
      local ts_indent = require("nvim-treesitter").indentexpr()
      if ts_indent >= 0 then
        return ts_indent
      end
      return vim.fn.GetTypescriptIndent()
    end
    _G._tsx_indentexpr = tsx_indentexpr

    vim.api.nvim_create_autocmd("FileType", {
      pattern = { "typescriptreact", "javascriptreact" },
      callback = function()
        vim.bo.indentexpr = "v:lua._tsx_indentexpr()"
      end,
    })

    -- Treesitter indent for all other filetypes
    local tsx_filetypes = { typescriptreact = true, javascriptreact = true }
    vim.api.nvim_create_autocmd("FileType", {
      callback = function()
        if not tsx_filetypes[vim.bo.filetype] then
          vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
      end,
    })
  end,
}

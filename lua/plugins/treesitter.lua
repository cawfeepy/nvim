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
        -- Fix treesitter double-indent: object_type inside formal_parameters
        -- both add @indent.begin, causing 2x indentation
        local ok, node = pcall(vim.treesitter.get_node)
        if ok and node then
          local in_object_type = false
          local in_formal_params = false
          local cur = node
          while cur do
            local t = cur:type()
            if t == "object_type" then in_object_type = true end
            if t == "formal_parameters" then in_formal_params = true end
            cur = cur:parent()
          end
          if in_object_type and in_formal_params then
            return math.max(ts_indent - vim.bo.shiftwidth, 0)
          end
        end
        return ts_indent
      end
      return vim.fn.GetTypescriptIndent()
    end
    _G._tsx_indentexpr = tsx_indentexpr

    vim.api.nvim_create_autocmd("FileType", {
      pattern = { "typescriptreact", "javascriptreact" },
      callback = function()
        vim.bo.indentexpr = "v:lua._tsx_indentexpr()"
        -- Remove 0{ and 0} from indentkeys so typing { or } inside JSX
        -- doesn't trigger re-indentation (treesitter returns wrong indent for these)
        local parts = vim.split(vim.bo.indentkeys, ",")
        parts = vim.tbl_filter(function(k) return k ~= "0{" and k ~= "0}" end, parts)
        vim.bo.indentkeys = table.concat(parts, ",")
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

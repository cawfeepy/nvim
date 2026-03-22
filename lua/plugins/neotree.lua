-- https://www.reddit.com/r/neovim/comments/17ysbe4/neotree_root_name/
return {
  "nvim-neo-tree/neo-tree.nvim",
  config = true,
  opts = {
    open_files_do_not_replace_types = { "terminal", "Trouble", "qf", "edgy" },
    window = {
      width = 36,
    },
    filesystem = {
      -- components = {
      --     name = function(config, node, state)
      --         local C = require('neo-tree.sources.common.components')
      --         local name = C.name(config, node, state)
      --         if node:get_depth() == 1 then
      --             name.text = vim.fs.basename(vim.loop.cwd() or '')
      --         end
      --         return name
      --     end,
      -- },
      filtered_items = {
        hide_dotfiles = false,
        hide_gitignored = true,
        never_show = { "node_modules", ".git"}
      }
    }
  }
}

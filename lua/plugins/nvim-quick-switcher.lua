return {
  "Everduin94/nvim-quick-switcher",
  config = function()
    local opts = { noremap = true, silent = true }

    local function find(file_regex, opts)
      return function() require('nvim-quick-switcher').find(file_regex, opts) end
    end

    vim.keymap.set("n", "<leader>oc", find('.+component|[A-Z][a-zA-Z0-9]*\\.tsx', { regex = true, maxdepth=1 }), opts)
    vim.keymap.set("n", "<leader>oS", find('.+css|.+scss|.+sass', { regex = true, prefix='full' }), opts)
    vim.keymap.set("n", "<leader>orm", find('.+model.ts|.+models.ts|.+types.ts', { regex = true, maxdepth= 1 }), opts)
    vim.keymap.set("n", "<leader>ot", find('.+test|.+spec', { regex = true, maxdepth=1 }), opts)
    vim.keymap.set("n", "<leader>os", find('.+story', { regex = true, maxdepth=1 }), opts)

  end
}

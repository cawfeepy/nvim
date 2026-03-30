return {
  {
    "last-vsplit", -- A name for the plugin
    dir = vim.fs.joinpath(vim.fn.stdpath("config"), "lua", "custom", "nvim-last-vsplit"),
    enabled = false,
    lazy = false, -- Set to true if you want it to load only when needed
    config = function()
      require("last_vsplit")
    end,
  },
}

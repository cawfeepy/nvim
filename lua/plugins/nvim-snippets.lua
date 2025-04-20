return {
  {
    "garymjr/nvim-snippets",
    dependencies = {
      "rafamadriz/friendly-snippets",
    },
    opts = { 
      search_paths = { vim.fn.stdpath("config") .. "snippets" },
      global_snippets = { "all", "global" }
    },
  },
}

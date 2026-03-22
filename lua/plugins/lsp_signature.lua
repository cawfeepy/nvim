return {
  "ray-x/lsp_signature.nvim",
  enabled = false,
  event = "VeryLazy",
  config = function ()
    require'lsp_signature'.setup()
  end
  -- config = function ()
  --   require'lsp_signature'.setup{
  --   }
  -- end
  -- config = function(_, opts) require'lsp_signature'.setup(opts) end
}

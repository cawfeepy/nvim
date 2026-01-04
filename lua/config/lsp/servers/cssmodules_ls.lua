return {
  filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
  on_attach = function(client, bufnr)
    client.server_capabilities.definitionProvider = false
  end,
}

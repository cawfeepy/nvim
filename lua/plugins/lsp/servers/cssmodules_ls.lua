return {

  on_attach = function(client, bufnr)
    -- cssmodules_ls gives hover/completion,
    -- but we let tsserver own go‑to‑definition
    client.server_capabilities.definitionProvider = false
  end
}

-- lua_ls config
return {
  cmd = {"lua-language-server", '--stdio'},
  filetypes = { 'lua' },
  settings = {
    Lua = {
      semantic = {
        enable = false,
      },
      hint = { enable = true },
      diagnostics = {
        globals = { "vim" },
      },
      telemetry = { enable = false },
    },
  },
}

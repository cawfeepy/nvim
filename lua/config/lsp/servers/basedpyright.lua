-- basedpyright config
return {
  cmd = {'basedpyright-langserver', '--stdio'},
  filetypes = {'python'},
  settings = {
    basedpyright = {
      analysis = {
        diagnosticSeverityOverrides = {
          reportImplicitStringConcatenation = "warning",
          reportUnreachable = "none",
          reportIncompatibleVariableOverride = "none"
        },
        diagnosticMode = "workspace",
        typeCheckingMode = "basic",
        reportImplicitStringConcatenation = true,
        autoImportCompletions = true,
        pythonPath = "/Users/work/.pyenv/shims/python"
      },
    },
  },
}

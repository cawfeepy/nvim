-- basedpyright config
return {
  cmd = {'nice', '-n', '19', 'basedpyright-langserver', '--stdio'},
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
        pythonPath = vim.fn.expand("~/.pyenv/shims/python"),
        exclude = {
          "**/.venv",
          "**/venv",
          "**/__pycache__",
          "**/.git",
          "**/build",
          "**/dist",
        },
      },
    },
  },
}

return {
  cmd = {'typescript-language-server', '--stdio'},
  filetypes = {'typescript', 'typescriptreact', 'javascript', 'javascriptreact'},
  handlers = {
    ["textDocument/definition"] = function(err, result, ctx, config)
      if err ~= nil then
        vim.notify("LSP Error: " .. err, vim.log.levels.ERROR)
        return
      end

      if not result or vim.tbl_isempty(result) then
        vim.notify("No definition found")
        return
      end

      if not vim.tbl_islist(result) then
        result = { result }
      end

      local filtered = {}
      for _, loc in ipairs(result) do
        local uri = loc.uri or loc.targetUri
        if not uri:match("%.d%.ts$") then
          table.insert(filtered, loc)
        end
      end

      if not vim.tbl_isempty(filtered) then
        return vim.lsp.handlers["textDocument/definition"](nil, filtered, ctx, config)
      end
    end,
  },
  single_file_support = false,
  settings = {
    typescript = {
      init_options = {
        preferences = {
          includeCompletionsForModuleExports = true,
          includeCompletionsWithSnippetText = true,
          includeCompletionsForImportStatements = true,
          importModuleSpecifierPreference = "project-relative",
          completeFunctionCalls = true,
        }
      },
      suggest = {
        completeFunctionCalls = true
      },
      plugins = {
        {
          name = "typescript-plugin-css-modules"
        }
      },
      referencesCodeLens = { enabled = true },
      inlayHints = {
          includeInlayEnumMemberValueHints = true,
          includeInlayFunctionLikeReturnTypeHints = false,
          includeInlayFunctionParameterTypeHints = false,
          includeInlayParameterNameHints = "all", -- 'none' | 'literals' | 'all';
          includeInlayParameterNameHintsWhenArgumentMatchesName = true,
          includeInlayPropertyDeclarationTypeHints = false,
          includeInlayVariableTypeHints = true,
      },
    },
  },
}

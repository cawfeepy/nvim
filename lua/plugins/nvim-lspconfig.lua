return {
  'neovim/nvim-lspconfig',
  dependencies = {
    "mason-org/mason.nvim",
    "mason-org/mason-lspconfig.nvim" },
  config = function()
    local capabilities = require('blink.cmp').get_lsp_capabilities()

    local function lcall(func)
      return "<cmd>lua " .. func .. "<CR>"
    end

    local function make_lsp_keymaps(bufnr, bufmappings)
      local mappings = {
        normal_mode = "n",
        insert_mode = "i",
        visual_mode = "v",
      }

      for mode_name, mode_char in pairs(mappings) do
        for key, remap in pairs(bufmappings[mode_name] or {}) do
          local opts = { buffer = bufnr, desc = remap[2], noremap = true, silent = true }
          vim.keymap.set(mode_char, key, remap[1], opts)
        end
      end
    end

    local buffer_mappings = {
      normal_mode = {
        -- ["gd"] = { lcall("vim.lsp.buf.definition()"), "Show definition" },
        ["gD"] = { lcall("vim.lsp.buf.declaration()"), "Goto Declaration!" },
        ["K"]  = { lcall("vim.lsp.buf.hover()"), "Show hover" },
        ["gr"] = { lcall("require('telescope.builtin').lsp_references()"), "Goto references" },
        ["gi"] = { lcall("vim.lsp.buf.implementation()"), "Goto Implementation" },
        ["ga"] = { lcall("vim.lsp.buf.code_action()"), "Code action" },
        ["gl"] = { lcall("vim.diagnostic.open_float()"), "Expand error" },
        ["gR"] = { lcall("vim.lsp.buf.rename()"), "Rename variable" },
        ["]d"] = { lcall("vim.diagnostic.goto_next()"), "Next diagnostic" },
        ["[d"] = { lcall("vim.diagnostic.goto_prev()"), "Previous diagnostic" },
      },
      insert_mode = {},
      visual_mode = {}
    }

    local function lsp_highlight(client, bufnr)
      if client.supports_method("textDocument/documentHighlight") then
        vim.api.nvim_create_augroup("lsp_document_highlight", { clear = false })
        vim.api.nvim_clear_autocmds({ buffer = bufnr, group = "lsp_document_highlight" })
        vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
          group = "lsp_document_highlight",
          buffer = bufnr,
          callback = vim.lsp.buf.document_highlight,
        })
        vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
          group = "lsp_document_highlight",
          buffer = bufnr,
          callback = vim.lsp.buf.clear_references,
        })
      end
    end

    local function on_attach(client, bufnr)
      lsp_highlight(client, bufnr)
      make_lsp_keymaps(bufnr, buffer_mappings)
    end

    vim.api.nvim_create_autocmd('LspAttach', {
      callback = function(args)
        local client = vim.lsp.get_client_by_id(args.data.client_id)
        local bufnr = args.buf

        lsp_highlight(client, bufnr)
        make_lsp_keymaps(bufnr, buffer_mappings)

      end,
    })

    local function on_init(client, _)
      if client.supports_method("textDocument/semanticTokens") then
        client.server_capabilities.semanticTokensProvider = nil
      end
    end

    local servers = {
      "lua_ls",
      "ts_ls",
      'basedpyright',
      'cssmodules_ls',
      'tailwindcss'
    }

    for _, server in ipairs(servers) do
      local config = require("config.lsp.servers." .. server) or {}
      if server == "cssmodules_ls" then
          print("Loading cssmodules_ls config:", vim.inspect(config))
      end
      vim.lsp.config(server, config)
      vim.lsp.enable(server)
    end
  end
}

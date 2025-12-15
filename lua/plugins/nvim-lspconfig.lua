return {
  'neovim/nvim-lspconfig',
  dependencies = { 
    'saghen/blink.cmp',
    'mason-org/mason.nvim', -- Optional: if you use Mason to install servers
    'mason-org/mason-lspconfig.nvim', 
  },
  config = function()
    local lspconfig = require("lspconfig")
    -- 1. Get the capabilities from blink.cmp
    local capabilities = require('blink.cmp').get_lsp_capabilities()

    -- =========================================================
    -- HELPER FUNCTIONS (Previously in opts.lua)
    -- =========================================================
    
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
        ["gd"] = { lcall("vim.lsp.buf.definition()"), "Show definition" },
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

    -- =========================================================
    -- MAIN ON_ATTACH FUNCTION
    -- =========================================================
    local function on_attach(client, bufnr)
      lsp_highlight(client, bufnr)
      make_lsp_keymaps(bufnr, buffer_mappings)
    end
    
    local function on_init(client, _)
      if client.supports_method("textDocument/semanticTokens") then
        client.server_capabilities.semanticTokensProvider = nil
      end
    end

    -- =========================================================
    -- SERVER SETUP
    -- =========================================================
    local servers = { "lua_ls", "ts_ls", 'basedpyright' } -- Add your servers here

    for _, server in ipairs(servers) do
      lspconfig[server].setup({
        capabilities = capabilities,
        on_attach = on_attach,
        on_init = on_init,
      })
    end
  end
}

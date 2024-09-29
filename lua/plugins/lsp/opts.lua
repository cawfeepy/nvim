local M = {}
local cmp_nvim_lsp = require("cmp_nvim_lsp")

local capabilities = cmp_nvim_lsp.default_capabilities()
M.capabilities = capabilities

local buffer_mappings = {
  normal_mode = {
    ["gd"] = {"<cmd>lua require('typescript').goToSourceDefinition<CR>", "Show definition"},
    ["gD"] = { "<cmd>lua vim.lsp.buf.declaration()<cr>", "Goto Declaration!" },
    ["K"] = { "<cmd>lua vim.lsp.buf.hover()", "Show hover" },
    ["gr"] = { "<cmd>lua require('telescope.builtin').lsp_references()<CR>", "Goto references" },
    ["gi"] = { "<cmd>lua vim.lsp.buf.implementation()<cr>", "Goto Implementation" },
    -- ["gs"] = { "<cmd>lua vim.lsp.buf.signature_help()<cr>", "show signature help" },
    ["ga"] = { "<cmd>lua vim.lsp.buf.code_action()<cr>", "Code action" },
    ["gl"] = { "<cmd>lua vim.diagnostic.open_float()<cr>", "Expand error" },
    ["gR"] = { "<cmd>lua vim.lsp.buf.rename()<cr>", "Rename variable" },
    ["]d"] = { "<cmd>lua vim.diagnostic.goto_next()<cr>", "Next diagnostic" },
    ["[d"] = { "<cmd>lua vim.diagnostic.goto_next()<cr>", "Previous diagnostic" },
  },
  insert_mode = {},
  visual_mode = {}
}

local function lsp_keymaps(bufnr)
  local mappings = {
    normal_mode = "n",
    insert_mode = "i",
    visual_mode = "v",

  }

  for mode_name, mode_char in pairs(mappings) do
    for key, remap in pairs(buffer_mappings[mode_name]) do
      local opts = { buffer = bufnr, desc = remap[2], noremap = true, silent = true }
      print(mode_char, key, remap[1], opts)
      vim.keymap.set(mode_char, key, remap[1], opts)
    end
  end
end

-- Highlight symbol under cursor
local function lsp_highlight(client, bufnr)
  if client.supports_method("textDocument/documentHighlight") then
    vim.api.nvim_create_augroup("lsp_document_highlight", {
      clear = false,
    })
    vim.api.nvim_clear_autocmds({
      buffer = bufnr,
      group = "lsp_document_highlight",
    })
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

M.on_attach = function(client, bufnr)
  lsp_highlight(client, bufnr)
  lsp_keymaps(bufnr)
end

M.on_init = function(client, _)
  if client.supports_method("textDocument/semanticTokens") then
    client.server_capabilities.semanticTokensProvider = nil
  end
end

return M

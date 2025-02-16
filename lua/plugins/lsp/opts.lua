local M = {}
-- local cmp_nvim_lsp = require("cmp_nvim_lsp")

-- local capabilities = cmp_nvim_lsp.default_capabilities()
-- M.capabilities = capabilities

M.lcall = function(func)
  return "<cmd>lua "..func.."<CR>"
end

M.make_lsp_keymaps = function(bufnr, bufmappings)
  local mappings = {
    normal_mode = "n",
    insert_mode = "i",
    visual_mode = "v",
  }

  for mode_name, mode_char in pairs(mappings) do
    for key, remap in pairs(bufmappings[mode_name]) do
      local opts = { buffer = bufnr, desc = remap[2], noremap = true, silent = true }
      vim.keymap.set(mode_char, key, remap[1], opts)
    end
  end
end

local buffer_mappings = {
  normal_mode = {
    ["gd"] = { M.lcall("vim.lsp.buf.definition()"), "Show definition" },
    ["gD"] = { M.lcall("vim.lsp.buf.declaration()"), "Goto Declaration!" },
    ["K"] = { M.lcall("vim.lsp.buf.hover()"), "Show hover" },
    ["gr"] = { M.lcall("require('telescope.builtin').lsp_references()"), "Goto references" },
    ["gi"] = { M.lcall("vim.lsp.buf.implementation()"), "Goto Implementation" },
    -- ["gs"] = { M.lcall("vim.lsp.buf.signature_help()"), "show signature help" },
    ["ga"] = { M.lcall("vim.lsp.buf.code_action()"), "Code action" },
    ["gl"] = { M.lcall("vim.diagnostic.open_float()"), "Expand error" },
    ["gR"] = { M.lcall("vim.lsp.buf.rename()"), "Rename variable" },
    ["]d"] = { M.lcall("vim.diagnostic.goto_next()"), "Next diagnostic" },
    ["[d"] = { M.lcall("vim.diagnostic.goto_prev()"), "Previous diagnostic" },  -- Fixed typo: should be `goto_prev()` for previous diagnostic
  },
  insert_mode = {},
  visual_mode = {}
}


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
  M.make_lsp_keymaps(bufnr, buffer_mappings)
end

M.on_init = function(client, _)
  -- if client.supports_method("textDocument/semanticTokens") then
  --   client.server_capabilities.semanticTokensProvider = nil
  -- end
end

return M

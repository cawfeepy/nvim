local M = {}

local ns = vim.api.nvim_create_namespace("custom_sig_help")
local state = { win = nil, buf = nil }
local MAX_WIDTH = 70

function M.close()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    pcall(vim.api.nvim_win_close, state.win, true)
  end
  state.win = nil
  state.buf = nil
end

local function get_buf()
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then
    state.buf = vim.api.nvim_create_buf(false, true)
    vim.bo[state.buf].bufhidden = "wipe"
    vim.bo[state.buf].buftype = "nofile"
  end
  return state.buf
end

local function render(_, result)
  if not result or not result.signatures or #result.signatures == 0 then
    M.close()
    return
  end

  if vim.fn.mode() ~= "i" then
    M.close()
    return
  end

  local sig_index = (result.activeSignature or 0) + 1
  sig_index = math.max(1, math.min(sig_index, #result.signatures))
  local sig = result.signatures[sig_index]
  local active_param = result.activeParameter or sig.activeParameter or 0

  local lines = {}
  local hl_ranges = {}

  local func_name = sig.label:match("^(.-)%(") or sig.label
  local return_type = sig.label:match("%): (.+)$")

  local title = " " .. vim.trim(func_name) .. " "
  if #result.signatures > 1 then
    title = " " .. vim.trim(func_name) .. " (" .. sig_index .. "/" .. #result.signatures .. ") "
  end

  if sig.parameters and #sig.parameters > 0 then
    for i, param in ipairs(sig.parameters) do
      local param_label
      if type(param.label) == "table" then
        param_label = sig.label:sub(param.label[1] + 1, param.label[2])
      else
        param_label = param.label
      end

      local is_active = (i - 1) == active_param
      local prefix = is_active and "> " or "  "
      local suffix = i < #sig.parameters and "," or ""
      local line = prefix .. param_label .. suffix
      table.insert(lines, line)

      if is_active then
        table.insert(hl_ranges, {
          line = #lines - 1,
          col_start = #prefix,
          col_end = #prefix + #param_label,
        })
      end
    end
  else
    table.insert(lines, "  (no parameters)")
  end

  if return_type then
    table.insert(lines, "")
    table.insert(lines, "-> " .. return_type)
  end

  -- Active parameter documentation
  if sig.parameters and sig.parameters[active_param + 1] then
    local param = sig.parameters[active_param + 1]
    if param.documentation then
      table.insert(lines, "")
      table.insert(lines, string.rep("-", 30))
      local doc = type(param.documentation) == "string" and param.documentation
        or (param.documentation.value or "")
      local doc_lines = 0
      for doc_line in doc:gmatch("[^\r\n]+") do
        table.insert(lines, doc_line)
        doc_lines = doc_lines + 1
        if doc_lines >= 10 then break end
      end
    end
  end

  local buf = get_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, hl in ipairs(hl_ranges) do
    vim.api.nvim_buf_add_highlight(buf, ns, "LspSignatureActiveParameter", hl.line, hl.col_start, hl.col_end)
  end

  local editor_w = vim.o.columns
  local editor_h = vim.o.lines - vim.o.cmdheight - (vim.o.laststatus > 0 and 1 or 0)

  local max_line_w = 0
  for _, l in ipairs(lines) do
    max_line_w = math.max(max_line_w, vim.fn.strdisplaywidth(l))
  end

  local win_w = math.min(math.max(max_line_w + 4, 30), MAX_WIDTH)
  local win_h = editor_h - 2

  local win_opts = {
    relative = "editor",
    anchor = "NE",
    row = 0,
    col = editor_w,
    width = win_w,
    height = win_h,
    style = "minimal",
    border = "rounded",
    focusable = false,
    zindex = 50,
    title = title,
    title_pos = "center",
  }

  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_set_buf(state.win, buf)
    vim.api.nvim_win_set_config(state.win, win_opts)
  else
    state.win = vim.api.nvim_open_win(buf, false, win_opts)
    vim.wo[state.win].wrap = true
  end
end

local function request_signature()
  if vim.fn.mode() ~= "i" then return end

  local bufnr = vim.api.nvim_get_current_buf()
  local clients = vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/signatureHelp" })
  if #clients == 0 then return end

  local client = clients[1]
  local encoding = client.offset_encoding or "utf-16"
  local params = vim.lsp.util.make_position_params(0, encoding)
  client.request("textDocument/signatureHelp", params, render, bufnr)
end

function M.toggle()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    M.close()
  else
    request_signature()
  end
end

function M.setup()
  -- Suppress default signature help handler - scheduled to run after all plugins load
  vim.schedule(function()
    vim.lsp.handlers["textDocument/signatureHelp"] = function() end
  end)

  local group = vim.api.nvim_create_augroup("CustomSignatureHelp", { clear = true })

  -- Strip signature help trigger characters from all LSP servers
  -- This prevents auto-triggering on ( and , while keeping manual requests working
  vim.api.nvim_create_autocmd("LspAttach", {
    group = group,
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if client and client.server_capabilities and client.server_capabilities.signatureHelpProvider then
        client.server_capabilities.signatureHelpProvider.triggerCharacters = {}
        client.server_capabilities.signatureHelpProvider.retriggerCharacters = {}
      end
    end,
  })

  -- Close when leaving insert mode or buffer
  vim.api.nvim_create_autocmd({ "InsertLeave", "BufLeave" }, {
    group = group,
    callback = M.close,
  })

  -- Toggle with <C-k> in insert mode
  vim.keymap.set("i", "<C-k>", M.toggle, { noremap = true, silent = true, desc = "Toggle signature help" })
end

return M

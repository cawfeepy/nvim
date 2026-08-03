local M = {}

-- Window/mode keymaps for *every* ergoterm terminal, Claude runners and
-- plain `:TermNew` shells alike. Wired through `terminal_defaults` rather
-- than a group's `on_open`: a group's `on_open` replaces this one instead of
-- stacking, so there is exactly one definition and no group re-declares it.
--
-- LazyVim maps <C-h/j/k/l> in normal mode only, so inside a terminal the
-- keys go to the program. Re-map them buffer-locally: leave terminal mode
-- first, then do the window motion.
function M.on_open(term)
  local buf = term._state.bufnr
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  -- Window-local, not buffer-local: the window isn't current during
  -- on_open (open.lua opens it with enter=false), so target it by id.
  local win = term:get_state("window")
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_set_option_value("winbar", "%{v:lua.ErgotermWinbar()}", { win = win })
  end
  for _, dir in ipairs({ "h", "j", "k", "l" }) do
    vim.keymap.set("t", "<C-" .. dir .. ">", [[<C-\><C-n><C-w>]] .. dir, {
      buffer = buf,
      desc = "Go to window " .. dir,
    })
  end
  -- Double-tap for normal mode, avoiding <Esc> (Claude Code uses it to
  -- interrupt). <C-;> needs CSI-u extended keys end to end -- see the
  -- extended-keys block in ~/.tmux.conf.local. <C-\> is a real control
  -- byte (0x1c) and transmits everywhere, so it stays as the fallback.
  for _, lhs in ipairs({ "<C-;><C-;>", [[<C-\><C-\>]] }) do
    vim.keymap.set("t", lhs, [[<C-\><C-n>]], {
      buffer = buf,
      desc = "Enter normal mode",
    })
  end
  -- Rename without leaving the program: <leader> maps are normal-mode only,
  -- so from terminal mode renaming otherwise costs a trip through <C-;><C-;>.
  --
  -- This makes <C-;> a shared prefix, so nvim now waits `timeoutlen` after it
  -- to tell <C-;><C-;> and <C-;>r apart. That delay is the price of the
  -- binding; <C-\> above stays a double-tap and is unaffected.
  --
  -- The prompt steals focus from the terminal, and snacks leaves us in normal
  -- mode afterwards, so focus it again on the way out. Entering the terminal
  -- buffer is what puts us back in terminal mode (persist_mode is off, so
  -- BufEnter re-runs start_in_insert); dismissing the prompt gets there on its
  -- own, since snacks restores focus here by itself.
  vim.keymap.set("t", "<C-;>r", function()
    require("plugins.ergoterm.relabel").rename(term, {
      on_done = function(t)
        vim.schedule(function()
          t:focus()
        end)
      end,
    })
  end, {
    buffer = buf,
    desc = "Rename terminal",
  })
  -- Dismiss the pane without leaving the program, for the same reason as
  -- <C-;>r above: the normal-mode half of this map is in init.lua, and getting
  -- to it from here would cost a trip through <C-;><C-;> first.
  --
  -- Reached from terminal mode the pane is open by definition, so this only
  -- ever takes toggle's close path.
  vim.keymap.set("t", "<C-;>c", function()
    require("plugins.ergoterm.pane").toggle()
  end, {
    buffer = buf,
    desc = "Toggle right terminal pane",
  })
end

-- Winbar label identifying the runner a window holds: "claude/claude (sonnet)".
-- Looked up per redraw rather than baked in at open time, so renames and
-- retags through the picker are reflected immediately.
--
-- g:statusline_winid is the window being drawn; the current window is not
-- necessarily it, so resolve the buffer through that rather than nvim_get_current_buf.
function _G.ErgotermWinbar()
  local win = tonumber(vim.g.statusline_winid) or vim.api.nvim_get_current_win()
  local ok, buf = pcall(vim.api.nvim_win_get_buf, win)
  if not ok then
    return ""
  end
  local term = require("ergoterm").find(function(t)
    return t:get_state("bufnr") == buf
  end)
  if not term then
    return ""
  end
  local label = term.name
  if #term.tags > 0 then
    label = table.concat(term.tags, ",") .. "/" .. label
  end
  -- Winbar takes statusline syntax, where % introduces a format item.
  local escaped = label:gsub("%%", "%%%%")
  return " " .. escaped
end

return M

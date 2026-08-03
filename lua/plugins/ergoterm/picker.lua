local M = {}

--- Run fzf-lua over `options`, with the list window carrying a border title.
---
--- ergoterm's picker interface is structural -- any table with
--- `select(terminals, prompt, callbacks)` will do -- and `collection/select.lua:22` takes
--- `defaults.picker` in preference to the configured one. So this adds
--- `winopts` on top of what the plugin's own picker builds, rather than
--- replacing or patching it.
---
--- fzf-lua puts `winopts.title` on the *list* window, via `update_main_title`
--- (fzf-lua/win.lua:1691). That is a different window from the one the previewer's
--- `update_preview_title` targets, which is what makes this the left-column
--- counterpart of the "name (layout)" title already on the right.
---
--- Every `require` here is deferred into a function body so this module can be
--- loaded headlessly, with neither plugin present, to check what it builds.
---@private
local function exec(title, options, prompt, callbacks)
  local fzf = require("ergoterm.pickers.p_fzf_lua")
  require("fzf-lua").fzf_exec(options, {
    prompt = prompt,
    actions = fzf.get_actions(callbacks),
    previewer = fzf.previewer,
    -- fzf-lua does not pad the title; without the spaces it runs into the
    -- border corners.
    winopts = {
      title = " " .. title .. " ",
      title_pos = "left",
      -- Every picker route lands here, so the focus guard is installed once
      -- rather than per keymap.
      on_create = function(ctx)
        M._keep_focus(ctx.winid, ctx.bufnr)
      end,
    },
  })
end

--- Whether focus landing on `current` should be pulled back to the list.
---
--- The preview window is exempt: fzf-lua's `focus_preview` action moves there
--- deliberately (fzf-lua/win.lua:1728), and bouncing out of it would take
--- scrolling the preview away. A nil `preview_winid` -- no preview open --
--- exempts nothing, since no window id is equal to nil.
---
--- Pure, so the policy can be checked without windows to hand.
---@private
function M._should_refocus(current, list_winid, preview_winid)
  return current ~= list_winid and current ~= preview_winid
end

--- Hold keyboard focus on the picker until it is dismissed.
---
--- fzf-lua registers only `WinClosed` (fzf-lua/win.lua:1030), so clicking into
--- another window leaves the list on screen with its fzf job alive and no
--- keyboard route back: Esc, like every other key, goes to whatever was
--- clicked. The one recovery fzf-lua ships is the reuse branch in `FzfWin.new`
--- (fzf-lua/win.lua:806-812), which switches "to fzf-lua's main window in case
--- the user switched out" -- which is why re-opening the picker and *then*
--- pressing Esc is what clears an orphaned list.
---
--- So a click outside keeps the picker instead of dismissing it, and Esc goes
--- on meaning Esc. Clicking a terminal while the list is up therefore does
--- nothing until you back out: the picker is modal for as long as it is on
--- screen, which is the trade that keeps Esc the only way out.
---
--- `preview_winid` is a function because the preview window is created and
--- destroyed while the picker runs, so the id cannot be captured up front. It
--- is injectable so the wiring can be driven without fzf-lua.
---@private
function M._keep_focus(list_winid, list_bufnr, preview_winid)
  preview_winid = preview_winid
    or function()
      local win = require("fzf-lua.win").__SELF()
      return win and win.preview_winid
    end

  vim.api.nvim_create_autocmd("WinEnter", {
    group = vim.api.nvim_create_augroup("ErgotermPickerFocus", { clear = true }),
    desc = "Keep focus on the ergoterm picker until it is dismissed",
    callback = function()
      -- The picker is gone. Returning true deletes this autocmd, so a closed
      -- list stops fighting for focus rather than pinning it to a dead window.
      if not vim.api.nvim_win_is_valid(list_winid) then
        return true
      end
      if not M._should_refocus(vim.api.nvim_get_current_win(), list_winid, preview_winid()) then
        return
      end
      -- Scheduled because switching windows from inside WinEnter runs while
      -- the entry that triggered it is still settling. By then the picker may
      -- have closed -- an action that focuses a terminal enters its window --
      -- so the validity check is worth repeating.
      vim.schedule(function()
        if not vim.api.nvim_win_is_valid(list_winid) then
          return
        end
        vim.api.nvim_set_current_win(list_winid)
        -- Clicking out of a terminal buffer leaves terminal mode, and fzf only
        -- sees keys in terminal mode, so restoring the window is not on its
        -- own enough. fzf-lua does the same on unhide (fzf-lua/win.lua:1513).
        if vim.api.nvim_buf_is_valid(list_bufnr) and vim.bo[list_bufnr].buftype == "terminal" then
          vim.cmd("startinsert")
        end
      end)
    end,
  })
end

--- Titled picker over the plugin's own "{icon} {name}" rows.
function M.titled(title)
  return {
    select = function(terminals, prompt, callbacks)
      local fzf = require("ergoterm.pickers.p_fzf_lua")
      -- Call get_options first and keep the result: it also rebuilds the
      -- display-name -> terminal map that the actions and the previewer read
      -- back (p_fzf_lua.lua:78).
      local options = fzf.get_options(terminals)
      exec(title, options, prompt, callbacks)
    end,
  }
end

--- Titled picker whose rows are "{icon} {tag}/{name}", grouped by tag.
---
--- Only worth using where the list spans several tags -- which is just the
--- all-terminals list. In a list already filtered to one tag the prefix would
--- repeat on every row and say nothing.
function M.grouped(title)
  return {
    select = function(terminals, prompt, callbacks)
      exec(title, M._tag_rows(terminals), prompt, callbacks)
    end,
  }
end

--- Build the grouped rows and register them so a selection resolves back to a
--- terminal.
---
--- Ordering is tag ascending, then name within a tag. A terminal with no tag
--- renders as a bare "{icon} {name}" and sorts after every tagged one, so the
--- tagged groups stay distinct instead of interleaving with the loose shells.
---
--- A terminal can carry several tags, but `retag` assigns exactly one
--- (`relabel.retag` sets `tags = { tag }`), so the first is the one that
--- matters here.
---
--- `terminals` is injectable, and the return value is the row list, so the
--- ordering can be checked without ergoterm.
---@private
function M._tag_rows(terminals)
  local entries = {}
  for _, term in ipairs(terminals) do
    entries[#entries + 1] = { term = term, tag = (term.tags or {})[1] }
  end

  table.sort(entries, function(a, b)
    if (a.tag == nil) ~= (b.tag == nil) then
      return b.tag == nil
    end
    if a.tag ~= b.tag then
      return a.tag < b.tag
    end
    return a.term.name < b.term.name
  end)

  local rows, map = {}, {}
  for _, entry in ipairs(entries) do
    local label = entry.tag and (entry.tag .. "/" .. entry.term.name) or entry.term.name
    local row = entry.term:get_status_icon() .. " " .. label
    rows[#rows + 1] = row
    map[row] = entry.term
  end

  -- Both the actions and the previewer resolve a selected row back through
  -- p_fzf_lua's own display-name -> terminal map (p_fzf_lua.lua:11), so our
  -- rows have to land in it. There is no public setter, and `get_options`
  -- would fill it with the plugin's own "{icon} {name}" keys -- which are not
  -- what we are displaying, so a selection would resolve to nothing.
  require("ergoterm.pickers.p_fzf_lua")._state.display_to_terminal = map

  return rows
end

return M

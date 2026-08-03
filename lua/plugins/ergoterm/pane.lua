local M = {}

-- The right-hand pane, addressed as a pane rather than as any one terminal.
--
-- Every terminal here declares `layout = "right"` with `exclusive_layout`, so
-- one split holds whichever terminal was opened last and the others wait with
-- their jobs still running. `<leader>tc` toggles one specific runner and the
-- pickers all ask which; neither answers "put the terminal back" or "get it
-- off my screen".

-- What to do when there is nothing to bring back. Injected by init.lua, which
-- owns the picker plumbing -- building a picker here would give this module a
-- second reopen handle competing with that one.
local on_empty

function M.setup(opts)
  on_empty = opts.on_empty
end

--- The terminal currently holding the pane, if any.
---
--- is_open() has to be tested before the layout: `_state.layout` is seeded
--- from the declared `layout` at construction, so a terminal that has never
--- been opened already reads "right" and would match on layout alone.
---
--- exclusive_layout is on for every terminal here, so at most one can hold the
--- pane -- taking find()'s first match is not a truncated list.
---@private
local function occupant()
  return require("ergoterm").find(function(term)
    return term:is_open() and term:get_state("layout") == "right"
  end)
end

--- The terminal to bring back: the one you were last in.
---
--- `last_focused` is ergoterm's own bookkeeping, set on BufEnter and cleared
--- when that terminal is deleted; is_cleaned_up() screens out one whose buffer
--- was wiped from under it. No is_open() guard -- unlike current_terminal() in
--- init.lua, reopening something closed is the whole point.
---@private
local function last_used()
  local term = require("ergoterm").get_state("last_focused")
  if term and not term:is_cleaned_up() then
    return term
  end
end

--- Open `term` in the pane and put the cursor in it.
---
--- Always "right", never the terminal's own layout: this is about one specific
--- split, so a terminal last opened as a float comes back docked into it.
---
--- Nothing here touches the mode, and nothing needs to: persist_mode is off
--- and start_in_insert is on, so entering the buffer re-runs start_in_insert
--- and the cursor lands in terminal mode every time. Should persist_mode ever
--- go back on, this is where forcing it would belong.
function M.show(term)
  return term:focus("right")
end

--- Show the pane, or hide it if it is already up.
---
--- A pure on/off toggle: an open pane closes wherever the cursor is, rather
--- than pulling focus into it first. <C-l> already moves into the pane.
function M.toggle()
  local term = occupant()
  if term then
    return term:close()
  end
  term = last_used()
  if term then
    return M.show(term)
  end
  if on_empty then
    on_empty()
  end
end

return M

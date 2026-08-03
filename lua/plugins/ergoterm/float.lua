-- A single-choice fzf float over a fixed list of items.
--
-- Extracted from relabel.pick_tag so the terminal-creation prompt can reuse
-- it: the three fzf-lua behaviours below are subtle enough that a second
-- hand-rolled copy would drift.
--
-- Every `require` is deferred into a function body so this module can be
-- loaded headlessly, with fzf-lua absent, to check what it builds.
local M = {}

--- Open the float. `items` is a list of `{ label = string, value = any }`;
--- rows are numbered here, so callers describe choices rather than
--- presentation.
---
--- Three fzf-lua details this depends on, all in its core.lua:
---
--- * A real abort never reaches us -- `fn_selected` is skipped outright when
---   fzf exits without a selection (core.lua:280). fzf-lua installs its own
---   `dummy_abort` on esc/ctrl-c/ctrl-q only when the caller hasn't claimed
---   those keys (core.lua:326), so claiming them here is what turns a
---   dismissal into a callback we can act on.
--- * `opts.header` is read only as a flag telling fzf-lua to skip building
---   its own actions header (core.lua:798); it is never displayed. The text
---   has to go through `fzf_opts`, and `header = false` is what stops
---   set_header overwriting it.
--- * `fzf_opts` values are shell-escaped by fzf-lua, so pass raw strings.
function M.choose(opts)
  local rows = M._rows(opts.items)
  local value_of = {}
  for i, item in ipairs(opts.items) do
    value_of[rows[i]] = item.value
  end

  local function cancel()
    if opts.on_cancel then
      opts.on_cancel()
    end
  end

  require("fzf-lua").fzf_exec(rows, {
    prompt = "> ",
    header = false,
    fzf_opts = { ["--header"] = opts.header },
    winopts = { height = 0.35, width = 0.45, row = 0.4 },
    actions = {
      ["enter"] = function(selected)
        local row = selected and selected[1]
        if not row then
          return cancel()
        end
        -- A row with no mapped value should never reach here, but treating it
        -- as a dismissal is the safe reading: the creation flow would
        -- otherwise build an untagged terminal from a nil choice.
        if value_of[row] == nil then
          return cancel()
        end
        opts.on_choose(value_of[row])
      end,
      ["esc"] = cancel,
      ["ctrl-c"] = cancel,
    },
  })
end

--- Numbered row text, one per item. The numbering also makes every row
--- unique, which is what lets the value be looked up by row text.
---
--- Pure, so the ordering can be checked without fzf-lua.
function M._rows(items)
  local rows = {}
  for i, item in ipairs(items) do
    rows[i] = string.format("%d. %s", i, item.label)
  end
  return rows
end

--- The three ways a terminal gets created, in the order they are offered.
---
--- Out here rather than inline at the call site so the rows can be checked
--- without fzf-lua: the labels are the only part of the creation flow that is
--- testable headlessly.
function M.creation_items()
  return {
    { label = "claude runner", value = "claude" },
    { label = "zsh (tag: term)", value = "term" },
    { label = "zsh (choose a tag)", value = "ask" },
  }
end

return M

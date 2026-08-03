-- What a freshly created terminal is called.
--
-- Names are always numbered -- claude-1, claude-2, zsh-1 -- and the lowest
-- free number wins, so deleting claude-1 frees that slot for the next runner
-- rather than leaving a hole. A monotonic counter would have to be persisted
-- per project to survive a restart, and one that resets produces collisions,
-- which ergoterm resolves by silently appending "-2".
--
-- Every `require` is deferred into a function body so this module can be
-- loaded headlessly, with ergoterm absent, to check what it computes.
local M = {}

--- The lowest free `base-{N}`, counting from 1.
---
--- `taken` is a list of names already in use. Pure, so the numbering can be
--- checked without ergoterm.
function M.next_name(base, taken)
  local used = {}
  for _, name in ipairs(taken or {}) do
    used[name] = true
  end
  local n = 1
  while used[base .. "-" .. n] do
    n = n + 1
  end
  return base .. "-" .. n
end

--- What to number: the template's own base, or the shell for a plain shell.
---
--- `name_base` sits on the template rather than in its `settings` because it
--- is an input to naming, not a terminal setting -- `state.settings_for`
--- deep-copies `settings` straight into `Terminal:new`, and a stray key there
--- would be passed through as one.
function M.base_for(template)
  if template and template.name_base then
    return template.name_base
  end
  return vim.fn.fnamemodify(vim.o.shell, ":t")
end

--- The name to give a terminal being built from `template` right now.
---
--- Must be called *before* the terminal is built: once it exists it is in the
--- collection under its own name and would collide with itself.
function M.next_for(template)
  local names = {}
  for _, term in ipairs(require("ergoterm").get_all()) do
    names[#names + 1] = term.name
  end
  return M.next_name(M.base_for(template), names)
end

return M

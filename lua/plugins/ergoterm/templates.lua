-- A tag is a template as well as a label: some tags imply what the terminal
-- should be running, and with what settings. Anything with no entry here is a
-- plain shell, which is ergoterm's own default when no `cmd` is given.
--
-- This is also where the parts of a terminal that cannot be persisted live.
-- `meta.add_file` is a function, so it never survives `vim.json.encode`;
-- state.lua stores `meta.template` instead and rebuilds the rest from here.
--
-- `settings` holds only what `term:update()` accepts. `cmd` sits outside it
-- because ergoterm refuses to update `cmd` after construction -- it has to be
-- passed to `Terminal:new`.
local by_name = {
  claude = {
    cmd = "claude --model sonnet",
    settings = {
      -- Without this, ergoterm's _compute_name() falls back to the command
      -- and the picker lists the runner as "claude --model sonnet" instead
      -- of the name the runners this template replaced used to carry.
      -- state.lua:settings_for() always overwrites this with a saved
      -- record's own name on restore, so this is only ever the name a
      -- freshly created runner gets.
      name = "claude (sonnet)",
      layout = "right",
      tags = { "claude" },
      auto_list = false, -- hide from the default :TermSelect list
      bang_target = false, -- exclude from `!` commands
      sticky = true, -- keep ready to restart after closing
      watch_files = true, -- reload buffers when Claude edits files
      -- Reuse the right-hand pane instead of stacking a new split per runner.
      exclusive_layout = true,
      meta = {
        -- What makes a terminal a Claude runner, checked by claudes() in
        -- init.lua. Deliberately not the tag: tags are free-form labels the
        -- user reassigns, and retagging must not drop a runner out of the
        -- send maps.
        claude = true,
        -- Which recipe built it. Persisted by state.lua and immutable, so a
        -- retagged runner still restores as a runner.
        template = "claude",
        add_file = function(file)
          return "@" .. file
        end,
      },
    },
  },
}

local M = {}

--- The recipe for `name`, or nil when there is none.
---
--- Lookup goes through a private table rather than `M` itself so that
--- `get("get")` cannot hand back this function.
function M.get(name)
  if type(name) ~= "string" then
    return nil
  end
  return by_name[name]
end

return M

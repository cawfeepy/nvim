local M = {}

--- Wrap ergoterm's fzf-lua picker so the list window carries a border title.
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
--- Both requires are deferred into `select` so this module can be loaded
--- headlessly, with neither plugin present, to check what it builds.
function M.titled(title)
  return {
    select = function(terminals, prompt, callbacks)
      local fzf = require("ergoterm.pickers.p_fzf_lua")
      -- Call get_options first and keep the result: it also rebuilds the
      -- display-name -> terminal map that the actions and the previewer read
      -- back (p_fzf_lua.lua:78).
      local options = fzf.get_options(terminals)
      require("fzf-lua").fzf_exec(options, {
        prompt = prompt,
        actions = fzf.get_actions(callbacks),
        previewer = fzf.previewer,
        -- fzf-lua does not pad the title; without the spaces it runs into the
        -- border corners.
        winopts = { title = " " .. title .. " ", title_pos = "left" },
      })
    end,
  }
end

return M

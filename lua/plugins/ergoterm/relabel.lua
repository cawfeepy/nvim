local M = {}

-- vim.ui.input wrapper for use from picker actions.
--
-- Snacks opens the prompt in insert mode with the cursor at #default, which
-- is correct. fzf-lua then restores the pre-picker mode after the action
-- returns, and that lands afterwards: its stopinsert clamps the cursor off
-- the end onto the last character, and the startinsert that follows has no
-- bang, so it resumes there. Result is "claude (opus|)" instead of
-- "claude (opus)|".
--
-- The teardown isn't ordered against us, so a single vim.schedule can run
-- before it and get undone -- re-assert over a short window instead. Forcing
-- end-of-line is harmless while it repeats: that is where typing appends
-- anyway, and 60ms is below the threshold for moving the cursor deliberately.
function M.prompt(opts, on_confirm)
  -- Snacks binds insert-mode <esc> to stopinsert (input.lua:66), so
  -- dismissing takes two presses. Rebind it straight to cancel. expr is
  -- pinned false because the default entry sets it and a deep merge would
  -- otherwise leave it on, feeding cancel's nil return back as keys.
  opts = vim.tbl_deep_extend("force", {
    win = { keys = { i_esc = { "<esc>", "cancel", mode = "i", expr = false } } },
  }, opts)
  vim.ui.input(opts, on_confirm)
  local function fix(tries)
    if vim.bo.buftype == "prompt" then
      pcall(vim.api.nvim_win_set_cursor, 0, { 1, #vim.api.nvim_get_current_line() })
      if vim.api.nvim_get_mode().mode:sub(1, 1) ~= "i" then
        vim.cmd("startinsert!")
      end
    end
    if tries < 4 then
      vim.defer_fn(function()
        fix(tries + 1)
      end, 15)
    end
  end
  vim.schedule(function()
    fix(1)
  end)
end

local function cancelled(opts)
  if opts and opts.on_cancel then
    opts.on_cancel()
  end
end

--- Rename `term`. `opts.on_cancel` runs when the prompt is dismissed or
--- submitted empty, so a picker caller can put its list back.
function M.rename(term, opts)
  vim.schedule(function()
    M.prompt({ prompt = "Rename terminal: ", default = term.name }, function(input)
      if input and input ~= "" then
        term:update({ name = input })
        -- Write through immediately rather than relying solely on
        -- VimLeavePre, which a crash or SIGKILL never reaches.
        require("plugins.ergoterm.labels").save()
      else
        -- Dismissed (nil) or submitted empty: nothing changed, so put the
        -- picker back rather than dropping the user out.
        cancelled(opts)
      end
    end)
  end)
end

--- Retag `term`. Task 4 replaces this body with the tag picker.
function M.retag(term, opts)
  vim.schedule(function()
    local current = table.concat(term.tags or {}, ", ")
    M.prompt({ prompt = "Tags (comma-separated): ", default = current }, function(input)
      if input == nil then
        return cancelled(opts)
      end
      local tags = {}
      for tag in input:gmatch("[^,%s]+") do
        table.insert(tags, tag)
      end
      term:update({ tags = tags })
      require("plugins.ergoterm.labels").save()
    end)
  end)
end

--- Tags currently carried by live terminals, most-used first, alphabetical on
--- ties. There is no registry: a tag exists exactly as long as some terminal
--- carries it.
---
--- `terms` is injectable so the ordering can be checked without ergoterm.
function M.tag_list(terms)
  terms = terms or require("ergoterm").get_all()
  local counts = {}
  for _, term in ipairs(terms) do
    for _, tag in ipairs(term.tags or {}) do
      counts[tag] = (counts[tag] or 0) + 1
    end
  end
  local list = {}
  for tag, count in pairs(counts) do
    list[#list + 1] = { tag = tag, count = count }
  end
  table.sort(list, function(a, b)
    if a.count ~= b.count then
      return a.count > b.count
    end
    return a.tag < b.tag
  end)
  return list
end

return M

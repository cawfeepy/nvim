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
--- submitted empty, so a picker caller can put its list back. `opts.on_done`
--- runs after a successful rename, which is how the terminal-mode binding
--- gets the cursor back into the terminal it just renamed.
function M.rename(term, opts)
  vim.schedule(function()
    M.prompt({ prompt = "Rename terminal: ", default = term.name }, function(input)
      if input and input ~= "" then
        term:update({ name = input })
        -- Write through immediately rather than relying solely on
        -- VimLeavePre, which a crash or SIGKILL never reaches.
        require("plugins.ergoterm.state").save()
        if opts and opts.on_done then
          opts.on_done(term, input)
        end
      else
        -- Dismissed (nil) or submitted empty: nothing changed, so put the
        -- picker back rather than dropping the user out.
        cancelled(opts)
      end
    end)
  end)
end

--- Delete `term` for good: stop the job, close the window, drop it from
--- ergoterm's collection, and write the shorter list through.
---
--- `force` is not optional. cleanup() leaves sticky terminals in the collection
--- without it, and every runner here is sticky -- so without force the terminal
--- would vanish from the screen and come straight back in the next picker.
---
--- Confirmation goes through M.prompt rather than vim.fn.confirm so it inherits
--- the single-press Esc and the cursor fixes above; anything but "y" is a no.
function M.remove(term, opts)
  opts = opts or {}
  vim.schedule(function()
    M.prompt({ prompt = "Delete " .. term.name .. "? (y/N): " }, function(input)
      if input and vim.trim(input):lower() == "y" then
        term:cleanup({ force = true })
        require("plugins.ergoterm.state").save()
        if opts.on_done then
          opts.on_done(term)
        end
      else
        cancelled(opts)
      end
    end)
  end)
end

--- Floating list of the tags in use, with an optional row for inventing one.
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
function M.pick_tag(opts)
  local rows, tag_of = {}, {}
  for i, entry in ipairs(M.tag_list()) do
    local row = string.format("%d. %s (%d)", i, entry.tag, entry.count)
    rows[#rows + 1] = row
    tag_of[row] = entry.tag
  end
  local create_row
  if opts.allow_create then
    create_row = string.format("%d. choose your tag", #rows + 1)
    rows[#rows + 1] = create_row
  end

  local function cancel()
    cancelled(opts)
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
        if create_row and row == create_row then
          return M._create_tag(opts)
        end
        opts.on_choose(tag_of[row])
      end,
      ["esc"] = cancel,
      ["ctrl-c"] = cancel,
    },
  })
end

--- Text prompt for a tag that doesn't exist yet. Dismissing or submitting
--- empty reopens the list rather than cancelling the whole interaction --
--- the user asked to pick a tag, and changing their mind about *inventing*
--- one shouldn't throw that away.
---@private
function M._create_tag(opts)
  vim.schedule(function()
    M.prompt({ prompt = "New tag: " }, function(input)
      local tag = input and vim.trim(input)
      if tag == nil or tag == "" then
        return vim.schedule(function()
          M.pick_tag(opts)
        end)
      end
      opts.on_choose(tag)
    end)
  end)
end

--- Assign a tag to `term`, replacing whatever it had. One tag, not a set:
--- a terminal belongs in one place.
function M.retag(term, opts)
  opts = opts or {}
  vim.schedule(function()
    M.pick_tag({
      header = opts.header or ("Tag: " .. term.name),
      allow_create = true,
      on_cancel = opts.on_cancel,
      on_choose = function(tag)
        term:update({ tags = { tag } })
        require("plugins.ergoterm.state").save()
        if opts.on_choose then
          opts.on_choose(term, tag)
        end
      end,
    })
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

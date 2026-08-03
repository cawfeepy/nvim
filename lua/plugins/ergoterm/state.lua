-- Terminals live only in ergoterm's in-memory collection, so they die with the
-- nvim process. Mirror their structure -- names, tags, and the command each one
-- would run -- to a JSON file keyed by project, and rebuild it on the next
-- start.
--
-- Structure only. Nothing here starts a job or restores scrollback: a restored
-- terminal is registered and inert until something reaches for it.
--
-- Every `require` of a plugin is deferred into a function body so this module
-- can be loaded headlessly, with nothing installed, to test what it computes.
local M = {}

M.path = vim.fs.joinpath(vim.fn.stdpath("state"), "ergoterm-state.json")

--- Resolve a cwd to a project key: the git root, so launching from
--- `~/proj/backend/api` restores what you created in `~/proj`; the directory
--- itself when there is no repo. Resolved first, so `/tmp` and `/private/tmp`
--- do not split into two projects -- and resolving before the walk means the
--- root comes back already resolved.
---@private
local function resolve_root(cwd)
  cwd = vim.fn.resolve(cwd)
  return vim.fs.root(cwd, ".git") or cwd
end

--- The project two nvim sessions have to share before they share terminals.
---
--- The key is computed once at config time and held for the session: the
--- first no-argument call resolves `vim.loop.cwd()` and caches it, every call
--- after returns that cached value. Recomputing it on every call would let a
--- `:cd` -- or a `:lcd`, which `vim.loop.cwd()` also follows -- migrate
--- terminals between projects mid-session, which is not a thing anyone asks
--- for. An explicit `cwd` argument (the specs probe other directories with
--- one) always resolves fresh and never reads or writes the cache, so it can
--- neither contaminate the session value nor be contaminated by it.
local session_key
function M.project_key(cwd)
  if cwd then
    return resolve_root(cwd)
  end
  session_key = session_key or resolve_root(vim.loop.cwd())
  return session_key
end

--- Decode the state file's contents. Best-effort by design: a corrupt file
--- means a session with no terminals, never a startup error.
function M.decode(text)
  if type(text) ~= "string" or text == "" then
    return {}
  end
  local ok, decoded = pcall(vim.json.decode, text)
  if not ok or type(decoded) ~= "table" then
    return {}
  end
  return decoded
end

--- The records saved for one project, in saved order.
---
--- `cmd` is the one field that cannot be reconstructed -- it is immutable after
--- construction, so a record without it could never be rebuilt -- which makes
--- it the test for whether an entry is usable at all. That test is also what
--- makes a top-level JSON array harmless: its keys are numbers, so no project
--- key ever finds anything.
function M.records(state, key)
  local saved = type(state) == "table" and state[key] or nil
  if type(saved) ~= "table" then
    return {}
  end
  local records = {}
  for _, record in ipairs(saved) do
    if type(record) == "table" and type(record.cmd) == "string" then
      records[#records + 1] = record
    end
  end
  return records
end

--- What gets written for one terminal.
---
--- Five fields, and no more. `cmd` and `dir` are immutable after construction,
--- so they have to be saved to be reproducible. `name` and `tags` are the point
--- of the exercise. `template` names the recipe that built it -- kept apart
--- from `tags` so that retagging a runner cannot change what it *is*.
---
--- Everything else (layout, stickiness, watch_files) is deliberately left to
--- the template and to `terminal_defaults`, so editing those reaches terminals
--- created before the edit.
function M.record_of(term)
  return {
    cmd = term.cmd,
    name = term.name,
    tags = term.tags or {},
    template = term.meta and term.meta.template or nil,
    dir = term.dir,
  }
end

--- Settings to hand `Terminal:new` for a saved record.
---
--- The template goes underneath and the record on top: a terminal built from
--- the `claude` template but carrying `claude --model opus` comes back as opus
--- while still getting `meta.claude`. An unknown template degrades to a plain
--- terminal with the saved command -- losing `meta` is a smaller failure than
--- dropping the terminal.
---
--- The template's settings are deep-copied because they are module state shared
--- by every terminal built from it. `vim.deepcopy` carries functions across by
--- reference, so `meta.add_file` survives.
function M.settings_for(record, templates)
  templates = templates or require("plugins.ergoterm.templates")
  local template = templates.get(record.template)
  local settings = vim.deepcopy(template and template.settings or {})
  settings.cmd = record.cmd
  settings.name = record.name
  settings.tags = record.tags or settings.tags or {}
  settings.dir = record.dir
  return settings
end

--- A copy of `state` with one project's records swapped out.
---
--- A copy, not an edit in place: save reads the file fresh every time, and two
--- nvim sessions in different projects must not overwrite each other's keys.
function M.replace(state, key, records)
  local out = vim.deepcopy(state)
  out[key] = records
  return out
end

--- Drop projects whose directory no longer exists. They will never be opened
--- again, so their records are dead weight.
---
--- Known limitation, accepted rather than fixed: "no longer exists" and
--- "merely unreachable right now" look identical to `isdirectory()`. A
--- project on an unmounted external or network volume gets pruned the next
--- time anything saves while it's disconnected, with no signal to the user
--- and no way back. Timestamps or a retry count would tell the two apart,
--- but nothing here tracks either -- this comment is the whole mitigation.
function M.prune(state, exists)
  exists = exists
    or function(dir)
      return vim.fn.isdirectory(dir) == 1
    end
  local out = {}
  for key, records in pairs(state) do
    if type(key) == "string" and exists(key) then
      out[key] = records
    end
  end
  return out
end

--- Read the state file, plus whether it was understood.
---
--- The second return tells `save()` "the file exists but did not parse"
--- apart from "there is no file yet": the first case must block a write --
--- overwriting it would use `decode()`'s empty-table fallback as the new
--- truth and silently erase every other project's records -- the second must
--- not, since the first run on a project has no file and that still has to
--- save normally. `decode()` itself stays a pure best-effort decoder (its
--- contract is pinned by the specs); this just also asks, independently,
--- whether the bytes it was given were valid JSON.
function M.read()
  if vim.fn.filereadable(M.path) == 0 then
    return {}, true
  end
  local ok, lines = pcall(vim.fn.readfile, M.path)
  if not ok then
    return {}, false
  end
  local text = table.concat(lines or {}, "\n")
  local decoded = M.decode(text)
  if text == "" then
    return decoded, true
  end
  local decode_ok, raw = pcall(vim.json.decode, text)
  return decoded, decode_ok and type(raw) == "table"
end

--- A failed write is swallowed rather than blocking `:q`.
---
--- Written to a sibling temp path and `os.rename`d over `M.path`, rather than
--- written in place: `os.rename` is atomic within a filesystem, so a crash or
--- a second nvim mid-write can never leave `M.path` half-written. That
--- truncated-mid-write file is exactly the shape of corruption `save()`
--- guards against by refusing to overwrite what `read()` reports as
--- unparseable -- this closes the window that produces it.
function M.write(state)
  local ok, encoded = pcall(vim.json.encode, state)
  if not ok then
    return
  end
  local tmp = M.path .. ".tmp"
  if not pcall(vim.fn.writefile, { encoded }, tmp) then
    return
  end
  pcall(os.rename, tmp, M.path)
end

--- Terminals in a stable order. `get_all()` is `pairs()` over a table that
--- grows holes as terminals are deleted, so its order is not defined; sorting
--- by id keeps the saved list -- and hence the restored list -- from
--- reshuffling itself between sessions.
---@private
local function terminals_by_id()
  local terms = require("ergoterm").get_all()
  table.sort(terms, function(a, b)
    return a.id < b.id
  end)
  return terms
end

--- Warned at most once per session: `save()` runs on every mutation, and a
--- notification per keystroke would be worse than the file staying stale
--- until the user fixes or deletes it.
---@private
local warned_unreadable = false

--- Write this project's terminals through.
---
--- Read-modify-write, never a blind overwrite: another nvim session in another
--- project owns its own key in the same file. Two sessions in the *same*
--- project are last-writer-wins, which is what the old labels file gave too.
---
--- Called on every mutation rather than only at exit, because VimLeavePre never
--- runs for a crash or a SIGKILL.
---
--- Skips the write entirely when the file exists but didn't parse: `replace`
--- would build the new state on top of `read()`'s empty-table fallback, and
--- writing that out would permanently erase every other project's records
--- for what may be a recoverable typo in the file. A genuinely absent file
--- (first run) is not this case and still saves normally.
function M.save()
  local records = {}
  for _, term in ipairs(terminals_by_id()) do
    records[#records + 1] = M.record_of(term)
  end
  local existing, readable = M.read()
  if not readable then
    if not warned_unreadable then
      warned_unreadable = true
      vim.notify(
        "ergoterm: " .. M.path .. " did not parse; skipping save to avoid erasing other projects' terminals",
        vim.log.levels.WARN
      )
    end
    return
  end
  M.write(M.prune(M.replace(existing, M.project_key(), records)))
end

--- Rebuild this project's terminals.
---
--- `Terminal:new` registers a terminal without starting it, so this spawns no
--- processes and creates no buffers -- the job starts when something first
--- toggles, picks, or sends to the terminal.
---
--- Guarded because `Terminal:new` uniquifies names by appending `-2`: a second
--- run would not error, it would quietly produce `claude (opus)-2` and a
--- duplicate row in every picker.
local restored = false
function M.restore()
  if restored then
    return
  end
  restored = true
  local ergoterm = require("ergoterm")
  for _, record in ipairs(M.records(M.read(), M.project_key())) do
    -- Best-effort per record: one unusable row must not cost the project the
    -- rest of its terminals, and must never take the config down with it.
    -- The guard above is already set, so there is no retry this session.
    --
    -- The closure matters: pcall(ergoterm.new, M.settings_for(record)) would
    -- evaluate settings_for outside the protected call, so an error there
    -- would still escape.
    pcall(function()
      -- Through the Terminal class, not ergoterm.new: `M:new` is a method, so
      -- a dot call binds settings to self and passes nil args, quietly
      -- rebuilding every record as an anonymous default shell.
      ergoterm.Terminal:new(M.settings_for(record))
    end)
  end
end

return M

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

--- The project two nvim sessions have to share before they share terminals.
---
--- The git root, so launching from `~/proj/backend/api` restores what you
--- created in `~/proj`; the directory itself when there is no repo. Resolved
--- first, so `/tmp` and `/private/tmp` do not split into two projects -- and
--- resolving before the walk means the root comes back already resolved.
function M.project_key(cwd)
  cwd = vim.fn.resolve(cwd or vim.loop.cwd())
  return vim.fs.root(cwd, ".git") or cwd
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

return M

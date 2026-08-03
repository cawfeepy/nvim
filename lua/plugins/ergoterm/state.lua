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

return M

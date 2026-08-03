package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local state = require("plugins.ergoterm.state")

-- Real directories, because project_key walks the filesystem. Built under /tmp
-- rather than with vim.fn.tempname(): tempname() respects 'directory', which in
-- this config points inside the config repo itself, so the "outside a repo"
-- case below would find /Users/work/.config/nvim/.git and fail. /tmp is also
-- symlinked to /private/tmp on macOS, which is exactly the case resolve()
-- has to handle.
local root = "/tmp/ergoterm-state-spec-" .. vim.fn.getpid()
vim.fn.mkdir(root .. "/proj/.git", "p")
vim.fn.mkdir(root .. "/proj/sub/deep", "p")
vim.fn.mkdir(root .. "/loose", "p")

t.test("a repo directory keys on its own root", function()
  t.eq(state.project_key(root .. "/proj"), vim.fn.resolve(root) .. "/proj")
end)

t.test("a subdirectory keys on the repo root", function()
  t.eq(state.project_key(root .. "/proj/sub/deep"), vim.fn.resolve(root) .. "/proj")
end)

t.test("a directory outside a repo keys on itself", function()
  t.eq(state.project_key(root .. "/loose"), vim.fn.resolve(root) .. "/loose")
end)

t.test("the key is symlink-resolved", function()
  local key = state.project_key(root .. "/proj")
  t.eq(key, vim.fn.resolve(key), "resolving the key again must be a no-op")
end)

t.test("decode round-trips a state table", function()
  local original = {
    ["/a"] = { { cmd = "claude --model opus", name = "opus", tags = { "claude" }, template = "claude" } },
  }
  t.eq(state.decode(vim.json.encode(original)), original)
end)

t.test("decode tolerates junk", function()
  t.eq(state.decode(nil), {})
  t.eq(state.decode(""), {})
  t.eq(state.decode("{not json"), {})
  t.eq(state.decode("42"), {}, "a bare number is not a state table")
end)

t.test("records returns a project's records in order", function()
  local decoded = state.decode('{"/a":[{"cmd":"one"},{"cmd":"two"}]}')
  local records = state.records(decoded, "/a")
  t.eq(#records, 2)
  t.eq(records[1].cmd, "one")
  t.eq(records[2].cmd, "two")
end)

t.test("records returns nothing for an unknown project", function()
  t.eq(state.records({ ["/a"] = { { cmd = "one" } } }, "/b"), {})
end)

t.test("records survives a top-level array", function()
  t.eq(state.records(state.decode('["nonsense"]'), "/a"), {},
    "a corrupt file must yield an empty restore, not an error")
end)

t.test("records drops entries with no command", function()
  local decoded = state.decode('{"/a":[{"name":"orphan"},{"cmd":"real"},"junk"]}')
  local records = state.records(decoded, "/a")
  t.eq(#records, 1)
  t.eq(records[1].cmd, "real")
end)

t.finish()

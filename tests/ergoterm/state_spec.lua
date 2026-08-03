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

t.test("record_of captures the five persisted fields", function()
  local term = {
    cmd = "claude --model opus",
    name = "claude (opus)",
    tags = { "claude" },
    dir = "git_dir",
    meta = { claude = true, template = "claude", add_file = function() end },
    id = 3,
    layout = "right",
  }
  t.eq(state.record_of(term), {
    cmd = "claude --model opus",
    name = "claude (opus)",
    tags = { "claude" },
    template = "claude",
    dir = "git_dir",
  })
end)

t.test("record_of tolerates a terminal with no meta and no tags", function()
  t.eq(state.record_of({ cmd = "/bin/zsh", name = "zsh" }), {
    cmd = "/bin/zsh",
    name = "zsh",
    tags = {},
    template = nil,
    dir = nil,
  })
end)

t.test("settings_for rebuilds meta from the template", function()
  local settings = state.settings_for({
    cmd = "claude --model opus",
    name = "claude (opus)",
    tags = { "claude" },
    template = "claude",
  })
  t.eq(settings.cmd, "claude --model opus", "the record's command beats the template's")
  t.eq(settings.name, "claude (opus)")
  t.eq(settings.meta.claude, true)
  t.eq(settings.meta.template, "claude")
  t.eq(settings.sticky, true, "template settings come through")
  t.eq(settings.meta.add_file("x"), "@x")
end)

t.test("settings_for keeps a retagged runner a runner", function()
  local settings = state.settings_for({
    cmd = "claude --model sonnet",
    name = "notes",
    tags = { "notes" },
    template = "claude",
  })
  t.eq(settings.tags, { "notes" }, "the saved tag wins over the template's")
  t.eq(settings.meta.claude, true, "but it is still a runner")
end)

t.test("settings_for does not mutate the template", function()
  local templates = require("plugins.ergoterm.templates")
  state.settings_for({ cmd = "x", name = "x", tags = { "mine" }, template = "claude" })
  t.eq(templates.get("claude").settings.tags, { "claude" })
end)

t.test("settings_for handles a missing or unknown template", function()
  local shell = state.settings_for({ cmd = "/bin/zsh", name = "zsh", tags = { "shell" } })
  t.eq(shell.cmd, "/bin/zsh")
  t.eq(shell.tags, { "shell" })
  t.eq(shell.meta, nil)
  local orphan = state.settings_for({ cmd = "/bin/zsh", name = "zsh", template = "gone" })
  t.eq(orphan.cmd, "/bin/zsh", "an unknown template still yields a usable shell")
end)

t.test("replace touches only its own project", function()
  local before = { ["/a"] = { { cmd = "one" } }, ["/b"] = { { cmd = "two" } } }
  local after = state.replace(before, "/a", { { cmd = "new" } })
  t.eq(after["/a"], { { cmd = "new" } })
  t.eq(after["/b"], { { cmd = "two" } }, "another project's records must survive")
  t.eq(before["/a"], { { cmd = "one" } }, "replace must not mutate its argument")
end)

t.test("replace adds a project that was not there", function()
  t.eq(state.replace({}, "/a", { { cmd = "one" } }), { ["/a"] = { { cmd = "one" } } })
end)

t.test("prune drops projects whose directory is gone", function()
  local before = { ["/live"] = { { cmd = "one" } }, ["/dead"] = { { cmd = "two" } } }
  local after = state.prune(before, function(dir)
    return dir == "/live"
  end)
  t.eq(after, { ["/live"] = { { cmd = "one" } } })
end)

t.test("prune defaults to the real filesystem", function()
  local pruned = state.prune({
    [vim.fn.resolve(root)] = { { cmd = "one" } },
    [root .. "/definitely-not-here"] = { { cmd = "two" } },
  })
  t.eq(pruned, { [vim.fn.resolve(root)] = { { cmd = "one" } } })
end)

t.test("write then read round-trips through the file", function()
  local original = state.path
  state.path = root .. "/state.json"
  local written = { ["/a"] = { { cmd = "one", name = "one", tags = {} } } }
  state.write(written)
  t.eq(state.read(), written)
  state.path = original
end)

t.test("read returns nothing when the file is missing", function()
  local original = state.path
  state.path = root .. "/never-written.json"
  t.eq(state.read(), {})
  state.path = original
end)

t.test("read returns nothing when the file is corrupt", function()
  local original = state.path
  state.path = root .. "/corrupt.json"
  vim.fn.writefile({ "{not json" }, state.path)
  t.eq(state.read(), {})
  state.path = original
end)

t.test("project_key with no argument is memoized across a cwd move", function()
  local original_cwd = vim.fn.getcwd()
  local first = state.project_key()
  vim.fn.chdir(root .. "/proj")
  local second = state.project_key()
  t.eq(second, first, "the session key must not follow a :cd/chdir mid-session")
  vim.fn.chdir(original_cwd)
end)

t.test("project_key with an explicit argument still tracks that argument", function()
  t.eq(state.project_key(root .. "/proj"), vim.fn.resolve(root) .. "/proj",
    "an explicit cwd must resolve fresh, not read the no-argument cache")
  t.eq(state.project_key(root .. "/loose"), vim.fn.resolve(root) .. "/loose")
end)

-- Last, because everything above reads from it. Not a test; the spec file owns
-- the directory it created.
vim.fn.delete(root, "rf")

t.finish()

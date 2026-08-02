# ergoterm Project State Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Persist each project's ergoterm terminal *structure* -- names, tags, and the command each would run -- keyed by project root, and rebuild it (unstarted) when nvim next opens there.

**Architecture:** A new `state.lua` owns persistence and nothing else; a new `templates.lua` owns the tag-to-recipe table including the non-serializable `meta` functions; `init.lua` loses its two hardcoded runners and becomes wiring. Restore calls `Terminal:new` without `start()`, so no process spawns at startup.

**Tech Stack:** Lua, Neovim 0.11.5, ergoterm.nvim, fzf-lua. Tests run headless via `nvim --headless --clean -l`.

**Spec:** `docs/superpowers/specs/2026-08-02-ergoterm-project-state-design.md`

## Global Constraints

- Config root is `/Users/work/.config/nvim`. Every path below is relative to it. All test commands are run from there.
- Module namespace is `plugins.ergoterm.*` (files live in `lua/plugins/ergoterm/`).
- State file: `~/.local/state/nvim/ergoterm-state.json`, i.e. `vim.fs.joinpath(vim.fn.stdpath("state"), "ergoterm-state.json")`.
- `state.lua` and `templates.lua` must load headlessly with neither ergoterm nor fzf-lua present: every `require` of a plugin goes **inside a function body**, never at module top level. `picker.lua` sets this precedent.
- `cmd` and `dir` are immutable on a `Terminal` -- `term:update()` errors on them. They can only be passed to `Terminal:new`.
- Formatting: `stylua.toml` exists at the config root; run `stylua` on touched Lua files if available.
- Commit messages follow the existing style in this repo: `feat(ergoterm): ...`, `test(ergoterm): ...`, `refactor(ergoterm): ...`. End every commit message body with `Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH`.

---

## File Structure

| File | Responsibility |
| --- | --- |
| `tests/harness.lua` | Create. Minimal assert/report harness, no dependencies. |
| `tests/ergoterm/templates_spec.lua` | Create. Covers `templates.lua`. |
| `tests/ergoterm/state_spec.lua` | Create. Covers `state.lua`'s pure functions. |
| `lua/plugins/ergoterm/templates.lua` | Create. Tag-to-recipe table; owns `meta` (including the `add_file` function). |
| `lua/plugins/ergoterm/state.lua` | Create. Project key, record mapping, read/write/prune/save/restore. |
| `lua/plugins/ergoterm/labels.lua` | Delete in Task 6. Superseded by `state.lua`. |
| `lua/plugins/ergoterm/relabel.lua` | Modify. Two `labels.save()` call sites move to `state.save()`; gains `M.remove`. |
| `lua/plugins/ergoterm/init.lua` | Modify. Drops the two declared runners and the inline `tag_templates`; gains restore, create-on-demand, and the delete action. |

---

### Task 1: Test harness

**Files:**
- Create: `tests/harness.lua`
- Create: `tests/ergoterm/harness_spec.lua`

**Interfaces:**
- Produces: `harness.test(name, fn)`, `harness.eq(actual, expected, msg?)`, `harness.truthy(value, msg?)`, `harness.finish()`. `finish()` prints a summary and calls `os.exit(1)` when any test failed, `os.exit(0)` otherwise. `eq` compares with `vim.deep_equal`.

- [ ] **Step 1: Write the harness**

Create `tests/harness.lua`:

```lua
-- Minimal test harness for headless nvim. No dependencies, so a spec can run
-- under `--clean` with no plugins loaded.
--
-- Run a spec with:
--   nvim --headless --clean -l tests/ergoterm/<name>_spec.lua
-- from the config root. Exit status is 0 when every test passed.
local M = { count = 0, failures = 0 }

function M.test(name, fn)
  M.count = M.count + 1
  local ok, err = pcall(fn)
  if ok then
    print("ok - " .. name)
  else
    M.failures = M.failures + 1
    print("NOT OK - " .. name)
    print("    " .. tostring(err))
  end
end

function M.eq(actual, expected, msg)
  if not vim.deep_equal(actual, expected) then
    error(
      string.format(
        "%s\n    expected: %s\n    actual:   %s",
        msg or "not equal",
        vim.inspect(expected),
        vim.inspect(actual)
      ),
      2
    )
  end
end

function M.truthy(value, msg)
  if not value then
    error(msg or "expected a truthy value, got " .. vim.inspect(value), 2)
  end
end

function M.finish()
  print(string.format("\n%d tests, %d failures\n", M.count, M.failures))
  os.exit(M.failures == 0 and 0 or 1)
end

return M
```

- [ ] **Step 2: Write a spec that proves the harness reports failures**

Create `tests/ergoterm/harness_spec.lua`:

```lua
-- Proves the harness itself: a passing assertion is reported ok, a failing one
-- is caught rather than aborting the run, and the exit status reflects it.
package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")

t.test("eq passes on equal tables", function()
  t.eq({ a = 1, b = { 2 } }, { a = 1, b = { 2 } })
end)

t.test("eq raises on different tables", function()
  local ok = pcall(t.eq, { a = 1 }, { a = 2 })
  t.eq(ok, false, "eq should raise when values differ")
end)

t.test("truthy raises on nil", function()
  local ok = pcall(t.truthy, nil)
  t.eq(ok, false, "truthy should raise on nil")
end)

t.finish()
```

- [ ] **Step 3: Run it**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/harness_spec.lua; echo "EXIT=$?"
```

Expected:

```
ok - eq passes on equal tables
ok - eq raises on different tables
ok - truthy raises on nil

3 tests, 0 failures

EXIT=0
```

- [ ] **Step 4: Prove a real failure exits non-zero**

Temporarily append `t.test("deliberate failure", function() t.eq(1, 2) end)` **above** the `t.finish()` line, re-run the command from Step 3, and confirm the output contains `NOT OK - deliberate failure` and `EXIT=1`. Then remove that line and re-run to confirm `EXIT=0` again.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add tests/harness.lua tests/ergoterm/harness_spec.lua
git commit -m "test: headless assertion harness

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 2: `templates.lua`

**Files:**
- Create: `lua/plugins/ergoterm/templates.lua`
- Test: `tests/ergoterm/templates_spec.lua`

**Interfaces:**
- Consumes: nothing.
- Produces: `templates.get(name) -> table|nil`, returning `{ cmd = string, settings = table }`. `settings` is a `TerminalCreateSettings` table suitable for `Terminal:new` **and** for `term:update()` -- it deliberately contains no `cmd` and no `dir`, because both are immutable after construction. `templates.get` returns `nil` for `nil`, a non-string, or an unknown name.

**Context:** this replaces two things that are the same table seen from opposite ends -- the `claude_runners` defaults at `lua/plugins/ergoterm/init.lua:89-107` and the `tag_templates` table at `lua/plugins/ergoterm/init.lua:134-142`. Read both before starting. The `meta.claude` flag is what `claudes()` filters on; `meta.template` is new and is what `state.lua` persists.

- [ ] **Step 1: Write the failing test**

Create `tests/ergoterm/templates_spec.lua`:

```lua
package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local templates = require("plugins.ergoterm.templates")

t.test("claude template carries a command", function()
  t.eq(templates.get("claude").cmd, "claude --model sonnet")
end)

t.test("claude settings mark the terminal as a runner", function()
  local meta = templates.get("claude").settings.meta
  t.eq(meta.claude, true)
  t.eq(meta.template, "claude", "the template name must round-trip through state")
end)

t.test("claude settings carry an add_file decorator", function()
  t.eq(templates.get("claude").settings.meta.add_file("lua/init.lua"), "@lua/init.lua")
end)

t.test("settings omit the immutable properties", function()
  local settings = templates.get("claude").settings
  t.eq(settings.cmd, nil, "cmd lives on the template, not in updatable settings")
  t.eq(settings.dir, nil, "dir is immutable after construction")
end)

t.test("unknown, nil and non-string names return nil", function()
  t.eq(templates.get("nope"), nil)
  t.eq(templates.get(nil), nil)
  t.eq(templates.get(42), nil)
  t.eq(templates.get("get"), nil, "the lookup must not expose the module's own fields")
end)

t.finish()
```

- [ ] **Step 2: Run it to make sure it fails**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/templates_spec.lua; echo "EXIT=$?"
```

Expected: FAIL — `module 'plugins.ergoterm.templates' not found`, `EXIT=1`.

- [ ] **Step 3: Write the implementation**

Create `lua/plugins/ergoterm/templates.lua`:

```lua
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
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/templates_spec.lua; echo "EXIT=$?"
```

Expected: five `ok -` lines, `5 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/templates.lua tests/ergoterm/templates_spec.lua
git commit -m "feat(ergoterm): tag templates as a module

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 3: `state.lua` -- project key

**Files:**
- Create: `lua/plugins/ergoterm/state.lua`
- Test: `tests/ergoterm/state_spec.lua`

**Interfaces:**
- Consumes: nothing.
- Produces: `state.project_key(cwd?) -> string`. Resolves symlinks, then returns the nearest ancestor containing `.git`, falling back to the resolved path itself. Defaults to `vim.loop.cwd()`.

- [ ] **Step 1: Write the failing test**

Create `tests/ergoterm/state_spec.lua`:

```lua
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

t.finish()
```

- [ ] **Step 2: Run it to make sure it fails**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: FAIL — `module 'plugins.ergoterm.state' not found`, `EXIT=1`.

- [ ] **Step 3: Write the implementation**

Create `lua/plugins/ergoterm/state.lua`:

```lua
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
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: `4 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/state.lua tests/ergoterm/state_spec.lua
git commit -m "feat(ergoterm): key terminal state on the project root

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 4: `state.lua` -- decoding and record extraction

**Files:**
- Modify: `lua/plugins/ergoterm/state.lua`
- Test: `tests/ergoterm/state_spec.lua`

**Interfaces:**
- Consumes: `state.project_key` from Task 3.
- Produces:
  - `state.decode(text) -> table` — never raises; returns `{}` for nil, empty, malformed, or non-table input.
  - `state.records(state_table, key) -> record[]` — the usable records for one project. A record is `{ cmd: string, name: string?, tags: string[]?, template: string?, dir: string? }`. Entries without a string `cmd` are dropped, because `cmd` is the one field that cannot be reconstructed.

- [ ] **Step 1: Write the failing tests**

Append to `tests/ergoterm/state_spec.lua`, **above** the existing `t.finish()` line:

```lua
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
```

- [ ] **Step 2: Run to verify they fail**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: FAIL — `attempt to call field 'decode' (a nil value)`, `EXIT=1`.

- [ ] **Step 3: Write the implementation**

In `lua/plugins/ergoterm/state.lua`, insert above the final `return M`:

```lua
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
```

- [ ] **Step 4: Run the tests to verify they pass**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: `10 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/state.lua tests/ergoterm/state_spec.lua
git commit -m "feat(ergoterm): decode saved terminal records

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 5: `state.lua` -- record mapping, replace, prune

**Files:**
- Modify: `lua/plugins/ergoterm/state.lua`
- Test: `tests/ergoterm/state_spec.lua`

**Interfaces:**
- Consumes: `templates.get` from Task 2; `state.records` from Task 4.
- Produces:
  - `state.record_of(term) -> record` — reads `term.cmd`, `term.name`, `term.tags`, `term.meta.template`, `term.dir`. Takes any table with those fields, so it needs no live terminal.
  - `state.settings_for(record, templates?) -> table` — settings for `Terminal:new`. Template settings underneath, record on top. `templates` is injectable for testing and defaults to `plugins.ergoterm.templates`.
  - `state.replace(state_table, key, records) -> table` — a copy with one project's key replaced. Never mutates its argument.
  - `state.prune(state_table, exists?) -> table` — drops project keys whose directory is gone. `exists` is injectable and defaults to `vim.fn.isdirectory(dir) == 1`.

- [ ] **Step 1: Write the failing tests**

Append to `tests/ergoterm/state_spec.lua`, **above** `t.finish()`:

```lua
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
```

- [ ] **Step 2: Run to verify they fail**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: FAIL — `attempt to call field 'record_of' (a nil value)`, `EXIT=1`.

- [ ] **Step 3: Write the implementation**

In `lua/plugins/ergoterm/state.lua`, insert above the final `return M`:

```lua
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
```

- [ ] **Step 4: Run the tests to verify they pass**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: `20 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/state.lua tests/ergoterm/state_spec.lua
git commit -m "feat(ergoterm): map terminals to and from saved records

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 6: `state.lua` -- read, write, save, restore

**Files:**
- Modify: `lua/plugins/ergoterm/state.lua`
- Test: `tests/ergoterm/state_spec.lua`

**Interfaces:**
- Consumes: everything from Tasks 3-5; `require("ergoterm")`'s `get_all()` and `new(settings)`.
- Produces:
  - `state.read() -> table` and `state.write(state_table)` — both swallow their errors.
  - `state.save()` — read, replace this project's key, prune, write. Called on every mutation.
  - `state.restore()` — build this project's saved terminals, unstarted. Runs at most once per session.

**Note:** `save` and `restore` touch ergoterm and the real state file, so they are verified by hand in Task 9, not here. `read`/`write` are tested against a temporary path.

- [ ] **Step 1: Write the failing tests**

Append to `tests/ergoterm/state_spec.lua`, **above** `t.finish()`:

```lua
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

-- Last, because everything above reads from it. Not a test; the spec file owns
-- the directory it created.
vim.fn.delete(root, "rf")
```

- [ ] **Step 2: Run to verify they fail**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: FAIL — `attempt to call field 'write' (a nil value)`, `EXIT=1`.

- [ ] **Step 3: Write the implementation**

In `lua/plugins/ergoterm/state.lua`, insert above the final `return M`:

```lua
function M.read()
  if vim.fn.filereadable(M.path) == 0 then
    return {}
  end
  local ok, lines = pcall(vim.fn.readfile, M.path)
  if not ok then
    return {}
  end
  return M.decode(table.concat(lines or {}, "\n"))
end

--- A failed write is swallowed rather than blocking `:q`.
function M.write(state)
  local ok, encoded = pcall(vim.json.encode, state)
  if ok then
    pcall(vim.fn.writefile, { encoded }, M.path)
  end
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

--- Write this project's terminals through.
---
--- Read-modify-write, never a blind overwrite: another nvim session in another
--- project owns its own key in the same file. Two sessions in the *same*
--- project are last-writer-wins, which is what the old labels file gave too.
---
--- Called on every mutation rather than only at exit, because VimLeavePre never
--- runs for a crash or a SIGKILL.
function M.save()
  local records = {}
  for _, term in ipairs(terminals_by_id()) do
    records[#records + 1] = M.record_of(term)
  end
  M.write(M.prune(M.replace(M.read(), M.project_key(), records)))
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
    ergoterm.new(M.settings_for(record))
  end
end
```

- [ ] **Step 4: Run the tests to verify they pass**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
```

Expected: `23 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/state.lua tests/ergoterm/state_spec.lua
git commit -m "feat(ergoterm): read, write and rebuild project terminal state

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 7: Switch over -- drop the declared runners, delete `labels.lua`

This is the task where the config changes behaviour. Everything before it was additive.

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua` (lines 89-142, 175-252, 292-294, 433-468)
- Modify: `lua/plugins/ergoterm/relabel.lua:59`, `lua/plugins/ergoterm/relabel.lua:154`
- Delete: `lua/plugins/ergoterm/labels.lua`

**Interfaces:**
- Consumes: `state.restore`, `state.save`, `templates.get`.
- Produces: `claudes()` (unchanged, filters `meta.claude`), `new_claude()`, `claude_runner()` — all local to `init.lua`'s `config` function and described below.

- [ ] **Step 1: Point `relabel.lua` at `state`**

Two call sites, both currently `require("plugins.ergoterm.labels").save()`. Replace each with `require("plugins.ergoterm.state").save()`:

```bash
cd /Users/work/.config/nvim
grep -n 'ergoterm.labels' lua/plugins/ergoterm/relabel.lua
```

Expected: two hits, at the end of `M.rename`'s success branch and in `M.retag`'s `on_choose`. Change both.

- [ ] **Step 2: Replace the declarations and templates in `init.lua`**

Delete lines 89-142 — the whole block from `local claude_runners = ergoterm.with_defaults({` through the closing `}` of `local tag_templates`, including the `sonnet` and opus `:new` calls and the `labels.restore()` call. Replace with:

```lua
    -- Rebuild whatever this project had last time: names, tags, and the command
    -- each terminal would run. Synchronous here, before any keymap can fire, so
    -- the first picker list is already correct.
    --
    -- Nothing is declared unconditionally any more. A project you have never
    -- opened starts with no terminals at all, and <leader>tc below builds one
    -- on demand.
    state.restore()
```

Update the requires at the top of `config` (lines 13-18): drop `local labels = require("plugins.ergoterm.labels")`, add

```lua
    local state = require("plugins.ergoterm.state")
    local templates = require("plugins.ergoterm.templates")
```

- [ ] **Step 3: Point `:TermNew` at templates and state**

Inside the `TermNew` command (lines 175-247), three changes:

`finish` currently merges only `template.meta`. A terminal created here must end up identical to the same terminal after a restart, so it takes the template's whole settings table:

```lua
      -- `name`, `tags` and `meta` are applied after construction rather than
      -- through the argument string, which is split on spaces and would mangle
      -- a multi-word tag. Only `cmd` has to be passed at build time.
      --
      -- The template's full settings are applied, not just its meta: a runner
      -- created here has to come out identical to the same runner rebuilt by
      -- state.restore(), or it would quietly lose sticky/watch_files until the
      -- next restart. `template.settings` holds nothing immutable, so it is
      -- safe to pass to update().
      local function finish(term, name, tag, template)
        if not term then
          return nil
        end
        local settings = vim.deepcopy(template and template.settings or {})
        if name then
          settings.name = name
        end
        if tag then
          settings.tags = { tag }
        end
        if settings.meta then
          settings.meta = vim.tbl_extend("force", term.meta or {}, settings.meta)
        end
        term:update(settings)
        state.save()
        return term
      end
```

In the `parsed.tags` early return, `labels.save()` is reached through `finish`, so nothing changes there.

In `on_choose`, `tag_templates[tag]` becomes `templates.get(tag)` and `template.cmd` still reads the same:

```lua
        on_choose = function(tag)
          local template = templates.get(tag)
```

- [ ] **Step 4: Replace the `VimLeavePre` callback**

Line 249-252 becomes:

```lua
    vim.api.nvim_create_autocmd("VimLeavePre", {
      desc = "Persist ergoterm terminal state",
      callback = state.save,
    })
```

- [ ] **Step 5: Add the Claude-runner helpers**

Immediately after the existing `claudes()` function (lines 259-263), add:

```lua
    -- Runners oldest-first. get_all() is pairs() over a table with holes, so
    -- its order is not defined; ordering by id makes "the project's Claude
    -- runner" mean the same terminal from one invocation to the next.
    local function claudes_by_id()
      local list = claudes()
      table.sort(list, function(a, b)
        return a.id < b.id
      end)
      return list
    end

    -- Build a runner from the template and write it through. The only creation
    -- path left for Claude runners now that nothing is declared.
    local function new_claude()
      local template = templates.get("claude")
      local settings = vim.deepcopy(template.settings)
      settings.cmd = template.cmd
      local term = ergoterm.new(settings)
      state.save()
      return term
    end

    -- The runner to fall back on: the oldest in this project, or a fresh one
    -- when the project has none. Cheap unless it has to build one.
    local function claude_runner()
      local list = claudes_by_id()
      if #list == 0 then
        return new_claude()
      end
      return list[1]
    end
```

- [ ] **Step 6: Replace `<leader>tc`**

Lines 292-294 become:

```lua
    -- No declared runner to toggle any more, so this resolves one first: build
    -- one if the project has none, toggle it if there is exactly one, ask when
    -- there are several.
    map("n", "<leader>tc", function()
      local list = claudes_by_id()
      if #list == 0 then
        return new_claude():toggle()
      end
      if #list == 1 then
        return list[1]:toggle()
      end
      open_picker(function()
        return {
          terminals = claudes(),
          picker = picker.titled("tag:claude"),
          prompt = "Toggle> ",
          callbacks = {
            default = {
              fn = function(term)
                term:toggle()
              end,
              desc = "Toggle",
            },
          },
        }
      end)
    end, { desc = "Toggle Claude" })
```

- [ ] **Step 7: Repoint the three send maps' `default`**

Each of the three maps at lines 433-468 currently passes `default = sonnet`. Each becomes `default = claude_runner()`, computed **before** the `select_started` call so that an empty project builds its runner before the terminal list is taken. `<leader>tf`:

```lua
    map("n", "<leader>tf", function()
      local file = vim.fn.expand("%:p")
      -- Resolved first: in a project with no runner this builds one, and the
      -- terminals list below then finds it.
      local fallback = claude_runner()
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send file> ",
        callbacks = function(term)
          return term:send({ term.meta.add_file(file) }, { new_line = false })
        end,
        default = fallback,
      })
    end, { desc = "Send current file to Claude" })
```

`<leader>ts` in normal mode:

```lua
    map("n", "<leader>ts", function()
      local fallback = claude_runner()
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send line> ",
        callbacks = function(term)
          return term:send("single_line")
        end,
        default = fallback,
      })
    end, { desc = "Send line to Claude" })
```

`<leader>ts` in visual mode:

```lua
    map("v", "<leader>ts", function()
      local fallback = claude_runner()
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send selection> ",
        callbacks = function(term)
          return term:send("visual_selection", { trim = false })
        end,
        default = fallback,
      })
    end, { desc = "Send selection to Claude" })
```

- [ ] **Step 8: Delete `labels.lua` and the old state file**

```bash
cd /Users/work/.config/nvim
git rm lua/plugins/ergoterm/labels.lua
rm -f ~/.local/state/nvim/ergoterm-labels.json
grep -rn 'ergoterm.labels\|labels\.' lua/plugins/ergoterm/ || echo "no references left"
```

Expected: `no references left`. The old file is deleted rather than imported — it is global and holds exactly the `drf-spectacular` and opus entries this work exists to clear.

- [ ] **Step 9: Verify the config still loads and the specs still pass**

```bash
cd /Users/work/.config/nvim
nvim --headless -c 'lua print("loaded ok")' -c 'qa' 2>&1
nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
nvim --headless --clean -l tests/ergoterm/templates_spec.lua; echo "EXIT=$?"
```

Expected: `loaded ok` with no error output, then both specs `EXIT=0`.

- [ ] **Step 10: Verify by hand in a live session**

Open nvim in a scratch git repo:

```bash
mkdir -p /tmp/ergoterm-check && cd /tmp/ergoterm-check && git init -q && nvim .
```

Check, in order:
1. `<leader>tL` lists no terminals (`No ergoterm terminals available`) — the declared runners are gone.
2. `<leader>tc` opens a Claude runner in the right-hand pane and starts `claude --model sonnet`.
3. `<leader>tr` renames it to `checker`.
4. `:q` out, reopen `nvim .`, and `<leader>tL` lists `checker` with no process running (`○` icon).
5. `<leader>tc` re-attaches to `checker` rather than building a second runner.
6. `cat ~/.local/state/nvim/ergoterm-state.json` shows one key, `/private/tmp/ergoterm-check`, holding one record with `"template":"claude"`.

- [ ] **Step 11: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua lua/plugins/ergoterm/relabel.lua
git commit -m "feat(ergoterm): make saved state the source of truth for terminals

Drops the declared sonnet and opus runners: a project starts with whatever
it had last time, and <leader>tc builds a runner on demand when it has none.

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 8: Delete a terminal from the picker

Persisted state means a terminal you no longer want comes back every session, which is how `drf-spectacular` got stuck. This is the way out.

**Files:**
- Modify: `lua/plugins/ergoterm/relabel.lua`
- Modify: `lua/plugins/ergoterm/init.lua` (the `extra_select_actions` table, lines 70-83)

**Interfaces:**
- Consumes: `relabel.prompt`, `state.save`.
- Produces: `relabel.remove(term, opts)` — `opts.on_cancel` runs when the confirmation is dismissed or answered anything but `y`; `opts.on_done` runs after the terminal is gone.

- [ ] **Step 1: Add `remove` to `relabel.lua`**

Insert after `M.rename` (which ends around line 70), so the confirmation sits beside the other prompt-driven mutations:

```lua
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
```

- [ ] **Step 2: Bind it in the picker**

Add a third entry to `extra_select_actions` in `init.lua`, after the `<C-g>` retag entry:

```lua
          ["<C-x>"] = {
            fn = function(term)
              -- Both paths put the list back: after a delete because the list
              -- is now one row shorter and you may want to delete another,
              -- after a cancel because nothing happened.
              relabel.remove(term, { on_cancel = reopen, on_done = reopen })
            end,
            desc = "Delete terminal",
          },
```

- [ ] **Step 3: Verify the config loads**

```bash
cd /Users/work/.config/nvim && nvim --headless -c 'lua print("loaded ok")' -c 'qa' 2>&1
```

Expected: `loaded ok`, no errors.

- [ ] **Step 4: Verify by hand**

In `/tmp/ergoterm-check` from Task 7:
1. `<leader>tn`, tag it `scratch`, to get a second terminal.
2. `<leader>tL`, highlight `scratch`, press `<C-x>`, answer `y`. The list reopens without it.
3. `<C-x>` on another row and press Esc — nothing is deleted and the list comes back.
4. `:q`, reopen, `<leader>tL` — `scratch` is still gone.
5. `cat ~/.local/state/nvim/ergoterm-state.json` — one record left for this project.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/relabel.lua lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): delete a terminal from the picker

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 9: Full-system verification and cleanup

**Files:**
- Modify: none expected. Fix whatever this turns up.

- [ ] **Step 1: Run every spec**

```bash
cd /Users/work/.config/nvim
for spec in tests/ergoterm/*_spec.lua; do
  echo "== $spec"
  nvim --headless --clean -l "$spec" || echo "FAILED: $spec"
done
```

Expected: every spec ends `0 failures` and nothing prints `FAILED:`.

- [ ] **Step 2: Verify project isolation by hand**

```bash
mkdir -p /tmp/ergoterm-a /tmp/ergoterm-b/sub
cd /tmp/ergoterm-a && git init -q
cd /tmp/ergoterm-b && git init -q
```

1. `cd /tmp/ergoterm-a && nvim .` — `<leader>tc`, rename it `alpha`, `:qa`.
2. `cd /tmp/ergoterm-b && nvim .` — `<leader>tL` shows **no** terminals. `<leader>tn`, tag `shell`, rename `beta`, `:qa`.
3. `cd /tmp/ergoterm-b/sub && nvim .` — `<leader>tL` shows `beta`, because the key is the git root.
4. `cd /tmp/ergoterm-a && nvim .` — `<leader>tL` shows `alpha` only.
5. `cat ~/.local/state/nvim/ergoterm-state.json` — two project keys, each with its own record.

- [ ] **Step 3: Verify pruning**

```bash
rm -rf /tmp/ergoterm-b
cd /tmp/ergoterm-a && nvim . -c 'lua require("plugins.ergoterm.state").save()' -c 'qa'
cat ~/.local/state/nvim/ergoterm-state.json
```

Expected: the `/private/tmp/ergoterm-b` key is gone; `/private/tmp/ergoterm-a` remains.

- [ ] **Step 4: Verify the corrupt-file path**

```bash
cp ~/.local/state/nvim/ergoterm-state.json /tmp/ergoterm-state.bak
echo '{not json' > ~/.local/state/nvim/ergoterm-state.json
cd /tmp/ergoterm-a && nvim .
```

Expected: nvim opens with no error message and `<leader>tL` reports no terminals. Then restore the backup:

```bash
cp /tmp/ergoterm-state.bak ~/.local/state/nvim/ergoterm-state.json
```

- [ ] **Step 5: Verify the send maps in a project with no runner**

```bash
mkdir -p /tmp/ergoterm-c && cd /tmp/ergoterm-c && git init -q && nvim README.md
```

1. `<leader>tf` with no runner in the project — a Claude runner is built, opens, and receives `@/private/tmp/ergoterm-c/README.md`.
2. `<leader>tf` again — the same runner receives it, no second runner appears in `<leader>tL`.

- [ ] **Step 6: Clean up the scratch projects**

```bash
rm -rf /tmp/ergoterm-check /tmp/ergoterm-a /tmp/ergoterm-c /tmp/ergoterm-state.bak
```

Then remove their now-dead keys by opening nvim once anywhere and letting prune run, or leave them — prune drops them on the next save from any project.

- [ ] **Step 7: Format and commit anything outstanding**

```bash
cd /Users/work/.config/nvim
command -v stylua >/dev/null && stylua lua/plugins/ergoterm/ tests/
git status --short
git diff --stat
```

Commit any formatting churn as `style(ergoterm): stylua`, with the session trailer.

---

## Notes for the implementer

**Reading order before Task 7.** `lua/plugins/ergoterm/init.lua` is 470 lines of heavily commented config, and the comments encode decisions that took real debugging to reach. Read the whole file before editing it. In particular: the `open_picker`/`reopen_picker` pair at lines 24-38 exists because ergoterm hands picker actions only the terminal; the `persist_mode = false` / `start_in_insert = true` pairing at lines 42-62 is load-bearing and must not be touched; and the `tag:claude` title comment at lines 313-317 explicitly warns against "fixing" the mismatch between the title and the filter.

**The `meta.claude` / `tags` distinction.** These are not redundant. `meta.claude` decides whether a terminal is a Claude runner, which is what `claudes()`, `<leader>tl` and the send maps use. `tags` is a free-form label the user reassigns at will. `meta.template` is a third thing: which recipe built the terminal, persisted so a retagged runner comes back a runner. Do not collapse them.

**Do not add `start()` anywhere in the restore path.** The entire point is that opening nvim spawns nothing. If a restored terminal is running before you touch it, something is wrong.

**When a hand-verification step fails,** use superpowers:systematic-debugging rather than patching around it.

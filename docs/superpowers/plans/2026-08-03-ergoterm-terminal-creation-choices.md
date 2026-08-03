# ergoterm Terminal Creation Choices Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the tag float on `<leader>tn` with a three-choice creation prompt, so a Claude runner and a plain shell each take one keystroke while the general tag path stays available.

**Architecture:** The fzf single-choice float is extracted out of `relabel.pick_tag` into `float.lua` and reused by both the tag float and the new choice float. Naming moves into `naming.lua` as a pure, testable `next_name(base, taken)`. The tag continues to decide the command, so the two shortcuts are shortcuts rather than special cases.

**Tech Stack:** Lua, Neovim 0.11.5, ergoterm.nvim, fzf-lua, Snacks (`vim.ui.input`).

**Spec:** `docs/superpowers/specs/2026-08-03-ergoterm-terminal-creation-choices-design.md`

## Global Constraints

- Config root is `/Users/work/.config/nvim`; every path below is relative to it and all commands run from there. Branch is `ergoterm-state` — do not create or switch branches.
- Module namespace is `plugins.ergoterm.*` (files in `lua/plugins/ergoterm/`).
- `float.lua`, `naming.lua` and `templates.lua` must load headlessly with no plugins present: every `require` of a plugin goes **inside a function body**. `picker.lua` and `state.lua` set this precedent.
- Specs run via `nvim --headless --clean -l tests/ergoterm/<name>_spec.lua` and use `tests/harness.lua`: `t.test(name, fn)`, `t.eq(actual, expected, msg?)` (compares with `vim.deep_equal`), `t.truthy(value, msg?)`, `t.finish()` (exits 1 on any failure). Every spec begins `package.path = "./lua/?.lua;./tests/?.lua;" .. package.path`.
- Existing suites must keep passing: `harness_spec` 3, `state_spec` 25, `templates_spec` 6 (its count changes in Task 3), plus `tests/ergoterm/e2e_check.sh` at 20/20.
- `stylua` is NOT installed; skip formatting.
- Commit message bodies MUST end with: `Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH`
- `git status` shows the user's unrelated uncommitted work (`lua/config/*`, `example.tsx`, `.gitignore`, `lazy-lock.json`, other `lua/plugins/*.lua`, a deleted `lua/plugins/neaterm.lua`). Never stage, revert or clean any of it.

---

## File Structure

| File | Responsibility |
| --- | --- |
| `lua/plugins/ergoterm/float.lua` | Create. Single-choice fzf float over a fixed item list. Owns the three fzf-lua quirks. |
| `lua/plugins/ergoterm/naming.lua` | Create. Terminal name selection: `next_name`, `base_for`, `next_for`. |
| `lua/plugins/ergoterm/relabel.lua` | Modify. `pick_tag` delegates to `float`; gains `create_first` and `cancel_on_empty_tag`. |
| `lua/plugins/ergoterm/templates.lua` | Modify. `settings.name` → `name_base` beside `cmd`. |
| `lua/plugins/ergoterm/init.lua` | Modify. `:TermNew` gets the choice flow; `new_claude` uses `naming`. |
| `tests/ergoterm/float_spec.lua` | Create. |
| `tests/ergoterm/naming_spec.lua` | Create. |
| `tests/ergoterm/relabel_spec.lua` | Create. Covers `_tag_items` ordering. |

---

### Task 1: `float.lua` and the `pick_tag` options

**Files:**
- Create: `lua/plugins/ergoterm/float.lua`
- Create: `tests/ergoterm/float_spec.lua`
- Create: `tests/ergoterm/relabel_spec.lua`
- Modify: `lua/plugins/ergoterm/relabel.lua` (`M.pick_tag`, `M._create_tag`)

**Interfaces:**
- Produces:
  - `float.choose({ header, items, on_choose, on_cancel })` — `items` is a list of `{ label = string, value = any }`. Rows are numbered by the float. `on_choose` receives the chosen item's `value`; `on_cancel` runs on Esc, `ctrl-c`, or an empty selection.
  - `float._rows(items) -> string[]` — pure, `"1. label"`, `"2. label"`, …
  - `relabel.CREATE` — sentinel table marking the create row's value.
  - `relabel._tag_items(opts, terms?) -> item[]` — pure given `terms`; the items `pick_tag` hands to the float.
  - `pick_tag` gains `opts.create_first` (create row first, labelled `Create tag`) and `opts.cancel_on_empty_tag` (a dismissed or blank new-tag prompt calls `on_cancel` instead of reopening the list). Both default to false, so `<leader>tg` and `<leader>tt` are unchanged.

**Context:** read `lua/plugins/ergoterm/relabel.lua` before starting. `M.pick_tag`'s doc comment records three fzf-lua behaviours that took real debugging to find (abort handling, the header flag, shell-escaping). That comment moves with the code to `float.lua` — do not drop or paraphrase it.

- [ ] **Step 1: Write the failing tests**

Create `tests/ergoterm/float_spec.lua`:

```lua
package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local float = require("plugins.ergoterm.float")

t.test("rows are numbered from one", function()
  t.eq(float._rows({ { label = "alpha" }, { label = "beta" } }), { "1. alpha", "2. beta" })
end)

t.test("rows of an empty list are empty", function()
  t.eq(float._rows({}), {})
end)

t.finish()
```

Create `tests/ergoterm/relabel_spec.lua`:

```lua
package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local relabel = require("plugins.ergoterm.relabel")

-- tag_list() counts tags across these, most-used first.
local terms = {
  { tags = { "claude" } },
  { tags = { "claude" } },
  { tags = { "term" } },
}

t.test("items list every tag in use with its count", function()
  local items = relabel._tag_items({}, terms)
  t.eq(#items, 2)
  t.eq(items[1], { label = "claude (2)", value = "claude" })
  t.eq(items[2], { label = "term (1)", value = "term" })
end)

t.test("the create row goes last by default", function()
  local items = relabel._tag_items({ allow_create = true }, terms)
  t.eq(#items, 3)
  t.eq(items[3].label, "choose your tag")
  t.eq(items[3].value, relabel.CREATE)
end)

t.test("create_first puts it first and relabels it", function()
  local items = relabel._tag_items({ allow_create = true, create_first = true }, terms)
  t.eq(#items, 3)
  t.eq(items[1].label, "Create tag")
  t.eq(items[1].value, relabel.CREATE)
  t.eq(items[2].value, "claude", "the tags follow the create row")
end)

t.test("no create row unless asked for", function()
  t.eq(#relabel._tag_items({ create_first = true }, terms), 2)
end)

t.test("the sentinel is not a string a tag could equal", function()
  t.eq(type(relabel.CREATE), "table")
end)

t.finish()
```

- [ ] **Step 2: Run both to verify they fail**

```bash
cd /Users/work/.config/nvim
nvim --headless --clean -l tests/ergoterm/float_spec.lua; echo "EXIT=$?"
nvim --headless --clean -l tests/ergoterm/relabel_spec.lua; echo "EXIT=$?"
```

Expected: the first FAILs with `module 'plugins.ergoterm.float' not found`; the second FAILs with `attempt to call field '_tag_items' (a nil value)`. Both `EXIT=1`.

- [ ] **Step 3: Write `float.lua`**

Create `lua/plugins/ergoterm/float.lua`:

```lua
-- A single-choice fzf float over a fixed list of items.
--
-- Extracted from relabel.pick_tag so the terminal-creation prompt can reuse
-- it: the three fzf-lua behaviours below are subtle enough that a second
-- hand-rolled copy would drift.
--
-- Every `require` is deferred into a function body so this module can be
-- loaded headlessly, with fzf-lua absent, to check what it builds.
local M = {}

--- Open the float. `items` is a list of `{ label = string, value = any }`;
--- rows are numbered here, so callers describe choices rather than
--- presentation.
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
function M.choose(opts)
  local rows = M._rows(opts.items)
  local value_of = {}
  for i, item in ipairs(opts.items) do
    value_of[rows[i]] = item.value
  end

  local function cancel()
    if opts.on_cancel then
      opts.on_cancel()
    end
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
        opts.on_choose(value_of[row])
      end,
      ["esc"] = cancel,
      ["ctrl-c"] = cancel,
    },
  })
end

--- Numbered row text, one per item. The numbering also makes every row
--- unique, which is what lets the value be looked up by row text.
---
--- Pure, so the ordering can be checked without fzf-lua.
function M._rows(items)
  local rows = {}
  for i, item in ipairs(items) do
    rows[i] = string.format("%d. %s", i, item.label)
  end
  return rows
end

return M
```

- [ ] **Step 4: Rewrite `pick_tag` and `_create_tag` in `relabel.lua`**

Replace the whole of `M.pick_tag` — including its doc comment, whose fzf-lua notes now live in `float.lua` — with:

```lua
--- Marks the row that invents a new tag. A table, so it can never collide
--- with a tag name.
M.CREATE = {}

--- Floating list of the tags in use, with an optional row for inventing one.
---
--- `opts.create_first` puts that row at the top and labels it "Create tag",
--- for a flow where inventing a tag is the expected move rather than the
--- fallback. `opts.cancel_on_empty_tag` makes backing out of the new-tag
--- prompt cancel the whole interaction. Both default off, so retag and
--- browse are unaffected.
function M.pick_tag(opts)
  require("plugins.ergoterm.float").choose({
    header = opts.header,
    items = M._tag_items(opts),
    on_cancel = function()
      cancelled(opts)
    end,
    on_choose = function(value)
      if value == M.CREATE then
        return M._create_tag(opts)
      end
      opts.on_choose(value)
    end,
  })
end

--- The items behind the tag float: one per tag in use, plus the create row
--- when allowed.
---
--- `terms` is injectable so the ordering can be checked without ergoterm.
---@private
function M._tag_items(opts, terms)
  local items = {}
  for _, entry in ipairs(M.tag_list(terms)) do
    items[#items + 1] = {
      label = string.format("%s (%d)", entry.tag, entry.count),
      value = entry.tag,
    }
  end
  if opts.allow_create then
    local create = {
      label = opts.create_first and "Create tag" or "choose your tag",
      value = M.CREATE,
    }
    table.insert(items, opts.create_first and 1 or #items + 1, create)
  end
  return items
end
```

Then in `M._create_tag`, replace the empty-input branch so it honours the new option, and extend the doc comment:

```lua
--- Text prompt for a tag that doesn't exist yet. Dismissing or submitting
--- empty reopens the list rather than cancelling the whole interaction --
--- the user asked to pick a tag, and changing their mind about *inventing*
--- one shouldn't throw that away.
---
--- Unless `opts.cancel_on_empty_tag` is set: when the tag is being chosen as
--- part of creating a terminal, backing out of the tag means backing out of
--- the terminal.
---@private
function M._create_tag(opts)
  vim.schedule(function()
    M.prompt({ prompt = "New tag: " }, function(input)
      local tag = input and vim.trim(input)
      if tag == nil or tag == "" then
        if opts.cancel_on_empty_tag then
          return cancelled(opts)
        end
        return vim.schedule(function()
          M.pick_tag(opts)
        end)
      end
      opts.on_choose(tag)
    end)
  end)
end
```

- [ ] **Step 5: Run the tests and the config load check**

```bash
cd /Users/work/.config/nvim
nvim --headless --clean -l tests/ergoterm/float_spec.lua; echo "EXIT=$?"
nvim --headless --clean -l tests/ergoterm/relabel_spec.lua; echo "EXIT=$?"
nvim --headless -c 'lua print("loaded ok")' -c 'qa' 2>&1
```

Expected: `2 tests, 0 failures` then `5 tests, 0 failures`, both `EXIT=0`, then `loaded ok` with no error output.

- [ ] **Step 6: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/float.lua lua/plugins/ergoterm/relabel.lua tests/ergoterm/float_spec.lua tests/ergoterm/relabel_spec.lua
git commit -m "refactor(ergoterm): extract the choice float, add tag-float options

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 2: `naming.lua`

**Files:**
- Create: `lua/plugins/ergoterm/naming.lua`
- Create: `tests/ergoterm/naming_spec.lua`

**Interfaces:**
- Consumes: `templates.get(name)`'s return shape — `{ cmd, name_base?, settings }` (Task 3 adds `name_base`; this task must not depend on its presence).
- Produces:
  - `naming.next_name(base, taken) -> string` — the lowest free `base-{N}` counting from 1. `taken` is a list of names.
  - `naming.base_for(template) -> string` — `template.name_base` when present, else the shell's basename.
  - `naming.next_for(template) -> string` — `next_name(base_for(template), <live terminal names>)`.

- [ ] **Step 1: Write the failing tests**

Create `tests/ergoterm/naming_spec.lua`:

```lua
package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local naming = require("plugins.ergoterm.naming")

t.test("numbers from one against an empty collection", function()
  t.eq(naming.next_name("claude", {}), "claude-1")
end)

t.test("takes the next free number", function()
  t.eq(naming.next_name("claude", { "claude-1" }), "claude-2")
  t.eq(naming.next_name("claude", { "claude-1", "claude-2" }), "claude-3")
end)

t.test("refills a gap left by a deletion", function()
  t.eq(naming.next_name("claude", { "claude-2" }), "claude-1",
    "deleting claude-1 must free that slot")
end)

t.test("ignores names of a different base", function()
  t.eq(naming.next_name("zsh", { "claude-1", "claude-2" }), "zsh-1")
end)

t.test("the first name is always numbered", function()
  t.eq(naming.next_name("zsh", { "zsh" }), "zsh-1",
    "an unnumbered zsh does not occupy the zsh-1 slot")
end)

t.test("base comes from the template when it has one", function()
  t.eq(naming.base_for({ name_base = "claude", cmd = "claude --model sonnet" }), "claude")
end)

t.test("base falls back to the shell for a plain shell", function()
  local expected = vim.fn.fnamemodify(vim.o.shell, ":t")
  t.eq(naming.base_for(nil), expected)
  t.eq(naming.base_for({ cmd = "x" }), expected, "a template with no name_base falls back too")
end)

t.finish()
```

- [ ] **Step 2: Run it to verify it fails**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/naming_spec.lua; echo "EXIT=$?"
```

Expected: FAIL — `module 'plugins.ergoterm.naming' not found`, `EXIT=1`.

- [ ] **Step 3: Write the implementation**

Create `lua/plugins/ergoterm/naming.lua`:

```lua
-- What a freshly created terminal is called.
--
-- Names are always numbered -- claude-1, claude-2, zsh-1 -- and the lowest
-- free number wins, so deleting claude-1 frees that slot for the next runner
-- rather than leaving a hole. A monotonic counter would have to be persisted
-- per project to survive a restart, and one that resets produces collisions,
-- which ergoterm resolves by silently appending "-2".
--
-- Every `require` is deferred into a function body so this module can be
-- loaded headlessly, with ergoterm absent, to check what it computes.
local M = {}

--- The lowest free `base-{N}`, counting from 1.
---
--- `taken` is a list of names already in use. Pure, so the numbering can be
--- checked without ergoterm.
function M.next_name(base, taken)
  local used = {}
  for _, name in ipairs(taken or {}) do
    used[name] = true
  end
  local n = 1
  while used[base .. "-" .. n] do
    n = n + 1
  end
  return base .. "-" .. n
end

--- What to number: the template's own base, or the shell for a plain shell.
---
--- `name_base` sits on the template rather than in its `settings` because it
--- is an input to naming, not a terminal setting -- `state.settings_for`
--- deep-copies `settings` straight into `Terminal:new`, and a stray key there
--- would be passed through as one.
function M.base_for(template)
  if template and template.name_base then
    return template.name_base
  end
  return vim.fn.fnamemodify(vim.o.shell, ":t")
end

--- The name to give a terminal being built from `template` right now.
---
--- Must be called *before* the terminal is built: once it exists it is in the
--- collection under its own name and would collide with itself.
function M.next_for(template)
  local names = {}
  for _, term in ipairs(require("ergoterm").get_all()) do
    names[#names + 1] = term.name
  end
  return M.next_name(M.base_for(template), names)
end

return M
```

- [ ] **Step 4: Run the test to verify it passes**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/naming_spec.lua; echo "EXIT=$?"
```

Expected: `7 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/naming.lua tests/ergoterm/naming_spec.lua
git commit -m "feat(ergoterm): number terminal names, refilling freed slots

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 3: `name_base` on the claude template

**Files:**
- Modify: `lua/plugins/ergoterm/templates.lua`
- Modify: `tests/ergoterm/templates_spec.lua`

**Interfaces:**
- Produces: `templates.get("claude")` now returns `{ cmd, name_base = "claude", settings }`, and `settings.name` is gone.

**Context:** `settings.name = "claude (sonnet)"` was added two commits ago so the picker would not list a runner as `claude --model sonnet`. Numbered names supersede it. It must be **removed**, not left alongside `name_base`: `state.settings_for` deep-copies `settings` into `Terminal:new`, so a surviving `name` would win over the computed one for every newly created runner.

Restored terminals are unaffected either way — `state.settings_for` assigns `settings.name = record.name` after merging the template, so a saved name still wins.

- [ ] **Step 1: Update the spec first**

In `tests/ergoterm/templates_spec.lua`, the existing test `"settings omit the immutable properties"` asserts on `cmd` and `dir`. Add `name_base` coverage and assert `settings.name` is gone. Replace that test with:

```lua
t.test("settings omit the immutable properties", function()
  local settings = templates.get("claude").settings
  t.eq(settings.cmd, nil, "cmd lives on the template, not in updatable settings")
  t.eq(settings.dir, nil, "dir is immutable after construction")
end)

t.test("the name base lives on the template, not in settings", function()
  local template = templates.get("claude")
  t.eq(template.name_base, "claude")
  t.eq(template.settings.name, nil,
    "a name in settings would beat the computed claude-{N} for every new runner")
end)
```

- [ ] **Step 2: Run it to verify the new test fails**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/templates_spec.lua; echo "EXIT=$?"
```

Expected: FAIL on `the name base lives on the template, not in settings` — `expected: "claude"`, `actual: nil`. `EXIT=1`.

- [ ] **Step 3: Change the template**

In `lua/plugins/ergoterm/templates.lua`, add `name_base` beside `cmd` and delete the `name` key together with the six-line comment above it:

```lua
local by_name = {
  claude = {
    cmd = "claude --model sonnet",
    -- What newly created runners are numbered from: claude-1, claude-2.
    -- Outside `settings` because it is an input to naming, not a terminal
    -- setting -- state.settings_for deep-copies `settings` straight into
    -- `Terminal:new`, and a `name` there would beat the computed one.
    -- A saved record's own name still wins on restore.
    name_base = "claude",
    settings = {
      layout = "right",
```

Leave the rest of `settings` untouched.

- [ ] **Step 4: Run the test to verify it passes**

```bash
cd /Users/work/.config/nvim && nvim --headless --clean -l tests/ergoterm/templates_spec.lua; echo "EXIT=$?"
```

Expected: `7 tests, 0 failures`, `EXIT=0`.

- [ ] **Step 5: Confirm nothing else regressed**

```bash
cd /Users/work/.config/nvim
nvim --headless --clean -l tests/ergoterm/state_spec.lua; echo "EXIT=$?"
nvim --headless -c 'lua print("loaded ok")' -c 'qa' 2>&1
```

Expected: `25 tests, 0 failures`, `EXIT=0`, then `loaded ok`.

- [ ] **Step 6: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/templates.lua tests/ergoterm/templates_spec.lua
git commit -m "feat(ergoterm): number claude runners instead of naming them all alike

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 4: The creation flow

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua`

**Interfaces:**
- Consumes: `float.choose`, `naming.next_for`, `relabel.pick_tag`'s `create_first` / `cancel_on_empty_tag`, `relabel.prompt`, `templates.get`.

**Context:** read the whole `:TermNew` override (roughly `init.lua:137-221`) before editing. Its `finish` helper, the `parsed.tags` early return and its comment about `:TermNew tags=claude` bypassing templates all stay as they are.

There is no automated test for this task — it is float and prompt wiring against a live plugin. The headless config-load check is the safety net; the behaviour is verified in Task 5.

- [ ] **Step 1: Add the new requires**

At the top of `config`, beside the existing `local relabel = ...` line, add:

```lua
    local float = require("plugins.ergoterm.float")
    local naming = require("plugins.ergoterm.naming")
```

- [ ] **Step 2: Replace `next_shell_name` and `shell_name_for`**

Delete the whole `local function next_shell_name()` block **and its long comment above it** (the comment explaining the `-2` suffix and the self-collision now lives in `naming.lua`). Delete `shell_name_for` from inside the `TermNew` callback.

In their place, inside the `TermNew` callback where `shell_name_for` was, add:

```lua
      -- An explicit `cmd=` means the user named the thing themselves; let
      -- ergoterm name it after that command rather than numbering it as a
      -- shell. A template's command does not count -- a runner still gets
      -- its numbered claude-{N}.
      local function name_for(template)
        if parsed.cmd then
          return nil
        end
        return naming.next_for(template)
      end
```

- [ ] **Step 3: Add the build helper**

Immediately after `finish` (which is unchanged), add:

```lua
      -- Everything the three choices have in common: let the tag's template
      -- supply the command, settle the name, build, label, save, focus.
      --
      -- `name = nil` means "compute the default for this tag"; choice 3
      -- passes the name the user typed.
      local function build(tag, name)
        local template = templates.get(tag)
        local args = opts.args
        -- An explicit `cmd=` always wins; a template only fills the gap.
        -- Appending is safe because the value is ours, not user input --
        -- a tag with a space in it would otherwise break arg parsing.
        if template and not parsed.cmd then
          args = args .. ' cmd="' .. template.cmd .. '"'
        end
        local term = finish(
          require("ergoterm.commands").new(args),
          name or name_for(template),
          tag,
          template
        )
        if not term then
          return
        end
        -- fzf-lua restores the pre-picker window after the action returns,
        -- which lands after commands.new focused us. Re-assert it.
        vim.schedule(function()
          term:focus()
        end)
      end
```

- [ ] **Step 4: Update the `parsed.tags` early return**

It currently calls `shell_name_for(nil)`. Change that one line:

```lua
      if parsed.tags and #parsed.tags > 0 then
        return finish(require("ergoterm.commands").new(opts.args), name_for(nil), nil, nil)
      end
```

- [ ] **Step 5: Replace the tag float with the choice float**

Replace the whole `relabel.pick_tag({ header = "How do you want to tag this:", ... })` call — from `relabel.pick_tag({` through its closing `})` — with:

```lua
      -- The three ways a terminal actually gets made. Rows 1 and 2 are
      -- shortcuts: they answer the tag question and the name question in one
      -- keystroke. Row 3 is the general path -- and because the tag decides
      -- the command there too, choosing "claude" from it yields a real
      -- runner, not a shell wearing the label.
      --
      -- No on_cancel anywhere in this flow: nothing is built until the last
      -- step, so backing out of any prompt simply leaves no terminal behind.
      float.choose({
        header = "How do you want to create this terminal:",
        items = {
          { label = "claude runner", value = "claude" },
          { label = "zsh (tag: term)", value = "term" },
          { label = "zsh (choose a tag)", value = "ask" },
        },
        on_choose = function(choice)
          if choice ~= "ask" then
            return build(choice, nil)
          end
          -- Schedule so the choice float is torn down before the tag float
          -- opens; stacking two fzf-lua windows in one tick misbehaves.
          vim.schedule(function()
            relabel.pick_tag({
              header = "Tag for this terminal:",
              allow_create = true,
              create_first = true,
              cancel_on_empty_tag = true,
              on_choose = function(tag)
                -- Scheduled for the same reason _create_tag schedules its
                -- own prompt: this runs from an fzf action, and opening a
                -- vim.ui.input before that float has torn down misbehaves.
                vim.schedule(function()
                  relabel.prompt({
                    prompt = "Terminal name: ",
                    default = naming.next_for(templates.get(tag)),
                  }, function(input)
                    local name = input and vim.trim(input)
                    -- Blank is indistinguishable from a dismissal through
                    -- vim.ui.input, so both abort rather than one falling
                    -- back to the default.
                    if name == nil or name == "" then
                      return
                    end
                    build(tag, name)
                  end)
                end)
              end,
            })
          end)
        end,
      })
```

- [ ] **Step 6: Point `new_claude` at `naming`**

In `new_claude`, add the name line after `settings.cmd = template.cmd`:

```lua
      settings.cmd = template.cmd
      -- Numbered like every other runner, so one born from this toggle and
      -- one born from the picker are named the same way.
      settings.name = naming.next_for(template)
```

- [ ] **Step 7: Verify the config loads and nothing regressed**

```bash
cd /Users/work/.config/nvim
nvim --headless -c 'lua print("loaded ok")' -c 'qa' 2>&1
for s in harness float naming relabel state templates; do
  echo -n "$s: "; nvim --headless --clean -l tests/ergoterm/${s}_spec.lua 2>&1 | tail -1
done
grep -n 'next_shell_name\|shell_name_for' lua/plugins/ergoterm/init.lua || echo "old naming helpers gone"
```

Expected: `loaded ok` with no error output; every spec `0 failures`; `old naming helpers gone`.

- [ ] **Step 8: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): ask what kind of terminal to create

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

---

### Task 5: Verification

**Files:**
- Modify: `tests/ergoterm/e2e_check.sh`

**Context:** `e2e_check.sh` drives a full (non-`--clean`) headless nvim, so it reaches the real plugin and the real modules. It currently runs 20 assertions and installs a `package.preload` shim to redirect `state.path`, keeping the user's real state file untouched — read it before adding to it.

- [ ] **Step 1: Add end-to-end coverage for the naming rules**

Add assertions that drive the real collection, not just the pure functions:

- Build two runners through `ergoterm.Terminal:new(state.settings_for({ cmd = "claude --model sonnet", template = "claude", tags = { "claude" }, name = require("plugins.ergoterm.naming").next_for(require("plugins.ergoterm.templates").get("claude")) }))` in sequence, asserting the names come out `claude-1` then `claude-2`.
- `cleanup({ force = true })` the first, then assert the next `naming.next_for` call returns `claude-1` again.
- Assert `naming.next_for(nil)` returns `<shell>-1` in a project with only runners, proving the bases do not interfere.
- Assert a restored terminal keeps its **saved** name rather than being renumbered: save a terminal named `mine`, restore in a second invocation, assert the name is still `mine`.

Follow the file's existing assertion style and update its summary count.

- [ ] **Step 2: Run everything**

```bash
cd /Users/work/.config/nvim
for s in harness float naming relabel state templates; do
  echo "== $s"; nvim --headless --clean -l tests/ergoterm/${s}_spec.lua || echo "FAILED: $s"
done
bash tests/ergoterm/e2e_check.sh; echo "EXIT=$?"
nvim --headless -c 'lua print("loaded ok")' -c 'qa' 2>&1
```

Expected: every spec `0 failures` with nothing printing `FAILED:`; the e2e at its new count with `EXIT=0`; `loaded ok`.

- [ ] **Step 3: Confirm the user's real state file is untouched**

```bash
md5 -q ~/.local/state/nvim/ergoterm-state.json
bash tests/ergoterm/e2e_check.sh >/dev/null 2>&1
md5 -q ~/.local/state/nvim/ergoterm-state.json
```

Expected: the two checksums are identical.

- [ ] **Step 4: Commit**

```bash
cd /Users/work/.config/nvim
git add tests/ergoterm/e2e_check.sh
git commit -m "test(ergoterm): cover numbered naming end to end

Claude-Session: https://claude.ai/code/session_01Czhip9vY1dLtQZCaHC2JpH"
```

- [ ] **Step 5: Hand off the interactive checks**

These need real keystrokes through fzf-lua and `vim.ui.input` and cannot be automated. List them for the user rather than attempting them:

```
cd /tmp && rm -rf tn-check && mkdir tn-check && cd tn-check && git init -q && nvim .
```

1. `<leader>tn` → float offers the three rows in order.
2. Row 1 → a runner opens, named `claude-1`, listed by `<leader>tl`.
3. `<leader>tn` → row 1 again → `claude-2`.
4. `<C-x>` delete `claude-1`, then `<leader>tn` → row 1 → the new runner is `claude-1` again.
5. `<leader>tn` → row 2 → a shell named `zsh-1`, tagged `term` (check with `<leader>tL`).
6. `<leader>tn` → row 3 → the tag float shows `Create tag` **first** → choose it → type `server` → the name prompt is pre-filled `zsh-2` → accept → a shell named `zsh-2` tagged `server`.
7. `<leader>tn` → row 3 → pick the existing `claude` tag → the name prompt pre-fills `claude-{N}` → accept → `<leader>tl` lists it, proving it is a real runner.
8. Esc at each of the four steps (choice float, tag float, new-tag prompt, name prompt) leaves no terminal behind — check `<leader>tL` after each.
9. `<leader>tg` retag still shows its create row **last**, labelled `choose your tag`, and dismissing the new-tag prompt reopens the tag list rather than cancelling.
10. Restart nvim: every terminal above comes back with the same name and tag, none of them running.

---

## Notes for the implementer

**`init.lua` is dense and its comments are load-bearing.** They record decisions that took real debugging. Do not touch `persist_mode` / `start_in_insert`, the `open_picker`/`reopen_picker` pair, or the `tag:claude` title comment, none of which this work goes near.

**The tag decides the command.** That is the rule the whole feature rests on. Choices 1 and 2 are shortcuts that pre-answer the tag question — they must not grow their own command handling.

**Do not make `:TermNew tags=foo` respect templates.** It is pre-existing behaviour, explicitly out of scope, and already carries a comment saying so.

**When a check fails,** use superpowers:systematic-debugging rather than patching around it.

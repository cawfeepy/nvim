# ergoterm Picker Title Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Move each terminal picker's identity off the fzf prompt line and onto a border title on the picker's left column, mirroring the `name (layout)` title already on the preview column.

**Architecture:** A new module, `lua/plugins/ergoterm/picker.lua`, exposes `titled(title)`, which returns an ergoterm-compatible picker table. It reproduces `p_fzf_lua.select` and appends `winopts`. Every keymap that opens a picker passes it as `defaults.picker`, which `select.lua:22` prefers over the configured picker. The plugin is not modified or forked.

**Tech Stack:** Lua, Neovim, ergoterm.nvim, fzf-lua.

**Spec:** `docs/superpowers/specs/2026-08-01-ergoterm-picker-title-design.md`

## Global Constraints

- Repo root is `/Users/work/.config/nvim`. All paths below are relative to it.
- `<leader>` is `<space>` in this config.
- `require("fzf-lua")` and `require("ergoterm.pickers.p_fzf_lua")` go **inside** `select`, not at module top level in `picker.lua` — Task 1 loads this module headlessly, where neither plugin exists.
- The title string is padded with one space on each side: `" " .. title .. " "`. fzf-lua does not pad it for you, and an unpadded title collides with the border corners.
- `title_pos` is `"left"` on the list window. The preview title stays centered; do not change it.
- Titles are lowercase and unpunctuated: `tag:claude`, `all terminals`. Not `Tag:Claude`, not `tag:claude:`.
- Prompts end with `"> "`. A browse picker's prompt is exactly `"> "` — it can **never** be omitted, because `select.lua:21` substitutes `"Please select a terminal"` for a nil prompt.
- `open_picker` in `init.lua` is not modified. It re-runs `build` per open so a retagged terminal lands in the right list; that re-run recomputes the title too, which `<leader>tt` depends on.
- No keymap gains or loses a terminal. This change is presentation only — if a list's membership changes, something is wrong.
- Preserve the existing explanatory comments when editing around them. They record workarounds that are not obvious from the code.

## Testing approach

This is a Neovim config, not a plugin: there is no test harness, and the approved spec puts verification as manual. So:

- **`picker.titled`** gets a real assertion script run under `nvim -l`, with both plugins stubbed via `package.loaded`. Written to the scratchpad, **not committed**.
- **Wiring** gets a scripted manual check with exact keystrokes and exact expected screen state. Run each in a **fresh `nvim`** — a reloaded config leaves stale terminals behind and will give misleading results.

Scratchpad for this session:
`/private/tmp/claude-502/-Users-work--config-nvim-repos/06abbf49-dec5-4418-b55c-45a0e868fb2d/scratchpad`

## File Structure

- **Create** `lua/plugins/ergoterm/picker.lua` — one responsibility: turn a title string into an ergoterm picker. Knows about fzf-lua; knows nothing about Claude runners, tags, or keymaps.
- **Modify** `lua/plugins/ergoterm/init.lua` — call sites only. Eight pickers each gain a `picker` field and a revised `prompt`.

`picker.lua` must not `require` `init.lua`, matching the existing rule for `relabel.lua`, `labels.lua`, and `window.lua`.

---

### Task 1: `picker.titled` builds the fzf-lua call

**Files:**
- Create: `lua/plugins/ergoterm/picker.lua`
- Test: scratchpad `picker_check.lua` (not committed)

**Interfaces:**
- Consumes: nothing from earlier tasks.
- Produces: `require("plugins.ergoterm.picker").titled(title: string) -> { select: fun(terminals: Terminal[], prompt: string, callbacks: table) }`. Tasks 2-4 call `titled` and nothing else in this module.

- [ ] **Step 1: Write the failing test**

Write to `/private/tmp/claude-502/-Users-work--config-nvim-repos/06abbf49-dec5-4418-b55c-45a0e868fb2d/scratchpad/picker_check.lua`:

```lua
-- Checks what plugins.ergoterm.picker hands to fzf-lua, with both plugins
-- stubbed. Run: nvim -l <this file>
local captured

package.loaded["ergoterm.pickers.p_fzf_lua"] = {
  previewer = "PREVIEWER_SENTINEL",
  get_options = function(terminals)
    local names = {}
    for _, t in ipairs(terminals) do
      names[#names + 1] = t.name
    end
    return names
  end,
  get_actions = function(callbacks)
    return { enter = callbacks.default }
  end,
}

package.loaded["fzf-lua"] = {
  fzf_exec = function(options, opts)
    captured = { options = options, opts = opts }
  end,
}

local picker = require("plugins.ergoterm.picker")

local function eq(got, want, label)
  if got ~= want then
    error(string.format("%s: got %q, want %q", label, tostring(got), tostring(want)))
  end
end

local p = picker.titled("tag:claude")
assert(type(p.select) == "function", "titled() must return a table with a select function")

p.select(
  { { name = "claude (sonnet)" }, { name = "claude (opus)" } },
  "> ",
  { default = { desc = "Select" } }
)

eq(captured.opts.winopts.title, " tag:claude ", "title is padded")
eq(captured.opts.winopts.title_pos, "left", "title_pos")
eq(captured.opts.prompt, "> ", "prompt passes through")
eq(captured.opts.previewer, "PREVIEWER_SENTINEL", "previewer passes through")
eq(captured.options[1], "claude (sonnet)", "options come from get_options")
eq(captured.opts.actions.enter.desc, "Select", "callbacks reach get_actions")

-- Each call builds its own picker: a second one must not inherit the first's
-- title. This is what makes it safe for open_picker to rebuild per open.
captured = nil
picker.titled("all terminals").select(
  { { name = "zsh" } },
  "Rename> ",
  { default = { desc = "Select" } }
)
eq(captured.opts.winopts.title, " all terminals ", "second title")
eq(captured.opts.prompt, "Rename> ", "second prompt")

print("picker.titled OK")
```

- [ ] **Step 2: Run it to verify it fails**

Run:
```bash
nvim -l "/private/tmp/claude-502/-Users-work--config-nvim-repos/06abbf49-dec5-4418-b55c-45a0e868fb2d/scratchpad/picker_check.lua"
```
Expected: fails with `module 'plugins.ergoterm.picker' not found`.

- [ ] **Step 3: Write `picker.lua`**

Create `lua/plugins/ergoterm/picker.lua`:

```lua
local M = {}

--- Wrap ergoterm's fzf-lua picker so the list window carries a border title.
---
--- ergoterm's picker interface is structural -- any table with
--- `select(terminals, prompt, callbacks)` will do -- and `select.lua:22` takes
--- `defaults.picker` in preference to the configured one. So this adds
--- `winopts` on top of what the plugin's own picker builds, rather than
--- replacing or patching it.
---
--- fzf-lua puts `winopts.title` on the *list* window, via `update_main_title`
--- (win.lua:1691). That is a different window from the one the previewer's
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
```

- [ ] **Step 4: Run it to verify it passes**

Run:
```bash
nvim -l "/private/tmp/claude-502/-Users-work--config-nvim-repos/06abbf49-dec5-4418-b55c-45a0e868fb2d/scratchpad/picker_check.lua"
```
Expected: `picker.titled OK`

If it instead fails with `module 'fzf-lua' not found`, a top-level `require` has crept into `picker.lua` — move it inside `select`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/picker.lua
git commit -m "feat(ergoterm): picker wrapper that titles the list window"
```

---

### Task 2: Title the browse pickers

`<leader>tl`, `<leader>tL` and `<leader>tt` exist to answer "what terminals are there?". Their prompt was carrying the answer; the title takes it over and the prompt goes bare.

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua` (require block near line 13; `<leader>tl` at 264-268; `<leader>tL` at 272-276; `<leader>tt` at 339-360)

**Interfaces:**
- Consumes: `picker.titled(title)` from Task 1.
- Produces: the local `picker` in `init.lua`, used by Tasks 3 and 4.

- [ ] **Step 1: Add the module require**

In the `config = function()` block, find:

```lua
    local ergoterm = require("ergoterm")
    local labels = require("plugins.ergoterm.labels")
    local relabel = require("plugins.ergoterm.relabel")
    local window = require("plugins.ergoterm.window")
```

Replace with:

```lua
    local ergoterm = require("ergoterm")
    local labels = require("plugins.ergoterm.labels")
    local picker = require("plugins.ergoterm.picker")
    local relabel = require("plugins.ergoterm.relabel")
    local window = require("plugins.ergoterm.window")
```

Note: `ergoterm.setup()` below takes a `picker = { picker = "fzf-lua" }` option. That is a table key, not a variable — it does not shadow this local and must not be renamed.

- [ ] **Step 2: Title `<leader>tl`**

Find:

```lua
    map("n", "<leader>tl", function()
      open_picker(function()
        return { terminals = claudes(), prompt = "Select Claude runner" }
      end)
    end, { desc = "List Claude runners" })
```

Replace with:

```lua
    map("n", "<leader>tl", function()
      open_picker(function()
        return {
          terminals = claudes(),
          -- claudes() filters on meta.claude, not on the tag, so a runner
          -- retagged to something else still appears here under a title
          -- reading "tag:claude". Accepted deliberately: the tag: prefix keeps
          -- this and <leader>tt reading as one scheme, and the mismatch only
          -- shows up for a retagged runner. Don't "fix" this title into a lie
          -- about the filter, or the filter into a lie about the runners.
          picker = picker.titled("tag:claude"),
          -- The title says what the list is, so the prompt has nothing left to
          -- say. It still can't be omitted: select.lua:21 substitutes
          -- "Please select a terminal" for a nil prompt.
          prompt = "> ",
        }
      end)
    end, { desc = "List Claude runners" })
```

- [ ] **Step 3: Title `<leader>tL`**

Find:

```lua
        return { terminals = ergoterm.get_all(), prompt = "All terminals" }
```

Replace with:

```lua
        return {
          terminals = ergoterm.get_all(),
          picker = picker.titled("all terminals"),
          prompt = "> ",
        }
```

Leave the `-- Unfiltered escape hatch:` comment above the map untouched.

- [ ] **Step 4: Title `<leader>tt`**

Find:

```lua
              return {
                terminals = ergoterm.filter_by_tag(tag),
                prompt = "Terminals tagged " .. tag,
              }
```

Replace with:

```lua
              return {
                terminals = ergoterm.filter_by_tag(tag),
                picker = picker.titled("tag:" .. tag),
                prompt = "> ",
              }
```

The tag-chooser float that runs *before* this keeps its `--header` ("Browse terminals by tag:"). That is deliberate and out of scope — see Non-goals in the spec.

- [ ] **Step 5: Verify**

Run: `nvim`, then:

1. `<space>tc` to start a runner, then `<space>tn`, choose `claude`, to get a second one.
2. `<space>tl` → left column's top border reads `tag:claude`, left-aligned. The query line reads just `> `. The right column's border still reads `<name> (right)`.
3. `<Esc>`, then `<space>tL` → title reads `all terminals`; both runners are listed.
4. `<Esc>`, then `<space>tt`, choose `claude` → title reads `tag:claude`.
5. `<Esc>`, `<space>tt` again, choose a different tag if one exists → title updates to that tag. If only `claude` exists, `<space>tn` a shell tagged `work` first, then retry.

- [ ] **Step 6: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): title the browse pickers by what they list"
```

---

### Task 3: Title the rename and tag pickers

`<leader>tr` and `<leader>tg` both list every terminal and both act on the one you pick. The title takes the list, the prompt keeps the action.

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua` (`with_terminal` at 303-322; `<leader>tr` at 324-328; `<leader>tg` at 330-334)

**Interfaces:**
- Consumes: the local `picker` from Task 2.
- Produces: nothing new. `with_terminal(prompt, fn)` keeps its signature; only what callers pass as `prompt` changes.

- [ ] **Step 1: Title the picker inside `with_terminal`**

Find:

```lua
      open_picker(function()
        return {
          terminals = ergoterm.get_all(),
          prompt = prompt,
          callbacks = {
```

Replace with:

```lua
      open_picker(function()
        return {
          terminals = ergoterm.get_all(),
          -- Titled with the list, not the action: `prompt` is the action, and
          -- callers pass it already shaped as one ("Rename> ").
          picker = picker.titled("all terminals"),
          prompt = prompt,
          callbacks = {
```

Leave the long comment block above `current_terminal` and `with_terminal` untouched — it explains the `on_cancel` and `last_focused` handling, none of which changes here.

- [ ] **Step 2: Shorten the two prompts**

Find:

```lua
      with_terminal("Rename which terminal?", function(term, on_cancel)
```

Replace with:

```lua
      with_terminal("Rename> ", function(term, on_cancel)
```

Then find:

```lua
      with_terminal("Tag which terminal?", function(term, on_cancel)
```

Replace with:

```lua
      with_terminal("Set tag> ", function(term, on_cancel)
```

- [ ] **Step 3: Verify**

Run: `nvim`, then:

1. `<space>tc`, then `<space>tn` → choose `claude`, so two terminals exist.
2. Move to a normal file buffer with no terminal focused or open (`:e /tmp/x.txt`, then `:only`).
3. `<space>tr` → picker opens, title `all terminals`, query line `Rename> `.
4. Pick one, `<Esc>` out of the rename prompt → the picker comes back, **still titled** `all terminals`. This is the `reopen_picker` path; a missing title here means the rebuilt table dropped the `picker` field.
5. `<Esc>`, `<space>tg` → title `all terminals`, query line `Set tag> `.
6. Focus a terminal and press `<space>tr` → **no picker at all**, straight to the rename prompt. The title change must not have disturbed the focused-terminal short-circuit.

- [ ] **Step 4: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): title the rename and tag pickers, shorten their prompts"
```

---

### Task 4: Title the send pickers

`<leader>tf` and the two `<leader>ts` maps go through `select_started`, not `select`. It forwards `picker` to `select` (`select.lua:53`), so they need no special handling — but they are a different call shape and worth their own gate.

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua` (`<leader>tf` at 364-374; `<leader>ts` normal at 376-385; `<leader>ts` visual at 387-396)

**Interfaces:**
- Consumes: the local `picker` from Task 2.
- Produces: nothing. This is the last wiring task.

- [ ] **Step 1: Title `<leader>tf`**

Find:

```lua
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send file to",
```

Replace with:

```lua
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send file> ",
```

- [ ] **Step 2: Title `<leader>ts` in normal mode**

Find:

```lua
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send line to",
```

Replace with:

```lua
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send line> ",
```

- [ ] **Step 3: Title `<leader>ts` in visual mode**

Find:

```lua
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send selection to",
```

Replace with:

```lua
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send selection> ",
```

- [ ] **Step 4: Verify**

Run: `nvim`, then:

1. `:e /tmp/x.txt`, type a line of text.
2. `<space>tc` to start one runner. Back in the file, `<space>tf` → **no picker**, the file goes straight to that runner. `select_started` short-circuits on a single started terminal; the title must not have broken that.
3. `<space>tn` → choose `claude`, and let it start. Back in the file, `<space>tf` → picker opens, title `tag:claude`, query line `Send file> `.
4. `<Esc>`, `<space>ts` → title `tag:claude`, query line `Send line> `.
5. `<Esc>`, select a few characters with `v`, then `<space>ts` → title `tag:claude`, query line `Send selection> `.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): title the send pickers"
```

---

### Task 5: Full-flow verification

Runs the spec's acceptance checks end to end in one fresh session, and confirms nothing was left behind.

**Files:**
- Modify: none expected. If a check fails, fix it in `lua/plugins/ergoterm/init.lua` or `lua/plugins/ergoterm/picker.lua` and re-run this task from Step 1.

**Interfaces:**
- Consumes: everything from Tasks 1-4.
- Produces: nothing.

- [ ] **Step 1: Confirm no prompt-as-label survives**

Run:
```bash
cd /Users/work/.config/nvim
grep -n 'prompt = "' lua/plugins/ergoterm/init.lua
```
Expected — exactly six matches, and nothing else:
```
prompt = "> ",
prompt = "> ",
prompt = "> ",
prompt = "Send file> ",
prompt = "Send line> ",
prompt = "Send selection> ",
```
`with_terminal` forwards its caller's prompt as `prompt = prompt,` — no quotes, so it does not appear here.
Any surviving `"Select Claude runner"`, `"All terminals"`, `"Terminals tagged "`, `"Rename which terminal?"` or `"Tag which terminal?"` means a call site was missed.

Then:
```bash
grep -c "picker.titled" lua/plugins/ergoterm/init.lua
```
Expected: `7` — three browse, one in `with_terminal`, three send.

- [ ] **Step 2: Run the spec's acceptance checks**

Run: `nvim`, then, in order:

1. `<space>tc`, then `<space>tn` → `claude`. `<space>tl` → title `tag:claude`, prompt bare, both runners listed.
2. `<space>tn` → choose `work` (create it). `<space>tg` on that terminal, retag it to `work`. Then `<space>tL` → title `all terminals`, and the `work` terminal is listed.
3. `<space>tt` → choose `claude` → title `tag:claude`. `<Esc>`, `<space>tt` → choose `work` → title `tag:work`. The title tracks the chosen tag.
4. From a plain file buffer with no terminal open: `<space>tr` → title `all terminals`, prompt `Rename> `. `<Esc>` from the rename prompt → picker returns, title intact.
5. `<space>tf` with two runners started → title `tag:claude`, prompt `Send file> `.
6. In every picker above, the **right** column's border still reads `<name> (<layout>)`, e.g. `claude (sonnet) (right)`.

- [ ] **Step 3: Confirm the tag float is untouched**

Run: `nvim`, then `<space>tt`.
Expected: the tag chooser still shows its header `Browse terminals by tag:` and has **no** border title. Converting it was an explicit non-goal.

- [ ] **Step 4: Confirm the scratchpad test was not committed**

Run:
```bash
cd /Users/work/.config/nvim
git status --porcelain lua/plugins/ergoterm/ && git log --oneline -5
```
Expected: no untracked or modified files under `lua/plugins/ergoterm/`, and four new commits from Tasks 1-4.

---

## Notes for the implementer

- **Do not touch `open_picker`.** It looks like the natural place to inject a title, but it must stay dumb: it re-runs `build` per open specifically so retagging is reflected, and putting title logic there would give it a second job.
- **Do not modify the ergoterm plugin** under `~/.local/share/nvim/lazy/ergoterm.nvim/` or the checkout in `repos/ergoterm.nvim/`. The whole point of the `picker` override is that it works without patching upstream.
- `require("ergoterm.pickers.p_fzf_lua")` is an internal plugin path. If it errors on first picker open, the plugin restructured — that is a known accepted risk in the spec, and the fix is to find the module's new home, not to work around it.

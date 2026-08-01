# ergoterm Relabel Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Split `lua/plugins/ergoterm.lua` into a folder and replace its two text-prompt labelling actions with a shared floating tag picker that also runs at `:TermNew`.

**Architecture:** `lua/plugins/ergoterm/` holds four modules — `init.lua` (lazy spec, setup, runners, keymaps), `relabel.lua` (rename + tag picking), `labels.lua` (JSON persistence), `window.lua` (buffer keymaps + winbar). One `relabel.pick_tag()` fzf-lua float serves every caller. "Is this a Claude runner?" moves from the `claude` tag to `meta.claude`, so tags become free-form labels that can be reassigned without breaking the send maps.

**Tech Stack:** Neovim Lua, lazy.nvim, ergoterm.nvim, fzf-lua, snacks.nvim (`vim.ui.input`).

**Spec:** `docs/superpowers/specs/2026-08-01-ergoterm-relabel-design.md`

## Global Constraints

- Repo root is `/Users/work/.config/nvim`. All paths below are relative to it.
- Applying a tag **replaces** the terminal's tags: `term:update({ tags = { tag } })`. Never merge.
- The tag list is derived from live terminals only. No persisted registry, no seed list.
- Tag order is count descending, then alphabetical. Do not hardcode `claude` first.
- `relabel.lua`, `labels.lua`, and `window.lua` must never `require` `init.lua`.
- `require("ergoterm")` and `require("fzf-lua")` go **inside** functions in `relabel.lua`, not at module top level — Task 3 verifies `tag_list` headlessly, where neither plugin exists.
- Every mutation calls `labels.save()` immediately. `VimLeavePre` alone never runs on a crash.
- Preserve the existing explanatory comments when moving code. They record workarounds that are not obvious from the code.

## Testing approach

This is a Neovim config, not a plugin: there is no test harness, and the approved spec puts verification as manual. So:

- **Pure logic** (`tag_list` ordering) gets a real assertion script run under `nvim -l`, written to the scratchpad and not committed.
- **UI flows** get a scripted manual check with exact keystrokes and the exact expected screen state. Run each in a fresh `nvim` — a reloaded config leaves stale terminals behind and will give misleading results.

`<leader>` is `<space>` in this config.

---

### Task 1: Split the file into a folder, with no behaviour change

This task moves code only. Nothing about how the plugin behaves may change; that is what makes it independently reviewable.

**Files:**
- Create: `lua/plugins/ergoterm/init.lua`
- Create: `lua/plugins/ergoterm/labels.lua`
- Create: `lua/plugins/ergoterm/window.lua`
- Create: `lua/plugins/ergoterm/relabel.lua`
- Delete: `lua/plugins/ergoterm.lua`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `labels.save()` → `nil`
  - `labels.restore()` → `nil`
  - `window.on_open(term)` → `nil`, and the global `_G.ErgotermWinbar()` → `string`
  - `relabel.prompt(opts, on_confirm)` → `nil` (the `vim.ui.input` wrapper)
  - `relabel.rename(term, opts)` → `nil`, `opts.on_cancel` is optional
  - `relabel.retag(term, opts)` → `nil`, `opts.on_cancel` is optional (comma prompt for now; Task 4 replaces the body)

lazy.nvim's `Util.lsmod` loads `lua/plugins/ergoterm/init.lua` as the spec `plugins.ergoterm` and does not scan the sibling files, so the three helper modules are invisible to lazy.

- [ ] **Step 1: Create `lua/plugins/ergoterm/labels.lua`**

Move lines 15–69 of the current `lua/plugins/ergoterm.lua` verbatim — the comment block, `labels_file`, `terminals_by_id`, `label_key`, `save_labels`, `restore_labels` — into this wrapper. Only the two public names change.

```lua
-- Renames and retags live only in ergoterm's in-memory collection, so they
-- die with the nvim process. Mirror them to a small JSON file and replay it
-- over the runners once they've been declared.
--
-- Keyed on `cmd` -- immutable after creation, so unlike the name it can't
-- drift out from under the saved entry -- plus an ordinal to separate
-- runners sharing a command. The ordinal comes from a sort by id rather
-- than get_all() order, which is pairs() over a table that grows holes as
-- terminals are deleted.
local M = {}

local labels_file = vim.fs.joinpath(vim.fn.stdpath("state"), "ergoterm-labels.json")

local function terminals_by_id()
  local terms = require("ergoterm").get_all()
  table.sort(terms, function(a, b)
    return a.id < b.id
  end)
  return terms
end

local function label_key(term, seen)
  seen[term.cmd] = (seen[term.cmd] or 0) + 1
  return term.cmd .. "\t" .. seen[term.cmd]
end

function M.save()
  local seen, out = {}, {}
  for _, term in ipairs(terminals_by_id()) do
    out[label_key(term, seen)] = { name = term.name, tags = term.tags }
  end
  local ok, encoded = pcall(vim.json.encode, out)
  if ok then
    pcall(vim.fn.writefile, { encoded }, labels_file)
  end
end

function M.restore()
  if vim.fn.filereadable(labels_file) == 0 then
    return
  end
  local read_ok, lines = pcall(vim.fn.readfile, labels_file)
  if not read_ok or vim.tbl_isempty(lines or {}) then
    return
  end
  local decode_ok, saved = pcall(vim.json.decode, table.concat(lines, "\n"))
  if not decode_ok or type(saved) ~= "table" then
    return
  end
  local seen = {}
  for _, term in ipairs(terminals_by_id()) do
    local entry = saved[label_key(term, seen)]
    if type(entry) == "table" and type(entry.name) == "string" then
      term:update({ name = entry.name, tags = entry.tags or {} })
    end
  end
end

return M
```

- [ ] **Step 2: Create `lua/plugins/ergoterm/window.lua`**

Move lines 125–160 (`on_terminal_open`) and 233–258 (`_G.ErgotermWinbar`) of the current file, with their comments, into this wrapper.

```lua
local M = {}

-- Window/mode keymaps for *every* ergoterm terminal, Claude runners and
-- plain `:TermNew` shells alike. Wired through `terminal_defaults` rather
-- than a group's `on_open`: a group's `on_open` replaces this one instead of
-- stacking, so there is exactly one definition and no group re-declares it.
--
-- LazyVim maps <C-h/j/k/l> in normal mode only, so inside a terminal the
-- keys go to the program. Re-map them buffer-locally: leave terminal mode
-- first, then do the window motion.
function M.on_open(term)
  local buf = term._state.bufnr
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  -- Window-local, not buffer-local: the window isn't current during
  -- on_open (open.lua opens it with enter=false), so target it by id.
  local win = term:get_state("window")
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_set_option_value("winbar", "%{v:lua.ErgotermWinbar()}", { win = win })
  end
  for _, dir in ipairs({ "h", "j", "k", "l" }) do
    vim.keymap.set("t", "<C-" .. dir .. ">", [[<C-\><C-n><C-w>]] .. dir, {
      buffer = buf,
      desc = "Go to window " .. dir,
    })
  end
  -- Double-tap for normal mode, avoiding <Esc> (Claude Code uses it to
  -- interrupt). <C-;> needs CSI-u extended keys end to end -- see the
  -- extended-keys block in ~/.tmux.conf.local. <C-\> is a real control
  -- byte (0x1c) and transmits everywhere, so it stays as the fallback.
  for _, lhs in ipairs({ "<C-;><C-;>", [[<C-\><C-\>]] }) do
    vim.keymap.set("t", lhs, [[<C-\><C-n>]], {
      buffer = buf,
      desc = "Enter normal mode",
    })
  end
end

-- Winbar label identifying the runner a window holds: "claude/claude (sonnet)".
-- Looked up per redraw rather than baked in at open time, so renames and
-- retags through the picker are reflected immediately.
--
-- g:statusline_winid is the window being drawn; the current window is not
-- necessarily it, so resolve the buffer through that rather than nvim_get_current_buf.
function _G.ErgotermWinbar()
  local win = tonumber(vim.g.statusline_winid) or vim.api.nvim_get_current_win()
  local ok, buf = pcall(vim.api.nvim_win_get_buf, win)
  if not ok then
    return ""
  end
  local term = require("ergoterm").find(function(t)
    return t:get_state("bufnr") == buf
  end)
  if not term then
    return ""
  end
  local label = term.name
  if #term.tags > 0 then
    label = table.concat(term.tags, ",") .. "/" .. label
  end
  -- Winbar takes statusline syntax, where % introduces a format item.
  local escaped = label:gsub("%%", "%%%%")
  return " " .. escaped
end

return M
```

- [ ] **Step 3: Create `lua/plugins/ergoterm/relabel.lua`**

`prompt` is lines 98–123 of the current file verbatim (keep the whole comment — it explains a non-obvious fzf-lua/snacks interaction). `rename` and `retag` are the two action bodies from lines 187–228, restructured to take `opts.on_cancel` instead of closing over `reopen_picker`.

```lua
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

return M
```

- [ ] **Step 4: Create `lua/plugins/ergoterm/init.lua`**

Everything not moved above: the header comment (lines 1–7), `open_picker`/`reopen_picker` (71–96), `ergoterm.setup` (162–231), the runner declarations (260–291), `restore` and the autocmd (293–302), `claudes()` (304–308) and all keymaps (310–407). `on_open`, the winbar, the labels calls and the two picker actions now delegate.

```lua
-- https://github.com/waiting-for-dev/ergoterm.nvim
-- Claude Code runners, tagged so they can be picked from a filtered list.
-- See docs/interactive-ai-assistants.md in the repo for the full guide.
--
-- Keymaps live under <leader>t, not the docs' <leader>a: <leader>a is the
-- mini.align operator here, so <leader>ai would swallow <leader>aip. Tab
-- management moved off <leader>t to <leader>T in lua/config/keymaps.lua.
return {
  "waiting-for-dev/ergoterm.nvim",
  event = "VeryLazy",
  dependencies = { "ibhagwan/fzf-lua" },
  config = function()
    local ergoterm = require("ergoterm")
    local labels = require("plugins.ergoterm.labels")
    local relabel = require("plugins.ergoterm.relabel")
    local window = require("plugins.ergoterm.window")

    -- ergoterm hands picker actions only the terminal, not a handle on the
    -- picker, so record how the current one was opened. `build` is re-run per
    -- open rather than reusing a captured table: retagging changes which
    -- terminals belong in a filtered list, and the list is a snapshot.
    local reopen_picker
    local function open_picker(build)
      reopen_picker = function()
        vim.schedule(function()
          ergoterm.select(build())
        end)
      end
      ergoterm.select(build())
    end

    local function reopen()
      if reopen_picker then
        reopen_picker()
      end
    end

    ergoterm.setup({
      -- Baseline for every terminal, including ones created ad hoc by :TermNew.
      terminal_defaults = {
        on_open = window.on_open,
        -- Same reasoning as the Claude runners: focusing shouldn't re-run
        -- start_in_insert and throw away a normal-mode scroll position.
        persist_mode = true,
        -- Plain :TermNew shells land in the same right-hand pane as the runners
        -- (plugin default is "below"), taking it over rather than stacking a new
        -- split. The displaced terminal's job keeps running -- only its window
        -- closes -- so it comes back intact from the picker.
        layout = "right",
        exclusive_layout = true,
        -- Tagged like the runners, so <leader>tl and <leader>tt reach them.
        -- Passing tags explicitly to :TermNew replaces this rather than adding
        -- to it: the merge is by list index, so {"foo"} wins outright.
        tags = { "claude" },
      },
      -- Auto-detection would find fzf-lua anyway (telescope isn't installed),
      -- but pinning it means a stray telescope dependency can't hijack this.
      picker = {
        picker = "fzf-lua",
        -- The plugin ships no keymaps for rename/retag; :TermUpdate is the only
        -- built-in path. These merge into the picker's own action table, so the
        -- picker doubles as the "which terminal?" prompt.
        extra_select_actions = {
          ["<C-r>"] = {
            fn = function(term)
              relabel.rename(term, { on_cancel = reopen })
            end,
            desc = "Rename terminal",
          },
          ["<C-g>"] = {
            fn = function(term)
              relabel.retag(term, { on_cancel = reopen })
            end,
            desc = "Set tags",
          },
        },
      },
    })

    -- Shared settings for every Claude runner. `tags` is what the picker
    -- filters on, so anything created here shows up under <leader>tl.
    local claude_runners = ergoterm.with_defaults({
      layout = "right",
      tags = { "claude" },
      auto_list = false, -- hide from the default :TermSelect list
      bang_target = false, -- exclude from `!` commands
      sticky = true, -- keep ready to restart after closing
      watch_files = true, -- reload buffers when Claude edits files
      -- Reuse the right-hand pane instead of stacking a new split per runner.
      -- Closes the sibling occupying the same layout; its job keeps running.
      exclusive_layout = true,
      -- persist_mode and the window/normal-mode keymaps come from
      -- terminal_defaults above -- shared with plain :TermNew shells.
      meta = {
        add_file = function(file)
          return "@" .. file
        end,
      },
    })

    -- Add runners here as needed: vary `cmd` for flags, or `cwd` to pin one
    -- to a subproject. Every instance inherits the tag automatically.
    local sonnet = claude_runners:new({
      cmd = "claude --model sonnet",
      name = "claude (sonnet)",
    })

    claude_runners:new({
      cmd = "claude --model opus",
      name = "claude (opus)",
    })

    -- Replay saved names/tags over the declarations above. Runs synchronously
    -- here, before any picker can be opened, so the first list is already
    -- correct. Runners created later at runtime aren't covered -- they have no
    -- declaration to restore onto.
    labels.restore()

    vim.api.nvim_create_autocmd("VimLeavePre", {
      desc = "Persist ergoterm names and tags",
      callback = labels.save,
    })

    -- filter_by_tag returns a snapshot, so re-run it per invocation; otherwise
    -- runners created after startup never show up in the picker.
    local function claudes()
      return ergoterm.filter_by_tag("claude")
    end

    local map = vim.keymap.set

    map("n", "<leader>tc", function()
      sonnet:toggle()
    end, { desc = "Toggle Claude (sonnet)" })

    map("n", "<leader>tl", function()
      open_picker(function()
        return { terminals = claudes(), prompt = "Select Claude runner" }
      end)
    end, { desc = "List Claude runners" })

    -- Unfiltered escape hatch: get_all() ignores both the "claude" tag and
    -- auto_list, so a terminal that lost its tag is still reachable here.
    map("n", "<leader>tL", function()
      open_picker(function()
        return { terminals = ergoterm.get_all(), prompt = "All terminals" }
      end)
    end, { desc = "List all terminals" })

    -- Two-step browse: pick a tag, then pick among the terminals carrying it.
    -- ergoterm has filter_by_tag but no tag picker, so derive the tag list from
    -- the live terminals -- tags added later via <C-g> show up automatically.
    local function tag_counts()
      local counts = {}
      for _, term in ipairs(ergoterm.get_all()) do
        for _, tag in ipairs(term.tags) do
          counts[tag] = (counts[tag] or 0) + 1
        end
      end
      local tags = vim.tbl_keys(counts)
      table.sort(tags)
      return tags, counts
    end

    map("n", "<leader>tt", function()
      local tags, counts = tag_counts()
      if #tags == 0 then
        vim.notify("No tagged terminals", vim.log.levels.INFO)
        return
      end
      vim.ui.select(tags, {
        prompt = "Select tag",
        format_item = function(tag)
          return tag .. " (" .. counts[tag] .. ")"
        end,
      }, function(tag)
        if not tag then
          return
        end
        -- Schedule so the tag picker's window is torn down before the terminal
        -- picker opens; stacking two fzf-lua windows in one tick misbehaves.
        vim.schedule(function()
          open_picker(function()
            return {
              terminals = ergoterm.filter_by_tag(tag),
              prompt = "Terminals tagged " .. tag,
            }
          end)
        end)
      end)
    end, { desc = "List terminals by tag" })

    -- The send maps below use select_started: no picker when zero or one
    -- runner is going, picker only once several are live.
    map("n", "<leader>tf", function()
      local file = vim.fn.expand("%:p")
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send file to",
        callbacks = function(term)
          return term:send({ term.meta.add_file(file) }, { new_line = false })
        end,
        default = sonnet,
      })
    end, { desc = "Send current file to Claude" })

    map("n", "<leader>ts", function()
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send line to",
        callbacks = function(term)
          return term:send("single_line")
        end,
        default = sonnet,
      })
    end, { desc = "Send line to Claude" })

    map("v", "<leader>ts", function()
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send selection to",
        callbacks = function(term)
          return term:send("visual_selection", { trim = false })
        end,
        default = sonnet,
      })
    end, { desc = "Send selection to Claude" })
  end,
}
```

- [ ] **Step 5: Delete the old file**

```bash
cd /Users/work/.config/nvim && git rm lua/plugins/ergoterm.lua
```

- [ ] **Step 6: Verify nothing changed**

Run: `nvim`, then:

1. `:checkhealth lazy` — expected: no errors mentioning `ergoterm`. A stray `plugins.ergoterm.labels` being treated as a spec would show up here.
2. `<space>tc` — expected: Claude (sonnet) opens in the right-hand pane with winbar `claude/claude (sonnet)`.
3. `<C-h>` from inside the terminal — expected: focus leaves the terminal and moves to the window on the left.
4. `<space>tl` — expected: fzf float listing both runners.
5. `<C-r>` on one, type ` X`, `<CR>` — expected: winbar updates to `claude/claude (sonnet) X`.
6. `<space>tl`, `<C-r>`, `<Esc>` — expected: the terminal list reappears.
7. `<space>tg` is not mapped yet; `<space>tl` then `<C-g>` — expected: the comma-separated tag prompt, unchanged.
8. `:qa`, reopen `nvim`, `<space>tl` — expected: the renamed runner still reads `claude (sonnet) X`. Rename it back.

- [ ] **Step 7: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm lua/plugins/ergoterm.lua
git commit -m "refactor(ergoterm): split config into a folder of focused modules"
```

---

### Task 2: Decouple the Claude filter from the `claude` tag

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua`

**Interfaces:**
- Consumes: `init.lua` from Task 1.
- Produces: every Claude runner carries `meta.claude == true`. Later tasks rely on ad-hoc terminals arriving with `tags == {}`.

- [ ] **Step 1: Mark the runners**

In `claude_runners`, add `claude = true` to the existing `meta` table:

```lua
      meta = {
        claude = true,
        add_file = function(file)
          return "@" .. file
        end,
      },
```

- [ ] **Step 2: Filter on the mark, not the tag**

Replace the `claudes()` function and its comment:

```lua
    -- What makes a terminal a Claude runner is `meta.claude`, set once at
    -- declaration, not its tag -- tags are free-form labels the user
    -- reassigns, and retagging must not drop a runner out of the send maps
    -- below. filter returns a snapshot, so re-run it per invocation;
    -- otherwise runners created after startup never show up.
    local function claudes()
      return ergoterm.filter(function(t)
        return t.meta and t.meta.claude
      end)
    end
```

`ergoterm.filter` is `vim.tbl_filter` over the terminal collection, so it returns a dense list. `term.meta` defaults to `{}` at construction, so the guard never errors.

- [ ] **Step 3: Stop force-tagging every terminal**

In `terminal_defaults`, delete the `tags = { "claude" }` entry and the three comment lines above it. Without this, ad-hoc terminals arrive pre-tagged and Task 7's `#term.tags == 0` guard would never fire.

The runners keep their own `tags = { "claude" }` — that is their initial label, and nothing depends on it surviving. Update the comment above it:

```lua
    -- Shared settings for every Claude runner. `tags` here is only the
    -- initial label; `meta.claude` is what claudes() actually filters on.
    local claude_runners = ergoterm.with_defaults({
```

- [ ] **Step 4: Verify**

Run: `nvim`, then:

1. `<space>tl` — expected: both runners listed, as before.
2. `<space>tl`, `<C-g>`, replace the text with `work`, `<CR>`. Then `<space>tl` — expected: **the runner is still listed**, now with winbar `work/claude (sonnet)`. This is the whole point of the task; before this change it would have vanished.
3. `<space>tf` — expected: the retagged runner is still offered as a send target.
4. `:TermNew` — expected: a plain shell opens with winbar showing just its name and **no** `claude/` prefix.
5. `<space>tl` — expected: that shell is **not** listed.
6. `<space>tL` — expected: that shell **is** listed.
7. Retag the runner back to `claude` via `<space>tl` `<C-g>`.

- [ ] **Step 5: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "refactor(ergoterm): identify Claude runners by meta, not tag"
```

---

### Task 3: `relabel.tag_list()`

**Files:**
- Modify: `lua/plugins/ergoterm/relabel.lua`
- Modify: `lua/plugins/ergoterm/init.lua`
- Test (scratch, not committed): `/private/tmp/claude-502/-Users-work--config-nvim-repos/3d50014e-3280-4233-b7ba-28931b241b96/scratchpad/tag_list_check.lua`

**Interfaces:**
- Consumes: `relabel` from Task 1.
- Produces: `relabel.tag_list(terms?)` → `{ { tag = string, count = integer }, ... }`, sorted by `count` descending then `tag` ascending. `terms` defaults to `require("ergoterm").get_all()` and exists so the sort can be checked without ergoterm loaded.

- [ ] **Step 1: Write the failing check**

Create the scratch file:

```lua
package.path = table.concat({
  "/Users/work/.config/nvim/lua/?.lua",
  "/Users/work/.config/nvim/lua/?/init.lua",
  package.path,
}, ";")

local relabel = require("plugins.ergoterm.relabel")

local function term(...)
  return { tags = { ... } }
end

local function check(name, got, want)
  local g, w = vim.inspect(got), vim.inspect(want)
  assert(g == w, string.format("%s\n  got:  %s\n  want: %s", name, g, w))
  print("ok - " .. name)
end

check("counts and sorts by use, then alphabetically", relabel.tag_list({
  term("claude"),
  term("claude"),
  term("work"),
  term("alpha"),
  term("zeta"),
  term("alpha"),
}), {
  { tag = "alpha", count = 2 },
  { tag = "claude", count = 2 },
  { tag = "work", count = 1 },
  { tag = "zeta", count = 1 },
})

check("no terminals means no tags", relabel.tag_list({}), {})

check("untagged terminals are skipped", relabel.tag_list({ term(), term("solo") }), {
  { tag = "solo", count = 1 },
})

print("all checks passed")
```

Note what the first case pins down: `alpha` sorts above `claude` on a tie. The rule is most-used-first, not `claude`-first.

- [ ] **Step 2: Run it to verify it fails**

Run:
```bash
nvim -l "/private/tmp/claude-502/-Users-work--config-nvim-repos/3d50014e-3280-4233-b7ba-28931b241b96/scratchpad/tag_list_check.lua"
```
Expected: fails with `attempt to call field 'tag_list' (a nil value)`.

If it instead fails with `module 'ergoterm' not found`, a top-level `require("ergoterm")` has crept into `relabel.lua` — move it inside the function that needs it.

- [ ] **Step 3: Implement `tag_list`**

Add to `relabel.lua`, above `pick_tag`'s eventual home:

```lua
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
```

- [ ] **Step 4: Run it to verify it passes**

Run:
```bash
nvim -l "/private/tmp/claude-502/-Users-work--config-nvim-repos/3d50014e-3280-4233-b7ba-28931b241b96/scratchpad/tag_list_check.lua"
```
Expected:
```
ok - counts and sorts by use, then alphabetically
ok - no terminals means no tags
ok - untagged terminals are skipped
all checks passed
```

- [ ] **Step 5: Drop the duplicate in `init.lua`**

Delete the `tag_counts()` function entirely and rewrite `<leader>tt`'s body to consume `tag_list()`. The UI stays `vim.ui.select` for now — Task 5 replaces it.

```lua
    map("n", "<leader>tt", function()
      local entries = relabel.tag_list()
      if #entries == 0 then
        vim.notify("No tagged terminals", vim.log.levels.INFO)
        return
      end
      vim.ui.select(entries, {
        prompt = "Select tag",
        format_item = function(entry)
          return entry.tag .. " (" .. entry.count .. ")"
        end,
      }, function(entry)
        if not entry then
          return
        end
        -- Schedule so the tag picker's window is torn down before the terminal
        -- picker opens; stacking two fzf-lua windows in one tick misbehaves.
        vim.schedule(function()
          open_picker(function()
            return {
              terminals = ergoterm.filter_by_tag(entry.tag),
              prompt = "Terminals tagged " .. entry.tag,
            }
          end)
        end)
      end)
    end, { desc = "List terminals by tag" })
```

Also delete the now-stale comment line `-- ergoterm has filter_by_tag but no tag picker, so derive the tag list from` / `-- the live terminals -- tags added later via <C-g> show up automatically.` above it, since that logic now lives in `relabel`.

- [ ] **Step 6: Verify in nvim**

Run: `nvim`, then:

1. `<space>tc` to start a runner, then `:TermNew`, `<space>tl` `<C-g>` on the shell, set it to `term`.
2. `<space>tt` — expected: `claude (2)` listed above `term (1)`, because two runners carry `claude`.
3. Select `claude` — expected: the terminal picker opens listing both runners.

- [ ] **Step 7: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/relabel.lua lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): derive the tag list in relabel, ordered by use"
```

---

### Task 4: The `pick_tag` float, and `retag` on top of it

**Files:**
- Modify: `lua/plugins/ergoterm/relabel.lua`

**Interfaces:**
- Consumes: `relabel.tag_list()` and `relabel.prompt()`.
- Produces:
  - `relabel.pick_tag(opts)` → `nil`. `opts`: `header` (string), `allow_create` (boolean), `on_choose(tag: string)`, `on_cancel()?`.
  - `relabel.retag(term, opts?)` → `nil`. `opts`: `header?` (defaults to `"Tag: " .. term.name`), `on_cancel?`, `on_choose?(term, tag)` — run *after* the tag is applied and saved.

- [ ] **Step 1: Replace the body of `retag` and add `pick_tag`**

Delete the whole comma-prompt `M.retag` from Task 1 and put this in its place:

```lua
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
        require("plugins.ergoterm.labels").save()
        if opts.on_choose then
          opts.on_choose(term, tag)
        end
      end,
    })
  end)
end
```

- [ ] **Step 2: Verify the picker**

Run: `nvim`, then:

1. `<space>tc`, then `<space>tl` and `<C-g>` on a runner — expected: a small float, header `Tag: claude (sonnet)`, rows `1. claude (2)` and `2. choose your tag`, cursor on row 1.
2. `<CR>` on row 1 — expected: float closes, winbar still reads `claude/claude (sonnet)`.
3. `<space>tl` `<C-g>`, then `<Esc>` — expected: the **terminal picker reappears** (that is `on_cancel` reaching `reopen`). If instead everything closes, the `esc` action is not registered.
4. `<space>tl` `<C-g>`, select `choose your tag`, type `work`, `<CR>` — expected: winbar reads `work/claude (sonnet)`, and the `claude` tag is gone, not appended.
5. `<space>tl` `<C-g>`, select `choose your tag`, `<Esc>` — expected: the **tag list reappears**, not the terminal picker.
6. `<space>tl` `<C-g>` — expected: the list now offers `1. claude (1)` and `2. work (1)`, alphabetical since both have one terminal.
7. Type `2` — expected: fzf narrows to the `work` row, so `2<CR>` is a two-keystroke assign.
8. Retag the runner back to `claude`.

- [ ] **Step 3: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/relabel.lua
git commit -m "feat(ergoterm): pick tags from a list instead of typing them"
```

---

### Task 5: `<leader>tt` browses through the same float

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua`

**Interfaces:**
- Consumes: `relabel.pick_tag(opts)` from Task 4.
- Produces: nothing new.

- [ ] **Step 1: Replace `<leader>tt`'s body**

```lua
    -- Two-step browse: pick a tag, then pick among the terminals carrying it.
    -- Same float as retag, minus the create row -- browsing to a tag nothing
    -- carries would only ever show an empty list.
    map("n", "<leader>tt", function()
      if #relabel.tag_list() == 0 then
        vim.notify("No tagged terminals", vim.log.levels.INFO)
        return
      end
      relabel.pick_tag({
        header = "Browse terminals by tag:",
        allow_create = false,
        on_choose = function(tag)
          -- Schedule so the tag float is torn down before the terminal picker
          -- opens; stacking two fzf-lua windows in one tick misbehaves.
          vim.schedule(function()
            open_picker(function()
              return {
                terminals = ergoterm.filter_by_tag(tag),
                prompt = "Terminals tagged " .. tag,
              }
            end)
          end)
        end,
      })
    end, { desc = "List terminals by tag" })
```

- [ ] **Step 2: Verify**

Run: `nvim`, then:

1. `<space>tc`, `:TermNew`, tag the shell `term` via `<space>tl` `<C-g>`.
2. `<space>tt` — expected: header `Browse terminals by tag:`, rows `1. claude (2)` and `2. term (1)`, and **no** `choose your tag` row.
3. `<CR>` on `claude` — expected: the terminal picker opens listing the two runners.
4. `<space>tt`, `<Esc>` — expected: everything closes cleanly, no error.
5. Confirm `vim.ui.select` no longer appears anywhere in `init.lua`: `grep -n "ui.select" lua/plugins/ergoterm/init.lua` — expected: no output.

- [ ] **Step 3: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "refactor(ergoterm): browse tags through the shared picker"
```

---

### Task 6: `<leader>tr` and `<leader>tg`

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua`

**Interfaces:**
- Consumes: `relabel.rename`, `relabel.retag`, `ergoterm.get_focused()`.
- Produces: nothing new.

- [ ] **Step 1: Add a target resolver and the two maps**

Insert after the `<leader>tL` map:

```lua
    -- Act on the terminal under the cursor when there is one, otherwise ask.
    -- ergoterm.select short-circuits the picker when a single terminal matches
    -- and there is exactly one callback named `default`, so a lone terminal
    -- goes straight through without a list.
    local function with_terminal(prompt, fn)
      local focused = ergoterm.get_focused()
      if focused then
        return fn(focused)
      end
      open_picker(function()
        return {
          terminals = ergoterm.get_all(),
          prompt = prompt,
          callbacks = { default = { fn = fn, desc = "Select" } },
        }
      end)
    end

    map("n", "<leader>tr", function()
      with_terminal("Rename which terminal?", function(term)
        relabel.rename(term, { on_cancel = reopen })
      end)
    end, { desc = "Rename terminal" })

    map("n", "<leader>tg", function()
      with_terminal("Tag which terminal?", function(term)
        relabel.retag(term, { on_cancel = reopen })
      end)
    end, { desc = "Tag terminal" })
```

These are normal-mode maps, so from a running terminal they need `<C-;><C-;>` or `<C-\><C-\>` first. That matches every other `<leader>` map in a terminal.

- [ ] **Step 2: Verify**

Run: `nvim`, then:

1. `<space>tc` to open a runner, `<C-\><C-\>` to reach normal mode, `<space>tg` — expected: the tag float, headed `Tag: claude (sonnet)`, acting on **that** terminal with no terminal picker first.
2. Assign `work` — expected: the winbar of that same window updates.
3. `<C-\><C-\>`, `<space>tr`, append ` X`, `<CR>` — expected: winbar reads `work/claude (sonnet) X`.
4. Move to a non-terminal window (`<C-h>`) and press `<space>tg` — expected: the **terminal picker** opens first; choosing one then opens the tag float for it.
5. `<space>tr` from a non-terminal window — expected: the picker again, **not** a direct prompt. Two runners are declared at startup, so `get_all()` never returns a single terminal in this config; ergoterm's short-circuit is there for the day the declarations drop to one, not something you can trigger today.
6. Undo the renames and retag back to `claude`.

- [ ] **Step 3: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): rename and tag the focused terminal directly"
```

---

### Task 7: Ask for a tag at `:TermNew`

**Files:**
- Modify: `lua/plugins/ergoterm/init.lua`

**Interfaces:**
- Consumes: `relabel.retag(term, opts)` with `opts.on_choose`.
- Produces: nothing new.

ergoterm's `on_create` setting cannot be used here: it appears in `instance/update.lua`'s `ALLOWED_SETTINGS` but the plugin never invokes it anywhere. Overriding the user command is the available hook.

- [ ] **Step 1: Re-register `TermNew` after setup**

Insert directly after the `labels.restore()` call, so it runs after `ergoterm.setup()` has registered the original:

```lua
    -- ergoterm registers :TermNew during setup() as a thin wrapper over
    -- commands.new, which returns the created (and focused) terminal. Re-register
    -- it to ask for a tag, reusing ergoterm's own completion function so
    -- `:TermNew cmd=... layout=...` keeps completing.
    --
    -- The plugin's `on_create` setting would be the obvious hook, but it is
    -- listed in the allowed settings and never called from anywhere.
    vim.api.nvim_create_user_command("TermNew", function(opts)
      local term = require("ergoterm.commands").new(opts.args)
      -- Only ask when nothing has answered already: `:TermNew tags=foo` is
      -- an explicit answer, and the declared runners set their tags at
      -- construction. Dismissing leaves it untagged, still reachable
      -- through <leader>tL.
      if term and #term.tags == 0 then
        relabel.retag(term, {
          header = "How do you want to tag this:",
          -- commands.new focuses the new terminal and it starts in insert
          -- mode; the float then opens over it. fzf-lua's restore doesn't
          -- reliably land us back inside, so re-focus explicitly.
          on_choose = function(t)
            t:focus()
          end,
        })
      end
    end, {
      complete = require("ergoterm.commandline").term_new_complete,
      nargs = "*",
    })
```

- [ ] **Step 2: Verify**

Run: `nvim`, then:

1. `<space>tc` to get a Claude runner going, then `:TermNew` — expected: the shell opens on the right and a float appears headed `How do you want to tag this:`, with `1. claude (2)` and `2. choose your tag`.
2. Select `choose your tag`, type `term`, `<CR>` — expected: the float closes, the winbar of the new shell reads `term/<name>`, and the cursor is back **inside** that terminal.
3. `:TermNew` again — expected: the list now offers `1. claude (2)`, `2. term (1)`, `3. choose your tag`.
4. `<Esc>` at that float — expected: the float closes, the terminal stays open and untagged. `<space>tL` finds it; `<space>tt` does not offer a row for it.
5. `:TermNew tags=scratch` — expected: **no prompt at all**, winbar reads `scratch/<name>`.
6. `:TermNew cmd=` then `<Tab>` — expected: completion still offers ergoterm's options.
7. Restart nvim and confirm `<space>tl` lists the two runners and startup is clean (`:messages` empty).

- [ ] **Step 3: Commit**

```bash
cd /Users/work/.config/nvim
git add lua/plugins/ergoterm/init.lua
git commit -m "feat(ergoterm): ask for a tag when :TermNew creates a terminal"
```

---

### Task 8: Full-flow verification

**Files:** none — this task only runs the spec's verification checklist end to end and fixes anything it turns up.

- [ ] **Step 1: Run the spec's checklist**

In a fresh `nvim`, work through §Verification of `docs/superpowers/specs/2026-08-01-ergoterm-relabel-design.md`, all nine steps. Every one has a stated expected result; note any that do not match.

- [ ] **Step 2: Confirm persistence survives a restart**

1. Rename a runner to `sonnet-main` and tag it `work`.
2. `:qa`
3. `nvim`, then `<space>tl` — expected: `sonnet-main` is listed with winbar `work/sonnet-main`.
4. `<space>tf` — expected: `sonnet-main` is offered as a send target despite not carrying the `claude` tag.
5. Rename and retag back to `claude (sonnet)` / `claude`.

- [ ] **Step 3: Confirm the old file is gone and no stale references remain**

```bash
cd /Users/work/.config/nvim
test ! -e lua/plugins/ergoterm.lua && echo "old file removed"
grep -rn "tag_counts\|save_labels\|restore_labels\|on_terminal_open" lua/ || echo "no stale references"
```
Expected: `old file removed` then `no stale references`.

- [ ] **Step 4: Commit any fixes**

If steps 1–3 turned up nothing, there is nothing to commit and the branch is done. Otherwise commit the fixes with a message naming the checklist step that caught it.

---

## Notes for the implementer

- **Do not add a `tests/` tree.** The spec settled on manual verification for UI flows; the one scratch script in Task 3 is deliberately outside the repo.
- **Do not reintroduce multi-tag support.** The comma-separated prompt is being replaced, not kept as a fallback.
- If ergoterm is updated mid-implementation, re-check the "Verified API facts" section of the spec before debugging — Tasks 4 and 7 lean on fzf-lua and ergoterm internals that are pinned to the vendored copy at `repos/ergoterm.nvim`.

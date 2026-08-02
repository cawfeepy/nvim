# ergoterm: rename, tag assignment, and tagging at creation

Date: 2026-08-01
Status: approved, not yet implemented

## Problem

`lua/plugins/ergoterm.lua` has grown to 409 lines covering persistence, window
setup, the winbar, runner declarations, keymaps, and two picker actions. The two
labelling actions it does have are both text prompts: `<C-r>` asks for a name,
`<C-g>` asks for a comma-separated tag string. Typing a tag from memory is the
wrong interaction — the set of tags in use is small and knowable, so it should be
a list.

Three things follow from that:

1. Tags should be picked from a list, with an explicit escape hatch for creating
   a new one.
2. A terminal created ad hoc with `:TermNew` should be asked for its tag at
   creation, rather than inheriting a hardcoded default.
3. Once tags are free-form labels the user reassigns, "is this a Claude runner?"
   can no longer be answered by looking at tags.

## Decisions

| Decision | Choice | Why |
| --- | --- | --- |
| Applying a tag | One tag replaces all existing tags | A terminal belongs to one place; multi-select adds UI for a case that has not come up |
| Tag list source | Derived from live terminals, no persisted registry | No extra state to keep consistent; a tag nobody uses is not a tag |
| Entry points | Picker actions *and* direct keymaps | Relabelling a terminal you are already sitting in should not require picking it first |
| Claude filtering | `meta.claude = true`, not the `claude` tag | Retagging must not silently remove a runner from the send maps |
| Ordering | Most-used tag first, alphabetical on ties | Puts `claude` under the cursor today without hardcoding it forever |

## Verified API facts

Checked against the vendored copy at `repos/ergoterm.nvim`. These are the
assumptions the design rests on; if an ergoterm update breaks one, the
corresponding piece below needs revisiting.

- `ergoterm.filter(predicate)` is exported (`collection.filter`) and returns a
  list snapshot.
- `Terminal:update(settings)` permits `name`, `tags`, and `meta`
  (`instance/update.lua` `ALLOWED_SETTINGS`).
- `term.meta` defaults to `{}` at construction (`instance.lua:133`), so
  `t.meta and t.meta.claude` never errors.
- ergoterm's own default for `tags` is `{}` (`config.lua:145`).
- **`on_create` has no call site.** It appears in `ALLOWED_SETTINGS` but nothing
  in the plugin ever invokes it. It cannot be used as a creation hook.
- `TermNew` is registered in `commands.setup` as
  `command("TermNew", function(opts) M.new(opts.args) end, { complete = commandline.term_new_complete, nargs = "*" })`.
- `commands.new(args)` returns `Terminal:new({...}):focus()`, and `focus` returns
  the terminal, so the created terminal is available to the caller.
- ergoterm's fzf-lua picker maps a display string back to a terminal and hands
  actions `selected[1]` only — there is no multi-select and no handle on the
  picker itself.
- `collection.select` short-circuits the picker when there is exactly one
  terminal and exactly one callback, named `default`.
- lazy.nvim's `Util.lsmod` loads `lua/plugins/<name>/init.lua` as the single spec
  `plugins.<name>` and does **not** scan sibling files in that directory.

## File layout

`lua/plugins/ergoterm.lua` becomes `lua/plugins/ergoterm/`:

| File | Owns | Public interface |
| --- | --- | --- |
| `init.lua` | lazy spec, `ergoterm.setup()`, runner declarations, keymaps, `TermNew` override, picker-reopen plumbing | — |
| `relabel.lua` | rename, tag list, tag picking | `rename(term, opts)`, `retag(term, opts)`, `pick_tag(opts)`, `tag_list()` |
| `labels.lua` | the labels JSON file | `save()`, `restore()` |
| `window.lua` | `on_open` buffer keymaps, winbar | `on_open(term)`, installs `_G.ErgotermWinbar` |

`relabel.lua` and `window.lua` must not require `init.lua` — the dependency runs
one way, from the spec into the helpers.

`opts` on `rename`/`retag`/`pick_tag` carries `on_cancel`, invoked when the user
dismisses. `init.lua` passes its existing `reopen_picker` closure so a dismissed
prompt puts the terminal picker back rather than dropping the user out — the
behaviour the current `<C-r>` already has.

Every mutation calls `labels.save()` immediately, as today: `VimLeavePre` alone
never runs on a crash or `SIGKILL`.

## Feature: rename

Unchanged in behaviour, moved into `relabel.rename(term, opts)`. It keeps the
`vim.ui.input` wrapper and the cursor-fixing loop that works around fzf-lua
restoring the pre-picker mode after the action returns; that workaround and its
explanatory comment move with it.

Reachable from `<C-r>` in the terminal picker and from `<leader>tr`.

## Feature: tag assignment

`relabel.pick_tag(opts)` is one fzf-lua float shared by every caller. `opts`:

- `header` — the prompt line
- `allow_create` — whether to append the `choose your tag` row
- `on_choose(tag)` — called with the chosen tag
- `on_cancel` — called on Esc

Rows are numbered so that typing the number and pressing Enter works as well as
arrowing:

```
How do you want to tag this:
> 1. claude
  2. term
  3. choose your tag
```

`tag_list()` builds the rows: the union of `term.tags` across
`ergoterm.get_all()`, sorted by how many terminals carry each tag descending,
then alphabetically. With two Claude runners declared this puts `claude` on row 1
under the cursor.

Choosing `choose your tag` opens a text prompt; submitting empty or dismissing it
reopens the tag list rather than cancelling outright.

`relabel.retag(term, opts)` wraps `pick_tag` with `on_choose` set to
`term:update({ tags = { tag } })` followed by `labels.save()`. Replace, not merge
— this is the decision above. It forwards `header` and `on_cancel` through to
`pick_tag`, defaulting `header` to `"Tag: " .. term.name`, and always sets
`allow_create = true`.

Reachable from `<C-g>` in the terminal picker and from `<leader>tg`.

`<leader>tt` (browse by tag) switches from `vim.ui.select` to the same
`pick_tag`, with `allow_create = false` and `on_choose` opening the terminal
picker filtered to that tag. That removes the second, differently-styled tag list
that exists today.

## Feature: choosing a tag at `:TermNew`

**Revised after first use.** The original design created the terminal and then
asked for a tag. In practice the question comes first: what you pick decides what
the terminal *is*, not just what it is called.

A tag is therefore a template as well as a label. `tag_templates` maps a tag to
the settings a terminal carrying it should be built with; anything absent from
that table is a plain shell, which is ergoterm's own default when no `cmd` is
given.

```lua
local tag_templates = {
  claude = {
    cmd = "claude --model sonnet",
    meta = { claude = true },
  },
}
```

`cmd` must be supplied at construction — it is deliberately absent from
ergoterm's updatable settings, and the labels file keys on it precisely because
it cannot change afterwards. That is what forces the pick to happen first.

`meta.claude` makes a claude-tagged terminal a real runner rather than a shell
that happens to run claude: `claudes()` filters on it, so `<leader>tl` lists it
and the `<leader>tf` / `<leader>ts` send maps target it.

`on_create` is unusable (see above) and would fire too late regardless, so
`init.lua` re-registers the command after `ergoterm.setup()`. The flow:

1. `:TermNew tags=foo` already answers the question — build immediately, no float.
2. Otherwise open `pick_tag`. Nothing exists yet.
3. On choose: append the template's `cmd` **only if** the user gave no `cmd=` of
   their own, build via `commands.new`, then apply `tags` and `meta` with
   `term:update` and save the labels.
4. On cancel: no terminal is created. Nothing was built yet, so there is nothing
   to leave behind.

Reusing ergoterm's own `term_new_complete` keeps `:TermNew` completion intact.

Two details worth keeping. An explicit `cmd=` always wins — the template only
fills a gap, so `:TermNew cmd=htop` tagged `claude` runs htop. And `tags` is
applied through `term:update` rather than appended to the argument string,
because the argument parser splits on spaces and a multi-word tag would be
mangled; only `cmd`, whose value this code authors itself, is appended.

### Naming plain shells

ergoterm names an unnamed terminal after its `cmd`, so a shell inherits whatever
`vim.o.shell` holds — usually an absolute path, leaving `/bin/zsh` in the picker.
Plain shells are instead named after the shell itself: `zsh`, then `zsh-1`,
`zsh-2`.

ergoterm's own duplicate handling would nearly do this, but its suffixes start at
`-2` (`zsh`, `zsh-2`, `zsh-3`), so the name is computed here. It has to be
computed *before* the terminal is built: once it exists it sits in the collection
under its cmd-derived name, and where `vim.o.shell` is bare (`zsh`, no path) the
new terminal would collide with itself and the first shell would come out as
`zsh-1`.

Only a plain shell is renamed this way. An explicit `cmd=` or a template's
command means the terminal is something more specific than "a shell", and
ergoterm's cmd-derived name describes it better — `:TermNew cmd=htop` stays
`htop`, and a claude-tagged terminal stays `claude --model sonnet`.

**Ordering wrinkle.** fzf-lua restores the pre-picker window after the action
returns, which lands after `commands.new` has focused the new terminal. This is
the same teardown-ordering problem the file already documents for
`vim.ui.input`, and gets the same treatment: re-assert the focus from a
`vim.schedule` rather than trusting fzf-lua's restore.

## Decoupling the Claude filter

`claude_runners` gains `meta.claude = true` alongside the existing
`meta.add_file`. `claudes()` becomes:

```lua
local function claudes()
  return ergoterm.filter(function(t)
    return t.meta and t.meta.claude
  end)
end
```

`terminal_defaults` drops its forced `tags = { "claude" }`. Without that, ad-hoc
terminals arrive with `tags = {}` and the `:TermNew` guard fires; with it, the
guard would never fire and every shell would silently claim to be a Claude
runner.

The runners keep `tags = { "claude" }` as their *initial* tag, so the winbar
reads the same on startup — but nothing depends on that tag surviving. Retagging
a runner to `work` now leaves `<leader>tl`, `<leader>tf`, and `<leader>ts`
working.

## Persistence

`labels.json` is unchanged: `{ [cmd .. "\t" .. ordinal] = { name, tags } }`,
written on every mutation and on `VimLeavePre`, replayed by `restore()` over the
declared runners at startup.

Known limitation, carried over rather than introduced: `restore()` iterates the
terminals that exist at startup, so tags on ad-hoc `:TermNew` terminals are saved
but never replayed — they have no declaration to restore onto. A hand-run
`:TermNew cmd="claude --model sonnet"` would also share the ordinal space with
the declared runner of the same command. Both are out of scope here.

## Keymaps

| Key | Action |
| --- | --- |
| `<leader>tn` | New terminal — asks for a tag before building anything |
| `<leader>tr` | Rename the current terminal |
| `<leader>tg` | Tag the current terminal |
| `<C-;>r` (terminal mode) | Rename without leaving the running program |
| `<C-r>` (in picker) | Rename the highlighted terminal |
| `<C-g>` (in picker) | Tag the highlighted terminal |

"The current terminal" is the one under the cursor, or failing that the one you
were last in — `ergoterm.get_state("last_focused")`, its own bookkeeping, set on
BufEnter and cleared when the terminal is deleted. An `is_open()` guard keeps
this from silently relabelling a terminal with no window on screen. Only when
neither exists does it fall back to `ergoterm.select` with rename/retag as the
sole `default` callback, which short-circuits the picker when one terminal
matches.

That fallback is what makes relabelling work from any pane without a picker
hop, which is the common case: you are looking at the terminal, not sitting
in it.

`<C-;>r` exists because `<leader>` maps are normal-mode only, so renaming from
inside a running program otherwise costs a trip through `<C-;><C-;>`. It makes
`<C-;>` a shared prefix, so nvim waits `timeoutlen` after it to tell `<C-;><C-;>`
and `<C-;>r` apart; `<C-\><C-\>` is unaffected. The prompt takes focus and
snacks leaves normal mode behind, so the binding re-focuses the terminal on the
way out via `rename`'s `on_done` — `persist_mode` then restores terminal mode.

The `<leader>` maps are normal-mode only, so from a running terminal they need `<C-;><C-;>` or
`<C-\><C-\>` first. That matches every other `<leader>` map in a terminal and is
not worth a terminal-mode binding.

## Verification

No test harness exists in an nvim config, so verification is manual. After
implementing, in a fresh `nvim`:

1. `<leader>tl` lists both Claude runners. `<C-r>` renames one; the winbar
   updates immediately.
2. `<C-r>` then Esc — the terminal picker comes back, name unchanged.
3. `<leader>tg` on a runner shows `claude` on row 1 with the cursor on it, plus
   `choose your tag`. Choose `choose your tag`, enter `work`, confirm the winbar
   reads `work/claude (sonnet)`.
4. `<leader>tf` still offers that runner as a send target, and `<leader>tl` still
   lists it — the `meta.claude` decoupling.
5. `<leader>tt` now lists `claude` and `work` with counts, and drilling into one
   opens the filtered terminal picker.
6. `:TermNew` opens the float headed `How do you want to tag this:` and **no
   terminal appears yet** — the window stays as it was until you choose.
7. Choose `claude`: a terminal opens running `claude --model sonnet`, tagged
   `claude`, and the cursor lands inside it. `<leader>tl` lists it and
   `<leader>tf` offers it as a send target — it is a full runner, not a shell
   that happens to run claude.
8. `:TermNew`, then `choose your tag`, enter `notes`: a plain shell opens tagged
   `notes`. `<leader>tt` then offers `notes`; `<leader>tl` does not list it.
9. `:TermNew cmd=htop`, then choose `claude`: runs htop, tagged `claude`. An
   explicit command always wins over the template.
10. `:TermNew tags=scratch` does not prompt at all.
11. `:TermNew` then Esc creates nothing — terminal count is unchanged.
12. `:qa` and reopen: the renamed runner and its tag are both restored.

## Out of scope

- Multi-tag terminals, and any UI for them. The comma-separated prompt is
  replaced, not kept as a fallback.
- A persisted tag registry or seed list.
- Deleting a tag as an operation — a tag disappears when its last terminal stops
  carrying it.
- Restoring tags onto ad-hoc terminals across restarts.

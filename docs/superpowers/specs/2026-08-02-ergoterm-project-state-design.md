# ergoterm project state

Persist the *structure* of a project's terminals -- their names, tags, and the
command each one would run -- and rebuild it when nvim next opens in that
project. Nothing is started; no scrollback is kept.

## Problem

`labels.lua` mirrors names and tags to `ergoterm-labels.json`, but that file is
global and keyed on `cmd` plus an ordinal, so it can only replay labels onto
terminals that some declaration already created. Three things follow:

- A rename made in one project shows up in every other one. Today's file holds
  `claude --model sonnet` renamed to `drf-spectacular`, which is a name that
  means something in exactly one repo and nothing anywhere else.
- Terminals created at runtime through `:TermNew` are saved but never restored
  -- there is no declaration for the saved entry to land on.
- A saved entry can never be removed. `drf-spectacular` has no path out except
  editing the JSON by hand.

Meanwhile `init.lua` hardcodes a sonnet and an opus runner into every project
whether or not that project wants either.

## Approach

State becomes the only source of truth for which terminals exist. The two
hardcoded runners go away; a fresh project opens with no terminals at all, and
whatever you create there persists there.

Restoring a terminal means calling `Terminal:new` with the saved settings. The
plugin registers it in the collection without starting it -- the same inert
state the declared runners sit in today -- so the job spawns on first toggle,
pick, or send, not at startup.

## Modules

Three files, each with one job.

### `state.lua` (new -- replaces `labels.lua`)

Persistence only. Reads and writes the JSON, computes the project key, maps
records to and from terminal settings, prunes dead projects. Knows nothing
about keymaps or pickers.

Every `require` is deferred into a function body, and the logic that can be
tested (project key, record mapping, merge, prune) takes its input as
arguments, so the module loads headlessly with no plugin present. `picker.lua`
already sets this precedent.

### `templates.lua` (new)

The tag-to-recipe table. Absorbs both today's `tag_templates` and the
`claude_runners` defaults, which describe the same thing from two directions:

```lua
M.claude = {
  cmd = "claude --model sonnet",
  settings = {
    layout = "right",
    tags = { "claude" },
    auto_list = false,
    bang_target = false,
    sticky = true,
    watch_files = true,
    exclusive_layout = true,
    meta = { claude = true, add_file = function(f) return "@" .. f end },
  },
}
```

This is where the non-serializable part of a terminal lives. `meta.add_file` is
a function; it cannot go through `vim.json.encode`, so restore rebuilds it from
the template rather than reading it back.

### `init.lua`

Loses the `sonnet`/`opus` declarations and the inline `tag_templates`, keeps
the setup call, the `:TermNew` override, and the keymaps.

## State file

`~/.local/state/nvim/ergoterm-state.json`, one object keyed by project root:

```json
{
  "/Users/work/proj": [
    {
      "cmd": "claude --model opus",
      "name": "claude (opus)",
      "tags": ["claude"],
      "template": "claude",
      "dir": null
    },
    { "cmd": "/bin/zsh", "name": "zsh", "tags": ["shell"], "template": null, "dir": null }
  ]
}
```

Array order is creation order: terminals are sorted by `id` on save and
restored in that order, so ids stay in the same relative sequence across
restarts and the picker list does not reshuffle itself.

### Fields

| Field      | Why it is there                                                                                                       |
| ---------- | --------------------------------------------------------------------------------------------------------------------- |
| `cmd`      | Immutable after construction (`update` errors on it), so it must be supplied at build time.                             |
| `name`     | The point of the exercise.                                                                                              |
| `tags`     | Mutable label, reassigned freely by `<leader>tg`.                                                                       |
| `template` | Which recipe built it. Immutable, like `cmd`. Separate from `tags` so retagging cannot change what a terminal *is*.      |
| `dir`      | Also immutable after construction. Stored so a terminal pinned to a subproject comes back pinned.                        |

`template` and `tags` are deliberately two fields rather than one. `init.lua`
already documents the invariant: what makes a terminal a Claude runner is
`meta.claude`, not its tag, because tags are free-form labels and retagging a
runner to `notes` must not drop it out of the send maps. Deriving `meta` from
the current tag on restore would break that invariant across a restart -- the
runner would come back as a plain shell. Keying on `template` preserves it, and
names the recipe rather than flagging one specific behaviour, so a second
template later needs no new field.

Nothing else is stored. Layout, stickiness, `auto_list`, `watch_files` and the
rest come from the template or from `terminal_defaults`; writing them per record
would freeze a config change out of terminals created before it.

### Project key

The git root of the startup cwd, falling back to the cwd itself when there is
no repo. Resolved through symlinks, so `/tmp` and `/private/tmp` do not split
into two projects.

Git root means launching nvim from `~/proj/backend/api` restores the terminals
you created from `~/proj`. This matches ergoterm's own `dir = "git_dir"`
setting, and it is the reading of "the project" that survives moving around
inside one.

The key is computed once at config time and held for the session. Recomputing
it on `DirChanged` would let a `:cd` migrate terminals between projects
mid-session, which is not a thing anyone asks for.

## Restore

Runs synchronously from `config()`, after `ergoterm.setup()` and before any
keymap can fire, so the first picker list is already correct.

For each record, in order:

1. Look up `templates[record.template]`. Missing or nil template means a plain
   shell -- `terminal_defaults` covers it.
2. Merge: template `settings` underneath the record's `cmd`, `name`, `tags` and
   `dir`. The record wins, so a runner built from the `claude` template but
   carrying `claude --model opus` comes back as opus while still getting
   `meta.claude`.
3. `Terminal:new(merged)`.

No `start()`, no `open()`. A restored terminal has no job and no buffer until
something reaches for it. The picker shows ergoterm's `○` for sticky-but-inactive,
so a restored terminal is visibly distinct from a live one.

Restore is guarded by a module-level flag and runs at most once per session.
`Terminal:new` uniquifies names by appending `-2`, so a second restore would
not error -- it would quietly produce `claude (opus)-2` and a duplicate row.

## Save

Read-modify-write, never a blind overwrite:

1. Read and decode the current file.
2. Replace this project's key with the current terminals.
3. Drop keys whose directory no longer exists.
4. Encode and write.

Step 1 is what makes two nvim sessions in different projects safe: each rewrites
only its own key. Two sessions in the *same* project are last-writer-wins, which
is the same guarantee the current file gives and is acceptable for labels.

Step 3 is the long-tail cleanup. A project directory that has been deleted or
moved will never be opened again, so its entry is dead weight.

Triggers: terminal created (`:TermNew`, create-on-demand), renamed, retagged,
deleted, and `VimLeavePre`. Writing through on every mutation rather than only
at exit is what survives a crash or `SIGKILL`; `relabel.lua` already saves this
way after a rename.

Terminals excluded from save: none. `get_all()` is the source, so anything in
the collection is persisted, including ad-hoc shells.

## Keymaps

### `<leader>tc` -- toggle Claude

There is no declared sonnet to toggle, so the map resolves a runner first:

- No Claude runner in this project: build one from `templates.claude`, save,
  toggle it.
- Exactly one: toggle it.
- Several: open the `tag:claude` picker with a toggle callback.

"Claude runner" means `meta.claude`, matching the existing `claudes()` filter.

### `<leader>tf` / `<leader>ts` -- send file, line, selection

`terminals = claudes()` with `default` set to the lowest-`id` Claude runner.
`select_started` falls back to `default` when nothing is started, which
reproduces today's behaviour (`default = sonnet`) without naming a specific
runner. A restored, never-started runner is therefore reused rather than
duplicated, and `send` starts it on its way to focusing it.

Lowest `id` rather than `claudes()[1]`: `get_all` is `pairs()` over a table that
grows holes as terminals are deleted, so its order is not defined. Ordering by
`id` means the fallback is the oldest runner in the project and stays the same
runner from one invocation to the next. `state.lua` sorts by `id` on save for
the same reason, and `labels.lua` already documents it.

When `claudes()` is empty, build one from the template first, then send.

### `<C-x>` -- delete terminal

A third entry in `picker.extra_select_actions`, alongside the existing rename
and retag, so it is available from every picker route at once. Confirms, then
`term:cleanup({ force = true })`, saves, and reopens the list through the same
`reopen` handle rename and retag use.

`force = true` is required: `cleanup` leaves sticky terminals in the collection
without it, and every runner here is sticky.

The confirmation goes through `relabel.prompt`, inheriting the Esc-to-cancel
binding and the cursor-position fixes already solved there.

### Unchanged

`<leader>tn`, `<leader>tl`, `<leader>tL`, `<leader>tt`, `<leader>tr`,
`<leader>tg`, `<C-;>c`.

## `:TermNew`

Keeps its current shape -- ask for a tag, let the tag's template supply `cmd`,
name plain shells after the shell. Two changes: the chosen tag is also recorded
as `template` when it has a recipe, and the terminal is saved on creation
through `state.save` rather than `labels.save`.

## Migration

`ergoterm-labels.json` is deleted, not imported. It is global and holds exactly
the two entries that prompted this work; importing it would resurrect
`drf-spectacular` into whichever project happens to be opened next. `labels.lua`
is deleted with it, and its two call sites in `relabel.lua` move to `state.save`.

## Error handling

Restore is best-effort and never blocks startup. A missing file, unreadable
file, or malformed JSON yields an empty restore and a session with no
terminals, matching what `labels.restore` already does. A save that fails to
write is swallowed rather than blocking `:q`.

A record whose `template` names a recipe that no longer exists restores as a
plain shell with its saved `cmd`, name and tags intact. Losing `meta` is a
smaller failure than dropping the terminal.

## Testing

There is no test runner in this config. `state.lua`'s pure functions -- project
key, record-to-settings mapping, merge, prune -- take injectable input and are
exercised by a headless `nvim --headless -l` script:

- Round-trip: a table of records encodes and decodes unchanged.
- Isolation: saving project A leaves project B's key byte-identical.
- Prune: a key naming a nonexistent directory is dropped; a live one is kept.
- Corrupt input: malformed JSON and a JSON array both yield an empty restore
  rather than an error.
- Merge: a record with `template = "claude"` and `cmd = "claude --model opus"`
  produces settings carrying both `meta.claude` and the opus command.
- Missing template: a record naming an unknown template still produces usable
  settings.

Verified by hand in a live session, because they need a running terminal:
restart restores names and tags; `<leader>tc` creates a runner in an empty
project and toggles the existing one afterwards; `<C-x>` removes a terminal and
it stays gone across a restart; a second project does not see the first's
terminals; a subdirectory of a repo sees the repo's terminals.

## Out of scope

- Scrollback and session history. A restored runner is a fresh `claude`
  session; `--continue` is a `cmd` choice, not something state can restore.
- Restoring which terminal was open, or the pane's occupant.
- Auto-starting anything at nvim startup.
- Sharing state between machines.

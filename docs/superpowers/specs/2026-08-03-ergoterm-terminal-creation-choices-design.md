# ergoterm terminal creation choices

Replace the tag float on `<leader>tn` with a three-choice prompt, so the two
terminals actually created day to day take one keystroke and the general case
stays available behind the third row.

## Problem

`<leader>tn` opens a float asking "How do you want to tag this:", listing every
tag in use plus a row for inventing one. Every creation therefore costs the same
effort, whether you want the thing you make ten times a day or something novel.

The two common cases are a Claude runner and a plain shell. Neither has a
shortcut, and neither gets a useful name: the claude template names every runner
`claude (sonnet)`, and shells are named `zsh`, `zsh-1`, `zsh-2` off the shell
basename.

## Approach

**The tag decides what runs.** That rule already exists in this config -- a tag
with a template entry supplies the command, anything else is a plain shell --
and the three choices are built on top of it rather than beside it:

| Choice | Tag | Command | Name | Prompts |
| --- | --- | --- | --- | --- |
| 1. claude runner | `claude` | claude template | `claude-{N}` | none |
| 2. zsh (tag: term) | `term` | shell | `zsh-{N}` | none |
| 3. zsh (choose a tag) | chosen | tag's template, else shell | prompted | tag, then name |

Choices 1 and 2 are shortcuts that skip the asking. Choice 3 is the general
path, and because the tag still decides the command, choosing tag `claude` there
yields a real runner -- `meta.claude`, `template = "claude"` -- identical to
choice 1 except that you named it.

## The choice float

A float in the same style as `relabel.pick_tag`: fzf-lua, numbered rows, header
text through `fzf_opts`, `esc`/`ctrl-c` claimed so a dismissal reaches a
callback rather than being swallowed.

```
How do you want to create this terminal:
1. claude runner
2. zsh (tag: term)
3. zsh (choose a tag)
```

The rows are static -- unlike `pick_tag`, they do not depend on which terminals
exist. Row 1 is offered whether or not the project already has runners; nothing
about a second runner is a mistake.

## Choice 3

1. **Tag picker.** Existing tags, with `Create tag` as the **first** row.
2. **Create tag prompt**, only when that first row is chosen.
3. **Name prompt**, pre-filled with the default name for the resolved tag:
   `claude-{N}` when the tag has a template, `zsh-{N}` otherwise.

Submitting the name prompt unchanged is the common case, so the default has to
be the name you would have got anyway.

## Naming

`next_shell_name()` generalises to `next_name(base)`: the lowest free
`base-{N}` counting from 1.

- Numbering always applies. The first runner is `claude-1`, not `claude`.
- Gaps are refilled. With `claude-1` and `claude-2`, deleting `claude-1` frees
  that slot and the next runner takes it back.
- The base comes from the template's new `name_base` field (`"claude"` for the
  claude template), falling back to the shell's basename for a plain shell.

Gap-filling rather than a monotonic counter: a counter would have to be
persisted per project to survive a restart, and a counter that resets produces
collisions, which ergoterm resolves by silently appending `-2`.

The scan must run against the live collection *before* the terminal is built.
Once it exists it is in the collection under its own name and would collide with
itself.

### Consequence for the claude template

`templates.claude.settings.name = "claude (sonnet)"` is removed and replaced by
`name_base = "claude"` on the template itself, beside `cmd`. It sits outside
`settings` because it is not a terminal setting -- it is an input to naming.

Saved names still win on restore: `state.settings_for` assigns
`settings.name = record.name` after merging the template, so terminals already
named keep their names. Only newly created runners are affected.

`<leader>tc`'s build-on-demand path uses `next_name` too, so a runner born from
the toggle and one born from the picker are named the same way.

## Cancelling

Dismissing anything aborts the whole creation: the choice float, the tag picker,
the create-tag prompt, and the name prompt. Nothing is constructed until the
final step, so an abort never leaves a terminal behind and there is nothing to
clean up.

This differs from `pick_tag`'s current behaviour on the create-tag prompt, which
reopens the tag list rather than cancelling -- deliberate for retagging, where
the user asked to pick a tag and changing their mind about inventing one should
not throw that away. Here the user asked to create a terminal, and backing out
of the tag means backing out of the terminal.

## Changes to `pick_tag`

Two explicit options, both defaulting to today's behaviour so `<leader>tg`
retag and `<leader>tt` browse are untouched:

- `create_first` -- put the create row first and label it `Create tag`
  (currently last, labelled `choose your tag`).
- `cancel_on_empty_tag` -- when the new-tag prompt is dismissed or submitted
  blank, call `on_cancel` instead of reopening the list.

The create row keeps its position in the retag float. The two floats reading
differently is accepted: they are different questions, and moving retag's row
is a change nobody asked for.

## `:TermNew`

The command keeps its shape and gains the new float in place of the old one, so
`<leader>tn` (a thin `<Cmd>TermNew<CR>`) and a typed `:TermNew` behave alike.

`:TermNew tags=foo` still bypasses the float entirely -- the argument answers
the question. It also still bypasses templates, so `:TermNew tags=claude`
produces a shell tagged `claude` rather than a runner. Pre-existing behaviour,
out of scope here, and already commented in the code.

`:TermNew cmd=...` continues to win over any template command.

## Error handling

An unknown template name on the resolved tag yields a plain shell with that tag,
matching how `state.settings_for` already degrades. A blank name submitted at
the name prompt aborts rather than falling back to the default -- blank is
indistinguishable from a dismissal through `vim.ui.input`, and treating the two
alike keeps the cancel rule uniform.

## Testing

Headless, via the existing `tests/harness.lua`:

- `next_name` returns `base-1` against an empty collection, `base-2` when
  `base-1` is taken, and refills `base-1` when only `base-2` is taken. Takes the
  set of existing names as an injectable argument so it runs with no plugin.
- The default-name computation picks the template's `name_base` for a templated
  tag and the shell basename otherwise.
- The choice rows build as the three expected strings.

Interactive, by hand -- these need real keystrokes through fzf-lua and
`vim.ui.input`:

- Each of the three choices creates a terminal with the right tag, command and
  name.
- Choice 3 with tag `claude` produces a runner that `<leader>tl` lists.
- Esc at each of the four steps leaves no terminal behind.
- `<leader>tg` retag still shows its create row last and still reopens the list
  when the new-tag prompt is dismissed.

## Out of scope

- Changing `<leader>tc`, beyond having it use `next_name`.
- Moving the retag float's create row.
- Templates beyond `claude`.
- Making `:TermNew tags=` respect templates.

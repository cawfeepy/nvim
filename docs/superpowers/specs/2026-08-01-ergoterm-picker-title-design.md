# ergoterm: name the list on the picker's left column

Date: 2026-08-01
Status: approved, not yet implemented

## Problem

Every terminal picker identifies itself through the fzf prompt string:
`<leader>tl` shows "Select Claude runner", `<leader>tL` shows "All terminals",
`<leader>tt` shows "Terminals tagged X". The prompt sits on the query line,
where it competes with what the user is typing, and it reads as a sentence
rather than a label.

Meanwhile the right column already has the pattern we want. ergoterm's fzf-lua
previewer sets a border title on the preview window — `drf-serializer (right)`
— naming what you are looking at, out of the way of the interaction
(`p_fzf_lua.lua:56`).

The left column should do the same: a border title naming the list, freeing the
prompt to describe what Enter will do.

## Decisions

| Decision | Choice | Why |
| --- | --- | --- |
| Where the label goes | Border title on the fzf list window | Matches the preview title on the right; off the query line |
| `<leader>tl`'s title | `tag:claude` | Consistent with the `tag:` scheme `<leader>tt` uses, even though the filter is `meta.claude` (see Known inaccuracy) |
| Title vs. prompt | Title = what is in the list; prompt = what Enter does | Two different questions, previously collapsed into one string |
| Scope | All terminal pickers | A picker that looks different depending on how it was opened is harder to read, not easier |
| How the title is injected | Per-call `picker` override | `select.lua:22` is a documented seam; no monkeypatching, no fork |
| Tag-chooser float | Unchanged | Different float, no preview, and its `--header` approach is load-bearing (see Non-goals) |

## Mechanism

`ergoterm.select(defaults)` passes `defaults.picker` through to
`select.lua:22`, which prefers it over `config.build_picker(config)`. A picker
is structurally just a table with `select(terminals, prompt, callbacks)`.

So a wrapper can reproduce `p_fzf_lua.select` (lines 105-114) and append
`winopts`. fzf-lua applies `winopts.title` and `winopts.title_pos` to the fzf
list window via `update_main_title` (`win.lua:1691-1699`), which is a wholly
separate window from the one `update_preview_title` targets — confirmed, this is
the left column and not the preview.

### New file: `lua/plugins/ergoterm/picker.lua`

```lua
function M.titled(title)
  return {
    select = function(terminals, prompt, callbacks)
      local fzf = require("ergoterm.pickers.p_fzf_lua")
      require("fzf-lua").fzf_exec(fzf.get_options(terminals), {
        prompt = prompt,
        actions = fzf.get_actions(callbacks),
        previewer = fzf.previewer,
        winopts = { title = " " .. title .. " ", title_pos = "left" },
      })
    end,
  }
end
```

`get_options` also builds the display-name-to-terminal mapping the actions and
previewer read back (`p_fzf_lua.lua:78`), so it must be called, and called
first — same ordering as upstream.

### Call sites

Each passes `picker = picker.titled(...)`. `open_picker` is untouched: it
re-runs `build` per open so a retagged terminal lands in the right list, and
that re-run recomputes the title too, which `<leader>tt` needs.

| Map | Title | Prompt |
| --- | --- | --- |
| `<leader>tl` | `tag:claude` | `> ` |
| `<leader>tL` | `all terminals` | `> ` |
| `<leader>tt` | `tag:<chosen>` | `> ` |
| `<leader>tr` | `all terminals` | `Rename> ` |
| `<leader>tg` | `all terminals` | `Set tag> ` |
| `<leader>tf` | `tag:claude` | `Send file> ` |
| `<leader>ts` (normal) | `tag:claude` | `Send line> ` |
| `<leader>ts` (visual) | `tag:claude` | `Send selection> ` |

Two details that constrain the implementation:

- Browse pickers cannot simply omit `prompt`. `select.lua:21` substitutes
  `"Please select a terminal"` when it is nil, so `"> "` has to be passed
  explicitly.
- `<leader>tf` and `<leader>ts` go through `select_started`, not `select`, but
  it forwards `picker` to `select` (`select.lua:53`), so they need no special
  handling.

## Known inaccuracy

`<leader>tl` filters on `meta.claude`, not on tags — deliberately, so that
retagging a runner does not drop it out of the send maps (`init.lua:243-252`).
A runner retagged to `work` therefore still appears under a title reading
`tag:claude`.

This was raised and accepted: the `tag:` prefix keeps `<leader>tl` and
`<leader>tt` reading as one scheme, and the edge case is rare and harmless.
Recorded here so a future reader does not "fix" the title into a lie about the
filter, or the filter into a lie about the runners.

## Non-goals

- **The tag-chooser float** (`relabel.pick_tag`) keeps its `--header` label.
  It has no previewer, and its use of `fzf_opts["--header"]` rather than
  `opts.header` is deliberate and documented at `relabel.lua:73-86`. Converting
  it is a separate change.
- **No new keymaps, no change to which terminals any list contains.** This is
  presentation only.
- **Picker-agnostic titling.** `winopts` is an fzf-lua concept; a telescope
  picker would need a different mechanism. The config pins fzf-lua explicitly
  (`init.lua:52-55`), so the wrapper targets it directly.

## Risks

`require("ergoterm.pickers.p_fzf_lua")` is an internal path, not part of the
`ergoterm` public module. A plugin restructure could move it. The blast radius
is one file and the failure is loud (a `require` error on first picker open),
so this is accepted rather than mitigated.

## Testing

Manual, in nvim — this is border-title rendering, which has no meaningful
automated surface:

1. `<leader>tl` with two runners live: title reads `tag:claude`, prompt is bare.
2. `<leader>tL`: title reads `all terminals`, and a terminal whose tag was
   removed still appears.
3. `<leader>tt`, choose a tag: title reads `tag:<that tag>`. Choose a different
   tag: title updates.
4. `<leader>tr` with no focused terminal: title `all terminals`, prompt
   `Rename> `. Esc backs out and re-opens the list with the title intact.
5. `<leader>tf` with two runners started: title `tag:claude`, prompt
   `Send file> `. With one runner started, no picker opens at all.
6. Preview title on the right still reads `<name> (<layout>)` in every case.

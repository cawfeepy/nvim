# ergoterm: right-pane toggle

One keymap that shows or hides the right-hand terminal pane, bringing back
whichever terminal you were last in.

## Why

Every terminal in this config lands in the same right-hand split:
`terminal_defaults` sets `layout = "right"` with `exclusive_layout = true`, so
at most one terminal holds that pane and opening another displaces it. What is
missing is a way to address the *pane* rather than a terminal.

`<leader>tc` toggles one specific runner (sonnet). The pickers under
`<leader>tl`/`<leader>tL`/`<leader>tt` all make you choose. Neither answers
"put the terminal back" or "get it off my screen", which is the common case.

## Behaviour

Bound to `<C-;>c` in normal mode and terminal mode.

| State | Result |
| --- | --- |
| A terminal is open in the right pane | Close it, wherever the cursor is |
| No terminal in the right pane, and there is a last-focused one | Open it right, focus it |
| No terminal in the right pane, and no last-focused one | Open the all-terminals picker |

A pure on/off toggle: when the pane is open and the cursor is in the editor,
the key hides the pane rather than jumping into it. This is deliberate — the
key is about the pane's visibility, and `<C-l>` already moves into it.

The cursor lands in terminal mode every time, and this keymap adds no mode
handling to make that happen. `terminal_defaults` sets `persist_mode = false`
with `start_in_insert = true`, so entering the buffer re-runs `start_in_insert`
rather than replaying a saved mode. Forcing the mode here would be redundant
with that setting and would quietly outlive a decision to change it.

## Design

### `lua/plugins/ergoterm/pane.lua` (new)

Owns the pane, which is not any one terminal's property and so does not belong
on a terminal.

- `occupant()` — the terminal currently holding the right pane, via
  `ergoterm.find`. Must test `is_open()` *before* layout: `_state.layout` is
  seeded from the declared `layout` at construction, so a terminal that has
  never been opened already reads `"right"`. `exclusive_layout` guarantees at
  most one match, so taking the first is not a truncated list.
- `last_used()` — `collection`'s own `last_focused`, screened through
  `is_cleaned_up()`. No `is_open()` guard, unlike `current_terminal()` in
  `init.lua`: reopening something closed is the entire point.
- `show(term)` — `term:focus("right")`. Always `"right"`, never the terminal's
  own layout, so a terminal last opened as a float comes back docked into the
  pane this keymap is named for.
- `toggle()` — the table above.
- `setup({ on_empty })` — the fallback is injected rather than built here.
  `init.lua` owns the picker plumbing (`open_picker`, `reopen_picker`), and
  duplicating it would give this module a second, competing reopen handle.

### `lua/plugins/ergoterm/window.lua`

Add a buffer-local terminal-mode map for `<C-;>c` alongside the existing
`<C-;><C-;>` and `<C-;>r`, so the pane can be dismissed without first leaving
the program. From terminal mode the pane is open by definition, so this map
only ever takes the close path.

`<C-;>` is already a shared prefix there, so this adds no new `timeoutlen`
cost. It carries the same CSI-u requirement as the existing `<C-;>` maps — see
the extended-keys block in `~/.tmux.conf.local`.

### `lua/plugins/ergoterm/init.lua`

Register the normal-mode half of `<C-;>c`, and call `pane.setup` with an
`on_empty` that opens `get_all()` under `picker.grouped("all terminals")` — the
same grouped rows as `<leader>tL`, which earn their tag prefix here for the
same reason: the list spans tags. Its `default` callback routes through
`pane.show`, so a terminal picked from the fallback lands in the right pane
like every other path through this keymap.

The fallback list is never empty in practice — the sonnet and opus runners are
declared at startup — so it always has rows to show.

## Out of scope

- Changing what `<leader>tc` does.
- Any handling for layouts other than `"right"`.
- Any mode handling of this keymap's own.

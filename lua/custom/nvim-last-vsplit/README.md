# nvim‑last‑vsplit

This Neovim plugin provides a simple command and key‑mapping that
automatically remembers the last file you edited in a vertical split and
reopens it on demand.  It is useful when you frequently jump between a
primary window and a secondary, temporary split.  Instead of opening a
fresh buffer every time, `<C‑V>` will recall the most recently edited
file in your split and restore it for you.

## Features

* Creates a vertical split when none is present.
* Remembers the last file edited in the split and reopens it when you
  press the mapping again.
* If the split is still open, the mapping jumps back to that split and
  re‑edits the stored file instead of creating a new split.
* Tracks file changes only in the split created by this plugin; editing
  files in other windows does not override the stored value.
* Exposes a `setup()` function for custom configuration.

## Installation

Use your favourite plugin manager to install the plugin.  For example
with [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  'yourname/nvim-last-vsplit',
  config = function()
    require('last_vsplit').setup({
      key = '<C-V>', -- change this if <C-V> is bound elsewhere
    })
  end,
}
```

Alternatively, copy the `lua/last_vsplit` directory into your
`~/.config/nvim/lua/` directory and call `require('last_vsplit').setup()`
from your `init.lua`:

```lua
require('last_vsplit').setup()
```

The plugin installs itself automatically when placed in the `plugin/`
directory.  The default mapping uses `<C-V>` in normal mode.  You can
override this in the call to `setup()`.

## Usage

1. Open a file in the main window.
2. Press `<C‑V>` to create a vertical split.  The split is initially
   empty, so open any file you wish—this will become the "last file"
   associated with the split.
3. Close the split at any time with `:q`.
4. Press `<C‑V>` again.  If the split has been closed, it will be
   reopened and automatically load the file you edited last in that
   split.  If the split is still open, Neovim jumps back into it and
   reloads the remembered file.

> **Note:** The split created by this plugin is tracked by its window ID.
> If you open additional splits manually, they will not affect the
> plugin’s memory.  Only buffers entered within the tracked split will
> update the stored file name.

## How it works

The plugin uses Neovim’s API to remember which window was created via
the plugin’s mapping.  It registers an autocommand on `BufEnter` to
record the file name of any buffer entered in the tracked split.  When
you trigger the mapping again, it checks whether the split still exists:

* **No split exists** — A new vertical split is opened using
  `:vsplit`.  If a last file is known, it is supplied as an argument to
  `:vsplit`.  Otherwise, an empty split is created and the user can
  choose a file manually.  The new window ID is recorded.
* **Split exists** — Neovim jumps to the existing split and runs
  `:edit` on the stored file.

The mapping also updates the "alternate file" name in the original
window.  This behaviour is identical to running `:vsplit` manually,
which Neovim’s documentation describes as splitting vertically and
starting to edit a file【718494099046564†L155-L166】.

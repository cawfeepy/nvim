# Neovim Configuration

Personal Neovim configuration built on **[LazyVim](https://www.lazyvim.org/)** (managed by [lazy.nvim](https://github.com/folke/lazy.nvim)).

- **Leader key:** `<Space>`
- **Which-key timeout:** `timeoutlen = 625` ms
- **Autoformat:** disabled globally (`vim.g.autoformat = false`) — format on demand with `<leader>cf`

This README is a cheatsheet of the custom keymaps, plugins, and notable options in this config. Standard LazyVim/Neovim defaults still apply on top of everything listed here.

---

## Keymaps

> Modes: `n` normal · `i` insert · `x` visual · `o` operator-pending · `c` command-line

### Editing / Insert mode

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `i` | Insert — but auto-indents (`"_cc`) when the current line is blank |
| `n` | `a` | Append — but auto-indents when the current line is blank |
| `i` | `kj` | Exit insert mode (`<Esc>`) |
| `i` | `<C-l>` | Jump to end of line (`<C-o>A`) |
| `i` | `<C-U>` | Uppercase the current word |
| `i` | `<C-k>` | Toggle the custom signature-help popup |

### Motion

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `<leader>j` | Go to first non-blank char (`^`) |
| `n` | `<leader>k` | Go to end of line (`$`) |
| `n` `x` `o` | `,` | Flash jump |
| `o` | `r` | Flash remote |
| `o` `x` | `R` | Flash treesitter search |
| `c` | `<C-s>` | Toggle Flash while searching |
| `n` | `[c` | Jump to the treesitter context (enclosing scope) |

### Windows & splits

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `<C-Enter>` | Horizontal split |
| `n` | `<C-'>` | Vertical split |
| `n` | `<C-c>` | Close window |
| `n` | `<leader>'` / `<leader>;` | Increase / decrease width (side-aware) |
| `n` | `<C-]>` / `<C-[>` | Increase / decrease height (side-aware) |
| `n` | `<leader><leader>` | Pick / jump to a window (nvim-window) |
| `n` | `]w` / `[w` | Next / previous open window (edgy) |
| `n` | `]W` / `[W` | Next / previous loaded window (edgy) |

### Tabs

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `<leader>ta` | New tab |
| `n` | `<leader>tc` | Close tab |
| `n` | `<leader>to` | Close all other tabs |
| `n` | `<leader>tn` / `<leader>tp` | Next / previous tab |
| `n` | `<leader>tmp` / `<leader>tmn` | Move tab left / right |

### Files, search & explorer

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `<leader>fs` | Smart find files (Snacks picker) |
| `n` | `<leader><space>` | Find files, prioritising the current directory |
| `n` | `<leader>3` | Focus the Neo-tree file explorer |
| `n` | `<leader>yp` | Copy the current file's relative path to the clipboard |
| `n` | `<leader>fl` | Open Legendary (command / keymap palette) |

### Project navigation — TS/React (nvim-quick-switcher)

Jump between related files in the same directory:

| Mode | Key | Target |
| --- | --- | --- |
| `n` | `<leader>oc` | Component (`*.tsx`) |
| `n` | `<leader>oS` | Styles (`*.css` / `*.scss` / `*.sass`) |
| `n` | `<leader>orm` | Model / types (`*model.ts`, `*types.ts`) |
| `n` | `<leader>ot` | Test / spec |
| `n` | `<leader>os` | Story |

### Harpoon (quick file marks)

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `<leader>hh` | Toggle the quick menu |
| `n` | `<leader>ha` | Add current file |
| `n` | `<leader>hn` / `<leader>hp` | Navigate to next / previous mark |

### LSP (buffer-local, active when a language server attaches)

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `gd` | Go to definition (custom: ignores `.d.ts` when a real source exists) |
| `n` | `gD` | Go to declaration |
| `n` | `K` | Hover documentation |
| `n` | `gr` | References (Telescope) |
| `n` | `gi` | Implementation |
| `n` | `ga` | Code action |
| `n` | `gR` | Rename symbol |
| `n` | `gl` | Open diagnostic float |
| `n` | `]d` / `[d` | Next / previous diagnostic |
| `n` | `gp` | Preview definition in a floating window (goto-preview) |
| `n` | `q` | Close all goto-preview windows |
| `n` | `<leader>cf` | Format buffer (conform) |
| `n` | `<leader>dd` | Toggle diagnostics on/off |
| `n` | `<leader>O` | Toggle the symbol Outline |
| `n` | `<leader>q` | Quit window (`:q`) |
| `n` | `<Esc>` | Clear search highlight |

### Terminal & REPL (neaterm)

| Mode | Key | Action |
| --- | --- | --- |
| `n` | `<C-\>` | Toggle terminal |
| `n` | `<leader>th` / `<leader>tv` / `<leader>tf` | New horizontal / vertical / floating terminal |
| `n` | `<C-L>` / `<C-H>` | Next / previous terminal |
| `n` | `<leader>tb` | Focus the terminal bar |
| `n` | `<leader>rt` | Toggle REPL |
| `n` | `<leader>rl` / `<leader>rs` / `<leader>rb` | Send line / selection / buffer to REPL |
| `n` | `<leader>rc` / `<leader>rh` | Clear REPL / show history |
| `n` | `<leader>rv` / `<leader>rR` | Show variables / restart REPL |

> ⚠️ **`<leader>tc`** is bound both to *close tab* (global) and *close terminal* (neaterm's own config). Whichever loads applies in context — rebind one if the overlap gets in your way.

---

## Plugins

### Core
- **[folke/lazy.nvim](https://github.com/folke/lazy.nvim)** — plugin manager
- **[LazyVim/LazyVim](https://github.com/LazyVim/LazyVim)** — base distribution / sensible defaults

### LSP
- **[neovim/nvim-lspconfig](https://github.com/neovim/nvim-lspconfig)** — native LSP client configuration
- **[mason.nvim](https://github.com/mason-org/mason.nvim)** + **[mason-lspconfig.nvim](https://github.com/mason-org/mason-lspconfig.nvim)** — install & wire up language servers

Configured servers: `lua_ls`, `ts_ls`, `basedpyright`, `cssmodules_ls`, `tailwindcss`, `css_variables`.

### Completion & snippets
- **[saghen/blink.cmp](https://github.com/saghen/blink.cmp)** — completion engine (sources: LSP, path, buffer, snippets; suppressed inside comments)
- **[garymjr/nvim-snippets](https://github.com/garymjr/nvim-snippets)** — native snippet expansion

### Treesitter
- **[nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter)** — parsing & highlighting (custom TSX/JSX indentation)
- **[nvim-treesitter-textobjects](https://github.com/nvim-treesitter/nvim-treesitter-textobjects)** — syntax-aware text objects
- **[nvim-treesitter-context](https://github.com/nvim-treesitter/nvim-treesitter-context)** — sticky scope header
- **[windwp/nvim-ts-autotag](https://github.com/windwp/nvim-ts-autotag)** — auto close/rename HTML/JSX tags

### Finding & exploring
- **[nvim-telescope/telescope.nvim](https://github.com/nvim-telescope/telescope.nvim)** — fuzzy finder
- **[nvim-neo-tree/neo-tree.nvim](https://github.com/nvim-neo-tree/neo-tree.nvim)** — file explorer sidebar
- **[folke/snacks.nvim](https://github.com/folke/snacks.nvim)** — QoL collection (pickers, indent guides, etc.)

### Motion & navigation
- **[folke/flash.nvim](https://github.com/folke/flash.nvim)** — label-based jumps
- **[ThePrimeagen/harpoon](https://github.com/ThePrimeagen/harpoon)** — quick file marks
- **[yorickpeterse/nvim-window](https://github.com/yorickpeterse/nvim-window)** — jump-to-window picker
- **[Everduin94/nvim-quick-switcher](https://github.com/Everduin94/nvim-quick-switcher)** — related-file switching
- **[folke/edgy.nvim](https://github.com/folke/edgy.nvim)** — sidebar / panel layout management

### Editing
- **[nvim-mini/mini.surround](https://github.com/nvim-mini/mini.nvim)** — add/change/delete surrounding pairs
- **[windwp/nvim-autopairs](https://github.com/windwp/nvim-autopairs)** — auto-insert matching pairs

### Formatting
- **[stevearc/conform.nvim](https://github.com/stevearc/conform.nvim)** — formatter runner (Python → `ruff_format`)
- **[MunifTanjim/prettier.nvim](https://github.com/MunifTanjim/prettier.nvim)** — Prettier integration

### UI & diagnostics
- **[folke/noice.nvim](https://github.com/folke/noice.nvim)** — cmdline / message / popup UI
- **[hedyhli/outline.nvim](https://github.com/hedyhli/outline.nvim)** — symbol outline
- **[rmagatti/goto-preview](https://github.com/rmagatti/goto-preview)** — floating definition previews
- **[OXY2DEV/markview.nvim](https://github.com/OXY2DEV/markview.nvim)** — in-buffer Markdown rendering
- **[shortcuts/no-neck-pain.nvim](https://github.com/shortcuts/no-neck-pain.nvim)** — centered, padded editing

### Terminal
- **[Dan7h3x/neaterm.nvim](https://github.com/Dan7h3x/neaterm.nvim)** — terminals + REPL integration

### Themes
- **[rose-pine/neovim](https://github.com/rose-pine/neovim)** and several others (see `lua/plugins/themes.lua`)
- **[zaldih/themery.nvim](https://github.com/zaldih/themery.nvim)** — live theme switcher
- **[xiyaowong/transparent.nvim](https://github.com/xiyaowong/transparent.nvim)** — transparent background

### Quality of life
- **[mrjones2014/legendary.nvim](https://github.com/mrjones2014/legendary.nvim)** — keymap / command palette
- **[Pocco81/auto-save.nvim](https://github.com/Pocco81/auto-save.nvim)** — automatic buffer saving

---

## Notable options

Set in `lua/config/options.lua`:

| Option | Value | Notes |
| --- | --- | --- |
| `autoformat` | `false` | No format-on-save; use `<leader>cf` |
| `showtabline` | `2` | Always show the tabline |
| `termguicolors` | `true` | 24-bit true color |
| `wrap` / `breakindent` / `linebreak` | `true` | Soft-wrap long lines at word boundaries, keeping indent |
| `swapfile` | `false` | No swap files |
| `clipboard` | `unnamedplus` | Use the system clipboard |
| `list` + `listchars` | `» · ␣` | Show tabs, trailing spaces, and non-breaking spaces |

---

## Layout

```
~/.config/nvim
├── init.lua                  # entry point
├── lua/config/
│   ├── lazy.lua              # lazy.nvim bootstrap
│   ├── options.lua           # editor options
│   ├── keymaps.lua           # global keymaps
│   ├── autocmds.lua          # autocommands
│   ├── closest.lua           # "find files near cwd" helper
│   └── signature-help.lua    # custom signature-help popup
└── lua/plugins/*.lua         # one spec per plugin
```

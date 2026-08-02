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

    -- Shared settings for every Claude runner. `tags` here is only the
    -- initial label; `meta.claude` is what claudes() actually filters on.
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
        claude = true,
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

    vim.api.nvim_create_autocmd("VimLeavePre", {
      desc = "Persist ergoterm names and tags",
      callback = labels.save,
    })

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

    -- Act on the terminal under the cursor when there is one, otherwise ask.
    -- ergoterm.select short-circuits the picker when a single terminal matches
    -- and there is exactly one callback named `default`, so a lone terminal
    -- goes straight through without a list.
    --
    -- `fn` receives an on_cancel only when a picker was actually opened.
    -- reopen_picker is long-lived -- it holds whichever list was opened last,
    -- from any keymap -- so handing it to the focused path would make Esc pop
    -- open an unrelated picker from minutes ago instead of simply backing out.
    local function with_terminal(prompt, fn)
      local focused = ergoterm.get_focused()
      if focused then
        return fn(focused, nil)
      end
      open_picker(function()
        return {
          terminals = ergoterm.get_all(),
          prompt = prompt,
          callbacks = {
            default = {
              fn = function(term)
                fn(term, reopen)
              end,
              desc = "Select",
            },
          },
        }
      end)
    end

    map("n", "<leader>tr", function()
      with_terminal("Rename which terminal?", function(term, on_cancel)
        relabel.rename(term, { on_cancel = on_cancel })
      end)
    end, { desc = "Rename terminal" })

    map("n", "<leader>tg", function()
      with_terminal("Tag which terminal?", function(term, on_cancel)
        relabel.retag(term, { on_cancel = on_cancel })
      end)
    end, { desc = "Tag terminal" })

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

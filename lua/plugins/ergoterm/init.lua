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
    local pane = require("plugins.ergoterm.pane")
    local picker = require("plugins.ergoterm.picker")
    local float = require("plugins.ergoterm.float")
    local naming = require("plugins.ergoterm.naming")
    local relabel = require("plugins.ergoterm.relabel")
    local state = require("plugins.ergoterm.state")
    local templates = require("plugins.ergoterm.templates")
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
        -- Entering a terminal always means typing in it, so focus lands in
        -- terminal mode every time -- including after a trip through normal
        -- mode to scroll, and after a prompt steals focus and hands it back.
        --
        -- These two settings are the whole of that behaviour and only work
        -- together: persist_mode saves the mode on WinLeave and replays it on
        -- BufEnter, so with it on, one <C-;><C-;> to scroll makes every later
        -- focus land in normal mode until something types again. Off, BufEnter
        -- re-runs start_in_insert instead. start_in_insert is already ergoterm's
        -- default; it is pinned here because the behaviour above depends on it.
        persist_mode = false,
        start_in_insert = true,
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
          ["<C-x>"] = {
            fn = function(term)
              -- Both paths put the list back: after a delete because the list
              -- is now one row shorter and you may want to delete another,
              -- after a cancel because nothing happened.
              relabel.remove(term, { on_cancel = reopen, on_done = reopen })
            end,
            desc = "Delete terminal",
          },
        },
      },
    })

    -- Rebuild whatever this project had last time: names, tags, and the command
    -- each terminal would run. Synchronous here, before any keymap can fire, so
    -- the first picker list is already correct.
    --
    -- Nothing is declared unconditionally any more. A project you have never
    -- opened starts with no terminals at all, and <leader>tc below builds one
    -- on demand.
    state.restore()

    -- ergoterm registers :TermNew during setup() as a thin wrapper over
    -- commands.new. Re-register it to ask for a tag *before* building
    -- anything, reusing ergoterm's own completion function so
    -- `:TermNew cmd=... layout=...` keeps completing.
    --
    -- The plugin's `on_create` setting would be the obvious hook, but it is
    -- listed in the allowed settings and never called from anywhere -- and it
    -- would fire too late regardless, since the tag now decides the command.

    vim.api.nvim_create_user_command("TermNew", function(opts)
      local commandline = require("ergoterm.commandline")
      local parsed = commandline.parse(opts.args)

      -- An explicit `cmd=` means the user named the thing themselves; let
      -- ergoterm name it after that command rather than numbering it as a
      -- shell. A template's command does not count -- a runner still gets
      -- its numbered claude-{N}.
      --
      -- An explicit `name=` is likewise the user's own answer, and returning
      -- nil here is what stops `finish` computing over the top of it.
      local function name_for(template)
        if parsed.cmd or parsed.name then
          return nil
        end
        return naming.next_for(template)
      end

      -- `name`, `tags` and `meta` are applied after construction rather than
      -- through the argument string, which is split on spaces and would mangle
      -- a multi-word tag. Only `cmd` has to be passed at build time.
      --
      -- The template's full settings are applied, not just its meta: a runner
      -- created here has to come out identical to the same runner rebuilt by
      -- state.restore(), or it would quietly lose sticky/watch_files until the
      -- next restart. `template.settings` holds nothing immutable, so it is
      -- safe to pass to update().
      local function finish(term, name, tag, template)
        if not term then
          return nil
        end
        local settings = vim.deepcopy(template and template.settings or {})
        if name then
          settings.name = name
        end
        if tag then
          settings.tags = { tag }
        end
        if settings.meta then
          settings.meta = vim.tbl_extend("force", term.meta or {}, settings.meta)
        end
        term:update(settings)
        state.save()
        return term
      end

      -- Everything the three choices have in common: let the tag's template
      -- supply the command, settle the name, build, label, save, focus.
      --
      -- `name = nil` means "compute the default for this tag"; choice 3
      -- passes the name the user typed.
      local function build(tag, name)
        local template = templates.get(tag)
        local args = opts.args
        -- An explicit `cmd=` always wins; a template only fills the gap.
        -- Appending is safe because the value is ours, not user input --
        -- a tag with a space in it would otherwise break arg parsing.
        if template and not parsed.cmd then
          args = args .. ' cmd="' .. template.cmd .. '"'
        end
        -- Resolved before the terminal is built, not as a sibling argument to
        -- commands.new: construction registers the terminal in the collection,
        -- and naming.next_for scans that collection. Argument evaluation order
        -- would otherwise let the new terminal be counted against itself.
        local resolved = name or name_for(template)
        local term = finish(require("ergoterm.commands").new(args), resolved, tag, template)
        if not term then
          return
        end
        -- fzf-lua restores the pre-picker window after the action returns,
        -- which lands after commands.new focused us. Re-assert it.
        vim.schedule(function()
          term:focus()
        end)
      end

      -- `:TermNew tags=foo` already answers the question, so build it now.
      -- commands.new has applied the tags; only the name is left to settle.
      --
      -- This bypasses templates entirely -- `finish` is called with
      -- `template = nil` -- so `:TermNew tags=claude` builds a plain shell
      -- tagged "claude", not a Claude runner: no `cmd`, no `meta.claude`, no
      -- `meta.template`. It saves and restores as that same plain shell.
      -- Pre-existing behavior, not a regression from this branch; left as is.
      if parsed.tags and #parsed.tags > 0 then
        local resolved = name_for(nil)
        return finish(require("ergoterm.commands").new(opts.args), resolved, nil, nil)
      end

      -- The three ways a terminal actually gets made. Rows 1 and 2 are
      -- shortcuts: they answer the tag question and the name question in one
      -- keystroke. Row 3 is the general path -- and because the tag decides
      -- the command there too, choosing "claude" from it yields a real
      -- runner, not a shell wearing the label.
      --
      -- No on_cancel anywhere in this flow: nothing is built until the last
      -- step, so backing out of any prompt simply leaves no terminal behind.
      float.choose({
        header = "How do you want to create this terminal:",
        items = float.creation_items(),
        on_choose = function(choice)
          if choice ~= "ask" then
            return build(choice, nil)
          end
          -- Schedule so the choice float is torn down before the tag float
          -- opens; stacking two fzf-lua windows in one tick misbehaves.
          vim.schedule(function()
            relabel.pick_tag({
              header = "Tag for this terminal:",
              allow_create = true,
              create_first = true,
              cancel_on_empty_tag = true,
              on_choose = function(tag)
                -- Scheduled to ensure the preceding float (tag picker or create
                -- dialog) has torn down before opening vim.ui.input; stacking
                -- ui windows in one tick misbehaves.
                vim.schedule(function()
                  relabel.prompt({
                    prompt = "Terminal name: ",
                    default = naming.next_for(templates.get(tag)),
                  }, function(input)
                    local name = input and vim.trim(input)
                    -- Blank is indistinguishable from a dismissal through
                    -- vim.ui.input, so both abort rather than one falling
                    -- back to the default.
                    if name == nil or name == "" then
                      return
                    end
                    build(tag, name)
                  end)
                end)
              end,
            })
          end)
        end,
      })
    end, {
      complete = require("ergoterm.commandline").term_new_complete,
      nargs = "*",
    })

    vim.api.nvim_create_autocmd("VimLeavePre", {
      desc = "Persist ergoterm terminal state",
      callback = state.save,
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

    -- Runners oldest-first. get_all() is pairs() over a table with holes, so
    -- its order is not defined; ordering by id makes "the project's Claude
    -- runner" mean the same terminal from one invocation to the next.
    local function claudes_by_id()
      local list = claudes()
      table.sort(list, function(a, b)
        return a.id < b.id
      end)
      return list
    end

    -- Build a runner from the template and write it through. The only creation
    -- path left for Claude runners now that nothing is declared.
    local function new_claude()
      local template = templates.get("claude")
      local settings = vim.deepcopy(template.settings)
      settings.cmd = template.cmd
      -- Numbered like every other runner, so one born from this toggle and
      -- one born from the picker are named the same way.
      settings.name = naming.next_for(template)
      -- Through the Terminal class, not ergoterm.new: `M:new` is a method, so
      -- a dot call binds settings to self and passes nil args, quietly
      -- building an anonymous default shell instead of the Claude runner.
      local term = ergoterm.Terminal:new(settings)
      state.save()
      return term
    end

    -- The runner to fall back on: the oldest in this project, or a fresh one
    -- when the project has none. Cheap unless it has to build one.
    local function claude_runner()
      local list = claudes_by_id()
      if #list == 0 then
        return new_claude()
      end
      return list[1]
    end

    -- Nothing to bring back -- ask rather than guess which terminal you meant.
    -- get_all() spans tags, so the grouped rows earn their tag prefix here for
    -- the same reason they do under <leader>tL. The default callback goes
    -- through pane.show so a terminal picked here lands in the right-hand pane
    -- like every other route through the toggle.
    pane.setup({
      on_empty = function()
        open_picker(function()
          return {
            terminals = ergoterm.get_all(),
            picker = picker.grouped("all terminals"),
            prompt = "Show> ",
            callbacks = {
              default = {
                fn = function(term)
                  pane.show(term)
                end,
                desc = "Show",
              },
            },
          }
        end)
      end,
    })

    local map = vim.keymap.set

    -- No declared runner to toggle any more, so this resolves one first: build
    -- one if the project has none, toggle it if there is exactly one, ask when
    -- there are several.
    map("n", "<leader>tc", function()
      local list = claudes_by_id()
      if #list == 0 then
        return new_claude():toggle()
      end
      if #list == 1 then
        return list[1]:toggle()
      end
      open_picker(function()
        return {
          terminals = claudes(),
          picker = picker.titled("tag:claude"),
          prompt = "Toggle> ",
          callbacks = {
            default = {
              fn = function(term)
                term:toggle()
              end,
              desc = "Toggle",
            },
          },
        }
      end)
    end, { desc = "Toggle Claude" })

    -- Toggles the pane rather than a terminal: whatever holds the right-hand
    -- split closes, and the one you were last in comes back. The terminal-mode
    -- half is in window.lua, with the rest of the <C-;> maps.
    map("n", "<C-;>c", function()
      pane.toggle()
    end, { desc = "Toggle right terminal pane" })

    -- Through the command rather than commands.new, so this inherits the tag
    -- float, the tag templates and the shell naming from the override above.
    map("n", "<leader>tn", "<Cmd>TermNew<CR>", { desc = "New terminal" })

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

    -- Unfiltered escape hatch: get_all() ignores both the "claude" tag and
    -- auto_list, so a terminal that lost its tag is still reachable here.
    map("n", "<leader>tL", function()
      open_picker(function()
        return {
          terminals = ergoterm.get_all(),
          -- The only list that spans tags, so the only one where prefixing
          -- each row with its tag tells you anything.
          picker = picker.grouped("all terminals"),
          prompt = "> ",
        }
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
    -- The terminal to act on: the one under the cursor, or failing that the
    -- one you were last in, so relabelling works from any pane without a
    -- picker. `last_focused` is ergoterm's own bookkeeping -- set on BufEnter,
    -- cleared when that terminal is deleted -- and the is_open() guard keeps
    -- this from silently renaming something with no window on screen.
    local function current_terminal()
      local focused = ergoterm.get_focused()
      if focused then
        return focused
      end
      local last = ergoterm.get_state("last_focused")
      if last and last:is_open() then
        return last
      end
    end

    local function with_terminal(prompt, fn)
      local term = current_terminal()
      if term then
        return fn(term, nil)
      end
      open_picker(function()
        return {
          terminals = ergoterm.get_all(),
          -- Titled with the list, not the action: `prompt` is the action, and
          -- callers pass it already shaped as one ("Rename> ").
          picker = picker.titled("all terminals"),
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
      with_terminal("Rename> ", function(term, on_cancel)
        relabel.rename(term, { on_cancel = on_cancel })
      end)
    end, { desc = "Rename terminal" })

    map("n", "<leader>tg", function()
      with_terminal("Set tag> ", function(term, on_cancel)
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
                picker = picker.titled("tag:" .. tag),
                prompt = "> ",
              }
            end)
          end)
        end,
      })
    end, { desc = "List terminals by tag" })

    -- The send maps below use select_started: no picker when zero or one
    -- runner is going, picker only once several are live.
    --
    -- Same tag:claude caveat as <leader>tl above: these list by meta.claude,
    -- not by tag.
    map("n", "<leader>tf", function()
      local file = vim.fn.expand("%:p")
      -- Resolved first: in a project with no runner this builds one, and the
      -- terminals list below then finds it.
      local fallback = claude_runner()
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send file> ",
        callbacks = function(term)
          return term:send({ term.meta.add_file(file) }, { new_line = false })
        end,
        default = fallback,
      })
    end, { desc = "Send current file to Claude" })

    map("n", "<leader>ts", function()
      local fallback = claude_runner()
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send line> ",
        callbacks = function(term)
          return term:send("single_line")
        end,
        default = fallback,
      })
    end, { desc = "Send line to Claude" })

    map("v", "<leader>ts", function()
      local fallback = claude_runner()
      ergoterm.select_started({
        terminals = claudes(),
        picker = picker.titled("tag:claude"),
        prompt = "Send selection> ",
        callbacks = function(term)
          return term:send("visual_selection", { trim = false })
        end,
        default = fallback,
      })
    end, { desc = "Send selection to Claude" })
  end,
}

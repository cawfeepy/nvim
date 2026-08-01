-- https://github.com/waiting-for-dev/ergoterm.nvim
-- Claude Code runners, tagged so they can be picked from a filtered list.
-- See docs/interactive-ai-assistants.md in the repo for the full guide.
--
-- Keymaps live under <leader>C, not the docs' <leader>a: <leader>a is the
-- mini.align operator here, so <leader>ai would swallow <leader>aip.
return {
  "waiting-for-dev/ergoterm.nvim",
  event = "VeryLazy",
  dependencies = { "ibhagwan/fzf-lua" },
  config = function()
    local ergoterm = require("ergoterm")

    -- Renames and retags live only in ergoterm's in-memory collection, so they
    -- die with the nvim process. Mirror them to a small JSON file and replay it
    -- over the runners once they've been declared below.
    --
    -- Keyed on `cmd` -- immutable after creation, so unlike the name it can't
    -- drift out from under the saved entry -- plus an ordinal to separate
    -- runners sharing a command. The ordinal comes from a sort by id rather
    -- than get_all() order, which is pairs() over a table that grows holes as
    -- terminals are deleted.
    local labels_file = vim.fs.joinpath(vim.fn.stdpath("state"), "ergoterm-labels.json")

    local function terminals_by_id()
      local terms = ergoterm.get_all()
      table.sort(terms, function(a, b)
        return a.id < b.id
      end)
      return terms
    end

    local function label_key(term, seen)
      seen[term.cmd] = (seen[term.cmd] or 0) + 1
      return term.cmd .. "\t" .. seen[term.cmd]
    end

    local function save_labels()
      local seen, out = {}, {}
      for _, term in ipairs(terminals_by_id()) do
        out[label_key(term, seen)] = { name = term.name, tags = term.tags }
      end
      local ok, encoded = pcall(vim.json.encode, out)
      if ok then
        pcall(vim.fn.writefile, { encoded }, labels_file)
      end
    end

    local function restore_labels()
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

    local function prompt(opts, on_confirm)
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

    ergoterm.setup({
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
              vim.schedule(function()
                prompt({ prompt = "Rename terminal: ", default = term.name }, function(input)
                  if input and input ~= "" then
                    term:update({ name = input })
                    -- Write through immediately rather than relying solely on
                    -- VimLeavePre, which a crash or SIGKILL never reaches.
                    save_labels()
                  elseif reopen_picker then
                    -- Dismissed (nil) or submitted empty: nothing changed, so
                    -- put the picker back rather than dropping the user out.
                    reopen_picker()
                  end
                end)
              end)
            end,
            desc = "Rename terminal",
          },
          ["<C-g>"] = {
            fn = function(term)
              vim.schedule(function()
                local current = table.concat(term.tags or {}, ", ")
                prompt({ prompt = "Tags (comma-separated): ", default = current }, function(input)
                  if input == nil then
                    if reopen_picker then
                      reopen_picker()
                    end
                    return
                  end
                  local tags = {}
                  for tag in input:gmatch("[^,%s]+") do
                    table.insert(tags, tag)
                  end
                  term:update({ tags = tags })
                  save_labels()
                end)
              end)
            end,
            desc = "Set tags",
          },
        },
      },
    })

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
      local term = ergoterm.find(function(t)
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

    -- Shared settings for every Claude runner. `tags` is what the picker
    -- filters on, so anything created here shows up under <leader>Cl.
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
      -- Stay in whichever mode you left the terminal in. Without this, focusing
      -- re-runs start_in_insert and throws away your normal-mode scroll spot.
      persist_mode = true,
      -- LazyVim maps <C-h/j/k/l> in normal mode only, so inside a terminal the
      -- keys go to the program. Re-map them buffer-locally for ergoterm
      -- terminals: leave terminal mode first, then do the window motion.
      on_open = function(term)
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
      end,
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
    restore_labels()

    vim.api.nvim_create_autocmd("VimLeavePre", {
      desc = "Persist ergoterm names and tags",
      callback = save_labels,
    })

    -- filter_by_tag returns a snapshot, so re-run it per invocation; otherwise
    -- runners created after startup never show up in the picker.
    local function claudes()
      return ergoterm.filter_by_tag("claude")
    end

    local map = vim.keymap.set

    map("n", "<leader>Cc", function()
      sonnet:toggle()
    end, { desc = "Toggle Claude (sonnet)" })

    map("n", "<leader>Cl", function()
      open_picker(function()
        return { terminals = claudes(), prompt = "Select Claude runner" }
      end)
    end, { desc = "List Claude runners" })

    -- Unfiltered escape hatch: get_all() ignores both the "claude" tag and
    -- auto_list, so a terminal that lost its tag is still reachable here.
    map("n", "<leader>CL", function()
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

    map("n", "<leader>Ct", function()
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
    map("n", "<leader>Cf", function()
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

    map("n", "<leader>Cs", function()
      ergoterm.select_started({
        terminals = claudes(),
        prompt = "Send line to",
        callbacks = function(term)
          return term:send("single_line")
        end,
        default = sonnet,
      })
    end, { desc = "Send line to Claude" })

    map("v", "<leader>Cs", function()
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

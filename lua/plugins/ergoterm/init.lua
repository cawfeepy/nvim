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

    map("n", "<leader>tt", function()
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

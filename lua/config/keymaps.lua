-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here
vim.o.timeoutlen = 625
local keymap = vim.keymap.set
local silent = { silent = true }
local silent_opts = { silent = true, noremap = true }

-- Auto-indent when pressing `i` on an empty/blank line
keymap("n", "i", function()
  if vim.fn.getline("."):match("^%s*$") then
    return [["_cc]]
  end
  return "i"
end, { expr = true, noremap = true })

-- Auto-indent when pressing `a` on an empty/blank line
keymap("n", "a", function()
  if vim.fn.getline("."):match("^%s*$") then
    return [["_cc]]
  end
  return "a"
end, { expr = true, noremap = true })

local function useOpts(opts)
  return vim.tbl_extend('force', silent_opts, opts)
end

keymap("i", "kj", "<ESC>", silent)
vim.api.nvim_set_keymap('i', '<C-l>', '<C-o>A', { noremap = true, silent = true })

keymap("n", "<leader>q", ":q<CR>")
keymap("n", "<esc>", ":noh<cr>", silent_opts)
keymap("n", "gp", "<cmd>lua require('goto-preview').goto_preview_definition()<CR>", silent_opts)
keymap("n", "q", "<cmd>lua require('goto-preview').close_all_win()<CR>", silent_opts)
keymap("n", "<leader>ta", ":$tabnew<CR>", silent_opts)
keymap("n", "<leader>tc", ":tabclose<CR>", silent_opts)
keymap("n", "<leader>to", ":tabonly<CR>", silent_opts)
keymap("n", "<leader>tn", ":tabn<CR>", silent_opts)
keymap("n", "<leader>tp", ":tabp<CR>", silent_opts)
-- move current tab to previous position
keymap("n", "<leader>tmp", ":-tabmove<CR>", silent_opts)
-- move current tab to next position
keymap("n", "<leader>tmn", ":+tabmove<CR>", silent_opts)
keymap("n", "<leader>fs", function() Snacks.picker.smart() end, useOpts({desc = 'Smart Find Files'}))

keymap("n", "<leader>j", "^", silent_opts)
keymap("n", "<leader>k", "$", silent_opts)

keymap("n", "<C-Enter>", ":split<CR>", silent_opts)
keymap("n", "<C-'>", ":vsplit<CR>", silent_opts)
keymap("n", "<C-c>", ":close<CR>", silent_opts)
keymap("n", "<leader>3", "<cmd>Neotree focus<CR>", silent_opts)

-- local builtin = require("telescope.builtin")
-- keymap('n', '<leader>fs', builtin.lsp_dynamic_workspace_symbols, { desc = 'Telescope dynamic workspace' })
keymap("i", "<C-U>", "<C-O>gUiw<Esc>ea", { noremap = true, silent = true })

vim.keymap.set('n', 'gd', function()
  vim.lsp.buf.definition({
    on_list = function(options)
      local items = options.items
      if #items > 1 then
        local filtered_items = {}
        for _, item in ipairs(items) do
          -- Filter out items that are .d.ts files
          if not item.filename:match("%.d%.ts$") then
            table.insert(filtered_items, item)
          end
        end

        -- If filtering leaves us with at least one result, use the filtered list
        -- (This ensures we don't break jump-to-definition for normal libraries that ONLY have .d.ts files)
        if #filtered_items > 0 then
          items = filtered_items
        end
      end

      -- If we have exactly one match (either originally or after filtering), jump to it directly
      if #items == 1 then
        local item = items[1]
        vim.cmd("edit " .. item.filename)
        vim.api.nvim_win_set_cursor(0, { item.lnum, item.col - 1 })
      else
        -- If we still have multiple (or 0), show the standard Quickfix list
        vim.fn.setqflist({}, ' ', { title = options.title, items = items })
        vim.cmd('copen')
      end
    end,
  })
end, { desc = "Go to definition (ignore .d.ts if possible)" })


--To make the resizing more intuitive, you can determine the behavior of the resize keys based on which side of the window you're currently in. This can be achieved by dynamically checking the position of the window and applying the appropriate resize logic.
local function adjust_window(direction, delta)
  -- direction: width is "x" and height is "y"
  -- delta: whether to "increase" or "decrease"

  local win_pos = vim.fn.winnr()
  local position
  if direction == "x" then
    position = "vertical"
  elseif direction == "y" then
    position = "horizontal"
  end

  local resize = position.." resize "
  if delta == "increase" then
    vim.cmd((win_pos == vim.fn.winnr("$") and resize.."-3") or resize.."+3")
  elseif delta == "decrease" then
    vim.cmd((win_pos == vim.fn.winnr("$") and resize.."+3") or resize.."-3")
  end
end

-- Increase/decrease window width
keymap('n', '<leader>\'',
  function() adjust_window("x", "increase") end,
  silent_opts)
keymap('n', '<leader>;',
  function() adjust_window("x", "decrease") end,
  silent_opts)
-- Increase/decrease window height remains the same
keymap('n', '<c-]>',
  function() adjust_window("y", "increase") end,
  silent_opts)
keymap('n', '<c-[>',
  function() adjust_window("y", "decrease") end,
  silent_opts)

-- Store the original diagnostics handler
local diagnostics_active = true
local original_publish_diagnostics = vim.lsp.handlers["textDocument/publishDiagnostics"]

local diagnostics_active = true

function ToggleDiagnostics()
  diagnostics_active = not diagnostics_active
  if diagnostics_active then
    vim.diagnostic.enable(true)
    print("Diagnostics enabled")
  else
    vim.diagnostic.enable(false)
    print("Diagnostics disabled")
  end
end

-- Map the toggle function to a key (e.g., <leader>d)
vim.api.nvim_set_keymap('n', '<leader>dd', ':lua ToggleDiagnostics()<CR>', { noremap = true, silent = true })

local closest = require("config.closest")
vim.keymap.set("n", "<leader><space>", function()
  closest.closest_files()  -- search in current working directory
end, { desc = "Find files prioritising current directory" })

--
-- Copy current file path to clipboard
keymap("n", "<leader>yp", function()
  local path = vim.fn.expand("%:.")  -- relative path from cwd
  vim.fn.setreg("+", path)
  print("Copied: " .. path)
end, useOpts({ desc = "Copy file path to clipboard" }))

--local lazyMapping = { silent = true, noremap = false  }
--keymap("n", "<leader>ll", ":Lazy<CR>", lazyMapping)
--keymap("n", "<leader>lg", ":LazyGit<CR>", silent_opts)

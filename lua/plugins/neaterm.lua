  return {
    "Dan7h3x/neaterm.nvim",
    branch = "stable",
    event = "VeryLazy",
    opts = {
      keymaps = {
        toggle = '<C-\\>',              -- Toggle terminal
        new_horizontal = '<leader>th',  -- New horizontal terminal
        new_vertical = '<leader>tv',    -- New vertical terminal
        new_float = '<leader>tf',       -- New floating terminal
        close = '<leader>tc',           -- Close terminal
        next = '<C-L>',          -- Next terminal
        prev = '<C-H>',            -- Previous terminal
        move_up = '<C-S-k>',            -- Move terminal up
        move_down = '<C-S-j>',          -- Move terminal down
        move_left = '<C-S-h>',          -- Move terminal left
        move_right = '<C-S-l>',         -- Move terminal right
        resize_up = '<C-Up>',           -- Resize terminal up
        resize_down = '<C-Down>',       -- Resize terminal down
        resize_left = '<C-Left>',       -- Resize terminal left
        resize_right = '<C-Right>',     -- Resize terminal right
        focus_bar = '<leader>tb',       -- Focus terminal bar
        repl_toggle = '<leader>rt',     -- Toggle REPL
        repl_send_line = '<leader>rl',  -- Send line to REPL
        repl_send_selection = '<leader>rs', -- Send selection to REPL
        repl_send_buffer = '<leader>rb',    -- Send buffer to REPL
        repl_clear = '<leader>rc',      -- Clear REPL
        repl_history = '<leader>rh',    -- REPL history
        repl_variables = '<leader>rv',  -- REPL variables
        repl_restart = '<leader>rR',    -- Restart REPL
      }
    },
    dependencies = {
      "nvim-lua/plenary.nvim",
      "ibhagwan/fzf-lua",
    },
  }

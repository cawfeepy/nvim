package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local state = require("plugins.ergoterm.state")

-- Real directories, because project_key walks the filesystem. Built under /tmp
-- rather than with vim.fn.tempname(): tempname() respects 'directory', which in
-- this config points inside the config repo itself, so the "outside a repo"
-- case below would find /Users/work/.config/nvim/.git and fail. /tmp is also
-- symlinked to /private/tmp on macOS, which is exactly the case resolve()
-- has to handle.
local root = "/tmp/ergoterm-state-spec-" .. vim.fn.getpid()
vim.fn.mkdir(root .. "/proj/.git", "p")
vim.fn.mkdir(root .. "/proj/sub/deep", "p")
vim.fn.mkdir(root .. "/loose", "p")

t.test("a repo directory keys on its own root", function()
  t.eq(state.project_key(root .. "/proj"), vim.fn.resolve(root) .. "/proj")
end)

t.test("a subdirectory keys on the repo root", function()
  t.eq(state.project_key(root .. "/proj/sub/deep"), vim.fn.resolve(root) .. "/proj")
end)

t.test("a directory outside a repo keys on itself", function()
  t.eq(state.project_key(root .. "/loose"), vim.fn.resolve(root) .. "/loose")
end)

t.test("the key is symlink-resolved", function()
  local key = state.project_key(root .. "/proj")
  t.eq(key, vim.fn.resolve(key), "resolving the key again must be a no-op")
end)

t.finish()

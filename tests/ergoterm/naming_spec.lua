package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local naming = require("plugins.ergoterm.naming")

t.test("numbers from one against an empty collection", function()
  t.eq(naming.next_name("claude", {}), "claude-1")
end)

t.test("takes the next free number", function()
  t.eq(naming.next_name("claude", { "claude-1" }), "claude-2")
  t.eq(naming.next_name("claude", { "claude-1", "claude-2" }), "claude-3")
end)

t.test("refills a gap left by a deletion", function()
  t.eq(naming.next_name("claude", { "claude-2" }), "claude-1",
    "deleting claude-1 must free that slot")
end)

t.test("ignores names of a different base", function()
  t.eq(naming.next_name("zsh", { "claude-1", "claude-2" }), "zsh-1")
end)

t.test("the first name is always numbered", function()
  t.eq(naming.next_name("zsh", { "zsh" }), "zsh-1",
    "an unnumbered zsh does not occupy the zsh-1 slot")
end)

t.test("base comes from the template when it has one", function()
  t.eq(naming.base_for({ name_base = "claude", cmd = "claude --model sonnet" }), "claude")
end)

t.test("base falls back to the shell for a plain shell", function()
  local expected = vim.fn.fnamemodify(vim.o.shell, ":t")
  t.eq(naming.base_for(nil), expected)
  t.eq(naming.base_for({ cmd = "x" }), expected, "a template with no name_base falls back too")
end)

t.finish()

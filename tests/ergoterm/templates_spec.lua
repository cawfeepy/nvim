package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local templates = require("plugins.ergoterm.templates")

t.test("claude template carries a command", function()
  t.eq(templates.get("claude").cmd, "claude --model sonnet")
end)

t.test("claude settings name a freshly created runner 'claude (sonnet)'", function()
  t.eq(templates.get("claude").settings.name, "claude (sonnet)",
    "without this the picker would list the runner as its raw command")
end)

t.test("claude settings mark the terminal as a runner", function()
  local meta = templates.get("claude").settings.meta
  t.eq(meta.claude, true)
  t.eq(meta.template, "claude", "the template name must round-trip through state")
end)

t.test("claude settings carry an add_file decorator", function()
  t.eq(templates.get("claude").settings.meta.add_file("lua/init.lua"), "@lua/init.lua")
end)

t.test("settings omit the immutable properties", function()
  local settings = templates.get("claude").settings
  t.eq(settings.cmd, nil, "cmd lives on the template, not in updatable settings")
  t.eq(settings.dir, nil, "dir is immutable after construction")
end)

t.test("unknown, nil and non-string names return nil", function()
  t.eq(templates.get("nope"), nil)
  t.eq(templates.get(nil), nil)
  t.eq(templates.get(42), nil)
  t.eq(templates.get("get"), nil, "the lookup must not expose the module's own fields")
end)

t.finish()

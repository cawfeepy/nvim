package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local float = require("plugins.ergoterm.float")

t.test("rows are numbered from one", function()
  t.eq(float._rows({ { label = "alpha" }, { label = "beta" } }), { "1. alpha", "2. beta" })
end)

t.test("rows of an empty list are empty", function()
  t.eq(float._rows({}), {})
end)

t.test("the creation rows read as the three offered choices", function()
  t.eq(float._rows(float.creation_items()), {
    "1. claude runner",
    "2. zsh (tag: term)",
    "3. zsh (choose a tag)",
  })
end)

t.test("the creation rows carry the values the flow branches on", function()
  local values = {}
  for i, item in ipairs(float.creation_items()) do
    values[i] = item.value
  end
  t.eq(values, { "claude", "term", "ask" })
end)

t.finish()

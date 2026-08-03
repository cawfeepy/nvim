package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local float = require("plugins.ergoterm.float")

t.test("rows are numbered from one", function()
  t.eq(float._rows({ { label = "alpha" }, { label = "beta" } }), { "1. alpha", "2. beta" })
end)

t.test("rows of an empty list are empty", function()
  t.eq(float._rows({}), {})
end)

t.finish()

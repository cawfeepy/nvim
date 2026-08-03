-- Proves the harness itself: a passing assertion is reported ok, a failing one
-- is caught rather than aborting the run, and the exit status reflects it.
package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")

t.test("eq passes on equal tables", function()
  t.eq({ a = 1, b = { 2 } }, { a = 1, b = { 2 } })
end)

t.test("eq raises on different tables", function()
  local ok = pcall(t.eq, { a = 1 }, { a = 2 })
  t.eq(ok, false, "eq should raise when values differ")
end)

t.test("truthy raises on nil", function()
  local ok = pcall(t.truthy, nil)
  t.eq(ok, false, "truthy should raise on nil")
end)

t.finish()

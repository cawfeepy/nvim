package.path = "./lua/?.lua;./tests/?.lua;" .. package.path
local t = require("harness")
local relabel = require("plugins.ergoterm.relabel")

-- tag_list() counts tags across these, most-used first.
local terms = {
  { tags = { "claude" } },
  { tags = { "claude" } },
  { tags = { "term" } },
}

t.test("items list every tag in use with its count", function()
  local items = relabel._tag_items({}, terms)
  t.eq(#items, 2)
  t.eq(items[1], { label = "claude (2)", value = "claude" })
  t.eq(items[2], { label = "term (1)", value = "term" })
end)

t.test("the create row goes last by default", function()
  local items = relabel._tag_items({ allow_create = true }, terms)
  t.eq(#items, 3)
  t.eq(items[3].label, "choose your tag")
  t.eq(items[3].value, relabel.CREATE)
end)

t.test("create_first puts it first and relabels it", function()
  local items = relabel._tag_items({ allow_create = true, create_first = true }, terms)
  t.eq(#items, 3)
  t.eq(items[1].label, "Create tag")
  t.eq(items[1].value, relabel.CREATE)
  t.eq(items[2].value, "claude", "the tags follow the create row")
end)

t.test("no create row unless asked for", function()
  t.eq(#relabel._tag_items({ create_first = true }, terms), 2)
end)

t.test("the sentinel is not a string a tag could equal", function()
  t.eq(type(relabel.CREATE), "table")
end)

t.finish()

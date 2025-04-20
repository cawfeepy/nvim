local ls = require("luasnip")
local s = ls.snippet
local i = ls.insert_node
local fmt = require("luasnip.extras.fmt").fmt

return {
  -- Snippet 1
  s("cn", fmt('<div className={{cn({})}}>{}</div>', {
    i(1, "className"),
    i(2)
  })),

  -- Snippet 2
  s("cls", fmt('<div className={{{}.{}}}>{}</div>', {
    i(1, "object"),
    i(2, "property"),
    i(3)
  })),
}

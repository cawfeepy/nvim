-- Renames and retags live only in ergoterm's in-memory collection, so they
-- die with the nvim process. Mirror them to a small JSON file and replay it
-- over the runners once they've been declared.
--
-- Keyed on `cmd` -- immutable after creation, so unlike the name it can't
-- drift out from under the saved entry -- plus an ordinal to separate
-- runners sharing a command. The ordinal comes from a sort by id rather
-- than get_all() order, which is pairs() over a table that grows holes as
-- terminals are deleted.
local M = {}

local labels_file = vim.fs.joinpath(vim.fn.stdpath("state"), "ergoterm-labels.json")

local function terminals_by_id()
  local terms = require("ergoterm").get_all()
  table.sort(terms, function(a, b)
    return a.id < b.id
  end)
  return terms
end

local function label_key(term, seen)
  seen[term.cmd] = (seen[term.cmd] or 0) + 1
  return term.cmd .. "\t" .. seen[term.cmd]
end

function M.save()
  local seen, out = {}, {}
  for _, term in ipairs(terminals_by_id()) do
    out[label_key(term, seen)] = { name = term.name, tags = term.tags }
  end
  local ok, encoded = pcall(vim.json.encode, out)
  if ok then
    pcall(vim.fn.writefile, { encoded }, labels_file)
  end
end

function M.restore()
  if vim.fn.filereadable(labels_file) == 0 then
    return
  end
  local read_ok, lines = pcall(vim.fn.readfile, labels_file)
  if not read_ok or vim.tbl_isempty(lines or {}) then
    return
  end
  local decode_ok, saved = pcall(vim.json.decode, table.concat(lines, "\n"))
  if not decode_ok or type(saved) ~= "table" then
    return
  end
  local seen = {}
  for _, term in ipairs(terminals_by_id()) do
    local entry = saved[label_key(term, seen)]
    if type(entry) == "table" and type(entry.name) == "string" then
      term:update({ name = entry.name, tags = entry.tags or {} })
    end
  end
end

return M

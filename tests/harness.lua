-- Minimal test harness for headless nvim. No dependencies, so a spec can run
-- under `--clean` with no plugins loaded.
--
-- Run a spec with:
--   nvim --headless --clean -l tests/ergoterm/<name>_spec.lua
-- from the config root. Exit status is 0 when every test passed.
local M = { count = 0, failures = 0 }

function M.test(name, fn)
  M.count = M.count + 1
  local ok, err = pcall(fn)
  if ok then
    print("ok - " .. name)
  else
    M.failures = M.failures + 1
    print("NOT OK - " .. name)
    print("    " .. tostring(err))
  end
end

function M.eq(actual, expected, msg)
  if not vim.deep_equal(actual, expected) then
    error(
      string.format(
        "%s\n    expected: %s\n    actual:   %s",
        msg or "not equal",
        vim.inspect(expected),
        vim.inspect(actual)
      ),
      2
    )
  end
end

function M.truthy(value, msg)
  if not value then
    error(msg or "expected a truthy value, got " .. vim.inspect(value), 2)
  end
end

function M.finish()
  print(string.format("\n%d tests, %d failures\n", M.count, M.failures))
  os.exit(M.failures == 0 and 0 or 1)
end

return M

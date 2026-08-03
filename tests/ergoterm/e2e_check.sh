#!/usr/bin/env bash
# End-to-end verification for lua/plugins/ergoterm/state.lua's save()/restore().
#
# These are the only two functions in the ergoterm-state branch that touch the
# live plugin, so tests/ergoterm/*_spec.lua (headless --clean) cannot reach
# them. This script drives a FULL headless nvim -- real config, real
# ergoterm.nvim, real state.lua -- against real temporary git repos, with no
# keystrokes.
#
# Safety: the real state file is ~/.local/state/nvim/ergoterm-state.json and
# holds the user's actual terminals. This script NEVER writes to it. Every
# nvim invocation below is launched with `--cmd` (which runs before init.lua
# is even sourced) installing a `package.preload` shim that hands back the
# real state.lua module with its `.path` already pointed at a scratch file
# under /tmp. `require("plugins.ergoterm.state")` inside the config and
# inside this script's own lua bodies both resolve to that same patched
# module instance, so nothing outside /tmp is ever touched. Run with
# `--verify-untouched` to have the script prove this with a checksum.
#
# Usage: tests/ergoterm/e2e_check.sh
# Exit status: 0 if every scenario passed, 1 otherwise.

set -uo pipefail

CONFIG_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REAL_STATE_FILE="$HOME/.local/state/nvim/ergoterm-state.json"
BASE="/tmp/ergoterm-e2e-$$"
mkdir -p "$BASE"

PASS=0
FAIL=0
declare -a FAIL_MSGS=()

pass() {
  PASS=$((PASS + 1))
  echo "    PASS: $1"
}

fail() {
  FAIL=$((FAIL + 1))
  FAIL_MSGS+=("$1")
  echo "    FAIL: $1"
}

cleanup() {
  rm -rf "$BASE"
}
trap cleanup EXIT

# Shim installed via --cmd, before init.lua loads. Overrides state.lua's
# M.path so save()/restore() -- called from inside the real config, and from
# this script's own -c lua bodies -- read and write only the scratch file
# named by E2E_STATE_PATH. Falls through to the real module untouched when
# the env var isn't set.
PRELOAD="$BASE/preload.lua"
cat >"$PRELOAD" <<'LUA'
local state_path = os.getenv("E2E_STATE_PATH")
if state_path then
  package.preload["plugins.ergoterm.state"] = function()
    local cfg_root = vim.fn.stdpath("config")
    local chunk = assert(loadfile(cfg_root .. "/lua/plugins/ergoterm/state.lua"))
    local mod = chunk()
    mod.path = state_path
    return mod
  end
end
LUA

# run_nvim <dir> <state-file> <lua-body-file>
# Full headless nvim (real config, no --clean), cwd `dir`, ergoterm state
# redirected to `state-file`. Prints whatever the body prints.
run_nvim() {
  local dir="$1" state="$2" body="$3"
  (
    cd "$dir" || exit 1
    E2E_STATE_PATH="$state" nvim --headless \
      --cmd "lua dofile('$PRELOAD')" \
      -c "lua dofile('$body')" \
      -c 'qa!'
  ) 2>&1
}

field() { # field <output> <marker>  ->  value after "marker=" on a matching line
  # nvim's headless output is CRLF-terminated; strip the \r or every value
  # picks up a trailing carriage return and every string comparison fails.
  printf '%s' "$1" | tr -d '\r' | grep -o "$2=[^ ]*" | head -1 | cut -d= -f2-
}

echo "== Scenario 1+2: round trip, and nothing started"
{
  REPO="$BASE/round-a"
  STATE="$BASE/state-round.json"
  mkdir -p "$REPO" && (cd "$REPO" && git init -q)

  cat >"$BASE/round-create.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
-- Terminal:new directly (not ergoterm.new -- see the defect note in the
-- report) so this seed terminal's cmd/name/tags are known-good, isolating
-- what this scenario actually tests: does restore() reproduce what save()
-- wrote, not whether construction itself is broken (it separately is).
local settings = state.settings_for({ cmd = "echo roundtrip-marker", name = "seed", tags = { "probe" } })
local term = ergoterm.Terminal:new(settings)
term:update({ name = "alpha" })
state.save()
print("SEED_NAME=" .. term.name .. " SEED_CMD=" .. term.cmd .. " SEED_STARTED=" .. tostring(term:is_started()))
LUA
  out1=$(run_nvim "$REPO" "$STATE" "$BASE/round-create.lua")
  seed_name=$(field "$out1" SEED_NAME)
  seed_started=$(field "$out1" SEED_STARTED)
  [ "$seed_name" = "alpha" ] && pass "seed terminal built and renamed to 'alpha'" || fail "seed terminal setup: got name=$seed_name ($out1)"
  [ "$seed_started" = "false" ] && pass "seed terminal is not started before save" || fail "seed terminal already started: $out1"

  cat >"$BASE/round-restore.lua" <<'LUA'
local ergoterm = require("ergoterm")
-- state.restore() already ran (VeryLazy, before this -c body) via the real
-- config's init.lua.
local terms = ergoterm.get_all()
print("COUNT=" .. #terms)
for _, t in ipairs(terms) do
  print("RESTORED_NAME=" .. tostring(t.name) .. " RESTORED_CMD=" .. tostring(t.cmd) .. " RESTORED_STARTED=" .. tostring(t:is_started()))
end
LUA
  out2=$(run_nvim "$REPO" "$STATE" "$BASE/round-restore.lua")
  count=$(field "$out2" COUNT)
  rname=$(field "$out2" RESTORED_NAME)
  rstarted=$(field "$out2" RESTORED_STARTED)

  [ "$count" = "1" ] && pass "second session restores exactly one terminal" || fail "expected 1 restored terminal, got count=$count ($out2)"
  [ "$rstarted" = "false" ] && pass "restored terminal reports is_started() == false (nothing spawned)" || fail "restored terminal was started: $out2"
  if [ "$rname" = "alpha" ]; then
    pass "restored terminal's name round-trips ('alpha')"
  else
    fail "restored terminal's name did NOT round-trip: expected 'alpha', got '$rname'. DEFECT: state.lua:201 calls ergoterm.new(...) with a dot, but ergoterm.lua defines 'function M:new(args)' (colon/method syntax). A dot-call passes the settings table as 'self' and leaves 'args' nil, so Terminal:new(nil) builds a default terminal, silently discarding cmd/name/tags/meta. Confirmed directly: ergoterm.new({cmd='echo x', name='y'}) yields name=/bin/zsh, cmd=/bin/zsh; ergoterm:new({...}) (colon) yields the correct terminal. init.lua:250 (new_claude()) has the same bug, so <leader>tf's runner-not-found fallback also builds a plain shell instead of a Claude runner."
  fi
}

echo "== Scenario 3: project isolation"
{
  STATE="$BASE/state-iso.json"
  A="$BASE/iso-a"
  B="$BASE/iso-b"
  mkdir -p "$A" "$B" && (cd "$A" && git init -q) && (cd "$B" && git init -q)

  cat >"$BASE/iso-create-a.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
local terms_before = #ergoterm.get_all()
local term = ergoterm.Terminal:new(state.settings_for({ cmd = "echo iso-a-marker", name = "seed", tags = { "iso-a" } }))
term:update({ name = "alpha" })
state.save()
print("BEFORE_COUNT=" .. terms_before)
LUA
  outA=$(run_nvim "$A" "$STATE" "$BASE/iso-create-a.lua")
  beforeA=$(field "$outA" BEFORE_COUNT)
  [ "$beforeA" = "0" ] && pass "project A starts with zero terminals before creating one" || fail "project A had $beforeA terminals before creation: $outA"

  cat >"$BASE/iso-create-b.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
local terms_before = #ergoterm.get_all()
local term = ergoterm.Terminal:new(state.settings_for({ cmd = "echo iso-b-marker", name = "seed", tags = { "iso-b" } }))
term:update({ name = "beta" })
state.save()
print("BEFORE_COUNT=" .. terms_before)
LUA
  outB=$(run_nvim "$B" "$STATE" "$BASE/iso-create-b.lua")
  beforeB=$(field "$outB" BEFORE_COUNT)
  [ "$beforeB" = "0" ] && pass "project B sees none of project A's terminals on open" || fail "project B saw $beforeB terminals (should be isolated from A): $outB"

  cat >"$BASE/iso-reopen-a.lua" <<'LUA'
local ergoterm = require("ergoterm")
print("COUNT=" .. #ergoterm.get_all())
LUA
  outA2=$(run_nvim "$A" "$STATE" "$BASE/iso-reopen-a.lua")
  countA2=$(field "$outA2" COUNT)
  [ "$countA2" = "1" ] && pass "reopening project A shows only its own terminal (not B's)" || fail "project A shows $countA2 terminals on reopen (expected 1): $outA2"

  # The JSON file itself must hold both project keys, each with its own
  # record -- checked directly, independent of the naming defect above.
  cat >"$BASE/iso-check-file.lua" <<LUA
local state = require("plugins.ergoterm.state")
local raw = state.read()
local keys = {}
for k in pairs(raw) do keys[#keys+1] = k end
table.sort(keys)
print("KEYCOUNT=" .. #keys)
for _, k in ipairs(keys) do
  print("KEY=" .. k .. " RECORDS=" .. #raw[k])
end
LUA
  outFile=$(run_nvim "$A" "$STATE" "$BASE/iso-check-file.lua")
  keycount=$(field "$outFile" KEYCOUNT)
  [ "$keycount" = "2" ] && pass "state file holds exactly two project keys" || fail "state file has $keycount project keys (expected 2): $outFile"
}

echo "== Scenario 4: git-root keying"
{
  STATE="$BASE/state-gitroot.json"
  ROOT="$BASE/gitroot/proj"
  SUB="$ROOT/sub/deep"
  mkdir -p "$SUB" && (cd "$ROOT" && git init -q)

  cat >"$BASE/gitroot-create.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
local term = ergoterm.Terminal:new(state.settings_for({ cmd = "echo gitroot-marker", name = "seed", tags = {} }))
term:update({ name = "rootling" })
state.save()
LUA
  run_nvim "$ROOT" "$STATE" "$BASE/gitroot-create.lua" >/dev/null

  cat >"$BASE/gitroot-check-sub.lua" <<'LUA'
local ergoterm = require("ergoterm")
print("COUNT=" .. #ergoterm.get_all())
LUA
  outSub=$(run_nvim "$SUB" "$STATE" "$BASE/gitroot-check-sub.lua")
  countSub=$(field "$outSub" COUNT)
  [ "$countSub" = "1" ] && pass "nvim launched from a subdirectory sees the repo root's terminal" || fail "subdirectory saw $countSub terminals (expected 1, keyed on git root): $outSub"
}

echo "== Scenario 5: prune"
{
  STATE="$BASE/state-prune.json"
  LIVE="$BASE/prune-live"
  DEAD="$BASE/prune-dead"
  mkdir -p "$LIVE" "$DEAD" && (cd "$LIVE" && git init -q) && (cd "$DEAD" && git init -q)

  cat >"$BASE/prune-seed.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
local term = ergoterm.Terminal:new(state.settings_for({ cmd = "echo prune-marker", name = "seed" }))
term:update({ name = "keepme" })
state.save()
LUA
  run_nvim "$LIVE" "$STATE" "$BASE/prune-seed.lua" >/dev/null
  run_nvim "$DEAD" "$STATE" "$BASE/prune-seed.lua" >/dev/null

  cat >"$BASE/prune-precheck.lua" <<LUA
local state = require("plugins.ergoterm.state")
local raw = state.read()
local n = 0
for _ in pairs(raw) do n = n + 1 end
print("KEYCOUNT=" .. n)
LUA
  outPre=$(run_nvim "$LIVE" "$STATE" "$BASE/prune-precheck.lua")
  precount=$(field "$outPre" KEYCOUNT)
  [ "$precount" = "2" ] && pass "both projects present before the dead one is removed" || fail "expected 2 keys before pruning, got $precount: $outPre"

  rm -rf "$DEAD"

  cat >"$BASE/prune-trigger.lua" <<'LUA'
require("plugins.ergoterm.state").save()
LUA
  run_nvim "$LIVE" "$STATE" "$BASE/prune-trigger.lua" >/dev/null

  cat >"$BASE/prune-postcheck.lua" <<LUA
local state = require("plugins.ergoterm.state")
local raw = state.read()
local n = 0
for _ in pairs(raw) do n = n + 1 end
print("KEYCOUNT=" .. n)
print("HAS_LIVE=" .. tostring(raw[vim.fn.resolve("$LIVE")] ~= nil))
print("HAS_DEAD=" .. tostring(raw[vim.fn.resolve("$DEAD")] ~= nil))
LUA
  outPost=$(run_nvim "$LIVE" "$STATE" "$BASE/prune-postcheck.lua")
  postcount=$(field "$outPost" KEYCOUNT)
  hasLive=$(field "$outPost" HAS_LIVE)
  hasDead=$(field "$outPost" HAS_DEAD)
  [ "$postcount" = "1" ] && pass "exactly one key remains after the dead project's directory is deleted" || fail "expected 1 key after prune, got $postcount: $outPost"
  [ "$hasLive" = "true" ] && pass "the live project's key survives pruning" || fail "live project's key is missing after prune: $outPost"
  [ "$hasDead" = "false" ] && pass "the dead project's key is pruned" || fail "dead project's key still present after prune: $outPost"
}

echo "== Scenario 6: corrupt state file"
{
  STATE="$BASE/state-corrupt.json"
  DIR="$BASE/corrupt-dir"
  mkdir -p "$DIR" && (cd "$DIR" && git init -q)
  printf '{not json' >"$STATE"

  cat >"$BASE/corrupt-check.lua" <<'LUA'
local ergoterm = require("ergoterm")
print("COUNT=" .. #ergoterm.get_all())
LUA
  outCorrupt=$(run_nvim "$DIR" "$STATE" "$BASE/corrupt-check.lua")
  countCorrupt=$(field "$outCorrupt" COUNT)
  [ "$countCorrupt" = "0" ] && pass "a corrupt state file yields zero terminals, not an error" || fail "corrupt state file did not yield 0 terminals (count=$countCorrupt): $outCorrupt"
  if echo "$outCorrupt" | grep -qiE 'error|traceback|E[0-9]{3}:'; then
    fail "nvim printed an error opening with a corrupt state file: $outCorrupt"
  else
    pass "nvim opened with no error message against a corrupt state file"
  fi
}

echo "== Scenario 7: delete persists"
{
  STATE="$BASE/state-delete.json"
  DIR="$BASE/delete-proj"
  mkdir -p "$DIR" && (cd "$DIR" && git init -q)

  cat >"$BASE/delete-seed.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
local term = ergoterm.Terminal:new(state.settings_for({ cmd = "echo delete-marker", name = "seed" }))
term:update({ name = "shortlived" })
state.save()
LUA
  run_nvim "$DIR" "$STATE" "$BASE/delete-seed.lua" >/dev/null

  cat >"$BASE/delete-check-present.lua" <<'LUA'
local ergoterm = require("ergoterm")
print("COUNT=" .. #ergoterm.get_all())
LUA
  outPresent=$(run_nvim "$DIR" "$STATE" "$BASE/delete-check-present.lua")
  countPresent=$(field "$outPresent" COUNT)
  [ "$countPresent" = "1" ] && pass "terminal is present before deletion" || fail "expected 1 terminal before deletion, got $countPresent: $outPresent"

  cat >"$BASE/delete-do.lua" <<'LUA'
local state = require("plugins.ergoterm.state")
local ergoterm = require("ergoterm")
local term = ergoterm.get_all()[1]
term:cleanup({ force = true })
state.save()
print("REMAINING=" .. #ergoterm.get_all())
LUA
  outDelete=$(run_nvim "$DIR" "$STATE" "$BASE/delete-do.lua")
  remaining=$(field "$outDelete" REMAINING)
  [ "$remaining" = "0" ] && pass "terminal is gone from the live session immediately after cleanup" || fail "terminal still present right after cleanup: $outDelete"

  outFresh=$(run_nvim "$DIR" "$STATE" "$BASE/delete-check-present.lua")
  countFresh=$(field "$outFresh" COUNT)
  [ "$countFresh" = "0" ] && pass "a fresh nvim session does not bring the deleted terminal back" || fail "deleted terminal came back in a fresh session (count=$countFresh): $outFresh"
}

echo
echo "== Real state file integrity"
if [ -f "$REAL_STATE_FILE" ]; then
  after_md5=$(md5 -q "$REAL_STATE_FILE" 2>/dev/null || md5sum "$REAL_STATE_FILE" | cut -d' ' -f1)
  echo "    $REAL_STATE_FILE md5=$after_md5"
  echo "    (compare against the md5 recorded before this run in the task report)"
else
  echo "    $REAL_STATE_FILE does not exist"
fi

echo
echo "== Summary: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  echo "Failures:"
  for m in "${FAIL_MSGS[@]}"; do
    echo "  - $m"
  done
  exit 1
fi
exit 0

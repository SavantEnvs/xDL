#!/usr/bin/env bash
# mayhem/test.sh — functional oracle for xDL's on-disk symbol-table reader.
#
# Upstream ships no test suite (only an Android sample app), so this runs mayhem/build/xdl_selftest
# (built by build.sh with normal flags) on the committed fixtures and diffs its output against
# known answers taken from `nm -S` on those fixtures (see mayhem/fixtures/make-fixtures.sh):
#   sym.elf      plain .symtab            -> xdl_symtab_load
#   sym_dbg.elf  only .gnu_debugdata (XZ) -> xdl_symtab_load_from_debugdata + xdl_lzma_decompress
# Each case checks xdl_dsym (name -> address/size, canonical-name matching) and xdl_addr4
# (address -> name/offset/size). A no-op program prints nothing and fails every case.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"
: "${SRC:=/mayhem}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

BIN="$SRC/mayhem/build/xdl_selftest"
FIX="$SRC/mayhem/fixtures"
if [ ! -x "$BIN" ]; then
  echo "test.sh: $BIN missing — run mayhem/build.sh first" >&2
  emit_ctrf xdl-selftest 0 1
  exit 1
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/xdl-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
# A copy cut off before its section headers: no symbol table can be loaded.
head -c 4096 "$FIX/sym.elf" > "$tmp/truncated.elf"

passed=0 failed=0
check() {  # check <name> <expected output> <file> <symbols...>
  local name="$1" want="$2"; shift 2
  local got
  got=$("$BIN" "$@" 2>&1)
  if [ "$got" == "$want" ]; then
    passed=$((passed + 1)); echo "PASS $name"
  else
    failed=$((failed + 1)); echo "FAIL $name"; diff <(echo "$want") <(echo "$got") | sed 's/^/    /'
  fi
}

SYMS_WANT='hidden_fn: value=0x1120 size=6 addr->hidden_fn+0x5 size=6
other_hidden: value=0x1130 size=8 addr->other_hidden+0x7 size=8
pub: value=0x1100 size=30 addr->pub+0x1d size=30
hidden: not found
no_such_symbol: not found'

check symtab-lookup "$SYMS_WANT" "$FIX/sym.elf" hidden_fn other_hidden pub hidden no_such_symbol
check debugdata-lookup "$SYMS_WANT" "$FIX/sym_dbg.elf" hidden_fn other_hidden pub hidden no_such_symbol
check truncated-file 'hidden_fn: not found
pub: not found' "$tmp/truncated.elf" hidden_fn pub

emit_ctrf xdl-selftest "$passed" "$failed"

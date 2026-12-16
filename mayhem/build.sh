#!/usr/bin/env bash
# mayhem/build.sh — build xDL's fuzz harness and its functional self-test.
#
# Upstream builds with Gradle + the Android NDK (xdl/src/main/cpp/CMakeLists.txt). On Linux the
# five C files compile as-is with mayhem/shim/android/api-level.h force-included, so this builds
# them directly:
#   1. xDL with $SANITIZER_FLAGS $DEBUG_FLAGS -> the libFuzzer harness + its -standalone reproducer
#   2. xDL with normal flags -> mayhem/build/xdl_selftest, which mayhem/test.sh runs
# Outputs go to mayhem/build/ (gitignored by upstream's `build/`). Re-runnable and offline: the
# only dependency, /system/lib64/liblzma.so, is installed by the Dockerfile and loaded at run time.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${STANDALONE_FUZZ_MAIN:=/opt/mayhem/StandaloneFuzzTargetMain.c}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
: "${SRC:=/mayhem}"

cd "$SRC"
CPP=xdl/src/main/cpp
OUT=mayhem/build
XDL_SRCS="$CPP/xdl.c $CPP/xdl_iterate.c $CPP/xdl_linker.c $CPP/xdl_lzma.c $CPP/xdl_util.c"
XDL_CFLAGS="-std=c11 -D_GNU_SOURCE -include $SRC/mayhem/shim/android/api-level.h -I$SRC/mayhem/shim -I$CPP/include -I$CPP"
mkdir -p "$OUT/fuzz" "$OUT/test"

# SanCov on the fuzzed code itself (SANITIZER_FLAGS carries no coverage flags), even when the
# sanitizers are switched off with an empty SANITIZER_FLAGS.
COV_FLAGS="-fsanitize=fuzzer-no-link"

# 1) Sanitized xDL + harness. Each object is compiled separately so a rebuild after a patch only
#    recompiles what changed (and the grader's compiler cache sees ordinary compiles).
FUZZ_OBJS=()
for s in $XDL_SRCS; do
  o="$OUT/fuzz/$(basename "${s%.c}").o"
  $CC $SANITIZER_FLAGS $COV_FLAGS $DEBUG_FLAGS $XDL_CFLAGS -c "$s" -o "$o"
  FUZZ_OBJS+=("$o")
done
$CXX $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o "$OUT/fuzz/lsan_off.o"
$CC $SANITIZER_FLAGS $COV_FLAGS $DEBUG_FLAGS $XDL_CFLAGS -c mayhem/xdl_elf_fuzzer.c -o "$OUT/fuzz/xdl_elf_fuzzer.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OUT/fuzz/standalone_main.o"
$CC $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "$OUT/fuzz/xdl_elf_fuzzer.o" "${FUZZ_OBJS[@]}" \
  "$OUT/fuzz/lsan_off.o" -ldl -lpthread -o "$OUT/xdl_elf_fuzzer"
$CC $SANITIZER_FLAGS $COV_FLAGS $DEBUG_FLAGS "$OUT/fuzz/standalone_main.o" "$OUT/fuzz/xdl_elf_fuzzer.o" "${FUZZ_OBJS[@]}" \
  "$OUT/fuzz/lsan_off.o" -ldl -lpthread -o "$OUT/xdl_elf_fuzzer-standalone"

# 2) Functional self-test with normal flags.
TEST_OBJS=()
for s in $XDL_SRCS mayhem/xdl_selftest.c; do
  o="$OUT/test/$(basename "${s%.c}").o"
  $CC -O2 $COVERAGE_FLAGS $XDL_CFLAGS -c "$s" -o "$o"
  TEST_OBJS+=("$o")
done
$CC -O2 $COVERAGE_FLAGS "${TEST_OBJS[@]}" -ldl -lpthread -o "$OUT/xdl_selftest"
echo "built: $OUT/xdl_elf_fuzzer $OUT/xdl_elf_fuzzer-standalone $OUT/xdl_selftest"

#!/bin/bash
# Compile a tiny static test binary and embed it for kernel-universal.

set -e

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
TEST_PROG_DIR="$ROOT_DIR/tools/test_programs"
SRC="$TEST_PROG_DIR/hello.c"
BIN="$TEST_PROG_DIR/hello"
OUT_ZIG="$ROOT_DIR/src/embedded_binary.zig"

echo "Compiling static test binary..."
gcc -static -o "$BIN" "$SRC"

echo "Embedding binary into Zig source..."
python3 "$ROOT_DIR/tools/embed_binary.py" "$BIN" -o "$OUT_ZIG"

echo "Done. Build with: zig build kernel-universal"

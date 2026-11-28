#!/bin/bash
# ZigKern CI Smoke Test
# Verifies that the documented baseline build commands succeed.

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

fail() {
    echo -e "${RED}❌ FAIL: $1${NC}" >&2
    exit 1
}

pass() {
    echo -e "${GREEN}✅ PASS: $1${NC}"
}

info() {
    echo -e "${BLUE}▶ $1${NC}"
}

info "Checking Zig toolchain"
zig version || fail "zig not found"
pass "zig version $(zig version)"

info "Building primary target: kernel-universal"
zig build kernel-universal || fail "kernel-universal build failed"
pass "kernel-universal built"

info "Building remaining kernel variants and proxy"
zig build kernel-freestanding kernel-multiboot kernel-simple kernel-redis proxy || fail "one or more variant builds failed"
pass "all kernel variants and proxy built"

info "Running framework test suite"
zig build test || fail "framework tests failed"
pass "framework tests passed"

info "Running binary analyzer on /bin/ls"
python3 tools/binary_analyzer.py /bin/ls >/tmp/zigkern_smoke_ls.txt || fail "binary analyzer failed"
if grep -q "Used syscalls:" /tmp/zigkern_smoke_ls.txt; then
    pass "binary analyzer produced a syscall report"
else
    fail "binary analyzer did not report used syscalls"
fi

info "Checking that kernel-universal artifact exists"
[[ -f "zig-out/bin/kernel_universal_framework" ]] || fail "kernel_universal_framework artifact missing"
pass "kernel_universal_framework artifact present"

echo ""
echo -e "${GREEN}🎉 All ZigKern smoke tests passed.${NC}"

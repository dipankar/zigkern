#!/bin/bash
# run-all.sh - Script to run both the kernel and proxy server

set -euo pipefail

PORT=4444

echo "Starting proxy server on port $PORT in background..."
./zig-out/bin/proxy $PORT &
PROXY_PID=$!

echo "Building kernel ISO..."
make iso -j4

echo "Starting kernel in QEMU with serial tcp:$PORT..."
qemu-system-x86_64 -cdrom kernel.iso -serial tcp:127.0.0.1:$PORT -no-reboot -no-shutdown

echo "Stopping proxy server..."
kill $PROXY_PID

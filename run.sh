#!/bin/bash
# run.sh - Script to run the kernel in QEMU

# Check if QEMU is installed
if ! command -v qemu-system-x86_64 &> /dev/null
then
    echo "QEMU is not installed. Please install QEMU to run the kernel."
    exit 1
fi

set -euo pipefail

echo "Attempting to build and run via Limine (stivale2)..."
make run

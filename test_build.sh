#!/bin/bash

# Test build script for ZigKern

echo "Testing ZigKern build..."

# Check if zig is available
if ! command -v zig &> /dev/null; then
    echo "Error: zig compiler not found. Please install Zig."
    exit 1
fi

echo "Zig version:"
zig version

# Clean previous builds
echo "Cleaning previous builds..."
rm -rf zig-out/
mkdir -p zig-out/bin

# Test kernel build
echo "Building kernel..."
zig build-obj src/kernel/start.zig -femit-bin=zig-out/bin/kernel --name kernel -target x86_64-freestanding -fno-entry -T linker.ld

if [ $? -eq 0 ]; then
    echo "✓ Kernel build successful"
else
    echo "✗ Kernel build failed"
    exit 1
fi

# Test freestanding kernel build
echo "Building freestanding kernel..."
zig build-obj src/kernel/start.zig -femit-bin=zig-out/bin/kernel_freestanding --name kernel_freestanding -target x86_64-freestanding -fno-entry -T linker.ld

if [ $? -eq 0 ]; then
    echo "✓ Freestanding kernel build successful"
else
    echo "✗ Freestanding kernel build failed"
    exit 1
fi

# Test proxy build
echo "Building proxy..."
zig build-exe src/proxy/proxy.zig -femit-bin=zig-out/bin/proxy --name proxy

if [ $? -eq 0 ]; then
    echo "✓ Proxy build successful"
else
    echo "✗ Proxy build failed"
    exit 1
fi

echo ""
echo "All builds successful! 🎉"
echo ""
echo "Next steps:"
echo "1. Install Limine bootloader files in ./limine/"
echo "2. Run 'make run' to test the kernel in QEMU"
echo "3. Or run 'make proxy' and './run-all.sh' for proxy testing"
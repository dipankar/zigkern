#!/bin/bash

echo "🚀 ZigKern QEMU Test Script"
echo "============================"
echo ""

# Build the kernel
echo "🔨 Building kernel..."
zig build kernel-universal

if [ $? -ne 0 ]; then
    echo "❌ Build failed"
    exit 1
fi

echo "✅ Build successful"
echo ""

# Check if QEMU is available
if ! command -v qemu-system-x86_64 &> /dev/null; then
    echo "⚠️  QEMU not found. Please install qemu-system-x86_64 to run the kernel."
    echo "   On Ubuntu: sudo apt install qemu-system-x86"
    echo "   On Fedora: sudo dnf install qemu-system-x86"
    echo "   On macOS: brew install qemu"
    exit 1
fi

echo "🧪 Testing kernel in QEMU..."
echo "   This will boot the ZigKern universal kernel"
echo "   Press Ctrl+C to exit QEMU"
echo ""

# Run QEMU with the kernel
qemu-system-x86_64 \
    -kernel zig-out/bin/kernel_universal_framework \
    -m 128M \
    -serial stdio \
    -display none \
    -no-reboot

echo "🎉 QEMU test completed"

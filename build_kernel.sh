#!/bin/bash

set -e

# Default values
ARCH="x86"
MODE="gui"
BUILD_ONLY=false

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

usage() {
    echo "Usage: $0 [OPTIONS]"
    echo ""
    echo "Build and run a simple Zig kernel with QEMU direct boot"
    echo ""
    echo "Options:"
    echo "  -a, --arch ARCH     Target architecture: x86, x86_64, or x86_64_pvh"
    echo "                      Default: x86"
    echo "  -m, --mode MODE     Display mode: gui, text, or nographic"
    echo "                      Default: gui"
    echo "  -b, --build-only    Build only, don't run QEMU"
    echo "  -h, --help          Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0                          # Build and run 32-bit kernel (GUI)"
    echo "  $0 -a x86_64_pvh           # Build and run 64-bit PVH kernel"
    echo "  $0 -a x86_64_pvh -m text   # 64-bit PVH kernel in text mode"
    echo "  $0 -b                      # Build only, don't run"
    echo ""
    echo "Supported architectures:"
    echo "  x86        - 32-bit kernel with multiboot1 (uses qemu-system-i386)"
    echo "  x86_64     - 32-bit kernel on 64-bit QEMU (uses qemu-system-x86_64)"
    echo "  x86_64_pvh - 64-bit kernel with PVH support [EXPERIMENTAL]"
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -a|--arch)
            ARCH="$2"
            shift 2
            ;;
        -m|--mode)
            MODE="$2"
            shift 2
            ;;
        -b|--build-only)
            BUILD_ONLY=true
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo -e "${RED}Unknown option: $1${NC}"
            echo "Use -h or --help for usage information."
            exit 1
            ;;
    esac
done

# Validate architecture
if [[ "$ARCH" != "x86" && "$ARCH" != "x86_64" && "$ARCH" != "x86_64_pvh" ]]; then
    echo -e "${RED}Error: Unsupported architecture '$ARCH'${NC}"
    echo "Supported: x86, x86_64, x86_64_pvh"
    exit 1
fi

# Validate mode
if [[ "$MODE" != "gui" && "$MODE" != "text" && "$MODE" != "nographic" ]]; then
    echo -e "${RED}Error: Unsupported mode '$MODE'${NC}"
    echo "Supported: gui, text, nographic"
    exit 1
fi

# Set architecture-specific variables
if [[ "$ARCH" == "x86" ]]; then
    KERNEL_SOURCE="src/simple_kernel.zig"
    LINKER_SCRIPT="simple_linker.ld"
    QEMU_SYSTEM="qemu-system-i386"
    KERNEL_NAME="simple_kernel_x86"
    ARCH_NAME="32-bit (x86)"
    ZIG_TARGET="x86-freestanding"
elif [[ "$ARCH" == "x86_64" ]]; then
    KERNEL_SOURCE="src/simple_kernel.zig"
    LINKER_SCRIPT="simple_linker.ld"
    QEMU_SYSTEM="qemu-system-x86_64"
    KERNEL_NAME="simple_kernel_x86_on_x64"
    ARCH_NAME="32-bit kernel on 64-bit QEMU"
    ZIG_TARGET="x86-freestanding"
else # x86_64_pvh
    KERNEL_SOURCE="src/simple_kernel_64_pvh.zig"
    LINKER_SCRIPT="simple_linker_64_pvh.ld"
    QEMU_SYSTEM="qemu-system-x86_64"
    KERNEL_NAME="simple_kernel_x86_64_pvh"
    ARCH_NAME="64-bit PVH (x86_64)"
    ZIG_TARGET="x86_64-freestanding"
fi

echo -e "${BLUE}=== Building Zig Kernel ===${NC}"
echo -e "Architecture: ${CYAN}$ARCH_NAME${NC}"
echo -e "Mode: ${CYAN}$MODE${NC}"
echo ""

# Build the kernel
echo -e "${YELLOW}Building kernel...${NC}"
echo "Source: $KERNEL_SOURCE"
echo "Target: $ZIG_TARGET"
echo "Linker: $LINKER_SCRIPT"
echo ""

if ! zig build-exe "$KERNEL_SOURCE" \
    -target "$ZIG_TARGET" \
    --script "$LINKER_SCRIPT" \
    --name "$KERNEL_NAME"; then
    echo -e "${RED}✗ Kernel build failed${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Kernel built: $KERNEL_NAME${NC}"

# Verify it's a valid multiboot kernel
if command -v grub-file &> /dev/null; then
    if grub-file --is-x86-multiboot "$KERNEL_NAME"; then
        echo -e "${GREEN}✓ Valid multiboot kernel confirmed${NC}"
    else
        echo -e "${YELLOW}⚠ Warning: Not a valid multiboot kernel${NC}"
    fi
else
    echo -e "${YELLOW}Note: grub-file not available, skipping multiboot verification${NC}"
fi

echo ""

# Exit if build-only mode
if [[ "$BUILD_ONLY" == true ]]; then
    echo -e "${GREEN}Build complete. Kernel ready: $KERNEL_NAME${NC}"
    exit 0
fi

# Set up QEMU display options
DISPLAY_ARGS=""
case "$MODE" in
    "gui")
        DISPLAY_ARGS="-display gtk"
        ;;
    "text")
        DISPLAY_ARGS="-nographic -serial mon:stdio"
        ;;
    "nographic")
        DISPLAY_ARGS="-nographic"
        ;;
esac

echo -e "${BLUE}=== Running in QEMU ===${NC}"
echo -e "QEMU: ${CYAN}$QEMU_SYSTEM${NC}"
echo -e "Display: ${CYAN}$MODE${NC}"

# Check if QEMU is available
if ! command -v "$QEMU_SYSTEM" &> /dev/null; then
    echo -e "${RED}✗ $QEMU_SYSTEM not found${NC}"
    echo "Please install QEMU:"
    echo "  Ubuntu/Debian: sudo apt install qemu-system-x86"
    echo "  Fedora: sudo dnf install qemu-system-x86"
    echo "  Arch: sudo pacman -S qemu-system-x86"
    exit 1
fi

if [[ "$MODE" != "gui" ]]; then
    echo ""
    echo -e "${YELLOW}Instructions:${NC}"
    echo "  - The kernel will boot and display a message"
    echo "  - Press Ctrl+A then X to exit QEMU"
    echo ""
fi

echo -e "${GREEN}Starting kernel...${NC}"

# Build and run QEMU command
QEMU_CMD="$QEMU_SYSTEM -kernel $KERNEL_NAME $DISPLAY_ARGS"
echo "Command: $QEMU_CMD"
echo ""

# Boot directly with QEMU - no bootloader needed!
exec $QEMU_CMD
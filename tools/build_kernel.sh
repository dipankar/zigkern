#!/bin/bash

set -e

# Default values - Build only by default (use Bochs for testing)
ARCH="x86"
MODE="gui"
BUILD_ONLY=true  # Changed to true - use Bochs for testing by default
KERNEL_TYPE="simple"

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
    echo "Build Zig kernels (use Bochs for testing)"
    echo ""
    echo "Options:"
    echo "  -a, --arch ARCH     Target architecture: x86, x86_64, or x86_64_pvh"
    echo "                      Default: x86"
    echo "  -k, --kernel TYPE   Kernel type: simple, syscall, or advanced"
    echo "                      Default: simple"
    echo "  -m, --mode MODE     Display mode: gui, text, or nographic (for optional QEMU)"
    echo "                      Default: gui"
    echo "  -b, --build-only    Build only (default - use Bochs for testing)"
    echo "  -r, --run           Also run with QEMU (optional, may have boot issues)"
    echo "  -h, --help          Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0                          # Build simple kernel (use Bochs to test)"
    echo "  $0 -k advanced              # Build advanced kernel"
    echo "  $0 -a x86_64_pvh -k advanced # Build 64-bit production kernel"
    echo "  $0 -r                       # Build and run with QEMU (optional)"
    echo ""
    echo "Supported architectures:"
    echo "  x86        - 32-bit kernel with multiboot1 (uses qemu-system-i386)"
    echo "  x86_64     - 32-bit kernel on 64-bit QEMU (uses qemu-system-x86_64)"
    echo "  x86_64_pvh - 64-bit kernel with PVH support [EXPERIMENTAL]"
    echo ""
    echo "Kernel types:"
    echo "  simple     - Basic kernel with console output"
    echo "  syscall    - Enhanced kernel with syscall dispatcher"
    echo "  advanced   - Phase 2 kernel with I/O, pipes, sockets"
}

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -a|--arch)
            ARCH="$2"
            shift 2
            ;;
        -k|--kernel)
            KERNEL_TYPE="$2"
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
        -r|--run)
            BUILD_ONLY=false  # Enable QEMU running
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

# Validate kernel type
if [[ "$KERNEL_TYPE" != "simple" && "$KERNEL_TYPE" != "syscall" && "$KERNEL_TYPE" != "advanced" ]]; then
    echo -e "${RED}Error: Unsupported kernel type '$KERNEL_TYPE'${NC}"
    echo "Supported: simple, syscall, advanced"
    exit 1
fi

# Validate mode
if [[ "$MODE" != "gui" && "$MODE" != "text" && "$MODE" != "nographic" ]]; then
    echo -e "${RED}Error: Unsupported mode '$MODE'${NC}"
    echo "Supported: gui, text, nographic"
    exit 1
fi

# Set kernel type specific variables
if [[ "$KERNEL_TYPE" == "simple" ]]; then
    BASE_KERNEL_SOURCE="simple_kernel.zig"
    KERNEL_TYPE_NAME="Simple"
elif [[ "$KERNEL_TYPE" == "syscall" ]]; then
    BASE_KERNEL_SOURCE="syscall_kernel_simple.zig"
    KERNEL_TYPE_NAME="Syscall"
else # advanced
    BASE_KERNEL_SOURCE="syscall_kernel_full_execution.zig"
    KERNEL_TYPE_NAME="Advanced"
fi

# Set architecture-specific variables
if [[ "$ARCH" == "x86" ]]; then
    KERNEL_SOURCE="src/$BASE_KERNEL_SOURCE"
    LINKER_SCRIPT="build/boot_test.ld"
    QEMU_SYSTEM="qemu-system-i386"
    KERNEL_NAME="${KERNEL_TYPE}_kernel_x86"
    ARCH_NAME="32-bit (x86)"
    ZIG_TARGET="x86-freestanding"
elif [[ "$ARCH" == "x86_64" ]]; then
    KERNEL_SOURCE="src/$BASE_KERNEL_SOURCE"
    LINKER_SCRIPT="build/boot_test.ld"
    QEMU_SYSTEM="qemu-system-x86_64"
    KERNEL_NAME="${KERNEL_TYPE}_kernel_x86_on_x64"
    ARCH_NAME="32-bit kernel on 64-bit QEMU"
    ZIG_TARGET="x86-freestanding"
else # x86_64_pvh
    QEMU_SYSTEM="qemu-system-x86_64"
    ARCH_NAME="64-bit PVH (x86_64)"
    ZIG_TARGET="x86_64-freestanding"

    if [[ "$KERNEL_TYPE" == "simple" ]]; then
        KERNEL_SOURCE="src/simple_kernel_64_pvh.zig"
        LINKER_SCRIPT="simple_linker_64_pvh.ld"
        KERNEL_NAME="simple_kernel_x86_64_pvh"
    elif [[ "$KERNEL_TYPE" == "advanced" ]]; then
        KERNEL_SOURCE="src/advanced_kernel_64_multiboot.zig"
        LINKER_SCRIPT="build/boot_test.ld"  # Use multiboot linker
        KERNEL_NAME="advanced_kernel_x86_64_enhanced"
        ZIG_TARGET="x86-freestanding"  # Override target for compatibility
    else # syscall
        echo -e "${RED}Error: Syscall kernel not yet supported for x86_64_pvh${NC}"
        echo "Use simple or advanced kernel with x86_64_pvh"
        exit 1
    fi
fi

echo -e "${BLUE}=== Building Zig Kernel ===${NC}"
echo -e "Kernel Type: ${CYAN}$KERNEL_TYPE_NAME${NC}"
echo -e "Architecture: ${CYAN}$ARCH_NAME${NC}"
echo -e "Mode: ${CYAN}$MODE${NC}"
echo ""

# Build the kernel
echo -e "${YELLOW}Building kernel...${NC}"
echo "Source: $KERNEL_SOURCE"
echo "Target: $ZIG_TARGET"
echo "Linker: $LINKER_SCRIPT"
echo ""

KERNEL_PATH="build/kernels/$KERNEL_NAME"

# Create output directory if it doesn't exist
mkdir -p build/kernels

if ! zig build-exe "$KERNEL_SOURCE" \
    -target "$ZIG_TARGET" \
    --script "$LINKER_SCRIPT" \
    --name "$KERNEL_NAME"; then
    echo -e "${RED}✗ Kernel build failed${NC}"
    exit 1
fi

# Move the kernel to the correct location
mv "$KERNEL_NAME" "$KERNEL_PATH"

echo -e "${GREEN}✓ Kernel built: $KERNEL_PATH${NC}"

# Verify it's a valid multiboot kernel
if command -v grub-file &> /dev/null; then
    if grub-file --is-x86-multiboot "$KERNEL_PATH"; then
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
    echo -e "${GREEN}Build complete. Kernel ready: $KERNEL_PATH${NC}"
    echo ""
    echo -e "${CYAN}Next steps:${NC}"
    echo "  Test with Bochs: ./tools/kernel_dev_harness.sh bochs"
    echo "  Host testing:    ./tools/kernel_dev_harness.sh hosted"
    echo "  Optional QEMU:   $0 -r (may have boot issues)"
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

echo -e "${BLUE}=== Running in QEMU (Optional - May Have Boot Issues) ===${NC}"
echo -e "QEMU: ${CYAN}$QEMU_SYSTEM${NC}"
echo -e "Display: ${CYAN}$MODE${NC}"
echo -e "${YELLOW}Note: Use Bochs for reliable kernel testing${NC}"

# Check if QEMU is available
if ! command -v "$QEMU_SYSTEM" &> /dev/null; then
    echo -e "${RED}✗ $QEMU_SYSTEM not found${NC}"
    echo "QEMU is optional. For reliable testing:"
    echo "  Use Bochs: ./tools/kernel_dev_harness.sh bochs"
    echo ""
    echo "To install QEMU anyway:"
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
QEMU_CMD="$QEMU_SYSTEM -kernel $KERNEL_PATH $DISPLAY_ARGS"
echo "Command: $QEMU_CMD"
echo ""

# Boot directly with QEMU - no bootloader needed!
exec $QEMU_CMD
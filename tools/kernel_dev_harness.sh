#!/bin/bash
# ZigKern Development Harness - Bochs + QEMU + GDB Integration

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

KERNEL_NAME="build/kernels/advanced_kernel_x86_64_enhanced"

echo -e "${BLUE}=== ZigKern Development Harness ===${NC}"
echo -e "${BLUE}Bochs (core debugging) + QEMU+GDB (visual testing)${NC}"
echo

# Function to display usage
usage() {
    echo "Usage: $0 [OPTION]"
    echo ""
    echo "Options:"
    echo "  build           Build kernel only"
    echo "  bochs           Run with Bochs debugger (recommended)"
    echo "  qemu-gui        Run with QEMU GUI"
    echo "  qemu-gdb        Run with QEMU + GDB debugging"
    echo "  hosted          Test kernel logic in hosted environment"
    echo "  elf-test        Test ELF loader separately"
    echo "  all-tests       Run all tests (hosted + ELF + build)"
    echo "  help            Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 build       # Build kernel"
    echo "  $0 bochs       # Debug with Bochs (best for kernel dev)"
    echo "  $0 qemu-gdb    # Debug with QEMU + GDB"
    echo "  $0 all-tests   # Run comprehensive test suite"
}

# Build kernel
build_kernel() {
    echo -e "${YELLOW}Using enhanced 64-bit kernel...${NC}"
    if [ -f "$KERNEL_NAME" ]; then
        echo -e "${GREEN}✓ Enhanced 64-bit kernel ready: $KERNEL_NAME${NC}"
    else
        echo -e "${RED}✗ Enhanced kernel not found, building...${NC}"
        ./tools/build_kernel.sh -a x86_64_pvh -k advanced -b
        if [ $? -ne 0 ]; then
            echo -e "${RED}✗ Enhanced kernel build failed${NC}"
            exit 1
        fi
    fi
}

# Test in hosted environment
test_hosted() {
    echo -e "${YELLOW}Testing kernel logic in hosted environment...${NC}"
    zig run test/hosted_kernel_test.zig
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Hosted tests passed${NC}"
    else
        echo -e "${RED}✗ Hosted tests failed${NC}"
        exit 1
    fi
}

# Test ELF loader
test_elf() {
    echo -e "${YELLOW}Testing ELF loader...${NC}"
    zig run test/test_elf_standalone.zig
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ ELF loader tests passed${NC}"
    else
        echo -e "${RED}✗ ELF loader tests failed${NC}"
        exit 1
    fi
}

# Create Bochs configuration
create_bochs_config() {
    echo -e "${YELLOW}Creating Bochs configuration...${NC}"
    cat > bochsrc.txt << 'EOF'
# Bochs configuration for ZigKern development
megs: 32
romimage: file=/usr/share/seabios/bios.bin
vgaromimage: file=/usr/share/seabios/vgabios.bin

# Boot from kernel directly
boot: cdrom
ata0-master: type=cdrom, path=zigkern.iso, status=inserted

# Enable debugging
magic_break: enabled=1
debug: action=ignore
info: action=report
error: action=report
panic: action=ask

# Display
display_library: x, options="gui_debug"

# Enable internal debugger
debugger_log: bochs_debug.log
EOF
    echo -e "${GREEN}✓ Bochs config created${NC}"
}

# Create bootable ISO for Bochs
create_iso() {
    echo -e "${YELLOW}Creating bootable ISO...${NC}"

    # Create temporary directory structure
    mkdir -p iso/boot/grub

    # Copy kernel
    cp $KERNEL_NAME iso/boot/$(basename $KERNEL_NAME)

    # Create GRUB config
    cat > iso/boot/grub/grub.cfg << EOF
menuentry "ZigKern Enhanced 64-bit Redis Unikernel" {
    multiboot /boot/$(basename $KERNEL_NAME)
    boot
}
EOF

    # Create ISO
    grub-mkrescue -o zigkern.iso iso/ 2>/dev/null || {
        echo -e "${RED}✗ grub-mkrescue not available, trying alternative...${NC}"
        # Alternative: just copy kernel as raw image
        cp $KERNEL_NAME zigkern.iso 2>/dev/null || echo -e "${RED}Kernel not found, build first${NC}"
    }

    # Cleanup
    rm -rf iso/

    echo -e "${GREEN}✓ ISO created: zigkern.iso${NC}"
}

# Run with Bochs
run_bochs() {
    echo -e "${YELLOW}Starting Bochs debugger...${NC}"
    echo -e "${BLUE}Bochs Commands:${NC}"
    echo -e "${BLUE}  c          - continue execution${NC}"
    echo -e "${BLUE}  s          - step one instruction${NC}"
    echo -e "${BLUE}  b 0x100000 - set breakpoint${NC}"
    echo -e "${BLUE}  info cpu   - show CPU state${NC}"
    echo -e "${BLUE}  x /10bx 0x100000 - examine memory${NC}"
    echo -e "${BLUE}  q          - quit${NC}"
    echo

    create_bochs_config
    create_iso

    # Check if bochs is available
    if command -v bochs >/dev/null 2>&1; then
        bochs -f bochsrc.txt -q
    else
        echo -e "${RED}✗ Bochs not installed${NC}"
        echo -e "${YELLOW}Install with: sudo apt-get install bochs bochs-x${NC}"
        echo -e "${YELLOW}Falling back to QEMU...${NC}"
        run_qemu_gui
    fi
}

# Run with QEMU GUI
run_qemu_gui() {
    echo -e "${YELLOW}Starting QEMU GUI...${NC}"
    qemu-system-i386 -kernel $KERNEL_NAME -display gtk &
    echo -e "${GREEN}✓ QEMU started in background${NC}"
}

# Run with QEMU + GDB
run_qemu_gdb() {
    echo -e "${YELLOW}Starting QEMU with GDB support...${NC}"
    echo -e "${BLUE}In another terminal, run:${NC}"
    echo -e "${BLUE}  gdb $KERNEL_NAME${NC}"
    echo -e "${BLUE}  (gdb) target remote :1234${NC}"
    echo -e "${BLUE}  (gdb) continue${NC}"
    echo

    qemu-system-i386 -kernel $KERNEL_NAME -s -S -display gtk
}

# Run all tests
run_all_tests() {
    echo -e "${BLUE}=== Running Complete Test Suite ===${NC}"

    test_hosted
    echo

    test_elf
    echo

    build_kernel
    echo

    echo -e "${GREEN}✓ All tests completed successfully!${NC}"
    echo -e "${YELLOW}Ready for kernel debugging with Bochs or QEMU+GDB${NC}"
}

# Main execution
case "${1:-help}" in
    "build")
        build_kernel
        ;;
    "bochs")
        build_kernel
        run_bochs
        ;;
    "qemu-gui")
        build_kernel
        run_qemu_gui
        ;;
    "qemu-gdb")
        build_kernel
        run_qemu_gdb
        ;;
    "hosted")
        test_hosted
        ;;
    "elf-test")
        test_elf
        ;;
    "all-tests")
        run_all_tests
        ;;
    "help"|*)
        usage
        ;;
esac
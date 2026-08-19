# ZigKern - A Minimal Kernel in Zig

A modular x86_64 kernel implementation in Zig designed for unikernel use cases with multi-threading, pluggable schedulers, and device driver support.

## Quick Start

```bash
# Install dependencies (Ubuntu/Debian)
sudo apt-get install qemu-system-x86 xorriso grub-pc-bin grub-common

# Build and run in QEMU (automatic)
./run-qemu.sh

# Or run with different options
./run-qemu.sh --help              # See all options
./run-qemu.sh -n -m 512M          # Text mode with 512MB RAM
./run-qemu.sh --serial            # Serial console output
```

## Features

- **Interactive Shell**: Full command-line interface with real-time keyboard input
- **Preemptive Multitasking**: Timer-driven scheduler with round-robin scheduling
- **Advanced Memory Management**: Free-list allocator with coalescing and statistics
- **Hardware Support**: IDT/GDT setup, PIC configuration, PS/2 keyboard driver
- **File System**: Virtual File System (VFS) with file operations and directory listing
- **System Calls**: 15 comprehensive syscalls for process/memory/file operations
- **Interrupt Handling**: Complete exception and hardware interrupt support
- **Development Ready**: Easy QEMU integration with automated build/run script

## Architecture

```
src/
├── kernel/           # Core kernel implementation
│   ├── arch/x86/     # x86 architecture (GDT, IDT, I/O)
│   ├── drivers/      # Hardware drivers (keyboard, console)
│   ├── fs/          # Virtual File System (VFS)
│   ├── mm/          # Memory management (basic + advanced allocators)
│   ├── sched/       # Preemptive scheduler with threading
│   └── syscalls/    # System call interface (15 calls)
├── proxy/           # Proxy server for development
├── bootloader/      # Limine bootloader binaries
└── docs/           # Documentation and guides
```

## Prerequisites

- **Zig**: 0.15.1 or later
- **QEMU**: For testing and development (`qemu-system-x86_64`)
- **GRUB**: For ISO creation (`grub-mkrescue`, `grub-pc-bin`)
- **Development Tools**: Modern Linux environment with GCC

## Build and Run

### Using the QEMU Runner (Recommended)
```bash
# Build and run with default settings (256MB RAM, 2 CPUs, graphics)
./run-qemu.sh

# Text-only mode (no graphics window)
./run-qemu.sh --nographic

# Serial console output
./run-qemu.sh --serial

# Custom memory and CPU settings
./run-qemu.sh -m 512M -c 4

# Enable KVM acceleration (Linux only)
./run-qemu.sh --kvm

# Build ISO only (don't run QEMU)
./run-qemu.sh --build-only

# Clean build before running
./run-qemu.sh --clean
```

### Manual Build
```bash
zig build                    # Build kernel binary
zig build kernel-freestanding # Build freestanding kernel
```

## Expected Output

When running successfully, you'll see:
- **Boot Banner**: "=== ZigKern v0.1 ==="
- **Subsystem Initialization**: GDT, IDT, PIC, memory manager, scheduler, drivers, VFS
- **Test Suite**: Memory allocation, threading, advanced memory, file system, syscalls
- **Interactive Shell**: Command prompt with available commands
  ```
  === ZigKern Interactive Shell ===
  Available commands:
    help    - Show this help
    stats   - Show system statistics
    mem     - Show memory information
    ls      - List files
    time    - Show system time
    halt    - Halt the system

  ZigKern> _
  ```

## Current Features

### ✅ **Fully Implemented & Working**
- **Interactive Shell**: Real-time keyboard input with command processing
- **Preemptive Multitasking**: Timer-driven round-robin scheduler
- **Advanced Memory Management**: Free-list allocator with coalescing
- **Hardware Drivers**: PS/2 keyboard, VGA console with scrolling
- **Virtual File System**: File operations, directory listing, file descriptors
- **Exception Handling**: Complete IDT setup with exception handlers
- **System Calls**: 15 comprehensive syscalls for all operations
- **Interrupt Support**: Timer (IRQ0) and keyboard (IRQ1) interrupts

### 🔧 **Technical Details**
- **Architecture**: x86_64 with GDT/IDT setup and PIC configuration
- **Memory**: Dual allocator system (basic + advanced with statistics)
- **Scheduling**: Preemptive with timer interrupts and thread switching
- **I/O**: VGA text mode (80x25) with real-time keyboard processing
- **Build**: Zig 0.15.1 with modern freestanding target
- **Boot**: Multiboot-compatible with GRUB bootloader

## Documentation

- [Troubleshooting Guide](docs/TROUBLESHOOTING.md) - Build and boot issues
- [Project Specifications](docs/specs.md) - Design goals and requirements

## Contributing

This project uses:
- **Language**: Zig 0.15.1+ with freestanding target
- **Bootloader**: GRUB with Multiboot2 protocol
- **Build System**: Native Zig build system (`build.zig`)
- **Testing**: QEMU with automated run script
- **Architecture**: Modular design with clean separation of concerns

### Development Workflow
1. Install prerequisites (Zig 0.15.1+, QEMU, GRUB)
2. Clone and run: `./run-qemu.sh`
3. Make changes to `src/kernel/`
4. Test with `./run-qemu.sh --clean`

See [troubleshooting guide](docs/TROUBLESHOOTING.md) for common setup issues.
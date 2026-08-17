# ZigKern - A Minimal Kernel in Zig

A modular kernel implementation in Zig language designed to be architecture-agnostic and support multiple syscalls, threading, and device drivers.

## Features
- Modular architecture for multiple CPU architectures
- Multi-threading with pluggable schedulers
- Memory management subsystem
- System call interface
- Device driver framework
- Proxy server for QEMU integration
- Unikernel use case support
 - VGA and serial console output (COM1)

## Project Structure
- `src/kernel/` - Core kernel implementation
- `src/kernel/arch/` - Architecture-specific helpers (x86 I/O)
- `src/kernel/arch/` - Architecture-specific code
- `src/kernel/mm/` - Memory management subsystem
- `src/kernel/sched/` - Threading and scheduler framework
- `src/kernel/syscalls/` - System call interface
- `src/kernel/drivers/` - Device driver framework
- `src/proxy/` - Proxy server for QEMU integration
- `docs/` - Documentation and design documents

## Prerequisites

- Zig compiler (0.11.0 or later)
- QEMU (for testing)
- xorriso (for ISO creation)
- Limine bootloader files

## Setup

1. **Install dependencies:**
   ```bash
   # Install Zig (if not already installed)
   # Visit https://ziglang.org/download/ for installation instructions
   
   # Install QEMU and xorriso
   sudo apt-get install qemu-system-x86 xorriso  # Ubuntu/Debian
   # or
   sudo pacman -S qemu-system-x86 xorriso        # Arch Linux
   ```

2. **Setup Limine:**
   ```bash
   # Run the setup script
   ./setup_limine.sh
   
   # Or manually:
   # Download Limine from https://github.com/limine-bootloader/limine
   # Build it: make
   # Copy limine-bios.sys and limine-bios-cd.bin to ./limine/
   ```

## Build and Run

### Quick Test
```bash
# Test if everything builds correctly
./test_build.sh
```

### Build Components
```bash
# Build kernel only
make kernel

# Build freestanding kernel (for ISO)
make kernel-freestanding

# Build proxy server
make proxy

# Build everything
make all
```

### Run in QEMU
```bash
# Build and run kernel with VGA + serial output
make run

# Or manually:
make iso-limine
qemu-system-x86_64 -cdrom kernel.iso -serial stdio
```

### Run with Proxy Server
```bash
# Build proxy and run with kernel
make proxy
./run-all.sh
```

## Expected Output

When running successfully, you should see:
- VGA output showing "ZigKern: Hello from kernel!"
- Serial output with the same message
- The kernel will initialize subsystems and create a test thread

## Troubleshooting

- **Build errors**: Run `./test_build.sh` to identify compilation issues
- **Missing Limine files**: Run `./setup_limine.sh` for setup instructions
- **QEMU not found**: Install QEMU system emulator
- **xorriso not found**: Install xorriso for ISO creation

Note: This project boots via the Stivale2 protocol (Limine). GRUB/Multiboot support was removed to target 64-bit native boot flow.

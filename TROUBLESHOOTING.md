# ZigKern Troubleshooting Guide

## "No config found" Error

If Limine loads but says "no config found", here are the steps to fix it:

### 1. Check Limine Configuration File

The `limine.cfg` file must be in the root of the ISO. Verify it exists:

```bash
# Build the ISO
make iso-limine

# Inspect ISO contents (using xorriso)
xorriso -indev kernel.iso -find / -type f -print
```

### 2. Verify Configuration Format

The `limine.cfg` file should look like this:

```
TIMEOUT=0

:ZigKern
PROTOCOL=stivale2
KERNEL_PATH=boot:///kernel.bin
CMDLINE=console=ttyS0
```

### 3. Check Kernel Binary

Ensure the kernel binary is properly built:

```bash
# Test kernel build
./test_build.sh

# Check if kernel binary exists
ls -la zig-out/bin/kernel_freestanding
```

### 4. Verify Limine Files

Make sure Limine BIOS files are present:

```bash
ls -la limine/
# Should show:
# limine-bios-cd.bin
# limine-bios.sys
```

### 5. Manual ISO Creation

If the Makefile approach doesn't work, try manual ISO creation:

```bash
# Create ISO root directory
mkdir -p iso_root

# Copy files
cp zig-out/bin/kernel_freestanding iso_root/kernel.bin
cp limine.cfg iso_root/
cp limine/limine-bios.sys iso_root/
cp limine/limine-bios-cd.bin iso_root/

# Create ISO
xorriso -as mkisofs -b limine-bios-cd.bin -no-emul-boot -boot-load-size 4 \
    -boot-info-table --protective-msdos-label -o kernel.iso iso_root

# Install Limine BIOS (if limine tool is available)
limine bios-install kernel.iso
```

### 6. Validate Limine Config

Ensure your `limine.cfg` matches the minimal example shown above and is placed at the ISO root. Rebuild the ISO:

```bash
make iso-limine
```

## Common Issues

### Build Errors
- Run `./test_build.sh` to identify compilation issues
- Ensure Zig compiler is installed and up to date
- Check that all source files are present

### Missing Limine Files
- Run `./setup_limine.sh` for setup instructions
- Download Limine from https://github.com/limine-bootloader/limine
- Build Limine: `make`
- Copy required files to `./limine/`

### QEMU Issues
- Install QEMU: `sudo apt-get install qemu-system-x86`
- Try different QEMU options:
  ```bash
  qemu-system-x86_64 -cdrom kernel.iso -serial stdio -display gtk
  ```

### Kernel Not Loading
- Check that the kernel binary is valid ELF format
- Verify Stivale2 header is present
- Ensure linker script is correct

## Getting Help

If you're still having issues:

1. List ISO contents: `xorriso -indev kernel.iso -find / -type f -print`
2. Check the QEMU serial output for error messages
3. Verify all prerequisites are installed
4. Try building with verbose output: `make iso-limine V=1`

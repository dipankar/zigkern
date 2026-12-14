# ZigKern Debugging Guide

This guide covers debugging tools and techniques for developing ZigKern.

> **Note:** parts of this guide were written for an earlier 32-bit layout. Paths such as `build/boot_test.ld`, `src/kernel.zig`, the kernels built by `tools/build_kernel.sh` / `tools/kernel_dev_harness.sh`, and scripts such as `test_redis_compat.sh`, `build_test_app.sh` and `app_test_harness.sh` may no longer exist. The Bochs, QEMU+GDB and triple-fault techniques still apply. Build with `zig build <target>` (Zig 0.16) as described in the [README](../README.md).

## Debugging Tools Overview

ZigKern provides multiple debugging approaches depending on the type of issue:

| Tool | Best For | Output | Use Case |
|------|----------|--------|----------|
| Bochs Debugger | Boot issues, CPU state | Text console | Triple faults, early boot |
| QEMU + GDB | Source debugging | Visual IDE | Logic errors, memory issues |
| Host Testing | Application logic | Native output | Compatibility verification |
| Build Analysis | Compilation issues | Build logs | Syntax, linking errors |

## 1. Bochs Debugging (Core Debugging)

### When to Use Bochs
- Kernel won't boot (boot loops)
- Triple fault errors
- Early initialization problems
- CPU state analysis
- Memory management issues

### Starting Bochs Debug Session
```bash
# Launch Bochs with built-in debugger
./tools/kernel_dev_harness.sh bochs
```

### Bochs Commands
```
<bochs:1> c                    # Continue execution
<bochs:2> s                    # Step one instruction
<bochs:3> info registers       # Show all registers
<bochs:4> info cpu             # Show CPU state
<bochs:5> x /10i $eip         # Disassemble at current IP
<bochs:6> x /10x 0x100000     # Examine memory
<bochs:7> break 0x100000       # Set breakpoint
<bochs:8> info break           # List breakpoints
<bochs:9> delete 1             # Delete breakpoint 1
<bochs:10> quit                # Exit debugger
```

### Common Bochs Debugging Scenarios

#### Boot Loop Detection
```
<bochs:1> break 0x100000      # Break at kernel entry
<bochs:2> c                   # Continue
# If it never hits, multiboot issue
# If it hits repeatedly, infinite loop
```

#### Triple Fault Analysis
```
<bochs:1> c                   # Run until triple fault
# Bochs will show:
# "Triple fault encountered, entering shutdown state"
<bochs:2> info registers      # Check register state
<bochs:3> x /10i $eip        # See what instruction failed
```

### Bochs Configuration Files
- **Location**: `build/bochsrc.txt`
- **BIOS Path**: Uses `/usr/share/seabios/bios.bin`
- **Display**: Terminal mode for debugging
- **Serial**: Redirected to console

## 2. QEMU + GDB Debugging (Visual Debugging)

### When to Use QEMU+GDB
- Source-level debugging
- Variable inspection
- Complex logic errors
- Memory corruption tracking
- System call tracing

### Starting GDB Debug Session
```bash
# Launch QEMU with GDB server
./tools/kernel_dev_harness.sh qemu-gdb
```

### GDB Setup
```bash
# In another terminal
gdb build/kernels/advanced_kernel_x86

# Connect to QEMU
(gdb) target remote localhost:1234

# Load symbols
(gdb) symbol-file build/kernels/advanced_kernel_x86

# Set breakpoints
(gdb) break _start
(gdb) break main
(gdb) break kernel_panic
```

### Useful GDB Commands for Kernel Debugging
```bash
# Memory examination
(gdb) x/10i $pc              # Disassemble current location
(gdb) x/10x 0xb8000          # Examine VGA buffer
(gdb) x/s 0x104000           # Examine string

# Stack analysis
(gdb) bt                     # Backtrace
(gdb) info frame             # Current frame info
(gdb) up/down               # Navigate stack frames

# Variable inspection
(gdb) print variable_name
(gdb) print *ptr
(gdb) print heap_offset

# Stepping
(gdb) step                   # Step into functions
(gdb) next                   # Step over functions
(gdb) continue               # Continue execution
```

### GDB Memory Layout Commands
```bash
# Check memory regions
(gdb) info mem

# Check multiboot info
(gdb) x/10x 0x100000         # Kernel load address
(gdb) x/10x 0xb8000          # VGA text buffer
(gdb) x/10x $esp             # Stack pointer
```

## 3. Host System Testing

### When to Use Host Testing
- Application compatibility verification
- Quick logic testing without kernel overhead
- Syscall requirement analysis
- Performance baseline establishment

### Host Testing Commands
```bash
# Test application compatibility
./tools/kernel_dev_harness.sh hosted

# Test Redis specifically
./tools/test_redis_compat.sh

# Build and test custom applications
./tools/build_test_app.sh my_app
./build/binaries/my_app
```

### Host Testing Benefits
- **Fast iteration**: No kernel build/boot cycle
- **Full debugging**: Use standard Linux debugging tools
- **System call tracing**: Use `strace` to see what the app needs
- **Memory profiling**: Use `valgrind` for memory issues

## 4. Common Issues and Solutions

### Boot Loop / Kernel Won't Start

**Symptoms**: QEMU keeps restarting, shows "Booting from ROM..." repeatedly, never reaches kernel code

This is a common issue that can affect all kernels in the system. The problem is typically related to QEMU kernel loading rather than individual kernel issues.

**Debug Steps**:
1. **Verify multiboot compliance** (should pass):
```bash
grub-file --is-x86-multiboot build/kernels/kernel_name
# Should output nothing (success) or show "is multiboot"
```

2. **Test with different QEMU versions/flags**:
```bash
# Try with memory specification
qemu-system-i386 -kernel kernel_name -m 32 -nographic

# Try with different machine type
qemu-system-i386 -kernel kernel_name -machine pc -nographic

# Try absolute path
qemu-system-i386 -kernel $(pwd)/build/kernels/kernel_name -nographic
```

3. **Use Bochs for detailed analysis**:
```bash
./tools/kernel_dev_harness.sh bochs
<bochs:1> break 0x100000    # Break at kernel load address
<bochs:2> c                 # Continue
<bochs:3> info registers    # Check if we reach the breakpoint
```

4. **Try alternative boot methods**:
```bash
# Create bootable ISO (sometimes more reliable)
mkdir -p /tmp/iso_test/boot/grub
echo 'menuentry "Test" { multiboot /boot/kernel }' > /tmp/iso_test/boot/grub/grub.cfg
cp kernel_name /tmp/iso_test/boot/kernel
grub-mkrescue -o test.iso /tmp/iso_test
qemu-system-i386 -cdrom test.iso
```

**Known Working Solutions**:
1. **Use host testing instead**: For development, use `./tools/kernel_dev_harness.sh hosted`
2. **Component testing**: Test individual modules with `./tools/test_runner.sh`
3. **Alternative emulators**: Try Bochs instead of QEMU for debugging
4. **Different QEMU versions**: Some QEMU versions handle `-kernel` flag differently

**Common Causes**:
- **QEMU configuration issue**: Modern QEMU versions may have different kernel loading behavior
- **System environment**: Missing dependencies or conflicting virtualization
- **Kernel format issues**: Even with valid multiboot headers, kernel format may cause loading failures
- **Memory constraints**: QEMU may fail to allocate sufficient memory for kernel loading

**Development Workflow Recommendation**:
Since kernel boot issues can be environment-dependent, use this workflow:
1. **Start with hosted testing**: `./tools/kernel_dev_harness.sh hosted`
2. **Validate logic**: Test application compatibility and kernel logic
3. **Use Bochs for debugging**: More reliable for kernel-level debugging
4. **Try multiple boot approaches**: ISO, different QEMU flags, alternative emulators

### Triple Fault Errors

**Symptoms**: Bochs reports "Triple fault encountered"

**Debug Steps**:
```bash
# Run in Bochs to catch triple fault
./tools/kernel_dev_harness.sh bochs
<bochs:1> c
# When it triple faults:
<bochs:2> info registers
<bochs:3> x /10i $eip
```

**Common Causes**:
- Stack overflow
- Invalid memory access
- Corrupted page tables
- Hardware exception without handler

### Memory Issues

**Symptoms**: Random crashes, data corruption, heap exhaustion

**Debug with GDB**:
```bash
# Check heap state
(gdb) print heap_offset
(gdb) print heap_memory.len

# Check for stack overflow
(gdb) info registers
(gdb) print $esp
(gdb) x/10x $esp
```

**Host Testing for Memory Issues**:
```bash
# Use valgrind on host
valgrind --tool=memcheck ./build/binaries/test_app
```

### Application Won't Load

**Symptoms**: ELF loading fails, application doesn't start

**Debug Steps**:
1. Test application on host system first
2. Check ELF format compatibility
3. Verify syscall requirements

```bash
# Test on host
./tools/kernel_dev_harness.sh hosted

# Check ELF format
file build/binaries/app_name
readelf -h build/binaries/app_name

# Trace syscalls needed
strace ./build/binaries/app_name 2>&1 | head -20
```

### Build Issues

**Symptoms**: Compilation errors, linking failures

**Debug Steps**:
```bash
# Clean build
rm -rf .zig-cache/
./tools/build_kernel.sh -k simple -b

# Check Zig version
zig version

# Verbose build output
zig build-exe src/kernel.zig -target x86-freestanding --script build/boot_test.ld --name test --verbose
```

## 5. Advanced Debugging Techniques

### Memory Layout Analysis
```bash
# Examine kernel memory layout
objdump -h build/kernels/kernel_name

# Check section addresses
readelf -S build/kernels/kernel_name

# Verify multiboot header location
hexdump -C build/kernels/kernel_name | grep -A 5 -B 5 "02 b0 ad 1b"
```

### Performance Debugging
```bash
# Time kernel boot
time ./tools/build_kernel.sh -k simple -m nographic

# Memory usage analysis
./tools/app_test_harness.sh memory

# Compare with host performance
./tools/kernel_dev_harness.sh hosted
```

### Network Debugging (Future)
```bash
# Monitor network packets
tcpdump -i lo port 6379

# Test Redis protocol
redis-cli ping
```

## 6. Debug Output and Logging

### Kernel Debug Output
```zig
// Add debug prints to kernel code
print_string("Debug: Reached function X\\n");
print_hex(variable_value);
```

### Build Debug Versions
```bash
# Build with debug information
zig build-exe src/kernel.zig -target x86-freestanding --script build/boot_test.ld --name debug_kernel --debug
```

### Log Files
- **Bochs logs**: `build/bochs_debug.log`
- **QEMU logs**: Use `-d guest_errors,cpu_reset`
- **Serial output**: Captured in development harness

## 7. Debugging Workflow

### For New Kernel Development
1. Start with `simple` kernel type
2. Test basic boot with Bochs
3. Add functionality incrementally
4. Use host testing for application logic
5. Switch to `syscall` then `advanced` types

### For Application Integration
1. Test application on host first
2. Identify syscall requirements with `strace`
3. Build compatible kernel with needed syscalls
4. Debug loading issues with GDB
5. Optimize with performance tools

### For Production Issues
1. Reproduce in development environment
2. Use Bochs for system-level issues
3. Use GDB for application-level issues
4. Add debug output strategically
5. Test fixes incrementally

## 8. Tool-Specific Tips

### Bochs Tips
- Use `info cpu` frequently to check CPU state
- Set breakpoints at critical addresses (0x100000, 0x102000)
- Use `x /10i $eip` to see upcoming instructions
- Check stack with `x /10x $esp`

### GDB Tips
- Always load symbols with `symbol-file`
- Use `info registers` for CPU state
- Set breakpoints early (like `_start`)
- Use `x/i $pc` to see current instruction

### QEMU Tips
- Use `-monitor stdio` for QEMU commands
- Add `-d guest_errors` for error logging
- Use `-nographic` for serial console debugging
- Try `-machine q35` for better hardware emulation

This comprehensive debugging guide should help you troubleshoot any issues in ZigKern development!
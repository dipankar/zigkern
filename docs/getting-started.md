# Getting Started with ZigKern

> ZigKern is an experimental research prototype and cannot yet run Linux binaries. See the "Status" section of the [README](../README.md).

## Quick Start

### Prerequisites

- Zig 0.16 (the build uses 0.16 standard-library APIs; older versions will not work)
- QEMU for testing
- Python 3 plus `file`, `readelf`, `objdump`, `strace` and `ldd` for the binary analyzer

### Building the Framework

```bash
# Default install step: multiboot kernel + proxy
zig build

# Build specific kernel types
zig build kernel-universal      # Demo of the intended load/run flow
zig build kernel-freestanding   # Hobby kernel (console, mm, sched, VFS, shell)
zig build kernel-simple         # Simple modular demo
# kernel-redis currently fails: its source file is missing from the repo
```

### Testing with Real Binaries

Test the framework with actual system binaries:

```bash
./tools/test_real_binaries.sh
```

This script analyzes binaries on your system and prints heuristic compatibility ratings. It does not run them on ZigKern.

### Basic Usage

1. **Identify your binary type**: Use the binary analyzer to understand requirements
   ```bash
   python3 tools/binary_analyzer.py /path/to/your/binary
   ```

2. **Build a kernel**: `zig build kernel-universal`. The kernel cannot yet load your binary; this step only exercises the build.

3. **Try QEMU**: `./test_qemu.sh` boots `kernel-universal` with `qemu-system-x86_64 -kernel`. This path is unverified: the kernel has no Multiboot or PVH header, and it produces no output yet.

## Development Workflow

### Adding New Syscalls

1. **Identify syscall category** (see [Architecture](architecture.md))
2. **Add to appropriate plugin** in `src/modules/syscall_plugin_system.zig`
3. **Implement handler** in `src/modules/working_syscalls.zig`
4. **Test thoroughly** using the test suite

### Creating Application Profiles

For new web frameworks or application types:

1. **Add profile** to `src/modules/web_app_profiles.zig`
2. **Specify memory requirements** and syscall dependencies
3. **Test with real applications**

### Running Tests

```bash
# Compiles the hosted framework module. It currently declares no `test`
# blocks, so no tests execute yet.
zig build test
```

## Performance

Nothing has been measured yet. The design targets (cold start, memory, syscall overhead) are listed in the README roadmap.

## Troubleshooting

### Common Issues

1. **Binary not loading**: Ensure it's a statically-linked x86_64 ELF binary
2. **Missing syscalls**: Check logs for unimplemented syscalls and add them
3. **Memory issues**: Adjust heap size in application profile
4. **Boot failures**: Check QEMU configuration and kernel build

### Debug Mode

All targets are already built in Debug mode (`build.zig` hard-codes `.Debug`).

### Getting Help

- Check [Architecture](architecture.md) for system overview
- Run test suite to validate your setup
- Use binary analyzer for compatibility assessment
- Review existing profiles for similar applications
# Getting Started with ZigKern

## Quick Start

### Prerequisites

- Zig 0.11+ (latest stable recommended)
- QEMU for testing
- GCC for test binary compilation

### Building the Framework

```bash
# Build all kernel variants
zig build

# Build specific kernel types
zig build kernel-universal      # Universal framework
zig build kernel-simple         # Simple modular demo
zig build kernel-redis          # Redis-optimized example
```

### Testing with Real Binaries

Test the framework with actual system binaries:

```bash
./tools/test_real_binaries.sh
```

This script analyzes binaries on your system and shows ZigKern compatibility ratings.

### Basic Usage

1. **Identify your binary type**: Use the binary analyzer to understand requirements
   ```bash
   python3 tools/binary_analyzer.py /path/to/your/binary
   ```

2. **Build appropriate kernel**: Choose based on your application needs
   - `kernel-universal`: Best for most applications
   - `kernel-simple`: For learning and development
   - `kernel-redis`: Optimized example for Redis-like applications

3. **Test with QEMU**: Boot your kernel with the target binary
   ```bash
   ./tools/kernel_dev_harness.sh
   ```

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
# Build and run comprehensive test suite
zig build test

# Test specific components
zig test src/tests/framework_test_suite.zig
```

## Performance Expectations

| Metric | Traditional Container | ZigKern | Improvement |
|--------|----------------------|---------|-------------|
| Cold Start | 1-5 seconds | 3-200ms | 10-1000x |
| Memory Usage | 200MB-1GB | 12MB-128MB | 3-10x |
| Syscall Overhead | Context switch | <1000ns | 10-100x |

## Troubleshooting

### Common Issues

1. **Binary not loading**: Ensure it's a statically-linked x86_64 ELF binary
2. **Missing syscalls**: Check logs for unimplemented syscalls and add them
3. **Memory issues**: Adjust heap size in application profile
4. **Boot failures**: Check QEMU configuration and kernel build

### Debug Mode

Enable detailed logging by building with debug flags:

```bash
zig build -Doptimize=Debug
```

### Getting Help

- Check [Architecture](architecture.md) for system overview
- Run test suite to validate your setup
- Use binary analyzer for compatibility assessment
- Review existing profiles for similar applications
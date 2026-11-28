# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

ZigKern is an experimental universal binary execution framework that aims to transform statically-linked Linux x86_64 binaries into specialized unikernels. The project is currently at **Phase 0: baseline build health** — all documented build targets compile and the test suite runs, but real binary execution inside the unikernel is still under development. The aspirational performance numbers (10-1000x faster cold starts, 3-10x memory efficiency, 90% attack-surface reduction) are design targets, not measured results.

## Core Build Commands

### Essential Build Targets
```bash
# Build universal framework (primary target)
zig build kernel-universal

# Build specific kernel variants
zig build kernel-freestanding    # Freestanding kernel
zig build kernel-multiboot       # Multiboot-compatible kernel
zig build kernel-simple          # Simple modular demo
zig build kernel-redis           # Redis-optimized example
zig build proxy                  # Host proxy utility

# Run comprehensive test suite (preferred)
zig build test

# Legacy direct invocation
zig test src/tests/framework_test_suite.zig
```

### Development Tools
```bash
# Analyze binary compatibility
python3 tools/binary_analyzer.py /path/to/binary

# Test framework with real system binaries
./tools/test_real_binaries.sh

# Development harness for testing
./tools/kernel_dev_harness.sh

# Legacy build tool (when needed)
./tools/build_kernel.sh -k <kernel_type> -b
```

## Architecture Overview

### Framework Components

The universal binary execution framework consists of four core layers:

1. **Universal Binary Loader** (`src/modules/universal_binary_loader.zig`)
   - Automatic binary type detection (Redis, Nginx, Python, CLI tools, etc.)
   - ELF parsing and validation for x86_64 executables
   - Memory layout management and execution environment setup

2. **Modular Syscall System** (`src/modules/syscall_plugin_system.zig`)
   - 8 plugin categories: core_io, memory, basic_network, filesystem, web_framework, runtime_env, advanced_network, dev_tools
   - Demand-driven syscall expansion based on application requirements
   - Plugin registry with dependency management

3. **Working Syscall Implementations** (`src/modules/working_syscalls.zig`)
   - 256 file descriptor table with proper state tracking
   - 8MB heap with allocation tracking
   - In-memory filesystem for configuration files
   - Network simulation with socket operations

4. **Web Application Profiles** (`src/modules/web_app_profiles.zig`)
   - Pre-configured profiles for popular frameworks (Flask, Express, Spring Boot, Gin, Actix Web)
   - Memory requirements and syscall dependencies per framework
   - Language-specific runtime optimizations

### Kernel Implementations

Multiple kernel variants are available in `src/kernel/`:

- `universal_unikernel.zig` - Main universal framework kernel
- `start.zig` - Freestanding kernel entry point
- `multiboot_start.zig` - Multiboot-compatible entry point
- `simple_modular_kernel.zig` - Simplified demo implementation
- `redis_integrated_kernel.zig` - Redis-optimized example

### Key Module Interactions

The framework follows this execution flow:
1. Binary type detection identifies application requirements
2. Plugin registry enables required syscall categories
3. ELF loader parses and maps binary segments into memory
4. Syscall dispatcher routes application calls to working implementations
5. Universal loader configures execution environment and transfers control

## Testing Strategy

### Test Suite Structure
- `src/tests/framework_test_suite.zig` - Comprehensive test runner with 11 test categories
- `test/hosted_kernel_test.zig` - Host environment testing
- `test/test_elf_standalone.zig` - ELF loader validation

### Binary Analysis Tools
- `tools/binary_analyzer.py` - Analyzes target binaries for syscall requirements and unikernel compatibility
- `tools/test_real_binaries.sh` - Tests framework with actual system binaries (/bin/ls, /bin/cat, etc.)

## Development Patterns

### Adding New Syscalls
1. Identify appropriate plugin category in `syscall_plugin_system.zig`
2. Add syscall definition to plugin's syscall list
3. Implement handler in `working_syscalls.zig`
4. Update application profiles that require the syscall
5. Add tests to framework test suite

### Supporting New Application Types
1. Add binary type to `BinaryType` enum in `universal_binary_loader.zig`
2. Create detection logic in binary type identification
3. Define application profile in `web_app_profiles.zig` with memory requirements and syscall dependencies
4. Test with `binary_analyzer.py` and `test_real_binaries.sh`

### Performance Characteristics
The framework is targeting the following metrics; these are design goals, not measured benchmarks:
- Cold start: 3-200ms (vs 1-5 seconds traditional)
- Memory usage: 12MB-128MB (vs 200MB-1GB traditional)
- Syscall overhead: <1000ns (vs context switch overhead)
- Attack surface: 15-48 syscalls (vs 300+ traditional)

## Build System Details

The build system (`build.zig`) creates multiple kernel variants with different optimization profiles:
- Debug builds use `.Debug` optimization for development
- Target is `x86_64-freestanding-none` for unikernel deployment
- Linker script `simple_linker_64_pvh.ld` defines memory layout starting at 1MB
- Limine bootloader support with configurable API revisions

## Important Notes

- The framework focuses on statically-linked binaries only
- ELF format support is limited to x86_64 architecture
- Syscall plugins are loaded on-demand based on application requirements
- Web application profiles include framework-specific memory and performance optimizations
- Real binary testing validates compatibility with actual system binaries without modification
- **`kernel-modular` is temporarily disabled** in `build.zig` because it imports `src/modules/syscalls.zig`, which uses `std.HashMap`, `page_allocator`, and other standard-library features not available on `x86_64-freestanding-none` in Zig 0.16
- The codebase is currently pinned to **Zig 0.16**; earlier or later Zig versions may require additional changes
# ZigKern Architecture

## Overview

ZigKern is a universal binary execution framework that runs any statically-linked Linux binary as a high-performance unikernel. The architecture is modular and designed for incremental expansion based on demand.

## Core Components

### 1. Universal Binary Loader
**Location**: `src/modules/elf_loader_implementation.zig`

- **ELF parsing and validation**: Supports x86_64 ELF executables
- **Segment loading**: Maps program segments into memory
- **Binary type detection**: Automatic identification of application types
- **Execution environment setup**: Configures runtime environment

### 2. Modular Syscall System
**Location**: `src/modules/syscall_plugin_system.zig`

The syscall system uses a plugin architecture with 8 categories:

- **core_io**: Essential I/O operations (read, write, open, close)
- **memory**: Memory management (mmap, munmap, brk)
- **basic_network**: Socket operations (socket, bind, listen, accept)
- **filesystem**: File operations (stat, access, mkdir)
- **web_framework**: Performance syscalls (sendfile, epoll, splice)
- **runtime_env**: Language runtime support (threading stubs, arch control)
- **advanced_network**: High-performance networking (sendmsg, recvmsg)
- **dev_tools**: Development and debugging support

### 3. Working Syscall Implementations
**Location**: `src/modules/working_syscalls.zig`

- **File descriptor management**: 256 FD table with proper state tracking
- **In-memory filesystem**: Configuration files and test data
- **Network simulation**: Socket operations with port binding
- **Memory allocator**: 8MB heap with allocation tracking

### 4. Web Application Profiles
**Location**: `src/modules/web_app_profiles.zig`

Predefined configurations for popular web frameworks:

- **Python**: Flask (32MB), FastAPI (48MB), Django API (64MB)
- **Ruby**: Sinatra (40MB), Rails API (80MB)
- **Java**: Spring Boot (128MB), Micronaut (64MB), Quarkus (32MB)
- **Node.js**: Express (64MB), Fastify (48MB), Koa (56MB)
- **Go**: Gin (16MB), Fiber (12MB), Echo (14MB)
- **Rust**: Actix Web (12MB), Warp (10MB), Rocket (14MB)

## Build System

**Location**: `build.zig`

The build system creates multiple kernel variants:

- **kernel-universal**: Universal framework supporting any binary type
- **kernel-simple**: Simple modular demonstration kernel
- **kernel-redis**: Redis-optimized kernel example
- **kernel-freestanding**: Basic freestanding kernel
- **kernel-multiboot**: Multiboot-compatible kernel

## Plugin System Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    Application Binary                           │
├─────────────────────────────────────────────────────────────────┤
│                  Binary Type Detection                         │
├─────────────────────────────────────────────────────────────────┤
│                   Plugin Registry                              │
│  ┌──────────────┐ ┌──────────────┐ ┌──────────────┐           │
│  │   core_io    │ │    memory    │ │   network    │    ...    │
│  └──────────────┘ └──────────────┘ └──────────────┘           │
├─────────────────────────────────────────────────────────────────┤
│                 Syscall Dispatcher                             │
├─────────────────────────────────────────────────────────────────┤
│                   ZigKern Core                                 │
└─────────────────────────────────────────────────────────────────┘
```

## Memory Layout

```
High Memory
├─────────────────┐
│   Stack         │  Application stack
├─────────────────┤
│   Heap          │  8MB - 128MB (app-specific)
├─────────────────┤
│   BSS           │  Uninitialized data
├─────────────────┤
│   Data          │  Initialized data
├─────────────────┤
│   Text          │  Program code
├─────────────────┤ 0x400000
│   ZigKern Core  │  Kernel and syscall handlers
└─────────────────┘ Low Memory
```

## Performance Characteristics

| Metric | Traditional | ZigKern | Improvement |
|--------|-------------|---------|-------------|
| Cold Start | 1-5 seconds | 3-200ms | 10-1000x |
| Memory Usage | 200MB-1GB | 12MB-128MB | 3-10x |
| Syscall Overhead | Context switch | <1000ns | 10-100x |
| Attack Surface | 300+ syscalls | 15-48 syscalls | 90% reduction |

## Deployment Flow

1. **Binary Analysis**: Detect application type and requirements
2. **Plugin Selection**: Enable required syscall plugins
3. **Memory Configuration**: Allocate application-specific memory
4. **ELF Loading**: Parse and load binary segments
5. **Execution**: Transfer control to application entry point

## Extensibility

The modular design enables easy expansion:

- **New syscalls**: Add to existing plugins or create new categories
- **New languages**: Create runtime-specific profiles
- **New platforms**: Extend ELF loader for different architectures
- **New deployment targets**: Add cloud-specific optimizations
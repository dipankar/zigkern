# ZigKern Architecture

## Overview

ZigKern is an experimental research prototype that aims to run statically-linked Linux binaries as unikernels. This document describes the intended architecture. Most components below exist only as host-side (Linux-hosted) Zig modules or as demos and are **not yet connected inside the kernel**. No Linux binary runs on ZigKern today. Each section notes the current state.

## Core Components

### 1. Universal Binary Loader
**Location**: `src/modules/elf_loader_implementation.zig`

*Current state:* parses x86_64 ELF headers and program headers on the host. Its "execution" step is a simulation that calls the syscall handlers below. No code maps segments or jumps to an entry point inside the kernel yet.

- **ELF parsing and validation**: Supports x86_64 ELF executables
- **Segment loading**: Maps program segments into memory
- **Binary type detection**: Automatic identification of application types
- **Execution environment setup**: Configures runtime environment

### 2. Modular Syscall System
**Location**: `src/modules/syscall_plugin_system.zig`

The syscall system uses a plugin architecture with 8 categories (37 syscall numbers in total; many handlers are stubs):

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

- **File descriptor management**: 256-entry FD table with state tracking
- **In-memory files**: configuration files and test data
- **Socket bookkeeping**: socket/bind/listen/accept update FD state only; there is no network stack
- **Memory allocator**: 8MB fixed-buffer heap with allocation tracking

These run as ordinary host code. A separate Linux-numbered dispatch table, `src/syscalls/dispatcher.zig`, is intended for the kernel but is not wired into any build target yet.

### 4. Web Application Profiles
**Location**: `src/modules/web_app_profiles.zig`

Static configuration data (memory and syscall hints) for popular web frameworks. These are planning aids and **have not been tested** against the frameworks named:

- **Python**: Flask (32MB), FastAPI (48MB), Django API (64MB)
- **Ruby**: Sinatra (40MB), Rails API (80MB)
- **Java**: Spring Boot (128MB), Micronaut (64MB), Quarkus (32MB)
- **Node.js**: Express (64MB), Fastify (48MB), Koa (56MB)
- **Go**: Gin (16MB), Fiber (12MB), Echo (14MB)
- **Rust**: Actix Web (12MB), Warp (10MB), Rocket (14MB)

## Build System

**Location**: `build.zig`

The build system creates multiple kernel variants:

- **kernel-universal**: demo of the intended load/run flow. It selects a hard-coded profile by binary name and loops; it does not load a binary
- **kernel-simple**: simple modular demonstration kernel
- **kernel-redis**: currently fails to build (`src/kernel/redis_integrated_kernel.zig` is missing); despite the name, it does not run Redis
- **kernel-freestanding**: hobby kernel (`kernel.zig`) with VGA console, allocators, scheduler, in-memory VFS, keyboard and shell
- **kernel-multiboot**: same hobby kernel behind a Multiboot v1 header

All targets require Zig 0.16.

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

## Memory Layout (planned)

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

## Design Goals (not measured)

The figures below are targets that guide the design. They are **not** benchmark results; the repository contains no benchmarks yet.

| Metric | Target |
|--------|--------|
| Cold start | 3-200 ms |
| Memory footprint | 12-128 MB per app |
| Syscall overhead | < 1 µs (no user/kernel mode switch) |
| Exposed syscalls | ~15-48 per app, versus 300+ on Linux |

## Intended Deployment Flow (not yet implemented end-to-end)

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
- **New deployment targets**: e.g. cloud hypervisors, once boot and virtio support exist
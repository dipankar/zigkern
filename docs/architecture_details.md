# Kernel Architecture Abstractions

## Modular Design Principles

The kernel follows a layered architecture with well-defined interfaces between components:

1. **Hardware Abstraction Layer (HAL)**
   - Located in `src/kernel/arch/`
   - Provides architecture-specific implementations
   - Abstracts CPU, MMU, and platform differences

2. **Core Kernel Services**
   - Memory Management (`src/kernel/mm/`)
   - Scheduler (`src/kernel/sched/`)
   - System Calls (`src/kernel/syscalls/`)
   - Device Drivers (`src/kernel/drivers/`)

3. **User Interface**
   - System call interface for applications
   - Proxy server for host communication

## Interface Definitions

### Architecture Interface
```zig
// Pseudo-code for architecture interface
const ArchInterface = struct {
    fn init() void;
    fn get_stack_pointer() usize;
    fn set_stack_pointer(usize) void;
    fn enable_interrupts() void;
    fn disable_interrupts() void;
};
```

### Memory Manager Interface
```zig
// Pseudo-code for memory manager interface
const MemoryManager = struct {
    fn init() void;
    fn allocate_pages(num_pages: usize) ?[]u8;
    fn free_pages(ptr: []u8) void;
    fn map_virtual_to_physical(virt: usize, phys: usize) void;
};
```

### Scheduler Interface
```zig
// Pseudo-code for scheduler interface
const Scheduler = struct {
    fn init() void;
    fn create_thread(entry: fn() void) !Thread;
    fn schedule() void;
    fn yield() void;
};
```

## Cross-Architecture Support

To support multiple architectures:
1. Each architecture implements the common interfaces
2. Build system selects the appropriate architecture module
3. Core kernel code remains architecture-agnostic
4. Conditional compilation for architecture-specific features
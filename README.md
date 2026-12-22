# ZigKern

An experimental x86_64 kernel in Zig, built to explore running statically-linked Linux binaries as unikernels.

![Language: Zig](https://img.shields.io/badge/language-Zig-f7a41d) ![License: MIT](https://img.shields.io/badge/license-MIT-blue)

## Status

**Experimental research prototype.** ZigKern cannot yet run a Linux binary. The repository holds a small hobby kernel, a few host-side building blocks for a Linux-compatible syscall layer, and a demo "universal" kernel that walks through the intended flow without loading or executing anything. Expect rough edges and APIs that change.

### What works today

- **Hobby kernel** (`kernel-freestanding`, `kernel-multiboot` → `src/kernel/kernel.zig`): VGA text console, PIC setup, a bump allocator and a free-list allocator, a round-robin thread scheduler, an in-memory VFS, a PS/2 keyboard driver and a small interactive shell (`help`, `stats`, `mem`, `ls`, `time`). It uses its own internal syscall numbering, called as functions (no `syscall`/`int 0x80` entry yet). GDT and IDT tables are built, but the `lgdt`/`lidt` instructions are still commented out.
- **Host-side building blocks** (`src/modules/`, compiled for Linux):
  - x86_64 ELF header and program-header parsing (`elf_loader_implementation.zig`).
  - Simulated Linux syscall handlers over a 256-entry in-memory file descriptor table: `read`, `write`, `open`, `close`, `socket`, `bind`, `listen`, `accept`, `mmap`, `munmap`, `brk`, `exit` (`working_syscalls.zig`). Sockets are bookkeeping only; there is no network stack.
  - A syscall plugin registry that groups 37 Linux syscall numbers into 8 categories (core_io, memory, basic_network, filesystem, web_framework, runtime_env, advanced_network, dev_tools). Several handlers are stubs (`syscall_plugin_system.zig`).
  - A table of application profiles (memory and syscall hints for Flask, Express, Gin and others). These are static data and have not been tested against those frameworks (`web_app_profiles.zig`).
- **Linux-numbered dispatcher** (`src/syscalls/dispatcher.zig`): a table for read, write, close, stat, fstat, lseek, mmap, munmap, brk, getpid and exit with errno mapping. No build target uses it yet.
- **Binary analyzer** (`tools/binary_analyzer.py`): reports a binary's ELF layout, dynamic dependencies and syscall usage (static via `objdump`, dynamic via `strace -c`). Its `--generate` option refers to kernel templates that are no longer in the repo, so it does not work.
- **Host proxy** (`zig build proxy`): a TCP echo server on `127.0.0.1:<port>` (default 8080), a placeholder for future host/guest forwarding.

### Not working yet

- Loading and jumping to an ELF entry point inside the kernel. The "universal" kernel (`kernel-universal`) picks a hard-coded profile by binary name, runs a timed loop and halts. Its logger is a no-op, so it produces no output.
- A real Linux syscall ABI entry point in the kernel, a network stack, block devices and a filesystem.
- Running Redis, SQLite, web frameworks or any other real application.
- `zig build test` builds `src/tests/framework_test_suite.zig`, but that file declares no `test` blocks, so no tests run. Its `run_all_tests` runner is not wired in.
- `zig build kernel-redis` fails: `build.zig` refers to `src/kernel/redis_integrated_kernel.zig`, which is not in the repository. `kernel-modular` is disabled in `build.zig`.

## Build

Requires **Zig 0.16**. `build.zig` uses the 0.15+ `root_module` API and the proxy uses 0.16's `std.process.Init`/`std.Io`. There is no `build.zig.zon` pinning a version. Earlier or later Zig releases will probably need changes.

```bash
git clone https://github.com/dipankar/zigkern
cd zigkern

zig build kernel-universal      # demo "universal" kernel -> zig-out/bin/kernel_universal_framework
zig build kernel-freestanding   # hobby kernel, Limine-style entry (start.zig)
zig build kernel-multiboot      # hobby kernel with a Multiboot v1 header
zig build kernel-simple         # standalone modular demo kernel
zig build proxy                 # host-side TCP echo server
zig build test                  # compiles the hosted module (see "Not working yet")
```

All kernels target `x86_64-freestanding-none`, build in Debug mode and use `simple_linker_64_pvh.ld` to load at 1 MiB. `tools/smoke_test.sh` runs these steps together. Because it also builds `kernel-redis`, it currently fails.

### Running in QEMU

```bash
./test_qemu.sh
```

This builds `kernel-universal` and runs:

```bash
qemu-system-x86_64 -kernel zig-out/bin/kernel_universal_framework -m 128M -serial stdio -display none -no-reboot
```

This path has not been confirmed to boot. QEMU's `-kernel` loader expects a 32-bit Multiboot ELF or an ELF with a PVH note, and the universal kernel has neither. Even if it booted, its logger writes nothing. Booting the hobby kernel needs a Limine or GRUB image, which the repo does not yet provide. `tools/kernel_dev_harness.sh` and `tools/build_kernel.sh` (Bochs and QEMU+GDB workflows, described in [docs/debugging-guide.md](docs/debugging-guide.md)) predate the current layout and point at kernel sources that are no longer in the repo.

### Analysing a binary

```bash
python3 tools/binary_analyzer.py /bin/ls          # needs file, readelf, objdump, strace
python3 tools/binary_analyzer.py /bin/ls --json
./tools/test_real_binaries.sh                      # survey of binaries on this machine
```

## Architecture

```
src/
├── kernel/
│   ├── kernel.zig                 # hobby kernel: console, mm, sched, VFS, shell
│   ├── start.zig, multiboot_start.zig
│   ├── universal_unikernel.zig    # demo of the intended load/run flow (no real loading)
│   ├── simple_modular_kernel.zig  # standalone demo kernel
│   ├── arch/x86/                  # GDT, IDT/PIC, port I/O
│   ├── mm/, sched/, fs/, drivers/, syscalls/
│   └── limine.zig                 # Limine boot protocol bindings
├── modules/                       # host-side ELF loader, syscall plugins, profiles
├── syscalls/dispatcher.zig        # Linux-numbered dispatch table (not yet wired in)
├── proxy/proxy.zig                # host TCP echo server
└── tests/framework_test_suite.zig
tools/                             # binary analyzer, dev harness, smoke test
docs/                              # architecture, getting started, debugging
```

The intended design: analyse a static ELF, select the syscall plugins it needs, map its segments into a single address space, then route its `syscall` instructions to in-kernel handlers. Today these pieces exist separately (the loader and plugins on the host, the kernel on bare metal) and are not yet connected. See [docs/architecture.md](docs/architecture.md).

## Roadmap

1. Load a static x86_64 ELF in-kernel, set up a stack and auxv, and jump to its entry point.
2. Install a `syscall`/`sysret` entry, port the dispatcher and syscall handlers into the kernel, and run a static "hello world".
3. Serial console output and an automated QEMU boot test.
4. virtio-net and a minimal TCP/IP path, then a real server binary (for example Redis).
5. Measure the project's design goals against Linux and containers. **None of these have been measured:**

| Goal | Target |
|------|--------|
| Cold start | 3–200 ms |
| Memory footprint | 12–128 MB per app |
| Syscall overhead | < 1 µs (no user/kernel mode switch) |
| Exposed syscalls | ~15–48 per app, versus 300+ on Linux |

## Releasing

1. Move the `[Unreleased]` entries in `CHANGELOG.md` into a new `## [X.Y.Z] - YYYY-MM-DD` section.
2. Tag the release and push the tag: `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. The release workflow creates the GitHub Release with that CHANGELOG section as its notes. If the section is missing, the workflow fails.

## License

MIT. See [LICENSE](LICENSE).

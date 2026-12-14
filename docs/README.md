# ZigKern Documentation

ZigKern is an experimental research prototype: an x86_64 kernel in Zig, built to explore running statically-linked Linux binaries as unikernels. It **cannot yet run a Linux binary**. For what works today and what does not, see the "Status" section of the [top-level README](../README.md).

## Guides

- [Getting Started](getting-started.md): toolchain, build targets, running the analyzer
- [Architecture](architecture.md): components, how they are meant to fit together, and their current state
- [Debugging Guide](debugging-guide.md): Bochs and QEMU+GDB techniques (partly written for an earlier 32-bit layout)

## Quick reference

```bash
zig build kernel-universal                         # demo kernel (Zig 0.16)
zig build kernel-freestanding kernel-multiboot     # hobby kernel variants
zig build proxy                                    # host TCP echo server
python3 tools/binary_analyzer.py /bin/ls           # syscall/ELF report for a host binary
./tools/test_real_binaries.sh                      # survey of host binaries
```

## Design goals (not measured)

Unikernel designs aim for fast cold starts, a small memory footprint, cheap syscalls (no user/kernel mode switch) and a small attack surface (only the syscalls an application needs). ZigKern's targets are listed in the README roadmap. No benchmarks exist yet, so none of these figures are results.

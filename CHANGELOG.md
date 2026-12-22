# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

ZigKern is an experimental research prototype and has no tagged releases yet.

### Added

- Hobby kernel (`kernel-freestanding`, `kernel-multiboot`): VGA text console, PIC setup, bump and free-list allocators, a round-robin scheduler, an in-memory VFS, a PS/2 keyboard driver and a small interactive shell.
- Host-side building blocks: x86_64 ELF header parsing, simulated Linux syscall handlers over an in-memory file descriptor table, and a syscall plugin registry.
- Linux-numbered syscall dispatcher table with errno mapping (not yet used by a build target).
- `tools/binary_analyzer.py` to report a binary's ELF layout, dependencies and syscall usage.
- Host proxy (`zig build proxy`): a TCP echo server placeholder for future host/guest forwarding.
- MIT licence.

### Changed

- README and docs rewritten to describe what works today and what does not.

[Unreleased]: https://github.com/dipankar/zigkern/commits/main

We want to implement a minimal kernel using ziglang.
It should be modular enough to be compiled across multiple architecture
It should be modular enough to add more syscalls
It should be modular enough to use linux device drivers

It should start small, and be enough to serve a unikernel use case, it should have multi threaded capability, with ability to add different kinds of schedulers, memory managers. 

Target running within qemu, with a small proxy server written in ziglang.

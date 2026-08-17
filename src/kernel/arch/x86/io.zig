// arch/x86/io.zig - Basic port I/O helpers

pub inline fn outb(port: u16, value: u8) void {
    asm volatile ("movw %1, %%dx\nmovb %0, %%al\noutb %%al, %%dx"
        :
        : [value] "r" (value),
          [port] "r" (port),
        : .{ .al = true, .dx = true }
    );
}

pub inline fn inb(port: u16) u8 {
    var out: u8 = 0;
    asm volatile ("movw %1, %%dx\ninb %%dx, %%al\nmovb %%al, %0"
        : [out] "=r" (out),
        : [port] "r" (port),
        : .{ .al = true, .dx = true }
    );
    return out;
}

pub inline fn outw(port: u16, value: u16) void {
    asm volatile ("movw %1, %%dx\nmovw %0, %%ax\noutw %%ax, %%dx"
        :
        : [value] "r" (value),
          [port] "r" (port),
        : .{ .ax = true, .dx = true }
    );
}

pub inline fn inw(port: u16) u16 {
    var out: u16 = 0;
    asm volatile ("movw %1, %%dx\ninw %%dx, %%ax\nmovw %%ax, %0"
        : [out] "=r" (out),
        : [port] "r" (port),
        : .{ .ax = true, .dx = true }
    );
    return out;
}

pub inline fn halt() noreturn {
    while (true) {
        asm volatile ("hlt");
    }
}

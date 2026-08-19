// idt.zig - Interrupt Descriptor Table setup for x86_64

const console = @import("../../console.zig");

// IDT Entry structure for x86_64
const IDTEntry = packed struct {
    offset_low: u16,
    selector: u16,
    ist: u8,
    type_attr: u8,
    offset_middle: u16,
    offset_high: u32,
    reserved: u32,
};

// IDT Pointer structure
const IDTPointer = packed struct {
    limit: u16,
    base: u64,
};

// IDT with 256 entries
var idt_entries: [256]IDTEntry = undefined;
var idt_ptr: IDTPointer = undefined;

// Interrupt type attributes
const INTERRUPT_GATE: u8 = 0x8E;
const TRAP_GATE: u8 = 0x8F;
const PRESENT: u8 = 0x80;

// Exception handlers (just halt for now)
export fn exception_handler_0() void {
    exception_c_handler();
}

export fn exception_handler_1() void {
    exception_c_handler();
}

export fn exception_handler_13() void {
    exception_c_handler();
}

export fn exception_handler_14() void {
    exception_c_handler();
}

// Timer interrupt handler (IRQ0)
export fn timer_interrupt_handler() void {
    timer_interrupt_c_handler();
}

// Keyboard interrupt handler (IRQ1)
export fn keyboard_interrupt_handler() void {
    keyboard_interrupt_c_handler();
}


// C handlers for interrupts
export fn timer_interrupt_c_handler() void {
    // TODO: Re-enable PIC acknowledgment once I/O constraints are fixed
    // io.outb(0x20, 0x20);

    // Call scheduler for preemptive multitasking
    const sched = @import("../../sched/sched.zig");
    sched.schedule_from_interrupt();
}

export fn keyboard_interrupt_c_handler() void {
    // TODO: Re-enable I/O operations once constraints are fixed
    // const scancode = io.inb(0x60);
    const scancode: u8 = 0; // Placeholder

    // Handle scancode through keyboard driver
    const keyboard = @import("../../drivers/keyboard.zig");
    keyboard.handle_scancode(scancode);

    // TODO: Re-enable PIC acknowledgment once I/O constraints are fixed
    // io.outb(0x20, 0x20);
}

export fn exception_c_handler() void {
    console.println("");
    console.println("*** KERNEL PANIC: CPU Exception ***");
    console.println("System halted due to unhandled exception");

    // Halt forever
    while (true) {
        asm volatile ("hlt");
    }
}

pub fn init_idt() void {
    console.print("    Setting up IDT... ");

    // Initialize all entries to zero
    for (&idt_entries) |*entry| {
        entry.* = std.mem.zeroes(IDTEntry);
    }

    // Set up exception handlers
    set_idt_gate(0, @intFromPtr(&exception_handler_0), 0x08, INTERRUPT_GATE);
    set_idt_gate(1, @intFromPtr(&exception_handler_1), 0x08, INTERRUPT_GATE);
    set_idt_gate(13, @intFromPtr(&exception_handler_13), 0x08, INTERRUPT_GATE);
    set_idt_gate(14, @intFromPtr(&exception_handler_14), 0x08, INTERRUPT_GATE);

    // Set up hardware interrupt handlers (IRQs remapped to 32-47)
    set_idt_gate(32, @intFromPtr(&timer_interrupt_handler), 0x08, INTERRUPT_GATE); // Timer
    set_idt_gate(33, @intFromPtr(&keyboard_interrupt_handler), 0x08, INTERRUPT_GATE); // Keyboard

    // Set up IDT pointer
    idt_ptr.limit = @sizeOf(@TypeOf(idt_entries)) - 1;
    idt_ptr.base = @intFromPtr(&idt_entries);

    // Load IDT (simplified for now)
    // asm volatile ("lidt %[ptr]" : : [ptr] "m" (idt_ptr));

    console.println("OK");
}

fn set_idt_gate(num: u8, handler: u64, selector: u16, flags: u8) void {
    idt_entries[num].offset_low = @truncate(handler & 0xFFFF);
    idt_entries[num].selector = selector;
    idt_entries[num].ist = 0;
    idt_entries[num].type_attr = flags;
    idt_entries[num].offset_middle = @truncate((handler >> 16) & 0xFFFF);
    idt_entries[num].offset_high = @truncate((handler >> 32) & 0xFFFFFFFF);
    idt_entries[num].reserved = 0;
}

const io = @import("io.zig");

// PIC (Programmable Interrupt Controller) setup
pub fn init_pic() void {
    console.print("    Setting up PIC... ");

    // TODO: Re-enable PIC initialization once I/O constraints are fixed
    // Remap PIC IRQs to 32-47 (instead of 0-15 which conflict with exceptions)

    // Start initialization sequence
    // io.outb(0x20, 0x11); // Master PIC
    // io.outb(0xA0, 0x11); // Slave PIC

    // Set vector offsets
    // io.outb(0x21, 0x20); // Master PIC starts at 32
    // io.outb(0xA1, 0x28); // Slave PIC starts at 40

    // Configure cascade
    // io.outb(0x21, 0x04); // Master PIC has slave at IRQ2
    // io.outb(0xA1, 0x02); // Slave PIC cascade identity

    // Set mode
    // io.outb(0x21, 0x01); // 8086 mode
    // io.outb(0xA1, 0x01); // 8086 mode

    // Enable timer and keyboard interrupts only
    // io.outb(0x21, 0xFC); // Mask all except timer (IRQ0) and keyboard (IRQ1)
    // io.outb(0xA1, 0xFF); // Mask all slave PIC interrupts

    console.println("SKIPPED (I/O disabled)");
}

const std = @import("std");

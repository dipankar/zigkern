/* linker.ld - Linker script for the kernel */

ENTRY(_start)

SECTIONS
{
    . = 0x100000; /* Start at 1MB */

    /* Keep stivale2 header first */
    .stivale2hdr : {
        KEEP(*(.stivale2hdr*))
    }

    /* Text section */
    .text : {
        *(.text*)
    }

    /* Read-only data */
    .rodata : {
        *(.rodata*)
    }

    /* Initialized data */
    .data : {
        *(.data*)
    }

    /* Uninitialized data */
    .bss : {
        *(.bss*)
        *(COMMON)
    }

    /* End of kernel */
    . = ALIGN(4096);
    _kernel_end = .;
}

ENTRY(_start)

SECTIONS
{
    . = 1M;

    /*
     * Multiboot header must be within first 8KB
     */
    .multiboot : ALIGN(4)
    {
        KEEP(*(.text.boot))
    }

    /*
     * Boot section with text
     */
    .text : ALIGN(4K)
    {
        *(.text)
        KEEP(*(.limine_reqs))
    }

    .rodata : ALIGN(4K)
    {
        *(.rodata)
    }

    .data : ALIGN(4K)
    {
        *(.data)
    }

    .bss : ALIGN(4K)
    {
        *(.bss)
    }

    /*
     * The .common section is for uninitialized global variables.
     * It is placed after .bss.
     */
    .common : ALIGN(4K)
    {
        *(COMMON)
    }

    /*
     * The .eh_frame section is for exception handling information.
     * It is often placed at the end.
     */
    .eh_frame : ALIGN(4K)
    {
        *(.eh_frame)
    }
}
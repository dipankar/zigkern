#include <unistd.h>

// Minimal freestanding-friendly static binary for ZigKern.
// Writes a greeting to stdout (fd 1) and exits with code 0.
// Compile with: gcc -static -nostdlib -o hello hello.c ...
// For now we use glibc static linking for the milestone, then move to musl/newlib.

int main(void) {
    const char msg[] = "Hello from embedded ZigKern binary!\n";
    write(1, msg, sizeof(msg) - 1);
    return 0;
}

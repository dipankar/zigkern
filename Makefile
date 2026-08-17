# Makefile for ZigKern

# Compiler
ZIG = zig
AS = nasm

# Directories
SRC_DIR = src
KERNEL_DIR = $(SRC_DIR)/kernel
PROXY_DIR = $(SRC_DIR)/proxy

# Output directories
OUT_DIR = zig-out
BIN_DIR = $(OUT_DIR)/bin

# Targets
KERNEL = $(BIN_DIR)/kernel
KERNEL_FREESTANDING = $(BIN_DIR)/kernel_freestanding
ISO_FILE = kernel.iso
PROXY = $(BIN_DIR)/proxy

# Default target
.PHONY: all
all: kernel proxy

# Build kernel
.PHONY: kernel
kernel: $(KERNEL)

$(KERNEL): $(KERNEL_DIR)/start.zig $(KERNEL_DIR)/kernel.zig linker.ld build.zig
	mkdir -p $(BIN_DIR)
	$(ZIG) build

# Build freestanding kernel
.PHONY: kernel-freestanding
kernel-freestanding: $(KERNEL_FREESTANDING)

$(KERNEL_FREESTANDING): $(KERNEL_DIR)/start.zig $(KERNEL_DIR)/kernel.zig linker.ld build.zig
	mkdir -p $(BIN_DIR)
	$(ZIG) build kernel-freestanding

# (Removed GRUB/32-bit entry; using Limine only)

# Build Limine (stivale2) ISO if Limine assets available
.PHONY: iso iso-limine
LIMINE_DIR ?= ./limine
ISO_ROOT = iso_root

iso iso-limine: kernel-freestanding
	@if [ ! -f "$(LIMINE_DIR)/limine-bios.sys" ] || [ ! -f "$(LIMINE_DIR)/limine-bios-cd.bin" ]; then \
		echo "Missing Limine BIOS files in $(LIMINE_DIR). Set LIMINE_DIR to your Limine build/output directory."; \
		exit 1; \
	fi
	@command -v xorriso >/dev/null 2>&1 || { echo "xorriso is required to build the ISO"; exit 1; }
	@rm -rf $(ISO_ROOT)
	mkdir -p $(ISO_ROOT)
	# Plain ISO9660 layout with uppercase 8.3 names
	cp zig-out/bin/kernel_freestanding $(ISO_ROOT)/KERNEL.BIN
	# Generate uppercase config pointing to KERNEL.BIN
	sed 's/kernel.bin/KERNEL.BIN/g' limine.cfg > $(ISO_ROOT)/LIMINE.CFG
	cp $(LIMINE_DIR)/limine-bios.sys $(ISO_ROOT)/
	cp $(LIMINE_DIR)/limine-bios-cd.bin $(ISO_ROOT)/
	xorriso -as mkisofs -iso-level 1 \
		-b limine-bios-cd.bin -no-emul-boot -boot-load-size 4 -boot-info-table \
		--protective-msdos-label -o $(ISO_FILE) $(ISO_ROOT)
	@if command -v limine >/dev/null 2>&1; then limine bios-install $(ISO_FILE); fi




# (Removed GRUB-based ISO; using Limine ISO)

# Build proxy
.PHONY: proxy
proxy: $(PROXY)

$(PROXY): $(PROXY_DIR)/proxy.zig
	mkdir -p $(BIN_DIR)
	$(ZIG) build-exe $< -femit-bin=$@ --name proxy

# Run kernel in QEMU with Limine
.PHONY: run
run: iso
	qemu-system-x86_64 -cdrom $(ISO_FILE) -serial stdio


# (Removed 32-bit multiboot path)

# Run proxy server
.PHONY: run-proxy
run-proxy: proxy
	$(PROXY)

# Clean build artifacts
.PHONY: clean
clean:
	rm -rf $(OUT_DIR) $(ISO_ROOT) $(ISO_FILE)

# Install dependencies (if any)
.PHONY: install-deps
install-deps:
	# No dependencies needed for Zig

# Help
.PHONY: help
help:
	@echo "Available targets:"
	@echo "  all                  - Build both kernel and proxy"
	@echo "  kernel               - Build the kernel"
	@echo "  kernel-freestanding  - Build the freestanding kernel"
	@echo "  proxy                - Build the proxy server"
	@echo "  iso                  - Build Limine ISO"
	@echo "  run                  - Run the kernel ISO in QEMU"
	@echo "  run-proxy            - Run the proxy server"
	@echo "  clean                - Clean build artifacts"
	@echo "  help                 - Show this help message"

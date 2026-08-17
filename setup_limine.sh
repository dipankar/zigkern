#!/bin/bash

# Setup script for Limine bootloader

echo "Setting up Limine for ZigKern..."

# Check if limine directory exists
if [ ! -d "./limine" ]; then
    echo "Creating limine directory..."
    mkdir -p ./limine
fi

# Check if limine files exist
if [ ! -f "./limine/limine-bios.sys" ] || [ ! -f "./limine/limine-bios-cd.bin" ]; then
    echo "Limine BIOS files not found in ./limine/"
    echo ""
    echo "To get Limine files:"
    echo "1. Download Limine from: https://github.com/limine-bootloader/limine"
    echo "2. Build Limine: make"
    echo "3. Copy the following files to ./limine/:"
    echo "   - limine-bios.sys"
    echo "   - limine-bios-cd.bin"
    echo ""
    echo "Or set LIMINE_DIR environment variable to point to your Limine build directory"
    echo "Example: export LIMINE_DIR=/path/to/limine/build"
    echo ""
    echo "You can also install Limine system-wide:"
    echo "  sudo make install"
    echo "  sudo limine bios-install /usr/share/limine/limine-bios-cd.bin"
    exit 1
fi

echo "✓ Limine files found"
echo "✓ Setup complete!"
echo ""
echo "You can now run:"
echo "  make run    # Build and run kernel in QEMU"
echo "  make proxy  # Build proxy server"
echo "  ./run-all.sh # Run proxy and kernel together"
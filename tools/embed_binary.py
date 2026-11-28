#!/usr/bin/env python3
"""Embed an arbitrary binary file as a Zig byte array for kernel use."""

import argparse
import os
from pathlib import Path


def embed_binary(input_path: Path, output_path: Path, symbol_name: str = "APP_BINARY_DATA") -> None:
    data = input_path.read_bytes()
    size_name = symbol_name.removesuffix("_DATA") + "_SIZE"

    lines = [
        "// Auto-generated embedded binary\n",
        "// Source: {}\n".format(input_path),
        "\n",
        "pub const {}: usize = {};\n".format(size_name, len(data)),
        "\n",
        "pub const {}: [{}]u8 = .{{".format(symbol_name, len(data)),
    ]

    chunk_size = 16
    for i in range(0, len(data), chunk_size):
        chunk = data[i:i + chunk_size]
        hex_values = ", ".join("0x{:02x}".format(b) for b in chunk)
        lines.append("\n    {},".format(hex_values))

    lines.append("\n};\n")

    output_path.write_text("".join(lines))
    print("Embedded {} ({} bytes) -> {}".format(input_path, len(data), output_path))


def main() -> None:
    parser = argparse.ArgumentParser(description="Embed a binary as a Zig byte array")
    parser.add_argument("input", help="Path to binary file to embed")
    parser.add_argument("-o", "--output", required=True, help="Output Zig file path")
    parser.add_argument("-s", "--symbol", default="APP_BINARY_DATA", help="Name of the generated array symbol")
    args = parser.parse_args()

    input_path = Path(args.input)
    output_path = Path(args.output)

    if not input_path.exists():
        raise SystemExit("Input file not found: {}".format(input_path))

    embed_binary(input_path, output_path, args.symbol)


if __name__ == "__main__":
    main()

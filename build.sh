#!/usr/bin/env bash
set -euo pipefail

# Build the bootloader and kernel, then generate a bootable disk image.

nasm -f bin boot/boot.asm -o boot/boot.bin
nasm -f bin kernel/kernel.asm -o kernel/kernel.bin
python3 tools/mkfs.py

echo "Build complete: tools/fdnix.img"

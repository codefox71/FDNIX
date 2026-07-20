# FDNIX

FDNIX is a minimal Unix-like operating system prototype for the Intel 80286.
It boots from a floppy or USB disk image, loads a small 16-bit kernel, and mounts a custom HFS-style block filesystem.

## Features

- 80286-compatible real mode bootloader
- Custom HFS-like disk filesystem with superblock, inodes, and directories
- Root filesystem with `/`, `/bin`, `/dev`, and `/etc`
- Simple shell and built-in disk utilities
- Everything is represented as a file, including devices and directory entries
- Installable via floppy disk or USB block device image

## Structure

- `boot/boot.asm` — 16-bit boot sector loader
- `kernel/kernel.asm` — 80286 kernel with shell, disk access, and filesystem utilities
- `tools/mkfs.py` — image builder and root filesystem generator
- `tools/install.sh` — write the generated disk image to a device
- `build.sh` — assemble and build the boot image and filesystem image

## Build

Run:

```bash
chmod +x build.sh tools/install.sh
./build.sh
```

This will assemble `boot/boot.asm`, `kernel/kernel.asm`, and create a bootable image at `tools/fdnix.img`.

## Run in QEMU

```bash
qemu-system-i386 -fda tools/fdnix.img
```

## Install to USB or floppy

1. Identify the device: `/dev/sdX` for USB or `/dev/fd0` for floppy.
2. Run:

```bash
sudo tools/install.sh /dev/sdX
```

**Warning:** This will overwrite the target device.

## Notes

This project is intentionally small and educational. The filesystem is block-based and supports directories, device nodes, and symlink-like entries.

- If the BIOS or computer does not expose a compatible disk interface, FDNIX may fail to load the kernel from disk and will fall back to safe mode.
- In safe mode, the bootloader provides a simple debug shell with the following commands:
  - `ld` — list the detected boot drive type
  - `syshlt` — halt the CPU
  - `mnt` — attempt to load the kernel from disk again
  - `bkn` — boot the kernel if it can be loaded
  - `sulk` — suppress errors and try to load the kernel into RAM

#!/usr/bin/env python3
import os
import struct

IMG_PATH = "tools/fdnix.img"
IMG_SIZE = 1474560  # 1.44 MB floppy image
SECTOR_SIZE = 512
BLOCK_SIZE = SECTOR_SIZE
BLOCKS = IMG_SIZE // BLOCK_SIZE
KERNEL_SECTORS = 3
FS_START_SECTOR = 2 + KERNEL_SECTORS
INODE_TABLE_BLOCKS = 4
NUM_INODES = INODE_TABLE_BLOCKS * (BLOCK_SIZE // 32)
ROOT_INODE = 1

superblock = {
    "magic": 0x46444E58,  # FDNX
    "block_size": BLOCK_SIZE,
    "blocks": BLOCKS,
    "inode_table_start": 1,
    "data_start": 1 + INODE_TABLE_BLOCKS,
    "root_inode": ROOT_INODE,
    "free_blocks": BLOCKS - (FS_START_SECTOR + 1 + INODE_TABLE_BLOCKS),
}

inode_format = "<IHHHHI16s"

class Inode:
    def __init__(self, number, mode, uid, gid, size, direct, name=b""):
        self.number = number
        self.mode = mode
        self.uid = uid
        self.gid = gid
        self.size = size
        self.direct = direct
        self.name = name

    def pack(self):
        return struct.pack(inode_format, self.number, self.mode, self.uid, self.gid, self.size, self.direct, self.name[:16].ljust(16, b"\x00"))


def write_sector(fd, sector_index, data):
    fd.seek(sector_index * SECTOR_SIZE)
    fd.write(data.ljust(SECTOR_SIZE, b"\x00"))


def write_fs_block(fd, block_index, data):
    write_sector(fd, FS_START_SECTOR + block_index, data)


def build_image():
    os.makedirs(os.path.dirname(IMG_PATH), exist_ok=True)
    with open(IMG_PATH, "wb") as fd:
        fd.write(b"\x00" * IMG_SIZE)

    with open(IMG_PATH, "r+b") as fd:
        # Write boot sector
        with open("boot/boot.bin", "rb") as boot_fd:
            boot_data = boot_fd.read()
        write_sector(fd, 0, boot_data)

        # Write kernel image after the boot sector
        with open("kernel/kernel.bin", "rb") as kfd:
            kernel_data = kfd.read()
        if len(kernel_data) > KERNEL_SECTORS * SECTOR_SIZE:
            raise RuntimeError("Kernel is too large for reserved sectors")
        fd.seek(SECTOR_SIZE)
        fd.write(kernel_data.ljust(KERNEL_SECTORS * SECTOR_SIZE, b"\x00"))

        # Write superblock in the filesystem partition
        sb_data = struct.pack(
            "<IIIIIII",
            superblock["magic"],
            superblock["block_size"],
            superblock["blocks"],
            superblock["inode_table_start"],
            superblock["data_start"],
            superblock["root_inode"],
            superblock["free_blocks"],
        )
        write_fs_block(fd, 0, sb_data)

        # Build inode table
        inodes = [Inode(i, 0, 0, 0, 0, 0, b"") for i in range(NUM_INODES)]
        inodes[ROOT_INODE] = Inode(ROOT_INODE, 0x4000 | 0o755, 0, 0, 0, superblock["data_start"], b"/")
        for n, inode in enumerate(inodes):
            fd.seek((FS_START_SECTOR + superblock["inode_table_start"]) * SECTOR_SIZE + (n * 32))
            fd.write(inode.pack())

        # Root directory block
        entries = [
            (ROOT_INODE, b"."),
            (ROOT_INODE, b".."),
            (2, b"bin"),
            (3, b"dev"),
            (4, b"etc"),
            (5, b"diskutils"),
            (14, b"hello"),
            (0, b""),
        ]
        entry_data = b"".join(struct.pack("<I16s", inode, name.ljust(16, b"\x00")) for inode, name in entries)
        write_fs_block(fd, superblock["data_start"], entry_data)

        # Additional directories
        for inode_num, name in [(2, b"bin"), (3, b"dev"), (4, b"etc"), (5, b"diskutils")]:
            mode = 0x4000 | 0o755
            block = superblock["data_start"] + inode_num
            inodes[inode_num] = Inode(inode_num, mode, 0, 0, BLOCK_SIZE, block, name)
            fd.seek((FS_START_SECTOR + superblock["inode_table_start"]) * SECTOR_SIZE + (inode_num * 32))
            fd.write(inodes[inode_num].pack())

            if inode_num == 2:
                dir_entries = [
                    (inode_num, b"."),
                    (ROOT_INODE, b".."),
                    (6, b"sh"),
                    (7, b"cat"),
                    (8, b"ls"),
                    (0, b""),
                ]
            elif inode_num == 3:
                dir_entries = [
                    (inode_num, b"."),
                    (ROOT_INODE, b".."),
                    (9, b"tty0"),
                    (10, b"disk0"),
                    (0, b""),
                ]
            elif inode_num == 4:
                dir_entries = [
                    (inode_num, b"."),
                    (ROOT_INODE, b".."),
                    (11, b"fstab"),
                    (0, b""),
                ]
            elif inode_num == 5:
                dir_entries = [
                    (inode_num, b"."),
                    (ROOT_INODE, b".."),
                    (12, b"mkfs"),
                    (13, b"fsck"),
                    (0, b""),
                ]
            entry_data = b"".join(struct.pack("<I16s", inode, name.ljust(16, b"\x00")) for inode, name in dir_entries)
            write_fs_block(fd, block, entry_data)

        # Simple file contents
        file_texts = {
            11: b"/dev/disk0 / hfs defaults 0 1\n",
            12: b"mkfs - create FDNIX filesystem\n",
            13: b"fsck - check FDNIX filesystem\n",
            6: b"#!/bin/sh\nexec /bin/sh\n",
            7: b"Cat utility placeholder\n",
            8: b"LS utility placeholder\n",
            14: b"Hello from FDNIX!\n",
        }
        for inode_num, text in file_texts.items():
            file_block = superblock["data_start"] + 10 + inode_num
            inodes[inode_num] = Inode(inode_num, 0x8000 | 0o755, 0, 0, len(text), file_block, name=b"file")
            fd.seek((FS_START_SECTOR + superblock["inode_table_start"]) * SECTOR_SIZE + (inode_num * 32))
            fd.write(inodes[inode_num].pack())
            write_fs_block(fd, file_block, text)

    print(f"Created disk image: {IMG_PATH}")

if __name__ == "__main__":
    build_image()

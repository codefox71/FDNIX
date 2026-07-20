#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 /dev/sdX or /dev/fd0"
  exit 1
fi

device="$1"
if [ ! -b "$device" ]; then
  echo "Error: $device is not a block device."
  exit 1
fi

if [ ! -f tools/fdnix.img ]; then
  echo "Error: tools/fdnix.img not found. Build the image first with ./build.sh"
  exit 1
fi

read -p "Install FDNIX to $device? All data on this device will be lost. [y/N] " confirm
if [ "$confirm" != "y" ] && [ "$confirm" != "Y" ]; then
  echo "Installation cancelled."
  exit 0
fi

sudo dd if=tools/fdnix.img of="$device" bs=512 status=progress conv=fsync
sync

echo "Installed FDNIX to $device"

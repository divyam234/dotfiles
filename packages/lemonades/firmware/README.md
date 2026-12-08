# Lemonades firmware

No proprietary archive is needed. The initrd mounts the Android modem and
Bluetooth FAT partitions and the DSP ext4 partition read-only under
`/run/lemonades-stock/`. The DSP mount uses `noload` to prevent journal replay.
The mounts stay available after switch-root (stage 2 rechecks them and mounts
any missing partitions). Stock firmware is exposed by symlinks in
`/run/lemonades-firmware/`; no firmware blobs are copied into RAM or the Nix store.
The kernel still loads individual firmware files into memory when needed.

The kernel uses split MDT files from the stock partitions and standard A650
firmware from linux-firmware. The normal NixOS firmware directory is linked
as a fallback. Slot A is the fallback when the bootloader passes no Android
slot argument. No EFS/NV or persist data is copied by this service.

Hardware validation is required, especially GPU signing compatibility, Wi-Fi
board data, mount persistence and early driver reprobe.

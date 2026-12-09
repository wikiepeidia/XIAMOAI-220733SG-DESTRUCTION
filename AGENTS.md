# Redmi A1 ROM lab

- Treat `220733SG` as the expected model. Read the [current device state](README.md#current-device-state) for the observed `ice` firmware, unlocked bootloader, and reported dm-verity boot warning. Confirm the connected device and its firmware before applying device-specific instructions.
- Start with `scripts/Setup-PlatformTools.ps1` and `scripts/Get-DeviceReport.ps1`. Use the repo-local ADB and Fastboot executables and keep preflight checks read-only.
- Use the Android userspace ABI, kernel architecture, Treble and VNDK information, partition layout, and bootloader state when evaluating a GSI. Verify the exact image, target partition, required Fastboot mode, and stock recovery route before writing a flashing procedure.
- Get explicit authorization before running commands that unlock or relock the bootloader, erase data, or write partitions. Keep ROM images, stock firmware and device reports in ignored local directories.

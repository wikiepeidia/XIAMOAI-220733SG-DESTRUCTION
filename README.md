# REDMI A1 DESTRICTION

A Windows PowerShell lab for experimenting with Generic System Images (GSIs) on the Redmi A1. Xiaomi lists `220733SG` as a Redmi A1 model. [Xiaomi user guide](https://alsgp0.fds.api.xiaomi.com/xiaomi-b2c-i18n-upload/user-guides/99fed17467d28a57e5ff1a2eccd8ff75.pdf#page=5)

## Confirmed ROM

**LineageOS 20 (Android 13)** booted via Dynamic System Updates (DSU) on the Redmi A1 `220733SG` (`ice`). ADB confirmed `sys.boot_completed=1` for build `20.0-20251021-UNOFFICIAL-a64_bvN`. The owner reported that Bluetooth did not work in the guest. [Download Andy Yan’s exact `a64_bvN` GSI](https://sourceforge.net/projects/andyyan-gsi/files/lineage-20-td/lineage-20.0-20251021-UNOFFICIAL-a64_bvN.img.gz/download)

<p>
  <img src="Pictures/Screenshot_20261209-193734_Setup%20Wizard.png" alt="LineageOS setup wizard on the Redmi A1" width="260">
  <img src="Pictures/Screenshot_20261209-194337_Param%C3%A8tres.png" alt="About device showing Android 13 and LineageOS 20 build 20251021 a64_bvN" width="260">
</p>

**LineageOS 21 (Android 14)** booted via DSU on the same Redmi A1. ADB confirmed `sys.boot_completed=1` for the November 9, 2026 build `21.0-20261109-UNOFFICIAL-a64_bvN`. This is the highest Android version confirmed on this phone so far. The owner reported the same Bluetooth issue as on LineageOS 20. [Download Andy Yan’s exact `a64_bvN` GSI](https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-pre-qpr2-td/lineage-21.0-20261109-UNOFFICIAL-a64_bvN.img.gz/download)

<img src="Pictures/Screenshot_20261209-200112_Defini%C3%A7%C3%B5es.png" alt="About device showing Android 14 and the November 2026 LineageOS 21 build" width="260">

**TrebleDroid AOSP (Android 13)** booted via DSU using the `arm32_binder64-ab-vanilla` image from build `ci-20230905`. ADB confirmed `sys.boot_completed=1`. The Bluetooth enable test briefly reached `BLE_TURNING_ON`, then the adapter returned to `OFF`. [TrebleDroid release and downloads](https://github.com/TrebleDroid/treble_experimentations/releases/tag/ci-20230905)

<p>
  <img src="Pictures/Screenshot_20261209-201400.png" alt="Android version screen showing Android 13 and TrebleDroid build 230905" width="260">
  <img src="Pictures/Screenshot_20261209-201407.png" alt="TrebleDroid AOSP home screen on the Redmi A1" width="260">
</p>

Use DSU for ROM experiments on this phone. It boots the GSI as a guest and keeps the stock system available. These tests used one-time boots, so a normal restart returns to stock Android. [Android DSU guide](https://developer.android.com/topic/dsu)

## Current device state

Stock baseline verified before the LineageOS DSU boot.

| Check | Observed value |
| --- | --- |
| Model and codename | Xiaomi Redmi A1 `220733SG`, `ice` (product and vendor) |
| Firmware | Global (`ice_global`), `V13.0.24.0.SGMMIXM`, Android 12 (SDK 31), security patch `2024-09-01` |
| Kernel and userspace | `armv7l` kernel, `armeabi-v7a` primary ABI, `armeabi-v7a,armeabi` ABI list, 64-bit ABI list unset |
| Treble and VNDK | Treble enabled, VNDK `31` |
| Partitions | A/B updates, Virtual A/B, and dynamic partitions enabled, stock boot confirmed on slot `_a` |
| Bootloader | Unlocked (`ro.boot.flash.locked=0`, `ro.boot.verifiedbootstate=orange`), `ro.boot.vbmeta.device_state` unset |

**Boot behavior reported by the owner** — dm-verity has not been patched. At startup the phone displays a dm-verity verification warning and says it will power off in five seconds unless the power button is pressed. Pressing it allows Android to boot. The ADB report captures the bootloader indicators above. The dm-verity patch status comes from the owner.

## Set up ADB and Fastboot

From the repository root, run the setup script. It downloads Google's Windows Platform-Tools into `.tools/platform-tools` and checks both executables. Subsequent runs print the installed versions. [Android SDK Platform-Tools](https://developer.android.com/tools/releases/platform-tools/)

```powershell
.\scripts\Setup-PlatformTools.ps1
```

If you already have a working copy, point the setup script at the folder containing `adb.exe` and `fastboot.exe`.

```powershell
.\scripts\Setup-PlatformTools.ps1 -SourceDirectory 'C:\Android\platform-tools'
```

## Inspect the phone

Boot into Android, enable **USB debugging** in Developer options, connect a USB data cable, and accept the debugging prompt on the phone. Then run the read-only report.

```powershell
.\scripts\Get-DeviceReport.ps1
```

If Windows PowerShell blocks local scripts, run `powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\Get-DeviceReport.ps1`. Use the same invocation with `Setup-PlatformTools.ps1` for setup. This sets the policy for that process only.

The report includes the detected model and firmware, Android ABI and kernel architecture, Treble and VNDK properties, and the available bootloader and partition hints. An `(unset)` property means the firmware did not expose that value. Use the report to choose a candidate GSI and confirm the model-specific recovery procedure with a matching stock ROM before any flash. [Android GSI compatibility guidance](https://developer.android.com/topic/generic-system-image/#device-compliance)

When the phone is already in Fastboot mode, use these read-only checks with only the intended phone connected. Variable availability depends on the bootloader.

```powershell
.\.tools\platform-tools\fastboot.exe devices
.\.tools\platform-tools\fastboot.exe getvar product
.\.tools\platform-tools\fastboot.exe getvar unlocked
.\.tools\platform-tools\fastboot.exe getvar is-userspace
```

## Test vbmeta preflight

Use the three originals from the `images/` directory of the Global `ice` Fastboot archive for `V13.0.24.0.SGMMIXM`. Put `vbmeta.img`, `vbmeta_system.img`, and `vbmeta_vendor.img` in `vbmeta/stock-V13.0.24.0.SGMMIXM/`, or pass that directory with `-StockDirectory`. The script compares each file against the SHA-256 of the matching stock image.

```powershell
.\scripts\Test-VbmetaPreflight.ps1 -Mode Offline
.\scripts\Test-VbmetaPreflight.ps1 -Mode Android
.\scripts\Test-VbmetaPreflight.ps1 -Mode Fastboot
```

`Offline` checks the three stock files. `Android` also checks the model, exact firmware fingerprint, unlock state, slot, and presence of the vbmeta partitions. With the phone already in Fastboot, `Fastboot` checks the product and current slot and reports the optional lock, mode, and partition size variables. These checks are read-only and cannot establish what is currently stored in the phone's vbmeta partitions.

## Local ROM files

Git ignores these folders in the repo root. Create them as needed.

| Folder | Contents |
| --- | --- |
| `gsi/` or `roms/` | Downloaded GSI archives and extracted ROMs |
| `firmware/` | Stock fastboot and recovery packages |
| `images/` | Extracted partition images |
| `vbmeta/` | Original and patched vbmeta images |
| `backups/` or `backup/` | Phone backups and partition dumps |
| `reports/` | Saved device reports |
| `.tools/` | Local ADB and Fastboot installation |

[Original repo link](https://valid.x86.fr/a/a5di4g)

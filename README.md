# REDMI A1 DESTRICTION

A Windows PowerShell lab for experimenting with Generic System Images (GSIs) on the Redmi A1. Xiaomi lists `220733SG` as a Redmi A1 model. [Xiaomi user guide](https://alsgp0.fds.api.xiaomi.com/xiaomi-b2c-i18n-upload/user-guides/99fed17467d28a57e5ff1a2eccd8ff75.pdf#page=5)

> [!CAUTION]
> **Warning:** Running or installing custom ROMs, GSIs, or modified boot images can cause unknown damage to your device (including bootloops, data loss, or permanent bricking). Proceed at your own risk.

> [!WARNING]
> **Disclaimer:** GSI builds are **unstable and not community tested** for the Redmi A1 (`220733SG` / `ice`). Expect bugs, incomplete hardware support, or regressions.

## Current device state

Stock baseline verified before GSI and root experiments.

| Check | Observed value |
| --- | --- |
| Model and codename | Xiaomi Redmi A1 `220733SG`, `ice` (product and vendor) |
| Firmware | Global (`ice_global`), `V13.0.24.0.SGMMIXM`, Android 12 (SDK 31), security patch `2024-09-01` |
| Kernel and userspace | `armv7l` kernel, `armeabi-v7a` primary ABI, `armeabi-v7a,armeabi` ABI list, 64-bit ABI list unset |
| Treble and VNDK | Treble enabled, VNDK `31` |
| Partitions | A/B updates, Virtual A/B, and dynamic partitions enabled, stock boot confirmed on slot `_a` |
| Bootloader | Unlocked (`ro.boot.flash.locked=0`, `ro.boot.verifiedbootstate=orange`), `ro.boot.vbmeta.device_state` unset |

**Boot behavior reported by the owner** — the phone shows a 5-second dm-verity warning and powers off unless **Power** is pressed. This is explained by the owner's earlier `mtkclient` LiveDVD (`livedvd6`) session, which flashed both `vbmeta_a` and `vbmeta_b` with `fastboot --disable-verity --disable-verification` (`Rewriting vbmeta struct at offset: 0`). That also leaves `ro.boot.veritymode` unset and allows modified `boot` images (such as Magisk) to boot without re-flashing `vbmeta`.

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

## Unlock the bootloader (mtkclient Live ISO)

On the Redmi A1 (`220733SG` / `ice`, MediaTek MT6761), standard `fastboot oem unlock` and `fastboot flashing unlock` commands are blocked by the bootloader (typically failing with `Err:0x1002`). If your unit is still locked (`ro.boot.flash.locked=1`), unlock it in MediaTek **BROM mode** using [bkerler/mtkclient](https://github.com/bkerler/mtkclient) via its **LiveDVD Linux ISO** (booting the Live ISO from a USB drive avoids Windows MediaTek VCOM / UsbDk driver issues).

> [!CAUTION]
> **Data wipe:** Unlocking the bootloader erases all user data and puts the device in the `orange` unlocked state. Back up anything important first.

1. **Prepare the phone:** In Android, enable **Developer options** → **OEM unlocking** and **USB debugging**, then **power off** the phone completely.
2. **Boot the mtkclient LiveDVD ISO:** Flash the Live ISO from [bkerler/mtkclient](https://github.com/bkerler/mtkclient) to a USB drive (e.g., with Rufus or Ventoy), boot your PC from it, and open a terminal (or launch `python mtk_gui.py`).
3. **Enter BROM mode:** Hold **Volume Up + Volume Down** on the powered-off phone and plug in the USB cable while keeping the buttons held until `mtkclient` detects the MT6761 chip.
4. **Wipe userdata and unlock `seccfg`:**

```bash
python mtk e metadata,userdata,md_udc
# If md_udc is not present on your partition table, run:
# python mtk e metadata,userdata

python mtk da seccfg unlock
python mtk reset
```

5. **Verify:** After rebooting into Android, re-enable USB debugging and run `.\scripts\Get-DeviceReport.ps1` to confirm `ro.boot.flash.locked=0` and `ro.boot.verifiedbootstate=orange`.

## Test vbmeta preflight

Use the three originals from the `images/` directory of the Global `ice` Fastboot archive for `V13.0.24.0.SGMMIXM`. Put `vbmeta.img`, `vbmeta_system.img`, and `vbmeta_vendor.img` in `vbmeta/stock-V13.0.24.0.SGMMIXM/`, or pass that directory with `-StockDirectory`. The script compares each file against the SHA-256 of the matching stock image.

```powershell
.\scripts\Test-VbmetaPreflight.ps1 -Mode Offline
.\scripts\Test-VbmetaPreflight.ps1 -Mode Android
.\scripts\Test-VbmetaPreflight.ps1 -Mode Fastboot
```

`Offline` checks the three stock files. `Android` also checks the model, exact firmware fingerprint, unlock state, slot, and presence of the vbmeta partitions. With the phone already in Fastboot, `Fastboot` checks the product and current slot and reports the optional lock, mode, and partition size variables. These checks are read-only and cannot establish what is currently stored in the phone's vbmeta partitions.

The attempt to enter Fastbootd dropped the USB connection. When bootloader Fastboot came back, the active slot had changed from `b` to `a`. Stock Android later booted successfully from `a`. The stock `system` partition was about 936 MB, smaller than the tested images, and Virtual A/B snapshot allocations were still visible. The lab used DSU for every successful GSI boot. Both `vbmeta_a` and `vbmeta_b` were already flashed with `--disable-verity --disable-verification` in an earlier `livedvd6` session, which explains the 5-second dm-verity boot prompt and why Magisk-patched `boot_a` booted directly without modifying `vbmeta` again.

<img src="Pictures/vbmeta_disable_verity_livedvd6.jpg" alt="Terminal on livedvd6 showing fastboot --disable-verity --disable-verification flash vbmeta_a and vbmeta_b" width="320">

## Confirmed ROM (GSI)

**LineageOS 20 (Android 13)** booted via Dynamic System Updates (DSU) on the Redmi A1 `220733SG` (`ice`). ADB confirmed `sys.boot_completed=1` for build `20.0-20251021-UNOFFICIAL-a64_bvN`. [Download Andy Yan’s exact `a64_bvN` GSI](https://sourceforge.net/projects/andyyan-gsi/files/lineage-20-td/lineage-20.0-20251021-UNOFFICIAL-a64_bvN.img.gz/download)

<p>
  <img src="Pictures/Screenshot_20261209-193734_Setup%20Wizard.png" alt="LineageOS setup wizard on the Redmi A1" width="260">
  <img src="Pictures/Screenshot_20261209-194337_Param%C3%A8tres.png" alt="About device showing Android 13 and LineageOS 20 build 20251021 a64_bvN" width="260">
</p>

**LineageOS 21 (Android 14)** booted via DSU on the same Redmi A1. ADB confirmed `sys.boot_completed=1` for the November 9, 2026 build `21.0-20261109-UNOFFICIAL-a64_bvN`. This is the highest Android version confirmed on this phone so far. [Download Andy Yan’s exact `a64_bvN` GSI](https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-pre-qpr2-td/lineage-21.0-20261109-UNOFFICIAL-a64_bvN.img.gz/download)

<img src="Pictures/Screenshot_20261209-200112_Defini%C3%A7%C3%B5es.png" alt="About device showing Android 14 and the November 2026 LineageOS 21 build" width="260">

**TrebleDroid AOSP (Android 13)** booted via DSU using the `arm32_binder64-ab-vanilla` image from build `ci-20230905`. ADB confirmed `sys.boot_completed=1`. [TrebleDroid release and downloads](https://github.com/TrebleDroid/treble_experimentations/releases/tag/ci-20230905)

<p>
  <img src="Pictures/Screenshot_20261209-201400.png" alt="Android version screen showing Android 13 and TrebleDroid build 230905" width="260">
  <img src="Pictures/Screenshot_20261209-201407.png" alt="TrebleDroid AOSP home screen on the Redmi A1" width="260">
</p>

Use DSU for ROM experiments on this phone. It boots the GSI as a guest and keeps the stock system available. These tests used one-time boots, so a normal restart returns to stock Android. [Android DSU guide](https://developer.android.com/topic/dsu)

## Run a GSI through DSU

1. **Pick the right architecture.** The tested images use `a64` or `arm32_binder64`, meaning 32-bit ARM userspace with 64-bit Binder. For a One UI port or another experiment, check that the maintainer offers that variant with an A/B system-as-root layout. An `arm64`-only release is incompatible with the tested setup. [Andy Yan’s variant guide](https://sourceforge.net/projects/andyyan-gsi/files/lineage-21-pre-qpr2-td/)
2. **Prepare a gzip-compressed raw image.** The two LineageOS `.img.gz` downloads are ready to use. For the TrebleDroid `.img.xz`, we decompressed the image and recompressed the same bytes with gzip. If a future image uses Android sparse format, use `simg2img` before compressing. Pass the uncompressed raw size to DSU. [Android DSU guide](https://developer.android.com/topic/dsu#launch-dsu)

| Tested guest | Raw system image bytes | Guest userdata used in the test |
| --- | ---: | ---: |
| LineageOS 20 `20251021` | `1649119232` | `4294967296` |
| LineageOS 21 `20261109` | `1815896064` | `2147483648` |
| TrebleDroid AOSP `ci-20230905` | `1407373312` | `2147483648` |

3. **Stage and start the guest from stock Android.** The PowerShell example uses the exact LineageOS 21 release linked above. Plug in only the Redmi and authorise USB debugging. Starting a new install can erase the previous DSU guest and its data, so copy out anything you want to keep first.

```powershell
$adb = '.\.tools\platform-tools\adb.exe'
$image = Get-Item -LiteralPath '.\gsi\lineage-21.0-20261109-UNOFFICIAL-a64_bvN.img.gz' -ErrorAction Stop
$sha256 = '7000876dee2b0f6f0814431626c495b0f254b00456c88964dee2a68473b3b146'
$remote = "/storage/emulated/0/Download/romlab-$($image.Name)"

$device = & $adb -d shell 'getprop ro.product.model; getprop ro.product.device; getprop ro.build.version.release; getprop sys.boot_completed'
if ($LASTEXITCODE -ne 0 -or ($device -join '/') -ne '220733SG/ice/12/1') {
    throw 'Expected fully booted stock Android 12 on the Redmi A1.'
}
if ((Get-FileHash -LiteralPath $image.FullName -Algorithm SHA256).Hash -ne $sha256) {
    throw 'The local archive does not match the release checksum.'
}

& $adb -d push $image.FullName $remote
if ($LASTEXITCODE -ne 0) { throw 'ADB upload failed.' }
$deviceHash = & $adb -d shell sha256sum $remote
if ($LASTEXITCODE -ne 0 -or ($deviceHash -split '\s+')[0] -ne $sha256) {
    throw 'The uploaded archive did not pass verification.'
}

& $adb -d shell am start -W -n com.android.dynsystem/.VerificationActivity `
    -a android.os.image.action.START_INSTALL -d "file://$remote" `
    --el KEY_SYSTEM_SIZE 1815896064 --el KEY_USERDATA_SIZE 2147483648
```

4. **Boot and verify.** Wait for the **Dynamic System Updates** notification to say the image is ready. Unlock the phone and scroll down in the notification shade if it is below the other alerts. Tap **Restart** or **Khởi động lại**. If the five-second dm-verity warning appears, press **Power** once. First boot took a few minutes. Wait for `sys.boot_completed=1`, then check the build and exercise the hardware you care about.

```powershell
& $adb -d shell 'getprop sys.boot_completed; getprop ro.build.display.id; gsi_tool status'
```

5. **Return to stock and clean up.** Reboot normally from the one-time guest. Once the vbmeta preflight confirms stock Android, use **Discard** in the DSU notification or run `gsi_tool wipe` to delete the guest. Remove the staged `.img.gz` copy from the phone’s Downloads folder separately. On this Redmi, `gsi_tool wipe` reclaimed the guest storage but reported a metadata-key cleanup error. After another stock reboot, the status was `normal` and the DSU notification was gone.

## Optimization stock rom

Use [Optimize-StockRom.ps1](scripts/Optimize-StockRom.ps1) over ADB to reduce RAM usage, disable background telemetry/bloatware, and speed up UI responsiveness on stock Android 12 Go (`V13.0.24.0.SGMMIXM`).

> [!IMPORTANT]
> **Launcher protection:** On Android 12 Go (`ice`), `com.gogo.launcher` (`GoGoLauncher`) is the only home launcher besides `FallbackHome`. Never disable or uninstall `com.gogo.launcher`—the script explicitly protects it along with `SystemUI`, `Settings`, `Phone`, `DSU`, and Google Play Services.

Preview changes first with `-WhatIf`, then apply or restore:

```powershell
# Preview all changes without modifying the phone
.\scripts\Optimize-StockRom.ps1 -WhatIf

# Apply debloat, animation scale 0.0, app freezer, and cache trim
.\scripts\Optimize-StockRom.ps1 -Mode Apply -AnimationScale 0.0

# Include optional apps (TalkBack, Google TTS, Assistant, FM Radio)
.\scripts\Optimize-StockRom.ps1 -Mode Apply -IncludeOptional

# Re-enable disabled packages and restore 1.0x animations
.\scripts\Optimize-StockRom.ps1 -Mode Restore
```

What the script changes:
- **Reversible debloat (`pm disable-user --user 0`):** Disables Xiaomi/Google/MediaTek background bloat and logging services (`com.miui.analytics.go`, `com.miui.android.fashiongallery`, `com.xiaomi.discover`, `com.miui.cleaner.go`, `com.google.android.apps.safetycore`, `com.google.android.gms.location.history`, `com.google.android.feedback`, `com.debug.loggerui`, `com.android.traceur`, print/daydream/bookmark stubs, and MediaTek test services).
- **UI & responsiveness:** Sets `window_animation_scale`, `transition_animation_scale`, and `animator_duration_scale` (default `0.0`).
- **RAM & background control:** Enables Android 12 `cached_apps_freezer`, disables `wifi_scan_always_enabled` and `ble_scan_always_enabled`, and runs `pm trim-caches 4096M`. Stock Android 12 Go (`ro.config.low_ram=true`) already configures ~1.37 GB of zRAM swap on ~1.8 GB total RAM; kernel zRAM size cannot be resized over ADB without root, so RAM gains come from halting background bloat and freezing cached apps.

## Root stock Android 12 (Magisk)

The Redmi A1 (`220733SG` / `ice`) runs an `armv7l` kernel with an `armeabi-v7a` userspace, so the official multi-arch [Magisk](https://github.com/topjohnwu/Magisk) APK (`v31.1` / `31100`) patches the stock `boot.img` directly using `armeabi-v7a` binaries.

1. **Extract `boot.img`** from the matching `V13.0.24.0.SGMMIXM` Global `ice` Fastboot archive into `images/stock-V13.0.24.0.SGMMIXM/boot.img` (`67108864` bytes).
2. **Install Magisk and push `boot.img`** to `/storage/emulated/0/Download/boot.img` over ADB.
3. **Patch in the Magisk app:** Open **Magisk** → **Install** → **Select and Patch a File**, pick `Download/boot.img`, and tap **Let's Go**. Magisk detects `armeabi-v7a`, patches the ramdisk (`Pre-init storage partition: md_udc`), and writes `Download/magisk_patched-31100_GLM3N.img`.

<p>
  <img src="Pictures/Screenshot_20261210-192435.png" alt="Magisk 31.1 patching stock boot.img on Redmi A1 showing armeabi-v7a and All done" width="260">
  <img src="Pictures/Screenshot_20261210-213322.png" alt="Magisk 31.1 installed on Redmi A1 with Ramdisk Yes and Wi-Fi active" width="260">
</p>

4. **Pull and flash in Fastboot (active slot `_a`):** Pull the patched image to `images/stock-V13.0.24.0.SGMMIXM/`, reboot to bootloader (`adb reboot bootloader`), and flash `boot_a` (keeping the stock `boot.img` ready to restore if needed). Confirmed working on `V13.0.24.0.SGMMIXM` (`31.1:MAGISKSU`).

> [!NOTE]
> **Superuser prompt notice:** The Magisk "Request Superuser" popup often does not appear automatically (especially for ADB `Shell` or background tools). If `su` returns `Permission denied`, open the **Magisk** app → **Superuser** tab and toggle access on manually.

### Magisk modules & extras

Because the Redmi A1 uses a 32-bit `armeabi-v7a` (`armv7l`) userspace/kernel, stick to `armeabi-v7a` or shell/data-only modules:

- **Verbose boot (`dmesg` + `logcat` on screen):** [Chainfire LiveBoot](https://www.apkmirror.com/apk/chainfire/liveboot/) (`universal` APK with `armeabi-v7a` support; open LiveBoot, grant Superuser in Magisk, and test before rebooting). *(Avoid `symbuzzer/livebootmodule`—its `libdaemonize.so` is `arm64`-only and will not run on `armv7l`.)*

<img src="Pictures/Liveboot.jpg" alt="Chainfire LiveBoot displaying live green and yellow logcat output on the Redmi A1 boot screen" width="260">

- **Bootloop protection:** [YetAnotherBootloopProtector](https://github.com/Magisk-Modules-Alt-Repo/YetAnotherBootloopProtector) — auto-disables broken modules if a module-induced bootloop occurs.
- **Systemless Hosts:** Enable **Systemless hosts** in Magisk Settings (or create `/data/adb/modules/hosts`) for system-wide `/etc/hosts` ad blocking (e.g., with AdAway).

### Root memory & zRAM tuning (`Optimize_Magiskroot.ps1`)

With Magisk root active, [Optimize_Magiskroot.ps1](scripts/Optimize_Magiskroot.ps1) resizes `/dev/block/zram0` (stock is `1440743424` bytes / ~1374 MB with `lz4`), tunes VM sysctls (`vm.swappiness=180`, `vm.page-cluster=0`, `vm.vfs_cache_pressure=100`, `vm.dirty_background_ratio=5`, `vm.dirty_ratio=15`), trims caches, and optionally installs a Magisk `service.d` boot script (`/data/adb/service.d/99-redmi-a1-zram.sh`).

```powershell
# Preview root zRAM & sysctl changes
.\scripts\Optimize_Magiskroot.ps1 -WhatIf -PersistBoot

# Resize zRAM to 2048 MB (lz4) and persist across reboots
.\scripts\Optimize_Magiskroot.ps1 -Mode Apply -ZramSizeMB 2048 -ZramAlgorithm lz4 -PersistBoot

# Restore stock 1374 MB zRAM and remove the boot script
.\scripts\Optimize_Magiskroot.ps1 -Mode Restore
```

### Demonstration of Rooted Redmi A1

[![Demonstration of Rooted Redmi A1](https://img.youtube.com/vi/59-ZVnZFiF4/maxresdefault.jpg)](https://youtu.be/59-ZVnZFiF4)

[Watch on YouTube](https://youtu.be/59-ZVnZFiF4)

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

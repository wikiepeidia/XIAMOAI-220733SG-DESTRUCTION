# REDMI A1 DESTRICTION

A Windows PowerShell lab for experimenting with Generic System Images (GSIs) on the Redmi A1. Xiaomi lists `220733SG` as a Redmi A1 model. [Xiaomi user guide](https://alsgp0.fds.api.xiaomi.com/xiaomi-b2c-i18n-upload/user-guides/99fed17467d28a57e5ff1a2eccd8ff75.pdf#page=5)

> [!WARNING]
> **Hardware / Stock Connectivity Disclaimer:** On this specific test unit, **both Wi-Fi and Bluetooth fail on stock Android 12 (`V13.0.24.0.SGMMIXM`)** because the MediaTek Connsys/WMT connectivity subsystem does not initialize (`vendor.connsys.driver.ready=no`, `/dev/wmtdetect` and `/dev/stpbt` missing). The Bluetooth (and Wi-Fi) failures reported in the DSU GSI sections below therefore do **not** prove those GSIs are broken on a healthy Redmi A1. Whether this unit's connectivity failure existed prior to earlier flashing/vbmeta experiments or is a hardware/modem fault is unconfirmed without root `dmesg` or pre-modification logs. See [Wi-Fi and Bluetooth failure analysis](#wi-fi-and-bluetooth-failure-analysis-stock-android-12).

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

**Boot behavior reported by the owner** — the phone sometimes shows a dm-verity warning and powers off after five seconds unless the power button is pressed. The owner previously tried flashing with dm-verity disabled. The live vbmeta contents and the cause of the warning remain unverified.

## Wi-Fi and Bluetooth failure analysis (Stock Android 12)

Diagnostics collected over ADB on stock Android 12 (`V13.0.24.0.SGMMIXM`, `gsi_tool status` = `normal`, SoC `MT6761V/WBB`, Connsys chip ID `0x6761`) show that **both Wi-Fi and Bluetooth fail at the MediaTek Connsys/WMT kernel-driver layer**, not in Android userspace or a GSI.

### Root cause summary

- **Connsys/WMT drivers are not loaded:** `/vendor/lib/modules/` contains `wmt_drv.ko`, `wmt_chrdev_wifi.ko`, `wlan_drv_gen4m.ko`, `bt_drv_connac1x.ko`, `fmradio_drv_mt6631.ko`, and `gps_drv.ko`, but `lsmod` shows only `connfem` loaded (`connfem 36864 0`). None of the WMT, Wi-Fi, Bluetooth, FM, or GPS kernel modules are loaded.
- **Missing kernel device nodes & sysfs:** `/dev/wmtdetect`, `/dev/stp*`, `/dev/fm*`, `/dev/gps*`, `/sys/devices/platform/*conn*`, `/sys/devices/platform/*wmt*`, and `/sys/bus/platform/drivers/*wmt*` do not exist. `ip link` shows no `wlan0`, `p2p0`, or `ap0` interface.
- **WMT daemon loop:** `vendor.connsys.driver.ready` remains `no`. `wmt_loader` and `wmt_launcher` continuously poll every ~300 ms:

```text
I wmt_loader: Can't open device node(/dev/wmtdetect) count(6637)
I wmt_launcher: get property(vendor.connsys.driver.ready) is no
```

- **Kernel log limitation:** `dmesg` returns `dmesg: klogctl: Permission denied` over unrooted ADB, so it is not possible to tell from userspace alone whether `wmt_drv.ko` failed to load due to hardware failure (dead Connsys/RF/PMIC) or a software/boot-image mismatch.

### Wi-Fi failure dump (`svc wifi enable` & `dumpsys wifi`)

Every Wi-Fi enable attempt fails within ~1 second because the Wi-Fi vendor HAL (`android.hardware.wifi@1.0-service-lazy`) cannot find the driver state control node:

```text
I WifiService: setWifiEnabled package=com.android.shell uid=2000 enable=true
E android.hardware.wifi@1.0-service-lazy: Failed to access driver state control param No such file or directory, 2: No such file or directory
E android.hardware.wifi@1.0-service-lazy: Failed to load WiFi driver
E android.hardware.wifi@1.0-service-lazy: Failed to initialize firmware mode controller
E android.hardware.wifi@1.0-service-lazy: Wifi HAL start failed
E HalDevMgr: Cannot start IWifi: 9 ()
E WifiVendorHal: Failed to start vendor HAL
E WifiNative: Failed to start vendor HAL
E WifiNative: Failed to start Hal
E WifiClientModeManager[unknown]: Failed to create ClientInterface. Sit in Idle
E WifiActiveModeWarden: ClientModeManager start failed!ConcreteClientModeManager{id=13088390 iface=null role=null}
I WifiScanningService: wifi driver unloaded
```

`dumpsys wifi` confirms:
- `Current wifi mode: DisabledState` (`mClientInterfaceName: null`, `mIfaceIsUp: false`)
- `HalDeviceManager`: `mInterfaceInfoCache: {}`, `mDebugChipsInfo: null`
- `WifiController` history: every `CMD_WIFI_TOGGLED` (`EnabledState`) transitions back to `DisabledState` on `CMD_STA_START_FAILURE` (~1 second later).

### Bluetooth failure dump (`svc bluetooth enable` & `dumpsys bluetooth_manager`)

Even though `ro.ril.oem.btmac` is set (`94:D3:31:C2:83:AF`), `mtk.hal.bt@1.1-impl` cannot open `/dev/stpbt`, causing `com.android.bluetooth` to abort (`SIGABRT`) repeatedly:

```text
W mtk.hal.bt@1.1-impl: Open: No pre-set Bluetooth Address!
W [BT]    : mtk_bt_init #45
E [BT]    : init_uart: Can't open /dev/stpbt (No such file or directory), errno[2]
E mtk.hal.bt@1.1-impl: Open: fd -1 is invalid!
F droid.bluetoot: [1210/185242.979722:FATAL:hci_layer_android.cc(122)] Check failed: status == Status::SUCCESS.
F libc    : Fatal signal 6 (SIGABRT), code -1 (SI_QUEUE) in tid 12711 (HwBinder:12659_), pid 12659 (droid.bluetooth)
E mtk.hal.bt-state-machine: VendorInterface -> Unable to call initializationComplete(ERR)
E BluetoothManagerService: MESSAGE_BLUETOOTH_SERVICE_DISCONNECTED(1)
```

`dumpsys bluetooth_manager` recorded 9 crashes (`Disabled due to CRASH by android`) with `enabled: false` and `state: OFF`.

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

## Test vbmeta preflight

Use the three originals from the `images/` directory of the Global `ice` Fastboot archive for `V13.0.24.0.SGMMIXM`. Put `vbmeta.img`, `vbmeta_system.img`, and `vbmeta_vendor.img` in `vbmeta/stock-V13.0.24.0.SGMMIXM/`, or pass that directory with `-StockDirectory`. The script compares each file against the SHA-256 of the matching stock image.

```powershell
.\scripts\Test-VbmetaPreflight.ps1 -Mode Offline
.\scripts\Test-VbmetaPreflight.ps1 -Mode Android
.\scripts\Test-VbmetaPreflight.ps1 -Mode Fastboot
```

`Offline` checks the three stock files. `Android` also checks the model, exact firmware fingerprint, unlock state, slot, and presence of the vbmeta partitions. With the phone already in Fastboot, `Fastboot` checks the product and current slot and reports the optional lock, mode, and partition size variables. These checks are read-only and cannot establish what is currently stored in the phone's vbmeta partitions.

The attempt to enter Fastbootd dropped the USB connection. When bootloader Fastboot came back, the active slot had changed from `b` to `a`. Stock Android later booted successfully from `a`. The stock `system` partition was about 936 MB, smaller than the tested images, and Virtual A/B snapshot allocations were still visible. The lab used DSU for every successful GSI boot. A permanent flash and a vbmeta write remain untested.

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

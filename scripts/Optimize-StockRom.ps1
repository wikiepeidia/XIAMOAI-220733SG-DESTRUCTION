[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Apply', 'Restore')]
    [string]$Mode = 'Apply',

    [ValidateSet('0.0', '0.5', '1.0')]
    [string]$AnimationScale = '0.0',

    [switch]$IncludeOptional
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$adb = Join-Path $repoRoot '.tools/platform-tools/adb.exe'
if (-not (Test-Path -LiteralPath $adb -PathType Leaf)) {
    throw 'Run .\scripts\Setup-PlatformTools.ps1 first.'
}

$deviceList = & $adb devices
if ($LASTEXITCODE -ne 0) { throw 'adb devices failed.' }
$devices = @($deviceList | Where-Object { $_ -match '^\S+\t\S' })
if ($devices.Count -eq 0) {
    throw 'No ADB device detected. Boot into Android, enable USB debugging and connect with a USB data cable.'
}
if ($devices.Count -gt 1) {
    throw 'Multiple ADB devices detected. Disconnect the other phones and emulators.'
}

$serial, $state = $devices[0] -split '\t', 2
if ($state -eq 'unauthorized') {
    throw 'Unlock the phone and accept the USB debugging prompt, then retry.'
}
if ($state -ne 'device') {
    throw "ADB reports '$state'. Boot into Android and reconnect the phone."
}

$model = (& $adb -s $serial shell getprop ro.product.model).Trim()
$device = (& $adb -s $serial shell getprop ro.product.device).Trim()
$release = (& $adb -s $serial shell getprop ro.build.version.release).Trim()
if ($model -ne '220733SG' -or $device -ne 'ice' -or $release -ne '12') {
    throw "Expected Redmi A1 (220733SG / ice) on stock Android 12; got '$model / $device / Android $release'."
}

# Never disable or uninstall the Android Go launcher (com.gogo.launcher) or core system/GMS packages.
$protectedPackages = @(
    'android'
    'com.gogo.launcher'
    'com.android.systemui'
    'com.android.settings'
    'com.android.phone'
    'com.android.server.telecom'
    'com.android.dynsystem'
    'com.android.providers.settings'
    'com.android.providers.telephony'
    'com.android.providers.contacts'
    'com.android.providers.media'
    'com.android.providers.media.module'
    'com.android.providers.downloads'
    'com.google.android.gms'
    'com.google.android.gsf'
    'com.android.vending'
    'com.google.android.permissioncontroller'
    'com.google.android.packageinstaller'
    'com.miui.global.packageinstaller'
    'com.google.android.inputmethod.latin'
    'com.google.android.webview'
)

$bloatPackages = @(
    'com.miui.analytics.go'
    'com.miui.android.fashiongallery'
    'com.xiaomi.discover'
    'com.miui.cleaner.go'
    'com.google.android.apps.safetycore'
    'com.google.android.gms.location.history'
    'com.google.android.feedback'
    'com.google.android.printservice.recommendation'
    'com.android.bips'
    'com.android.printspooler'
    'com.android.dreams.basic'
    'com.android.bookmarkprovider'
    'com.android.providers.partnerbookmarks'
    'com.android.egg'
    'com.android.traceur'
    'com.debug.loggerui'
    'com.mediatek.ygps'
    'com.mediatek.lbs.em2.ui'
    'com.mediatek.atci.service'
)

$optionalPackages = @(
    'com.google.android.marvin.talkback'
    'com.google.android.tts'
    'com.google.android.apps.assistant'
    'com.android.fmradio'
)

$targetPackages = [System.Collections.Generic.List[string]]::new()
foreach ($pkg in $bloatPackages) { $targetPackages.Add($pkg) }
if ($IncludeOptional) {
    foreach ($pkg in $optionalPackages) { $targetPackages.Add($pkg) }
}

$installedRaw = & $adb -s $serial shell pm list packages
if ($LASTEXITCODE -ne 0) { throw 'Failed to query installed packages.' }
$installedSet = [System.Collections.Generic.HashSet[string]]::new()
foreach ($line in $installedRaw) {
    if ($line -match '^package:(\S+)$') {
        [void]$installedSet.Add($Matches[1])
    }
}

if ($Mode -eq 'Apply') {
    Write-Output "Applying stock ROM optimizations on $model ($device, serial $serial)..."

    foreach ($pkg in $targetPackages) {
        if ($protectedPackages -contains $pkg) {
            Write-Warning "Skipping protected package: $pkg"
            continue
        }
        if (-not $installedSet.Contains($pkg)) {
            continue
        }
        if ($PSCmdlet.ShouldProcess($pkg, 'pm disable-user --user 0')) {
            $out = & $adb -s $serial shell pm disable-user --user 0 $pkg 2>&1
            Write-Output "  $pkg -> $($out -join ' ')"
        }
    }

    $globalSettings = [ordered]@{
        window_animation_scale     = $AnimationScale
        transition_animation_scale = $AnimationScale
        animator_duration_scale    = $AnimationScale
        cached_apps_freezer        = 'enabled'
        wifi_scan_always_enabled   = '0'
        ble_scan_always_enabled    = '0'
    }

    foreach ($key in $globalSettings.Keys) {
        $val = $globalSettings[$key]
        if ($PSCmdlet.ShouldProcess("global/$key", "settings put global $key $val")) {
            & $adb -s $serial shell settings put global $key $val
            if ($LASTEXITCODE -ne 0) { throw "Failed to set global/$key=$val" }
            Write-Output "  settings global/$key = $val"
        }
    }

    if ($PSCmdlet.ShouldProcess($serial, 'pm trim-caches 4096M')) {
        & $adb -s $serial shell pm trim-caches 4096M
        Write-Output '  Trimmed app caches (pm trim-caches 4096M).'
    }

    Write-Output 'Done. Note: Kernel zRAM size cannot be resized without root; disabling background bloat frees RAM instead.'
} else {
    Write-Output "Restoring stock ROM settings on $model ($device, serial $serial)..."

    foreach ($pkg in ($bloatPackages + $optionalPackages)) {
        if (-not $installedSet.Contains($pkg)) {
            continue
        }
        if ($PSCmdlet.ShouldProcess($pkg, 'pm enable --user 0')) {
            $out = & $adb -s $serial shell pm enable --user 0 $pkg 2>&1
            Write-Output "  $pkg -> $($out -join ' ')"
        }
    }

    $restoreSettings = [ordered]@{
        window_animation_scale     = '1.0'
        transition_animation_scale = '1.0'
        animator_duration_scale    = '1.0'
        cached_apps_freezer        = 'device_default'
    }

    foreach ($key in $restoreSettings.Keys) {
        $val = $restoreSettings[$key]
        if ($PSCmdlet.ShouldProcess("global/$key", "settings put global $key $val")) {
            & $adb -s $serial shell settings put global $key $val
            if ($LASTEXITCODE -ne 0) { throw "Failed to restore global/$key=$val" }
            Write-Output "  settings global/$key = $val"
        }
    }

    Write-Output 'Restore complete.'
}

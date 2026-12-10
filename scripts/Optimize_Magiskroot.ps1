[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Apply', 'Restore')]
    [string]$Mode = 'Apply',

    [ValidateRange(512, 3072)]
    [int]$ZramSizeMB = 2048,

    [ValidateSet('lz4', 'zstd', 'lzo')]
    [string]$ZramAlgorithm = 'lz4',

    [switch]$PersistBoot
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

$uid = (& $adb -s $serial shell 'su -c "id -u"' 2>&1).Trim()
if ($LASTEXITCODE -ne 0 -or $uid -ne '0') {
    throw "Root check failed ('su -c id -u' returned '$uid'). Grant Shell root access in Magisk and retry."
}

$serviceScript = '/data/adb/service.d/99-redmi-a1-zram.sh'
$stockZramBytes = 1440743424

function Invoke-RootShell {
    param([string]$Command)
    $clean = $Command -replace "`r", ''
    & $adb -s $serial shell "su -c '$($clean -replace "'", "'\''")'"
    if ($LASTEXITCODE -ne 0) { throw "Root command failed: $clean" }
}

if ($Mode -eq 'Apply') {
    $zramBytes = [int64]$ZramSizeMB * 1MB
    Write-Output "Applying Magisk root optimizations on $model ($device, serial $serial)..."

    if ($PersistBoot) {
        $bootScript = @"
#!/system/bin/sh
sleep 10
swapoff /dev/block/zram0 2>/dev/null || true
echo 1 > /sys/block/zram0/reset
echo $ZramAlgorithm > /sys/block/zram0/comp_algorithm
echo $zramBytes > /sys/block/zram0/disksize
mkswap /dev/block/zram0
swapon /dev/block/zram0 -p 32758
sysctl -w vm.swappiness=180 >/dev/null
sysctl -w vm.page-cluster=0 >/dev/null
sysctl -w vm.vfs_cache_pressure=100 >/dev/null
sysctl -w vm.dirty_background_ratio=5 >/dev/null
sysctl -w vm.dirty_ratio=15 >/dev/null
"@ -replace "`r", ''
        if ($PSCmdlet.ShouldProcess($serviceScript, 'Install Magisk service.d boot persistence script')) {
            $b64 = [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($bootScript))
            Invoke-RootShell -Command "mkdir -p /data/adb/service.d && echo '$b64' | base64 -d > $serviceScript && chmod 0755 $serviceScript"
            Write-Output "  Installed boot persistence: $serviceScript"
        }
    }

    if ($PSCmdlet.ShouldProcess($serial, 'Trim caches, kill background apps, and drop clean pagecache before zRAM resize')) {
        & $adb -s $serial shell pm trim-caches 4096M
        & $adb -s $serial shell am kill-all
        Invoke-RootShell -Command 'sync; echo 3 > /proc/sys/vm/drop_caches'
    }

    $zramCmd = @"
swapoff /dev/block/zram0 2>/dev/null || true
echo 1 > /sys/block/zram0/reset
echo $ZramAlgorithm > /sys/block/zram0/comp_algorithm
echo $zramBytes > /sys/block/zram0/disksize
mkswap /dev/block/zram0
swapon /dev/block/zram0 -p 32758
sysctl -w vm.swappiness=180
sysctl -w vm.page-cluster=0
sysctl -w vm.vfs_cache_pressure=100
sysctl -w vm.dirty_background_ratio=5
sysctl -w vm.dirty_ratio=15
"@

    if ($PSCmdlet.ShouldProcess("/dev/block/zram0", "Resize zRAM to ${ZramSizeMB}MB ($ZramAlgorithm) and tune VM sysctls")) {
        Write-Output "  Resizing zram0 to ${ZramSizeMB}MB ($ZramAlgorithm) — draining active swap first..."
        Invoke-RootShell -Command $zramCmd
    }

    if (-not $WhatIfPreference) {
        Write-Output 'Current memory & zRAM status:'
        Invoke-RootShell -Command 'cat /sys/block/zram0/disksize; cat /sys/block/zram0/comp_algorithm; free -m'
    }
} else {
    Write-Output "Restoring stock zRAM and removing Magisk service.d script on $model ($device, serial $serial)..."

    $restoreCmd = @"
rm -f $serviceScript
swapoff /dev/block/zram0 2>/dev/null || true
echo 1 > /sys/block/zram0/reset
echo lz4 > /sys/block/zram0/comp_algorithm
echo $stockZramBytes > /sys/block/zram0/disksize
mkswap /dev/block/zram0
swapon /dev/block/zram0 -p 32758
"@
    if ($PSCmdlet.ShouldProcess('/dev/block/zram0', 'Restore stock 1374MB lz4 zRAM and remove boot script')) {
        Invoke-RootShell -Command $restoreCmd
    }

    if (-not $WhatIfPreference) {
        Invoke-RootShell -Command 'cat /sys/block/zram0/disksize; cat /sys/block/zram0/comp_algorithm; free -m'
    }
}

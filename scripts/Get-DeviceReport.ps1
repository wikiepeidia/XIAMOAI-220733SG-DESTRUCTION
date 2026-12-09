[CmdletBinding()]
param()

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

$properties = @(
    'ro.product.manufacturer'
    'ro.product.model'
    'ro.product.device'
    'ro.product.vendor.device'
    'ro.build.fingerprint'
    'ro.build.version.release'
    'ro.build.version.sdk'
    'ro.build.version.security_patch'
    'ro.product.cpu.abi'
    'ro.product.cpu.abilist'
    'ro.product.cpu.abilist64'
    'ro.treble.enabled'
    'ro.vndk.version'
    'ro.build.ab_update'
    'ro.virtual_ab.enabled'
    'ro.boot.slot_suffix'
    'ro.boot.dynamic_partitions'
    'ro.boot.flash.locked'
    'ro.boot.vbmeta.device_state'
    'ro.boot.verifiedbootstate'
)

$kernelArch = & $adb -s $serial shell uname -m
if ($LASTEXITCODE -ne 0) { throw 'Could not read the kernel architecture over ADB.' }
Write-Output "kernel.arch=$kernelArch"

foreach ($property in $properties) {
    $value = & $adb -s $serial shell getprop $property
    if ($LASTEXITCODE -ne 0) { throw "Could not read $property over ADB." }
    if ($value) {
        Write-Output "$property=$value"
    } else {
        Write-Output "$property=(unset)"
    }
}

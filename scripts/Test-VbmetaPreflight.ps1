[CmdletBinding()]
param(
    [ValidateSet('Android', 'Fastboot', 'Offline')]
    [string]$Mode = 'Android',
    [string]$StockDirectory
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$stockBuild = 'V13.0.24.0.SGMMIXM'
$expectedFingerprint = "Redmi/ice_global/ice:12/SP1A.210812.016/${stockBuild}:user/release-keys"
if (-not $StockDirectory) {
    $StockDirectory = Join-Path $repoRoot "vbmeta/stock-$stockBuild"
}

# SHA-256 values from Xiaomi's matching Global Fastboot archive.
$stockHashes = [ordered]@{
    vbmeta        = 'cbe363c5f7910896d4cfbeec61b4b913f221fdfa753b721428f0da1fac87e40e'
    vbmeta_system = '1e6e43483ac18fb3617bbc56fa342bbf4a76e245ff47bc890474463ad44b0fce'
    vbmeta_vendor = 'bc4386a880fc74519a126f4636036aee32575ee2ceb1c95a9d122b8f9a15d640'
}

foreach ($partition in $stockHashes.Keys) {
    $image = Join-Path $StockDirectory "$partition.img"
    if (-not (Test-Path -LiteralPath $image -PathType Leaf)) {
        throw "Missing $image. Extract the three vbmeta images from the matching stock Fastboot archive."
    }
    $hash = (Get-FileHash -LiteralPath $image -Algorithm SHA256).Hash
    if ($hash -ne $stockHashes[$partition]) {
        throw "$image does not match the stock SHA-256 for $stockBuild."
    }
    Write-Output "Stock $partition.img SHA-256 matches ($stockBuild, AVB flags=0)."
}

if ($Mode -eq 'Offline') { return }

$toolsDirectory = Join-Path $repoRoot '.tools/platform-tools'
if ($Mode -eq 'Android') {
    $adb = Join-Path $toolsDirectory 'adb.exe'
    if (-not (Test-Path -LiteralPath $adb -PathType Leaf)) {
        throw 'Run .\scripts\Setup-PlatformTools.ps1 first.'
    }

    $probe = @'
for property in ro.product.model ro.product.device ro.build.fingerprint ro.boot.slot_suffix ro.boot.flash.locked ro.boot.verifiedbootstate ro.boot.veritymode ro.boot.vbmeta.digest; do
    printf '%s=%s\n' "$property" "$(getprop "$property")"
done
for partition in vbmeta vbmeta_system vbmeta_vendor; do
    for slot in a b; do
        name="${partition}_${slot}"
        if test -b "/dev/block/by-name/$name"; then
            printf '%s=present\n' "$name"
        fi
    done
done
'@
    $report = & $adb -d shell ($probe -replace "`r", '')
    if ($LASTEXITCODE -ne 0) {
        throw 'ADB probe failed. Connect only the Redmi by USB, boot into Android, and approve USB debugging.'
    }
    $values = ConvertFrom-StringData ($report -join "`n")
    if ($values['ro.product.model'] -ne '220733SG' -or $values['ro.product.device'] -ne 'ice') {
        throw 'The connected Android device does not match Redmi A1 220733SG (ice).'
    }
    if ($values['ro.build.fingerprint'] -ne $expectedFingerprint) {
        throw "The connected device's fingerprint does not match stock $stockBuild."
    }
    if ($values['ro.boot.slot_suffix'] -notin '_a', '_b') {
        throw 'ADB did not report a valid active slot.'
    }
    if ($values['ro.boot.flash.locked'] -ne '0' -or $values['ro.boot.verifiedbootstate'] -ne 'orange') {
        throw 'ADB did not report the expected unlocked bootloader state.'
    }
    foreach ($partition in $stockHashes.Keys) {
        foreach ($slot in 'a', 'b') {
            $name = "${partition}_${slot}"
            if ($values[$name] -ne 'present') { throw "ADB could not confirm partition $name." }
        }
    }
    $report
    Write-Output 'Android preflight passed. Partition contents and the boot warning cause remain unverified.'
    return
}

$fastboot = Join-Path $toolsDirectory 'fastboot.exe'
if (-not (Test-Path -LiteralPath $fastboot -PathType Leaf)) {
    throw 'Run .\scripts\Setup-PlatformTools.ps1 first.'
}
$deviceList = & $fastboot devices
if ($LASTEXITCODE -ne 0) { throw 'fastboot devices failed.' }
$devices = @($deviceList | Where-Object { $_ -match '^\S+\s+fastboot\s*$' })
if ($devices.Count -ne 1) { throw 'Connect exactly one phone in Fastboot mode.' }
$serial = ($devices[0] -split '\s+', 2)[0]

function Get-FastbootValue([string]$Variable, [switch]$Optional) {
    # Fastboot writes successful getvar output to stderr, including on Windows PowerShell.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    $response = & $fastboot -s $serial getvar $Variable 2>&1
    $prefix = [regex]::Escape($Variable)
    $line = $response | ForEach-Object { [string]$_ } |
        Where-Object { $_ -match "^\s*(?:\(bootloader\)\s*)?${prefix}:\s*\S" } |
        Select-Object -First 1
    if ($LASTEXITCODE -eq 0 -and $line) {
        return ($line -replace "^\s*(?:\(bootloader\)\s*)?${prefix}:\s*", '').Trim()
    }
    if (-not $Optional) { throw "Fastboot did not report $Variable." }
    return '(unavailable)'
}

$product = Get-FastbootValue 'product'
if ($product -ne 'ice') { throw "Unexpected Fastboot product '$product'; expected 'ice'." }
$slot = Get-FastbootValue 'current-slot'
if ($slot -notin 'a', 'b') { throw "Unexpected Fastboot slot '$slot'." }
$unlocked = Get-FastbootValue 'unlocked' -Optional
if ($unlocked -eq 'no') { throw 'Fastboot reports a locked bootloader.' }
$userspace = Get-FastbootValue 'is-userspace' -Optional
Write-Output "product=$product" "current-slot=$slot" "unlocked=$unlocked" "is-userspace=$userspace"
foreach ($partition in $stockHashes.Keys) {
    $name = "${partition}_${slot}"
    $size = Get-FastbootValue "partition-size:$name" -Optional
    Write-Output "partition-size:$name=$size"
}
Write-Output 'Fastboot product and slot checks passed. Unavailable values and partition contents remain unverified.'

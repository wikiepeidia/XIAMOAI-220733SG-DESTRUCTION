[CmdletBinding()]
param([string]$SourceDirectory)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$toolsRoot = Join-Path $repoRoot '.tools'
$destination = Join-Path $toolsRoot 'platform-tools'
$requiredFiles = 'adb.exe', 'fastboot.exe', 'AdbWinApi.dll', 'AdbWinUsbApi.dll'

function Show-ToolVersions([string]$Directory) {
    foreach ($file in $requiredFiles) {
        if (-not (Test-Path -LiteralPath (Join-Path $Directory $file) -PathType Leaf)) {
            throw "Missing $file in $Directory. Use a complete Windows Platform-Tools package."
        }
    }

    & (Join-Path $Directory 'adb.exe') version
    if ($LASTEXITCODE -ne 0) { throw 'adb version failed.' }
    & (Join-Path $Directory 'fastboot.exe') --version
    if ($LASTEXITCODE -ne 0) { throw 'fastboot --version failed.' }
}

if (-not (Test-Path -LiteralPath $destination)) {
    New-Item -ItemType Directory -Path $toolsRoot -Force | Out-Null
    $stage = Join-Path $toolsRoot ('setup-' + [guid]::NewGuid())
    New-Item -ItemType Directory -Path $stage | Out-Null

    try {
        $stagedTools = Join-Path $stage 'platform-tools'
        if ($SourceDirectory) {
            $source = (Resolve-Path -LiteralPath $SourceDirectory).ProviderPath
            New-Item -ItemType Directory -Path $stagedTools | Out-Null
            foreach ($file in $requiredFiles) {
                Copy-Item -LiteralPath (Join-Path $source $file) -Destination $stagedTools
            }
        } else {
            $archive = Join-Path $stage 'platform-tools.zip'
            $downloadUrl = 'https://dl.google.com/android/repository/platform-tools-latest-windows.zip'
            Invoke-WebRequest -Uri $downloadUrl -UseBasicParsing -OutFile $archive -TimeoutSec 120
            Expand-Archive -LiteralPath $archive -DestinationPath $stage
        }

        Show-ToolVersions $stagedTools | Out-Null
        [System.IO.Directory]::Move($stagedTools, $destination)
    } finally {
        $resolvedStage = (Resolve-Path -LiteralPath $stage).ProviderPath
        $resolvedToolsRoot = (Resolve-Path -LiteralPath $toolsRoot).ProviderPath
        if ((Split-Path -Parent $resolvedStage) -eq $resolvedToolsRoot) {
            Remove-Item -LiteralPath $resolvedStage -Recurse -Force
        }
    }
}

Show-ToolVersions $destination

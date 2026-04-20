param(
    [string]$InputDir = "./logs",
    [string]$OutputZip = "",
    [string]$PackageName = "com.example.key_manager"
)

$ErrorActionPreference = "Stop"

$resolvedInput = Resolve-Path -LiteralPath $InputDir -ErrorAction SilentlyContinue
if (-not $resolvedInput) {
    Write-Error "Input directory not found: $InputDir"
}
$resolvedInput = $resolvedInput.Path

$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
if ([string]::IsNullOrWhiteSpace($OutputZip)) {
    $OutputZip = Join-Path $resolvedInput ("log-bundle-{0}.zip" -f $stamp)
}

$tempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("km-log-export-{0}" -f $stamp)
New-Item -ItemType Directory -Path $tempDir -Force | Out-Null

try {
    $buildDebugViewScript = Join-Path $PSScriptRoot "build_debug_view.ps1"
    if (Test-Path $buildDebugViewScript) {
        & $buildDebugViewScript -InputDir $resolvedInput -PackageName $PackageName | Out-Null
    }

    Copy-Item -Path (Join-Path $resolvedInput "*") -Destination $tempDir -Recurse -Force

    $deviceInfo = Join-Path $tempDir "adb-devices.txt"
    adb devices | Out-File -FilePath $deviceInfo -Encoding utf8

    $fullDump = Join-Path $tempDir "adb-devices-full.txt"
    adb devices -l | Out-File -FilePath $fullDump -Encoding utf8

    if (Test-Path $OutputZip) {
        Remove-Item -LiteralPath $OutputZip -Force
    }

    Compress-Archive -Path (Join-Path $tempDir "*") -DestinationPath $OutputZip -CompressionLevel Optimal

    Write-Host "Created log bundle: $OutputZip"
}
finally {
    Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
}

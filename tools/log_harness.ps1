param(
    [string[]]$DeviceIds,
    [string]$PackageName = "com.example.key_manager",
    [string]$OutputDir = "./logs",
    [switch]$ClearBuffers
)

$ErrorActionPreference = "Stop"

function Get-ConnectedDevices {
    $lines = adb devices
    if (-not $lines) { return @() }

    $ids = @()
    foreach ($line in $lines) {
        if ($line -match "^([a-zA-Z0-9._:-]+)\s+device$") {
            $ids += $Matches[1]
        }
    }
    return $ids
}

if (-not $DeviceIds -or $DeviceIds.Count -eq 0) {
    $DeviceIds = Get-ConnectedDevices
}

if (-not $DeviceIds -or $DeviceIds.Count -eq 0) {
    Write-Error "No connected devices found. Connect device/emulator and retry."
}

$resolvedOutputDir = Resolve-Path -LiteralPath $OutputDir -ErrorAction SilentlyContinue
if (-not $resolvedOutputDir) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    $resolvedOutputDir = Resolve-Path -LiteralPath $OutputDir
}
$resolvedOutputDir = $resolvedOutputDir.Path

$sessionStamp = Get-Date -Format "yyyyMMdd-HHmmss"
$jobs = @()

Write-Host "Starting log harness session: $sessionStamp"
Write-Host "Output dir: $resolvedOutputDir"
Write-Host "Targets: $($DeviceIds -join ', ')"
Write-Host "Package hint: $PackageName"
Write-Host "Press Ctrl+C to stop all capture jobs."

foreach ($device in $DeviceIds) {
    if ($ClearBuffers) {
        & adb -s $device logcat -c | Out-Null
    }

    $safeDevice = $device -replace "[^a-zA-Z0-9._-]", "_"
    $logFile = Join-Path $resolvedOutputDir ("log-{0}-{1}.txt" -f $safeDevice, $sessionStamp)
    $metaFile = Join-Path $resolvedOutputDir ("meta-{0}-{1}.txt" -f $safeDevice, $sessionStamp)

    "SessionStart=$sessionStamp" | Out-File -FilePath $metaFile -Encoding utf8
    "Device=$device" | Add-Content -Path $metaFile
    "PackageName=$PackageName" | Add-Content -Path $metaFile
    "HostTime=$(Get-Date -Format o)" | Add-Content -Path $metaFile

    $job = Start-Job -Name ("logcat-{0}" -f $safeDevice) -ScriptBlock {
        param($DeviceId, $Package, $LogPath)

        while ($true) {
            $start = Get-Date -Format o
            "" | Add-Content -Path $LogPath
            "===== LOGCAT SESSION START device=$DeviceId time=$start packageHint=$Package =====" | Add-Content -Path $LogPath

            # Important: no --pid filter, so capture survives app restarts/crashes.
            & adb -s $DeviceId logcat -v threadtime -b all *:V >> $LogPath 2>&1

            $exitCode = $LASTEXITCODE
            $ended = Get-Date -Format o
            "===== LOGCAT SESSION END device=$DeviceId time=$ended exit=$exitCode =====" | Add-Content -Path $LogPath

            Start-Sleep -Seconds 2
        }
    } -ArgumentList $device, $PackageName, $logFile

    $jobs += [pscustomobject]@{
        Device = $device
        LogFile = $logFile
        MetaFile = $metaFile
        JobId = $job.Id
        JobName = $job.Name
    }

    Write-Host "[$device] writing to $logFile"
}

$statusFile = Join-Path $resolvedOutputDir ("harness-{0}.json" -f $sessionStamp)
$jobs | ConvertTo-Json -Depth 4 | Out-File -FilePath $statusFile -Encoding utf8
Write-Host "Harness status file: $statusFile"

try {
    while ($true) {
        Start-Sleep -Seconds 5
        foreach ($j in $jobs) {
            $state = (Get-Job -Id $j.JobId -ErrorAction SilentlyContinue).State
            if ($state -and $state -ne "Running") {
                Write-Host "[$($j.Device)] job state changed: $state"
            }
        }
    }
}
finally {
    Write-Host "Stopping capture jobs..."
    foreach ($j in $jobs) {
        Stop-Job -Id $j.JobId -ErrorAction SilentlyContinue | Out-Null
        Remove-Job -Id $j.JobId -ErrorAction SilentlyContinue | Out-Null
    }
    Write-Host "Stopped. Logs are in $resolvedOutputDir"
}

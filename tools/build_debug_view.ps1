param(
    [string]$InputDir = "./logs",
    [string]$PackageName = "com.example.key_manager"
)

$ErrorActionPreference = "Stop"

$resolvedInput = Resolve-Path -LiteralPath $InputDir -ErrorAction SilentlyContinue
if (-not $resolvedInput) {
    Write-Error "Input directory not found: $InputDir"
}
$resolvedInput = $resolvedInput.Path

$rawLogs = Get-ChildItem -Path $resolvedInput -File -Filter "log-*.txt"
if (-not $rawLogs -or $rawLogs.Count -eq 0) {
    Write-Error "No raw harness logs found in $resolvedInput"
}

$debugDir = Join-Path $resolvedInput "debug_view"
New-Item -ItemType Directory -Path $debugDir -Force | Out-Null

$timestamp = Get-Date -Format "yyyyMMdd-HHmmss"

# App-focused view keeps package + Flutter runtime signals.
$appPattern = [regex]::Escape($PackageName) + '|(?i)\bFlutter\b|\bDartVM\b|E/flutter|I/flutter|W/flutter|D/flutter|MethodChannel|ActivityTaskManager.*' + [regex]::Escape($PackageName)

# Crash-focused markers are intentionally strict to avoid emulator telephony noise.
$crashCorePattern = '(?i)' + (
    [regex]::Escape($PackageName) +
    '|AndroidRuntime|FATAL EXCEPTION|am_crash|am_anr|libflutter\.so|UnsatisfiedLinkError|Fatal signal|SIGABRT|SIGSEGV|ANR in\s+' + [regex]::Escape($PackageName)
)

$summary = @()

foreach ($raw in $rawLogs) {
    $safeBase = [System.IO.Path]::GetFileNameWithoutExtension($raw.Name)
    $appOut = Join-Path $debugDir ("{0}-app-{1}.txt" -f $safeBase, $timestamp)
    $crashOut = Join-Path $debugDir ("{0}-crash-{1}.txt" -f $safeBase, $timestamp)

    $appHits = Select-String -Path $raw.FullName -Pattern $appPattern -AllMatches
    $crashHits = Select-String -Path $raw.FullName -Pattern $crashCorePattern -Context 2,6

    if ($appHits) {
        $appHits | ForEach-Object { $_.Line } | Out-File -FilePath $appOut -Encoding utf8
    } else {
        "No app-focused lines matched pattern: $appPattern" | Out-File -FilePath $appOut -Encoding utf8
    }

    if ($crashHits) {
        $crashLines = New-Object System.Collections.Generic.List[string]

        foreach ($hit in $crashHits) {
            foreach ($ln in $hit.Context.PreContext) {
                $crashLines.Add($ln)
            }
            $crashLines.Add($hit.Line)
            foreach ($ln in $hit.Context.PostContext) {
                $crashLines.Add($ln)
            }
            $crashLines.Add("-----")
        }

        # Remove immediate duplicate lines while preserving order.
        $deduped = New-Object System.Collections.Generic.List[string]
        $last = $null
        foreach ($ln in $crashLines) {
            if ($ln -ne $last) {
                $deduped.Add($ln)
                $last = $ln
            }
        }

        $deduped | Out-File -FilePath $crashOut -Encoding utf8
    } else {
        "No crash-focused lines matched pattern: $crashCorePattern" | Out-File -FilePath $crashOut -Encoding utf8
    }

    $summary += [pscustomobject]@{
        RawLog = $raw.Name
        AppFocused = [System.IO.Path]::GetFileName($appOut)
        CrashFocused = [System.IO.Path]::GetFileName($crashOut)
        AppLineCount = if ($appHits) { $appHits.Count } else { 0 }
        CrashLineCount = if ($crashHits) { $crashHits.Count } else { 0 }
    }
}

$summaryPath = Join-Path $debugDir ("debug-summary-{0}.json" -f $timestamp)
$summary | ConvertTo-Json -Depth 4 | Out-File -FilePath $summaryPath -Encoding utf8

Write-Host "Built debug view in: $debugDir"
Write-Host "Summary: $summaryPath"
$ErrorActionPreference = "Stop"

function Write-HookLog {
    param([string]$Message)
    $logPath = Join-Path (Join-Path (git rev-parse --show-toplevel) ".codex/hooks") "hook.log"
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    [System.IO.Directory]::CreateDirectory((Split-Path $logPath)) | Out-Null
    [System.IO.File]::AppendAllText($logPath, "[$timestamp] $Message`n", [System.Text.UTF8Encoding]::new($false))
}

function Write-Json {
    param([object]$Object)
    $Object | ConvertTo-Json -Compress -Depth 10
}

function Get-ChangedFiles {
    $statusLines = @(git status --short)
    $files = New-Object System.Collections.Generic.List[string]
    foreach ($line in $statusLines) {
        if (-not $line.Trim()) { continue }
        if ($line.Length -lt 4) { continue }
        $path = $line.Substring(3)
        if ($path -match "->") {
            $path = ($path -split "->")[-1].Trim()
        }
        if ($path) {
            $files.Add($path)
        }
    }
    return $files
}

Write-HookLog "[HOOK] Stop test and commit started"

$repoRoot = git rev-parse --show-toplevel
$changedFiles = @(Get-ChangedFiles)

if ($changedFiles.Count -eq 0) {
    Write-HookLog "[HOOK] Stop skip: no changes"
    Write-Output (Write-Json @{ continue = $true })
    exit 0
}

$testTargets = @()
foreach ($file in $changedFiles) {
    if ($file.ToLowerInvariant().EndsWith(".html") -or $file.ToLowerInvariant().EndsWith(".py")) {
        $testTargets += $file
    }
}

$failures = New-Object System.Collections.Generic.List[string]

foreach ($file in $testTargets) {
    $fullPath = Join-Path $repoRoot $file
    if ($file.ToLowerInvariant().EndsWith(".html")) {
        if (-not (Test-Path -LiteralPath $fullPath)) {
            $failures.Add("$file missing")
            continue
        }
        $content = Get-Content -LiteralPath $fullPath -Raw
        if ($file -ieq "index.html") {
            foreach ($token in @("<html", "<head", "<body")) {
                if ($content.ToLowerInvariant().Contains($token) -eq $false) {
                    $failures.Add("$file missing $token")
                }
            }
        } elseif ($content.ToLowerInvariant().Contains("<html") -eq $false) {
            $failures.Add("$file missing <html")
        }
    } elseif ($file.ToLowerInvariant().EndsWith(".py")) {
        $pyCompile = & python -m py_compile $fullPath 2>&1
        if ($LASTEXITCODE -ne 0) {
            $failures.Add("$file py_compile failed: $pyCompile")
        }
    }
}

if ($failures.Count -gt 0) {
    $reason = ($failures -join "; ")
    Write-HookLog "[HOOK] Stop failed: $reason"
    Write-Output (Write-Json @{
        decision = "block"
        reason = "Tests failed: $reason"
    })
    exit 0
}

git add .
git commit -m "auto: Codex generated update" | Out-Null
$commitHash = (git rev-parse --short HEAD).Trim()
Write-HookLog "[HOOK] Stop commit success: $commitHash"
Write-Output (Write-Json @{ continue = $true })
exit 0

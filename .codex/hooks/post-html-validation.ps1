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

Write-HookLog "[HOOK] PostToolUse html validation started"

$stdinText = ""
try {
    $stdinText = [Console]::In.ReadToEnd()
} catch {
    $stdinText = ""
}

$inputData = $null
if ($stdinText.Trim()) {
    try {
        $inputData = $stdinText | ConvertFrom-Json
    } catch {
        $inputData = $null
    }
}

$repoRoot = git rev-parse --show-toplevel
$indexChanged = $false
try {
    $diffNames = @(git diff --name-only -- index.html)
    $cachedDiffNames = @(git diff --name-only --cached -- index.html)
    $statusLines = @(git status --short -- index.html)
    $untrackedHit = $false
    foreach ($line in $statusLines) {
        if ($line -match '^\?\?\s+index\.html$') {
            $untrackedHit = $true
            break
        }
    }
    if (($diffNames -contains "index.html") -or ($cachedDiffNames -contains "index.html") -or $untrackedHit) {
        $indexChanged = $true
    }
} catch {
    $indexChanged = $false
}

if (-not $indexChanged) {
    Write-HookLog "[HOOK] PostToolUse skip: index.html unchanged"
    Write-Output (Write-Json @{ continue = $true })
    exit 0
}

$indexPath = Join-Path $repoRoot "index.html"
if (-not (Test-Path -LiteralPath $indexPath)) {
    $reason = "index.html does not exist"
    Write-HookLog "[HOOK] PostToolUse failed: $reason"
    Write-Output (Write-Json @{
        decision = "block"
        reason = "HTML validation failed: $reason"
        hookSpecificOutput = @{
            hookEventName = "PostToolUse"
            additionalContext = $reason
        }
    })
    exit 0
}

$content = Get-Content -LiteralPath $indexPath -Raw
$missing = @()
foreach ($token in @("<html", "<head", "<body")) {
    if ($content.ToLowerInvariant().Contains($token) -eq $false) {
        $missing += $token
    }
}

if ($missing.Count -gt 0) {
    $reason = "index.html is missing: $($missing -join ', ')"
    Write-HookLog "[HOOK] PostToolUse failed: $reason"
    Write-Output (Write-Json @{
        decision = "block"
        reason = "HTML validation failed: $reason"
        hookSpecificOutput = @{
            hookEventName = "PostToolUse"
            additionalContext = $reason
        }
    })
    exit 0
}

Write-HookLog "[HOOK] PostToolUse success: index.html basic HTML structure is valid"
Write-Output (Write-Json @{ continue = $true })
exit 0

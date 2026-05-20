$ErrorActionPreference = "Stop"

function Get-RepoRoot {
    $root = git rev-parse --show-toplevel 2>$null
    if (-not $root) {
        throw "repo root not found"
    }

    (Resolve-Path $root).Path
}

function Get-FirecrawlKey {
    param([string]$RepoRoot)

    $envPath = Join-Path $RepoRoot ".env"
    if (-not (Test-Path -LiteralPath $envPath)) {
        return $null
    }

    foreach ($line in Get-Content -LiteralPath $envPath -ErrorAction Stop) {
        if ($line -match '^\s*FIRECRAWL_API_KEY\s*=\s*(.+?)\s*$') {
            $value = $Matches[1].Trim()
            if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
                $value = $value.Substring(1, $value.Length - 2)
            }

            return $value
        }
    }

    return $null
}

try {
    $repoRoot = Get-RepoRoot
    $apiKey = Get-FirecrawlKey -RepoRoot $repoRoot

    if ([string]::IsNullOrWhiteSpace($apiKey)) {
        Write-Error "FIRECRAWL_API_KEY missing"
        exit 1
    }

    $env:FIRECRAWL_API_KEY = $apiKey
    & npx -y firecrawl-mcp
    exit $LASTEXITCODE
} catch {
    Write-Error $_.Exception.Message
    exit 1
}

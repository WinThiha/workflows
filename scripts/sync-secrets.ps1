<#
.SYNOPSIS
    Syncs reusable GitHub Actions secrets from a local (uncommitted) .env file
    to any repository on your personal GitHub account using `gh secret set`.

.DESCRIPTION
    Personal GitHub accounts do not have Organization-level shared secrets.
    Keep a single local secrets file outside Git (e.g. ~/.config/winthiha-secrets.env)
    and run this script once per repository to push only the secrets that repo needs.

.EXAMPLE
    .\sync-secrets.ps1 -Repo winthiha/my-web-app -Targets cloudflare -EnvFile "$HOME\.config\winthiha-secrets.env"

.EXAMPLE
    .\sync-secrets.ps1 -Repo winthiha/my-app -Targets dokploy,android -EnvFile "$HOME\.config\winthiha-secrets.env" -DryRun
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Repo,

    [Parameter(Mandatory)]
    [ValidateSet("cloudflare", "dokploy", "android", "play", "firebase", "tauri")]
    [string[]]$Targets,

    [string]$EnvFile = "$HOME\.config\winthiha-secrets.env",

    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

if (-not $DryRun -and -not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Error "GitHub CLI (gh) is required. Install via 'scoop install gh' and authenticate with 'gh auth login'."
}

$targetSecrets = @{
    cloudflare = @("CLOUDFLARE_API_TOKEN", "CLOUDFLARE_ACCOUNT_ID")
    dokploy    = @("DOKPLOY_WEBHOOK_URL", "DOKPLOY_WEBHOOK_TOKEN")
    android    = @("ANDROID_KEYSTORE_BASE64", "ANDROID_KEYSTORE_PASSWORD", "ANDROID_KEY_ALIAS", "ANDROID_KEY_PASSWORD")
    play       = @("PLAY_SERVICE_ACCOUNT_JSON")
    firebase   = @("FIREBASE_APP_ID", "FIREBASE_SERVICE_CREDENTIALS")
    tauri      = @("TAURI_SIGNING_PRIVATE_KEY", "TAURI_SIGNING_PRIVATE_KEY_PASSWORD")
}

# Parse local key=value file if present
$values = @{}
if (Test-Path $EnvFile) {
    foreach ($line in Get-Content $EnvFile) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith("#")) { continue }
        $idx = $trimmed.IndexOf("=")
        if ($idx -lt 1) { continue }
        $key = $trimmed.Substring(0, $idx).Trim()
        $val = $trimmed.Substring($idx + 1).Trim()
        if (($val.StartsWith('"') -and $val.EndsWith('"')) -or ($val.StartsWith("'") -and $val.EndsWith("'"))) {
            $val = $val.Substring(1, $val.Length - 2)
        }
        $values[$key] = $val
    }
}
else {
    Write-Warning "EnvFile '$EnvFile' not found; falling back to current process environment variables."
}

$requiredKeys = @()
foreach ($t in $Targets) {
    $requiredKeys += $targetSecrets[$t]
}
$requiredKeys = $requiredKeys | Select-Object -Unique

foreach ($key in $requiredKeys) {
    $secretVal = if ($values.ContainsKey($key)) { $values[$key] } else { [Environment]::GetEnvironmentVariable($key) }
    if ([string]::IsNullOrEmpty($secretVal)) {
        Write-Host "  [SKIP] $key (not set in $EnvFile or environment)" -ForegroundColor Yellow
        continue
    }
    if ($DryRun) {
        Write-Host "  [DRY-RUN] Would set $key on $Repo" -ForegroundColor Cyan
    }
    else {
        $secretVal | gh secret set $key --repo $Repo
        Write-Host "  [SET] $key -> $Repo" -ForegroundColor Green
    }
}

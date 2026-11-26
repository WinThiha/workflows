<#
.SYNOPSIS
    Onboards a new or existing repository onto winthiha/workflows using Copier,
    with optional GitHub repository configuration via `gh`.

.EXAMPLE
    # Onboard the current repository from GitHub (interactive, with auto-detected defaults)
    .\onboard.ps1

.EXAMPLE
    # Onboard using a local checkout of winthiha/workflows before pushing to GitHub
    .\onboard.ps1 -TargetPath D:\projects\my-app -TemplateSource D:\playground\workflows

.EXAMPLE
    # Update an already-onboarded repository to the latest template version
    .\onboard.ps1 -TargetPath D:\projects\my-old-app -Update
#>
[CmdletBinding()]
param(
    [string]$TargetPath = ".",
    [string]$TemplateSource = "gh:winthiha/workflows",
    [switch]$Update,
    [switch]$ConfigureGitHub,
    [switch]$NonInteractive
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command uvx -ErrorAction SilentlyContinue)) {
    Write-Error "uvx is required to run Copier. Install uv from https://docs.astral.sh/uv/ (e.g. `scoop install uv`)."
}

$resolvedTarget = (Resolve-Path -Path $TargetPath).Path
Write-Host "Target repository: $resolvedTarget" -ForegroundColor Cyan

$answersFile = Join-Path $resolvedTarget ".copier-answers.yml"

if ($Update -or (Test-Path $answersFile)) {
    if (-not (Test-Path $answersFile)) {
        Write-Error "No .copier-answers.yml found in $resolvedTarget. Run without -Update first."
    }
    Write-Host "Existing .copier-answers.yml detected -> running 'uvx copier update'..." -ForegroundColor Green
    $cmdArgs = @("copier", "update", "--trust")
    if ($NonInteractive) { $cmdArgs += "--defaults" }
    $cmdArgs += $resolvedTarget
    & uvx @cmdArgs
}
else {
    # Auto-detect project stacks to pre-fill sensible Copier defaults
    $dataArgs = @()

    $pkgJsonPath = Join-Path $resolvedTarget "package.json"
    $hasTauri = (Test-Path (Join-Path $resolvedTarget "src-tauri"))
    $hasElectron = $false
    if (Test-Path $pkgJsonPath) {
        $pkgRaw = Get-Content $pkgJsonPath -Raw
        if ($pkgRaw -match '"electron"\s*:') {
            $hasElectron = $true
        }
    }

    if ($hasTauri) {
        Write-Host "  Detected: Tauri desktop app" -ForegroundColor DarkGray
        $dataArgs += @("-d", "include_desktop=true", "-d", "desktop_framework=tauri")
    }
    elseif ($hasElectron) {
        Write-Host "  Detected: Electron desktop app" -ForegroundColor DarkGray
        $dataArgs += @("-d", "include_desktop=true", "-d", "desktop_framework=electron")
    }
    elseif (Test-Path $pkgJsonPath) {
        Write-Host "  Detected: Web (Node/TypeScript)" -ForegroundColor DarkGray
        $dataArgs += @("-d", "include_web=true")
    }

    if ((Test-Path (Join-Path $resolvedTarget "gradlew")) -or (Test-Path (Join-Path $resolvedTarget "android\gradlew"))) {
        $androidDir = if (Test-Path (Join-Path $resolvedTarget "gradlew")) { "." } else { "android" }
        Write-Host "  Detected: Android Gradle ($androidDir)" -ForegroundColor DarkGray
        $dataArgs += @("-d", "include_android=true", "-d", "android_dir=$androidDir")
    }

    if ((Test-Path (Join-Path $resolvedTarget "Cargo.toml")) -and (-not $hasTauri)) {
        Write-Host "  Detected: Rust (Cargo)" -ForegroundColor DarkGray
        $dataArgs += @("-d", "include_rust=true")
    }

    if ((Test-Path (Join-Path $resolvedTarget "Package.swift")) -or (Get-ChildItem -Path $resolvedTarget -Filter "*.xcodeproj" -ErrorAction SilentlyContinue)) {
        Write-Host "  Detected: iOS / Swift" -ForegroundColor DarkGray
        $dataArgs += @("-d", "include_ios=true")
    }

    # Detect current git branch and latest SemVer tag if available
    Push-Location $resolvedTarget
    try {
        if (Test-Path ".git") {
            $branch = git rev-parse --abbrev-ref HEAD 2>$null
            if ($branch -and $branch -ne "HEAD") {
                $dataArgs += @("-d", "default_branch=$branch")
            }
            $latestTag = git describe --tags --abbrev=0 2>$null
            if ($latestTag -and $latestTag -match '^v?(\d+\.\d+\.\d+)$') {
                Write-Host "  Detected latest git tag: $($Matches[1])" -ForegroundColor DarkGray
                $dataArgs += @("-d", "initial_version=$($Matches[1])")
            }
        }
    }
    finally {
        Pop-Location
    }

    Write-Host "Running 'uvx copier copy $TemplateSource $resolvedTarget'..." -ForegroundColor Green
    $cmdArgs = @("copier", "copy", "--trust")
    if ($NonInteractive) { $cmdArgs += "--defaults" }
    $cmdArgs += $dataArgs
    $cmdArgs += @($TemplateSource, $resolvedTarget)
    & uvx @cmdArgs
}

if ($ConfigureGitHub) {
    if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
        Write-Warning "GitHub CLI (gh) not found. Install via 'scoop install gh' and run 'gh auth login' to automate repo settings."
        return
    }

    Push-Location $resolvedTarget
    try {
        $repoSlug = gh repo view --json nameWithOwner -q .nameWithOwner 2>$null
        if (-not $repoSlug) {
            Write-Warning "Could not determine GitHub repository for $resolvedTarget. Push the repo to GitHub first."
            return
        }

        Write-Host "Configuring GitHub repository settings for $repoSlug..." -ForegroundColor Cyan
        # 1. Enable squash merge with PR title (keeps Conventional Commits clean) & auto-delete branches
        gh api -X PATCH "repos/$repoSlug" `
            -F allow_squash_merge=true `
            -F squash_merge_commit_title=PR_TITLE `
            -F squash_merge_commit_message=PR_BODY `
            -F delete_branch_on_merge=true | Out-Null

        # 2. Allow GitHub Actions to create & approve Pull Requests (required for Release Please!)
        gh api -X PUT "repos/$repoSlug/actions/permissions/workflow" `
            -f default_workflow_permissions=write `
            -F can_approve_pull_request_reviews=true | Out-Null

        Write-Host "GitHub settings updated for $repoSlug." -ForegroundColor Green
    }
    finally {
        Pop-Location
    }
}

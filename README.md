# `winthiha/workflows`

Centralized, reusable GitHub Actions workflows, Copier onboarding templates, and shared Renovate configuration for **Web**, **Android**, **iOS**, **Rust**, **Tauri**, and **Electron** projects.

> **Important (Personal GitHub Account):** Keep this repository **public** and **secret-free** so both your public and private personal repositories can call its reusable workflows via `@v1`.

---

## What's Included

| Workflow | Purpose |
| --- | --- |
| `pr-guard.yml` | Enforces Conventional Commit PR titles (feeds Release Please) and optionally requires a `## Testing checklist` section in PR descriptions. |
| `qa-checklist.yml` | Writes per-commit testing checklists to the Actions job summary (`mode: commit`) or aggregates batch QA checklists into a sticky Release PR comment (`mode: release`) while preserving checked boxes. |
| `ci-web.yml` | Auto-detects `pnpm`/`npm`/`yarn`/`bun`, caches deps, runs `lint`, `typecheck`, `test`, `build` (skips missing scripts so older repos onboard cleanly). |
| `ci-android.yml` | JDK + Gradle cache, lint, unit tests, debug APK artifact. |
| `ci-ios.yml` | macOS runner supporting SwiftPM (`Package.swift`) and Xcode projects/workspaces. |
| `ci-rust.yml` | Cargo toolchain + `rust-cache`, `rustfmt`, `clippy`, `cargo test`. |
| `ci-desktop.yml` | Desktop CI for **Tauri** (frontend + Rust clippy/test) and **Electron**. |
| `release-please.yml` | Automated Release PRs, SemVer bumps, `CHANGELOG.md`, and GitHub Releases. |
| `release-web.yml` | Deploys to **Cloudflare Pages**, **GitHub Pages**, **Dokploy Webhook**, or **Dokploy GHCR + Webhook**. |
| `release-android.yml` | Builds signed APK/AAB, attaches to GitHub Release with SHA256SUMS, optionally publishes to **Google Play** / **Firebase App Distribution**. |
| `release-desktop.yml` | Cross-platform release builds (Linux/Windows/macOS) for **Rust**, **Tauri**, and **Electron**, uploaded to GitHub Releases. |
| `self-release.yml` | Releases this repo itself and automatically fast-forwards the floating `@v1` tag so improvements propagate everywhere. |

---

## First-Time Setup (Publish This Repo Once)

1. Create a **public** GitHub repository named `winthiha/workflows`.
2. Push this directory and tag `v1.0.0` + `v1`:
   ```powershell
   cd D:\playground\workflows
   git init -b main
   git add .
   git commit -m "feat: initial reusable workflows and copier template"
   git remote add origin https://github.com/winthiha/workflows.git
   git push -u origin main
   git tag v1.0.0
   git tag v1
   git push origin v1.0.0 v1
   ```
3. In **Settings -> Actions -> General -> Workflow permissions** on `winthiha/workflows`:
   - Select **Read and write permissions**
   - Check **Allow GitHub Actions to create and approve pull requests**

From then on, whenever you merge a `feat:` or `fix:` PR into `winthiha/workflows` and merge the Release PR, `self-release.yml` automatically updates `@v1` so every consuming repository receives the improvement on its next run.

---

## Onboarding a Brand-New or Older Repository

### Option A: Direct Copier Command (works anywhere with `uv`)

```powershell
# Inside any new OR existing project repo:
uvx copier copy --trust gh:winthiha/workflows .
```

### Option B: Auto-Detecting PowerShell Wrapper

Detects existing stacks (`package.json`, `gradlew`, `Cargo.toml`, `src-tauri`, Electron, Swift, git branch & latest tag) and optionally configures GitHub repo settings (`gh` required for `-ConfigureGitHub`):

```powershell
# Before pushing winthiha/workflows to GitHub (test locally):
D:\playground\workflows\scripts\onboard.ps1 -TargetPath D:\projects\my-app -TemplateSource D:\playground\workflows

# After pushing to GitHub:
D:\playground\workflows\scripts\onboard.ps1 -TargetPath D:\projects\my-app -ConfigureGitHub
```

### Upgrading an Older Onboarded Repository Later

Whenever you revisit an older repo and want to pull in new Copier template features or bump `@v1` -> `@v2`:

```powershell
uvx copier update --trust
```

`.release-please-manifest.json` is listed in `_skip_if_exists`, so `copier update` will **never** reset your project's live version.

---

## One-Time GitHub Repo Requirement for Release Please

On each project repository, enable:
**Settings -> Actions -> General -> Workflow permissions -> Allow GitHub Actions to create and approve pull requests**
*(Or pass `-ConfigureGitHub` to `scripts/onboard.ps1` if you have `gh` CLI installed.)*

Also prefer **Squash and merge** with PR title as commit message so `pr-guard.yml` guarantees clean Conventional Commits on `main`.

---

## Dokploy: Deploy Webhook URL vs. GHCR + Webhook

`release-web.yml` supports **both** strategies:

| Mode | How It Works | Best For |
| --- | --- | --- |
| `dokploy-webhook` *(simplest)* | GitHub Actions sends a `POST` to your Dokploy Deploy Webhook URL; Dokploy pulls Git and builds on your VPS. | Small-to-medium apps, fast setup (only 1 secret: `DOKPLOY_WEBHOOK_URL`), zero Docker registry config. |
| `dokploy-ghcr` *(most resilient)* | GitHub Actions builds the Docker image on GitHub's runners, tags it `vX.Y.Z` + `latest`, pushes to `ghcr.io/winthiha/<repo>`, then triggers Dokploy to `docker pull` & restart. | Heavier builds (Next.js, Rust, monorepos) so you don't spike CPU/RAM on your live VPS, plus instant image-tag rollbacks and CI-visible build failures. |

---

## Secrets Reference & Sync Script

Since personal GitHub accounts don't have Org-level shared secrets, you can keep a local uncommitted file (e.g., `~/.config/winthiha-secrets.env`) and push the required secrets to any repo in one command:

```powershell
D:\playground\workflows\scripts\sync-secrets.ps1 `
  -Repo winthiha/my-app `
  -Targets cloudflare,android `
  -EnvFile "$HOME\.config\winthiha-secrets.env"
```

| Target | Required / Optional Repo Secrets |
| --- | --- |
| **Cloudflare Pages** | `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID` |
| **GitHub Pages** | *(None — enable Pages source = "GitHub Actions" in repo settings)* |
| **Dokploy** | `DOKPLOY_WEBHOOK_URL`, optional `DOKPLOY_WEBHOOK_TOKEN` |
| **Android Signing** | `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` |
| **Google Play** | `PLAY_SERVICE_ACCOUNT_JSON` |
| **Firebase** | `FIREBASE_APP_ID`, `FIREBASE_SERVICE_CREDENTIALS` |
| **Tauri Updater** | Optional `TAURI_SIGNING_PRIVATE_KEY`, `TAURI_SIGNING_PRIVATE_KEY_PASSWORD` |

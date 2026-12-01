# deploy.ps1
# Run from inside your SAT-Prep repo folder (the one where you ran git init).
# It will: put the site files in place, commit + push to GitHub, then deploy to Vercel.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File .\deploy.ps1
#   powershell -ExecutionPolicy Bypass -File .\deploy.ps1 -ZipPath "C:\Users\you\Downloads\SAT_Hard_Set.zip"

param(
    [string]$ZipPath = "",
    [string]$RemoteUrl = "https://github.com/Alphacodde/SAT-Prep.git",
    [string]$CommitMessage = "Add SAT prep site"
)

$ErrorActionPreference = "Stop"

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Check($what) {
    if ($LASTEXITCODE -ne 0) { throw "$what failed (exit code $LASTEXITCODE)" }
}

# ---------- 0. Prerequisites ----------
Step "Checking tools"
foreach ($tool in "git", "node", "npm") {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "'$tool' not found. Install it first (Node.js: https://nodejs.org, Git: https://git-scm.com) and reopen PowerShell."
    }
}

if (-not (Test-Path ".git")) {
    throw "No .git folder here. cd into your SAT-Prep repo folder first."
}

# ---------- 1. Get the site files into the repo folder ----------
Step "Locating site files"
if (-not (Test-Path "index.html")) {
    # Already unzipped into a subfolder? (e.g. Windows "Extract All" makes SAT_Hard_Set\)
    $nested = Get-ChildItem -Path . -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne ".git" -and (Test-Path (Join-Path $_.FullName "index.html")) } |
        Select-Object -First 1
    if ($nested) {
        Write-Host "Found site files in subfolder '$($nested.Name)', moving them up one level"
        Get-ChildItem -Path $nested.FullName -Force | Move-Item -Destination . -Force
        Remove-Item $nested.FullName -Force -ErrorAction SilentlyContinue
    }
}
if (-not (Test-Path "index.html")) {
    if (-not $ZipPath) {
        $found = Get-ChildItem -Path . -Filter "SAT_Hard_Set.zip" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { $ZipPath = $found.FullName }
    }
    if ($ZipPath -and (Test-Path $ZipPath)) {
        Write-Host "Extracting $ZipPath"
        Expand-Archive -Path $ZipPath -DestinationPath . -Force
    } else {
        throw "index.html not found. Put SAT_Hard_Set.zip in this folder, or pass -ZipPath <path>, or extract it here yourself."
    }
}
if (-not (Test-Path "index.html") -or -not (Test-Path "data")) {
    throw "Expected index.html and a data\ folder in $(Get-Location). If the zip extracted into a subfolder, move its contents up one level."
}
Write-Host "Found index.html and data\ ($((Get-ChildItem data -Filter *.js).Count) shard files)"

# ---------- 2. Git: commit and push ----------
Step "Preparing git"
git branch -M main; Check "git branch"

$hasOrigin = (git remote) -contains "origin"
if (-not $hasOrigin) {
    git remote add origin $RemoteUrl; Check "git remote add"
} else {
    Write-Host "Remote 'origin' already set: $(git remote get-url origin)"
}

# Keep Vercel's local link folder out of the repo
if (-not (Test-Path ".gitignore") -or -not (Select-String -Path ".gitignore" -Pattern "^\.vercel" -Quiet)) {
    Add-Content -Path ".gitignore" -Value ".vercel"
}

git add .; Check "git add"

if (git status --porcelain) {
    git commit -m $CommitMessage; Check "git commit"
} else {
    Write-Host "Nothing new to commit."
}

Step "Pushing to GitHub"
git push -u origin main; Check "git push"

# ---------- 3. Vercel ----------
Step "Setting up Vercel CLI"
if (-not (Get-Command vercel -ErrorAction SilentlyContinue)) {
    npm i -g vercel; Check "npm install vercel"
}

# Log in if not already
vercel whoami *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Not logged in to Vercel. A login prompt will open."
    vercel login; Check "vercel login"
}

Step "Deploying to Vercel (production)"
# --yes accepts defaults: no framework, no build command, output dir = ./
vercel --prod --yes; Check "vercel deploy"

Write-Host "`nDone. Your production URL is printed above (look for 'Production:' / 'Aliased:')." -ForegroundColor Green

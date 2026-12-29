<#
.SYNOPSIS
    Publishes a new version of ZARC AI Bridge on GitHub. Run it on the PC that built the package.

.DESCRIPTION
    First add the version at the top of CHANGELOG.md, with its date and what changed, then commit
    and push. This script then:

      1. checks the package against CHANGELOG.md, and that the version is not published yet
      2. pushes a branch release/<version> that carries the package
      3. waits until GitHub has published it, and compares the SHA-256

    GitHub does the publishing itself (.github/workflows/publish.yml) and deletes the branch, so the
    main branch never holds a package. Afterwards run set-bridge.ps1 in the website's folder.

.EXAMPLE
    .\tools\new-release.ps1 -Package C:\path\to\dist\ZARC-AI-Bridge-One-0.3.0.mcpb
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Package,
    [string]$Repository = 'ZARC-AI/bridge',
    # Makes every check and the branch, but pushes nothing.
    [switch]$Rehearse
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'package.ps1')

function Invoke-Git {
    # git reports progress on stderr, which Windows PowerShell would take for an error.
    $previous = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { $answer = & git @args 2>&1 | ForEach-Object { "$_" } } finally { $ErrorActionPreference = $previous }
    if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' ') failed:`n$($answer -join "`n")" }
    $answer
}
function Find-Release([string]$Tag) {
    try { Invoke-RestMethod "https://api.github.com/repos/$Repository/releases/tags/$Tag" -Headers @{ 'User-Agent' = 'zarc-ai-bridge-release' } }
    catch { if ($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -eq 404) { $null } else { throw } }
}

$new = Read-Package $Package
$version = $new.Version
$branch = "release/$version"
"ZARC AI Bridge $version, $($new.Bytes) bytes, SHA-256 $($new.Sha256)"

if ($new.Bytes -ge 100MB) { throw 'GitHub refuses files of 100 MB and more in a push.' }
$entry = Read-Versions (Join-Path $root 'CHANGELOG.md') | Select-Object -First 1
if ($entry.Version -ne $version) { throw "Add $version at the top of CHANGELOG.md first; it starts with $($entry.Version)." }
if (Invoke-Git -C $root status --porcelain) { throw 'Commit the changes in this folder first.' }
if (-not $Rehearse) {
    Invoke-Git -C $root fetch --quiet origin main | Out-Null
    if ((Invoke-Git -C $root rev-parse main) -ne (Invoke-Git -C $root rev-parse origin/main)) { throw 'Push the main branch first.' }
    if (Find-Release "v$version") { throw "Version $version is already published. A changed package needs a new version." }
}

$work = Join-Path ([IO.Path]::GetTempPath()) "bridge-release-$version-$PID"
Invoke-Git -C $root worktree add --quiet --detach $work main | Out-Null
try {
    New-Item -ItemType Directory -Force (Join-Path $work 'package') | Out-Null
    Copy-Item $Package (Join-Path $work "package\$($new.FileName)")
    Invoke-Git -C $work add --force "package/$($new.FileName)" | Out-Null
    Invoke-Git -C $work commit --quiet -m "The package of ZARC AI Bridge $version" | Out-Null
    if ($Rehearse) { "Rehearsal: $branch would be pushed with $(Invoke-Git -C $work show --stat --format=%s HEAD)"; return }
    Invoke-Git -C $work push --quiet origin "HEAD:refs/heads/$branch" | Out-Null
}
finally { Invoke-Git -C $root worktree remove --force $work | Out-Null }

"Pushed $branch. Waiting for GitHub to publish it."
$until = (Get-Date).AddMinutes(4)
do { Start-Sleep -Seconds 6; $release = Find-Release "v$version" } until ($release -or (Get-Date) -gt $until)
if (-not $release) { throw "Not published after 4 minutes. See https://github.com/$Repository/actions" }
$file = @($release.assets)[0]
if ($file.digest -ne "sha256:$($new.Sha256)") { throw 'The published file is not this package.' }
"Published: $($release.html_url)"
"Download:  $($file.browser_download_url)"

<#
.SYNOPSIS
    Turns a pushed release/<version> branch into a published release. Runs on GitHub only
    (.github/workflows/publish.yml); tools/new-release.ps1 pushes the branch.

.DESCRIPTION
    The release is made as a draft first and published only when GitHub reports the same SHA-256
    for the file it stored, so nobody can download a damaged or wrong file. A version that is
    already published is never replaced.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [Parameter(Mandatory)][string]$Branch
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'package.ps1')

function Invoke-Gh {
    $answer = & gh @args
    if ($LASTEXITCODE -ne 0) { throw "gh $($args[0..1] -join ' ') failed with exit code $LASTEXITCODE." }
    $answer
}
function Get-Release([string]$Tag) {
    # Drafts are in this list too; asking for one tag would not find them.
    $all = Invoke-Gh api "repos/$Repository/releases?per_page=100" | Out-String | ConvertFrom-Json
    @($all | ForEach-Object { $_ } | Where-Object { $_.tag_name -eq $Tag }) | Select-Object -First 1
}

$files = @(Get-ChildItem (Join-Path $root 'package') -Filter '*.mcpb')
if ($files.Count -ne 1) { throw "The branch must carry one package, and has $($files.Count)." }
$package = Read-Package $files[0].FullName
$version = $package.Version
$tag = "v$version"
if ($Branch -ne "release/$version") { throw "The branch is $Branch, but the package is version $version." }
if ($files[0].Name -ne $package.FileName) { throw "The package must be named $($package.FileName)." }
if (Get-Release $tag) { throw "Version $version is already published. A changed package needs a new version." }

$entry = Read-Versions (Join-Path $root 'CHANGELOG.md') | Select-Object -First 1
if ($entry.Version -ne $version) { throw "The first version in CHANGELOG.md is $($entry.Version), not $version." }

$notes = @(
    $entry.Text
    "**Install:** download ``$($package.FileName)`` below and open it in Claude Desktop. The [install guide](https://zarcai.tech/bridge/) has the details."
    "**SHA-256:** ``$($package.Sha256)``"
    'By installing it you accept the [licence agreement](https://zarcai.tech/licence/).'
) -join "`n`n"
$notesFile = Join-Path ([IO.Path]::GetTempPath()) 'notes.md'
[IO.File]::WriteAllText($notesFile, $notes, (New-Object Text.UTF8Encoding($false)))

$target = (Invoke-Gh api "repos/$Repository/commits/main" --jq '.sha' | Out-String).Trim()
Invoke-Gh release create $tag $files[0].FullName --repo $Repository --draft --target $target --title "ZARC AI Bridge $version" --notes-file $notesFile | Out-Null

$stored = @((Get-Release $tag).assets)
if ($stored.Count -ne 1 -or $stored[0].size -ne $package.Bytes -or $stored[0].digest -ne "sha256:$($package.Sha256)") {
    throw "GitHub stored something other than the package. The release is still a draft: delete it and try again."
}
Invoke-Gh release edit $tag --repo $Repository --draft=false --latest | Out-Null
"Published ZARC AI Bridge $version, SHA-256 $($package.Sha256)"

Invoke-Gh api --method DELETE "repos/$Repository/git/refs/heads/$Branch" | Out-Null
Invoke-Gh workflow run record-downloads.yml --repo $Repository --ref main | Out-Null
"Deleted the branch and started the download record."

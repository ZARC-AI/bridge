<#
.SYNOPSIS
    Writes the day's download counts into records/downloads.csv.

.DESCRIPTION
    GitHub counts how often each file of a release is downloaded, but keeps only the running
    total. This notes the total once a day, so the record also shows when the downloads happened.

    There is one row for a day and a version:

      date         the day, in UTC
      version      the version of ZARC AI Bridge
      downloads    since the row before for that version
      total        GitHub's running total
      read_at_utc  when the total was read

    Run again for the same day, it brings that day's row up to date. An older version gets a new
    row only when someone downloaded it. A total is a number: GitHub does not say who downloaded.

.EXAMPLE
    ./tools/record-downloads.ps1 -Repository ZARC-AI/bridge -Day yesterday
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    # The nightly run is just after midnight, so it is about the day that has ended.
    [ValidateSet('today', 'yesterday')][string]$Day = 'today',
    [string]$Record,
    # For tests: a saved answer from GitHub, and a clock.
    [string]$SavedReleases,
    [string]$Clock
)

$ErrorActionPreference = 'Stop'
$invariant = [Globalization.CultureInfo]::InvariantCulture
if (-not $Record) { $Record = Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'records') 'downloads.csv' }

$now = if ($Clock) { [DateTime]::Parse($Clock, $invariant, [Globalization.DateTimeStyles]'AdjustToUniversal, AssumeUniversal') } else { [DateTime]::UtcNow }
$about = if ($Day -eq 'yesterday') { $now.AddDays(-1) } else { $now }
$date = $about.ToString('yyyy-MM-dd', $invariant)
$readAt = $now.ToString('yyyy-MM-ddTHH:mm:ssZ', $invariant)

if ($SavedReleases) { $answer = [IO.File]::ReadAllText($SavedReleases) | ConvertFrom-Json }
else {
    $headers = @{ Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28'; 'User-Agent' = 'zarc-ai-bridge-record' }
    if ($env:GITHUB_TOKEN) { $headers.Authorization = "Bearer $env:GITHUB_TOKEN" }
    $answer = Invoke-RestMethod "https://api.github.com/repos/$Repository/releases?per_page=100" -Headers $headers
}

# Newest first, whatever order GitHub answers in.
$releases = @($answer | ForEach-Object { $_ } | Where-Object { $_ -and -not $_.draft } | ForEach-Object {
        $total = 0
        foreach ($file in @($_.assets)) { if ($file.name -like '*.mcpb') { $total += [int]$file.download_count } }
        [pscustomobject]@{ Version = ([string]$_.tag_name).TrimStart('v'); Published = [DateTime]$_.published_at; Total = $total }
    } | Sort-Object Published -Descending)
if ($releases.Count -eq 0) { "Nothing to record: $Repository has no release yet."; return }

$rows = New-Object Collections.Generic.List[object]
if (Test-Path $Record) { foreach ($row in @(Import-Csv $Record)) { $rows.Add($row) } }

$added = 0; $all = 0
foreach ($release in $releases) {
    $all += $release.Total
    $own = @($rows | Where-Object { $_.version -eq $release.Version })
    $before = @($own | Where-Object { [string]::CompareOrdinal($_.date, $date) -lt 0 } | Sort-Object date) | Select-Object -Last 1
    $same = @($own | Where-Object { $_.date -eq $date }) | Select-Object -First 1
    if (@($own | Where-Object { [string]::CompareOrdinal($_.date, $date) -gt 0 })) { "The record already has a later day than $date for $($release.Version); left as it is."; continue }

    $downloads = $release.Total - $(if ($before) { [int]$before.total } else { 0 })
    if ($downloads -lt 0) { $downloads = $release.Total } # the file was replaced and GitHub started again
    $added += $downloads

    if ($same) { $same.downloads = $downloads; $same.total = $release.Total; $same.read_at_utc = $readAt }
    elseif ($release -eq $releases[0] -or -not $before -or $downloads -gt 0) {
        $rows.Add([pscustomobject]@{ date = $date; version = $release.Version; downloads = $downloads; total = $release.Total; read_at_utc = $readAt })
    }
}

$lines = @('date,version,downloads,total,read_at_utc') + @($rows | Sort-Object date, version | ForEach-Object { '{0},{1},{2},{3},{4}' -f $_.date, $_.version, $_.downloads, $_.total, $_.read_at_utc })
New-Item -ItemType Directory -Force (Split-Path $Record) | Out-Null
[IO.File]::WriteAllText($Record, ($lines -join "`n") + "`n", (New-Object Text.UTF8Encoding($false)))

$message = "Downloads on ${date}: $added, $all in total"
if ($env:GITHUB_OUTPUT) { Add-Content -Path $env:GITHUB_OUTPUT -Value "message=$message" -Encoding utf8 }
$message

<#
.SYNOPSIS
    Brings records/downloads.csv up to date with GitHub's download counts.

.DESCRIPTION
    GitHub counts how often each file of a release is downloaded, but keeps only the running
    total. This reads the total and writes down when it grew, so the record also shows the day of
    each download. There is one row for a day and a version:

      date         the day, in UTC
      version      the version of ZARC AI Bridge
      downloads    on that day
      total        GitHub's running total at the end of the row's last reading
      read_at_utc  the reading that last filled in the row; after the day is over for a finished day

    New downloads happened somewhere between two readings, so they get the day halfway between
    them. That is the right day, except for some downloads near midnight, and the further apart the
    readings, the more of those. GitHub is asked for a reading every hour but can start one hours
    late. It adds new downloads to its total about every ten minutes.

    A day without downloads gets its row once it is over. If GitHub skipped every reading of a day and
    the total grew meanwhile, that day has no row, rather than a 0 that may be wrong. When nothing is
    new the file stays as it is.

    A total is a number: GitHub does not say who downloaded.

.EXAMPLE
    ./tools/record-downloads.ps1 -Repository ZARC-AI/bridge
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Repository,
    [string]$Record,
    # For tests: a saved answer from GitHub, the time now, and the time of the reading before.
    [string]$SavedReleases,
    [string]$Clock,
    [string]$ReadBefore
)

$ErrorActionPreference = 'Stop'
$invariant = [Globalization.CultureInfo]::InvariantCulture
if (-not $Record) { $Record = Join-Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'records') 'downloads.csv' }

# Newer PowerShell turns the dates in GitHub's answers into dates; older PowerShell leaves text.
function ConvertTo-Utc($Value) {
    if ($Value -is [DateTime]) { return $Value.ToUniversalTime() }
    [DateTime]::Parse($Value, $invariant, [Globalization.DateTimeStyles]'AdjustToUniversal, AssumeUniversal')
}
function Format-Day([DateTime]$Time) { $Time.ToString('yyyy-MM-dd', $invariant) }
function Get-FromGitHub([string]$Path) {
    $headers = @{ Accept = 'application/vnd.github+json'; 'X-GitHub-Api-Version' = '2022-11-28'; 'User-Agent' = 'zarc-ai-bridge-record' }
    if ($env:GITHUB_TOKEN) { $headers.Authorization = "Bearer $env:GITHUB_TOKEN" }
    Invoke-RestMethod "https://api.github.com/repos/$Repository/$Path" -Headers $headers
}

$now = if ($Clock) { ConvertTo-Utc $Clock } else { [DateTime]::UtcNow }
$readAt = $now.ToString('yyyy-MM-ddTHH:mm:ssZ', $invariant)
$midnight = $now.Date
$today = Format-Day $now
$yesterday = Format-Day $midnight.AddDays(-1)

# --- the totals now, newest version first, whatever order GitHub answers in ---
$answer = if ($SavedReleases) { [IO.File]::ReadAllText($SavedReleases) | ConvertFrom-Json } else { Get-FromGitHub 'releases?per_page=100' }
$releases = @($answer | ForEach-Object { $_ } | Where-Object { $_ -and -not $_.draft } | ForEach-Object {
        $total = 0
        foreach ($file in @($_.assets)) { if ($file.name -like '*.mcpb') { $total += [int]$file.download_count } }
        [pscustomobject]@{ Version = ([string]$_.tag_name).TrimStart('v'); Published = ConvertTo-Utc $_.published_at; Total = $total }
    } | Sort-Object Published -Descending)
if ($releases.Count -eq 0) { "Nothing to record: $Repository has no release yet."; return }

# --- the record so far ---
$script:rows = New-Object Collections.Generic.List[object]
$text = ''
if (Test-Path $Record) {
    $text = [IO.File]::ReadAllText($Record)
    foreach ($row in @(Import-Csv $Record)) { $script:rows.Add($row) }
}
function Get-Row([string]$Day, [string]$Version) { $script:rows | Where-Object { $_.date -eq $Day -and $_.version -eq $Version } | Select-Object -First 1 }
function Get-LastRow([string]$Version) { @($script:rows | Where-Object { $_.version -eq $Version } | Sort-Object date) | Select-Object -Last 1 }
function Add-Row([string]$Day, [string]$Version, [int]$Downloads, [int]$Total) {
    $script:rows.Add([pscustomobject]@{ date = $Day; version = $Version; downloads = $Downloads; total = $Total; read_at_utc = $readAt })
}
function Get-Sum([string]$Day) { $n = 0; foreach ($row in $script:rows) { if ($row.date -eq $Day) { $n += [int]$row.downloads } }; $n }

# --- the reading before this one: the last run that worked, or else the newest one in the record ---
$before = $null
if ($ReadBefore) { $before = ConvertTo-Utc $ReadBefore }
elseif (-not $SavedReleases) {
    try {
        $run = @((Get-FromGitHub 'actions/workflows/record-downloads.yml/runs?status=success&per_page=1').workflow_runs) | Select-Object -First 1
        if ($run) { $before = ConvertTo-Utc $run.run_started_at }
    }
    catch { "Could not ask GitHub for the last reading ($($_.Exception.Message)); using the record's own." }
}
if (-not $before) {
    $newest = @($script:rows | Sort-Object read_at_utc) | Select-Object -Last 1
    $before = if ($newest) { ConvertTo-Utc $newest.read_at_utc } else { $now }
}
if ($before -gt $now) { $before = $now }
$between = Format-Day $before.AddTicks([long](($now - $before).Ticks / 2))

$touched = New-Object 'Collections.Generic.SortedSet[string]'

# --- days that are over since the reading before ---
# Until that reading the total had not grown, so the days up to it had no downloads. If it has not
# grown since either, none of the days had any.
$main = $releases | Where-Object { Get-LastRow $_.Version } | Select-Object -First 1
if ($main) {
    $last = Get-LastRow $main.Version
    $row = Get-Row $yesterday $main.Version
    if ($row -and (ConvertTo-Utc $row.read_at_utc) -lt $midnight) { $row.read_at_utc = $readAt; [void]$touched.Add($yesterday) }

    $quiet = $main.Total -eq [int]$last.total
    $seen = Format-Day $before
    for ($time = (ConvertTo-Utc $last.date).AddDays(1); $time -lt $midnight; $time = $time.AddDays(1)) {
        $day = Format-Day $time
        if ($quiet -or [string]::CompareOrdinal($day, $seen) -le 0) { Add-Row $day $main.Version 0 ([int]$last.total); [void]$touched.Add($day) }
    }
}

# --- what is new since the reading before ---
$all = 0
foreach ($release in $releases) {
    $all += $release.Total
    $last = Get-LastRow $release.Version
    if (-not $last) { Add-Row $today $release.Version $release.Total $release.Total; [void]$touched.Add($today); continue }

    $new = $release.Total - [int]$last.total
    if ($new -lt 0) { $new = $release.Total } # the file was replaced and GitHub started again
    if ($new -eq 0) { continue }
    $day = if ([string]::CompareOrdinal($between, $last.date) -lt 0) { $last.date } else { $between }
    $row = Get-Row $day $release.Version
    if ($row) { $row.downloads = [int]$row.downloads + $new; $row.total = $release.Total; $row.read_at_utc = $readAt }
    else { Add-Row $day $release.Version $new $release.Total }
    [void]$touched.Add($day)
}
$lines = @('date,version,downloads,total,read_at_utc') + @($script:rows | Sort-Object date, version | ForEach-Object { '{0},{1},{2},{3},{4}' -f $_.date, $_.version, $_.downloads, $_.total, $_.read_at_utc })
$updated = ($lines -join "`n") + "`n"
if ($updated -ceq $text) { "Nothing new: $all in total"; return }

New-Item -ItemType Directory -Force (Split-Path $Record) | Out-Null
[IO.File]::WriteAllText($Record, $updated, (New-Object Text.UTF8Encoding($false)))

$said = foreach ($day in $touched) { "${day}: $(Get-Sum $day)$(if ($day -eq $today) { ' so far' })" }
$message = "Downloads on $($said -join ', '); $all in total"
if ($env:GITHUB_OUTPUT) { Add-Content -Path $env:GITHUB_OUTPUT -Value "message=$message" -Encoding utf8 }
$message

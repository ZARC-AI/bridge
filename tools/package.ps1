# Shared by the other scripts here: what a package says about itself, and the list of versions.

function Read-Package([string]$Path) {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
    $full = (Resolve-Path $Path).Path
    $zip = [IO.Compression.ZipFile]::OpenRead($full)
    try {
        $entry = $zip.GetEntry('manifest.json')
        if (-not $entry) { throw "$full is not a Claude Desktop extension: it has no manifest.json." }
        $reader = New-Object IO.StreamReader($entry.Open(), [Text.Encoding]::UTF8)
        try { $manifest = $reader.ReadToEnd() | ConvertFrom-Json } finally { $reader.Dispose() }
    }
    finally { $zip.Dispose() }
    if ($manifest.version -notmatch '^\d+\.\d+\.\d+$') { throw "$full has no x.y.z version." }
    [pscustomobject]@{
        Version  = $manifest.version
        FileName = "ZARC-AI-Bridge-$($manifest.version).mcpb"
        Bytes    = (Get-Item $full).Length
        Sha256   = (Get-FileHash $full -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}

# CHANGELOG.md, newest first: "## 0.1.0 (29 December 2026)" and the paragraphs under it. Lines are
# joined into paragraphs, because GitHub shows a line break in release notes as a line break.
function Read-Versions([string]$Path) {
    $text = [IO.File]::ReadAllText((Resolve-Path $Path).Path).Replace("`r`n", "`n")
    $found = [regex]::Matches($text, '(?ms)^## (\d+\.\d+\.\d+) \((\d{1,2} [A-Z][a-z]+ \d{4})\)\n(.*?)(?=^## |\z)')
    if ($found.Count -eq 0) { throw "$Path lists no version." }
    foreach ($m in $found) {
        $paragraphs = @($m.Groups[3].Value.Trim() -split '\n\s*\n' | ForEach-Object { ($_ -replace '\s*\n\s*', ' ').Trim() } | Where-Object { $_ })
        if ($paragraphs.Count -eq 0) { throw "Version $($m.Groups[1].Value) in $Path says nothing about what changed." }
        [pscustomobject]@{ Version = $m.Groups[1].Value; Date = $m.Groups[2].Value; Text = $paragraphs -join "`n`n" }
    }
}

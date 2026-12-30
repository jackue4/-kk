# PowerShell 7. Keep only the current game assets and the three review files.
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../../..')).Path
$source = Join-Path $repo '美术资源/06_音频/学院混音'
$target = Join-Path $repo 'artifacts/audio26/pass2/Academy-Audio-v2.zip'
$report = Get-Content -LiteralPath (Join-Path $repo 'artifacts/audio26/verify.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($report.count -ne 406 -or $report.bad.Count -or $report.distinct -ne 406) { throw 'Incomplete verification' }
$files = [ordered]@{}
foreach ($file in @('Listen.html','Academy-AB.mp4','Academy-Mix.mp3')) {
    $files[$file] = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $source $file)).Hash
}
foreach ($row in $report.stats) { $files[$row.p] = $row.sha }
if ($files.Count -ne 409 -or (Test-Path -LiteralPath $target)) { throw 'Unexpected inventory or existing review package' }
$zip = [IO.Compression.ZipFile]::Open($target, [IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($file in $files.Keys) {
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,(Join-Path $source $file),$file,[IO.Compression.CompressionLevel]::Fastest)
    }
} finally { $zip.Dispose() }
$zip = [IO.Compression.ZipFile]::OpenRead($target)
try {
    if ($zip.Entries.Count -ne 409) { throw 'Wrong file count' }
    foreach ($file in $files.Keys) {
        $s = $zip.GetEntry($file).Open()
        try {
            if ((Get-FileHash -InputStream $s -Algorithm SHA256).Hash -ne $files[$file]) { throw "Mismatch $file" }
        } finally { $s.Dispose() }
    }
} finally { $zip.Dispose() }
"Verified $($files.Count) files"
Get-Item -LiteralPath $target | Select-Object FullName,Length

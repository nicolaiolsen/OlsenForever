[CmdletBinding(DefaultParameterSetName='Package')]
param(
    [Parameter(ParameterSetName='Sync', Mandatory)][switch]$Sync,
    [Parameter(ParameterSetName='Package')][string]$OutputDirectory = [IO.Path]::GetTempPath()
)

$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path $PSScriptRoot)
$files = @(git ls-files -- 'OlsenForever*/*')
if ($LASTEXITCODE -ne 0) { throw 'Cannot list tracked addon files.' }
$folders = @($files | ForEach-Object { $_.Split('/')[0] } | Sort-Object -Unique)
$main = 'OlsenForever/OlsenForever.toc'
if ($main -cnotin $files) { throw "Missing $main" }

$pattern = '(?m)^## Version:[ \t]*((?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*))(?=\r?$)'
$versions = @{}
$releaseFolders = @('OlsenForever')
foreach ($folder in $folders) {
    $toc = "$folder/$folder.toc"
    if ($toc -cnotin $files) { throw "Missing $toc" }
    $content = Get-Content -LiteralPath $toc -Raw -Encoding UTF8
    if ([regex]::Matches($content, '(?im)^##\s*Version:').Count -ne 1 -or $content -cnotmatch $pattern) {
        throw "$toc needs one ## Version: X.Y.Z line."
    }
    $versions[$toc] = $Matches[1]
    if ($toc -ceq $main) { continue }
    $status = @($content -split '\r?\n' | Where-Object { $_ -match '^##\s*X-OlsenForever-Status:' })
    if ($status.Count -ne 1 -or $status[0] -cnotmatch '^## X-OlsenForever-Status: (stable|experimental)$') {
        throw "$toc needs one X-OlsenForever-Status line set to stable or experimental."
    }
    if ($Matches[1] -ceq 'stable') { $releaseFolders += $folder }
}
$version = $versions[$main]
foreach ($toc in $versions.Keys) {
    if ($versions[$toc] -eq $version) { continue }
    if (!$Sync) { throw "$toc is not at $version. Run .github/release.ps1 -Sync." }
    $path = (Resolve-Path -LiteralPath $toc).Path
    $text = [IO.File]::ReadAllText($path)
    [IO.File]::WriteAllText($path, [regex]::Replace($text, $pattern, "## Version: $version"))
    Write-Host "Updated $toc to $version"
}
if ($Sync) { return }

# Keep all source versions in sync, but ship only the core and stable modules.
$files = @($files | Where-Object { $_.Split('/')[0] -cin $releaseFolders })

$tags = @(git tag --list 'v*' | Where-Object { $_ -match '^v\d+\.\d+\.\d+$' })
if ($LASTEXITCODE -ne 0) { throw 'Cannot check tags.' }
foreach ($tag in $tags) {
    if ([version]$version -le [version]$tag.Substring(1)) {
        throw "Version $version must be newer than $tag."
    }
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = Join-Path $OutputDirectory "OlsenForever-$version-forever.zip"
$archive = [IO.Compression.ZipFile]::Open($zip, 'Create')
try {
    foreach ($file in $files) {
        $path = (Resolve-Path -LiteralPath $file).Path
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $path, $file)
    }
} finally { $archive.Dispose() }

$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try {
    if (Compare-Object $files $archive.Entries.FullName -CaseSensitive) { throw 'ZIP contents differ from tracked addon files.' }
} finally { $archive.Dispose() }
Write-Host "Verified $zip ($($releaseFolders.Count) addon folders)"
[PSCustomObject]@{ Version = $version; Zip = $zip }

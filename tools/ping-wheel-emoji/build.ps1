param(
    [string]$OutputDirectory = (Join-Path $PSScriptRoot 'dist')
)

$ErrorActionPreference = 'Stop'
$bundle = Join-Path $PSScriptRoot 'package'
$luaFiles = @(Get-ChildItem -LiteralPath (Join-Path $bundle 'LuaUI') -Filter '*.lua' -Recurse -File)
foreach ($file in $luaFiles) {
    & luac -p $file.FullName
    if ($LASTEXITCODE -ne 0) { throw "Lua syntax check failed: $($file.Name)" }
}

$manifestPath = Join-Path $bundle 'SHA256SUMS.txt'
$files = @(Get-ChildItem -LiteralPath $bundle -Recurse -File |
    Where-Object { $_.FullName -ne $manifestPath } |
    Sort-Object FullName)
$manifest = foreach ($file in $files) {
    $relative = [IO.Path]::GetRelativePath($bundle, $file.FullName).Replace('\', '/')
    '{0}  {1}' -f (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant(), $relative
}
[IO.File]::WriteAllLines($manifestPath, $manifest, [Text.UTF8Encoding]::new($false))

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$archive = Join-Path $OutputDirectory 'Ping-Wheel+Emoji.zip'
Compress-Archive -Path (Join-Path $bundle '*') -DestinationPath $archive -CompressionLevel Optimal -Force

$zip = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    $entries = @($zip.Entries | Where-Object { $_.Name })
    $expected = @(Get-ChildItem -LiteralPath $bundle -Recurse -File)
    if ($entries.Count -ne $expected.Count) { throw 'Archive file count does not match the package.' }
    foreach ($entry in $entries) {
        $relative = $entry.FullName.Replace('\', '/')
        if ($relative.StartsWith('/') -or $relative.Split('/') -contains '..') { throw 'Unsafe archive path.' }
        $source = Join-Path $bundle $relative
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Unexpected archive file: $relative" }
        $stream = $entry.Open()
        try {
            $hasher = [Security.Cryptography.SHA256]::Create()
            try { $actualHash = [Convert]::ToHexString($hasher.ComputeHash($stream)) }
            finally { $hasher.Dispose() }
        }
        finally { $stream.Dispose() }
        if ($actualHash -ne (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash) {
            throw "Archive hash mismatch: $relative"
        }
    }
}
finally { $zip.Dispose() }

$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText("$archive.sha256", "$hash  Ping-Wheel+Emoji.zip`n", [Text.UTF8Encoding]::new($false))
Write-Output "Verified $($expected.Count) packaged files."
Write-Output $archive
Write-Output "SHA256: $hash"

& (Join-Path $PSScriptRoot 'build-single-file.ps1')

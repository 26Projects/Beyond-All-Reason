param([string]$OutputPath = (Join-Path $PSScriptRoot 'single-file/gui_emoji_wheel.lua'))
$ErrorActionPreference = 'Stop'
$bundle = Join-Path $PSScriptRoot 'package'
$images = @(Get-ChildItem -LiteralPath (Join-Path $bundle 'LuaUI/Images/emoji_wheel') -File | Sort-Object Name)
$parts = [Collections.Generic.List[string]]::new()
$parts.Add('-- Ping-Wheel + Emoji: self-contained single-file edition.')
$parts.Add('-- stylua: ignore start')
$parts.Add('-- Install only this file in BAR data/LuaUI/Widgets/gui_emoji_wheel.lua.')
$parts.Add('-- Images are verified and cached in LuaUI/Config/PingWheelEmoji/ on first load.')
$parts.Add('-- No external Lua includes, image downloads, or changes to BAR game files are needed.')
$notices = @((Get-Content -LiteralPath (Join-Path $bundle 'README.md') -Raw), (Get-Content -LiteralPath (Join-Path $bundle 'ATTRIBUTION.md') -Raw))
foreach ($license in Get-ChildItem -LiteralPath (Join-Path $bundle 'LICENSES') -File | Sort-Object Name) {
    $notices += "`nLICENSE: $($license.Name)`n" + [IO.File]::ReadAllText($license.FullName)
}
$noticeText = $notices -join "`n`n"
$delimiter = '===='
while ($noticeText.Contains("]$delimiter]")) { $delimiter += '=' }
$parts.Add("--[$delimiter[`n$noticeText`n]$delimiter]")
$parts.Add('local embedded = { modules = {}, assets = {} }')
foreach ($module in Get-ChildItem -LiteralPath (Join-Path $bundle 'LuaUI/Include') -Filter '*.lua' -File | Sort-Object Name) {
    $path = 'LuaUI/Include/' + $module.Name
    $parts.Add(('embedded.modules["{0}"] = function()' -f $path))
    $parts.Add([IO.File]::ReadAllText($module.FullName))
    $parts.Add('end')
}

$fixtureDir = Join-Path $PSScriptRoot 'dist/standalone-fixtures'
New-Item -ItemType Directory -Path $fixtureDir -Force | Out-Null
$fixtures = [Collections.Generic.List[string]]::new()
$fixtures.Add('return {')
$fingerprints = ''
foreach ($image in $images) {
    $raw = [IO.File]::ReadAllBytes($image.FullName)
    $hash = (Get-FileHash -LiteralPath $image.FullName -Algorithm SHA512).Hash.ToLowerInvariant()
    $fingerprints += $image.Name + ':' + $hash + "`n"
    $memory = [IO.MemoryStream]::new()
    try {
        $compressor = [IO.Compression.ZLibStream]::new($memory, [IO.Compression.CompressionLevel]::SmallestSize, $true)
        try { $compressor.Write($raw, 0, $raw.Length) } finally { $compressor.Dispose() }
        $compressed = $memory.ToArray()
    } finally { $memory.Dispose() }
    # Verify the same RFC 1950 zlib stream format consumed by VFS.ZlibDecompress.
    $inputStream = [IO.MemoryStream]::new($compressed)
    $outputStream = [IO.MemoryStream]::new()
    try {
        $inflater = [IO.Compression.ZLibStream]::new($inputStream, [IO.Compression.CompressionMode]::Decompress)
        try { $inflater.CopyTo($outputStream) } finally { $inflater.Dispose() }
        if ([Convert]::ToHexString([Security.Cryptography.SHA512]::HashData($outputStream.ToArray())).ToLowerInvariant() -ne $hash) {
            throw "Compression round-trip failed for $($image.Name)"
        }
    } finally { $inputStream.Dispose(); $outputStream.Dispose() }
    $base64 = [Convert]::ToBase64String($compressed)
    $wrapped = [regex]::Replace($base64, '.{1,120}', '$0' + "`n").TrimEnd()
    $parts.Add(('embedded.assets[#embedded.assets + 1] = {{name = "{0}", size = {1}, sha512 = "{2}", data = [==[' -f $image.Name, $raw.Length, $hash))
    $parts.Add($wrapped)
    $parts.Add(']==]}')
    [IO.File]::WriteAllBytes((Join-Path $fixtureDir ($image.Name + '.zlib')), $compressed)
    $fixtures.Add(('{{name = "{0}", size = {1}, sha512 = "{2}"}},' -f $image.Name, $raw.Length, $hash))
}
$fingerprintBytes = [Text.Encoding]::UTF8.GetBytes($fingerprints)
$version = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($fingerprintBytes)).Substring(0,16).ToLowerInvariant()
$cachePath = 'LuaUI/Config/PingWheelEmoji/' + $version + '/'
$parts.Add(('embedded.cachePath = "{0}"' -f $cachePath))
$parts.Add([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'standalone-bootstrap.lua')))
$widget = [IO.File]::ReadAllText((Join-Path $bundle 'LuaUI/Widgets/gui_emoji_wheel.lua'))
$initialization = @'
    local ready, reason = pcall(embedded.prepare)
    if not ready then
        Spring.Echo("[Ping Wheel + Emoji] Cannot prepare " .. tostring(embedded.currentAsset or "bundled images") .. ": " .. tostring(reason))
        widgetHandler:RemoveWidget(self)
        return
    end
    emoji = embedded.modules["LuaUI/Include/emoji_wheel_images.lua"]()
'@
$pattern = 'local path = "LuaUI/Include/emoji_wheel_images.lua"[\s\S]*?emoji = VFS.Include\(path\)'
if (-not [regex]::IsMatch($widget, $pattern)) { throw 'Widget initialization template has changed.' }
$widget = [regex]::Replace($widget, $pattern, [Text.RegularExpressions.MatchEvaluator]{param($match) $initialization})
$widget = [regex]::Replace($widget, 'VFS.Include\("(LuaUI/Include/[^\"]+)"\)', 'embedded.modules["$1"]()')
$widget = $widget.Replace('local pings = embedded.modules["LuaUI/Include/emoji_wheel_pings.lua"]()', @'
local pings = embedded.modules["LuaUI/Include/emoji_wheel_pings.lua"]()
    for _, group in ipairs({catalog.emojis, catalog.bar}) do
        for _, item in ipairs(group) do item.texture = embedded.texturePath(item.texture) end
    end
'@)
$widget = $widget.Replace('gl.Texture(":n:LuaUI/Images/emoji_wheel/ping_ring.dds")', 'gl.Texture(embedded.texturePath(":n:LuaUI/Images/emoji_wheel/ping_ring.dds"))')
if ($widget.Contains('VFS.Include(')) { throw 'An external Lua dependency remains in the single-file widget.' }
$parts.Add($widget)
$parts.Add('-- stylua: ignore end')
New-Item -ItemType Directory -Path (Split-Path $OutputPath) -Force | Out-Null
$generated = ($parts -join "`n").Replace("`r`n", "`n").Replace("`n", "`r`n") + "`r`n"
[IO.File]::WriteAllText($OutputPath, $generated, [Text.UTF8Encoding]::new($false))
$fixtures.Add('}')
[IO.File]::WriteAllLines((Join-Path $fixtureDir 'manifest.lua'), $fixtures, [Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $fixtureDir 'cache-path.txt'), $cachePath, [Text.UTF8Encoding]::new($false))
& luac -p $OutputPath
if ($LASTEXITCODE -ne 0) { throw 'Single-file widget failed Lua 5.1 syntax validation.' }
Write-Output "Embedded $($images.Count) verified images."
Write-Output $OutputPath
Write-Output "Size: $((Get-Item -LiteralPath $OutputPath).Length) bytes"

# Ping-Wheel + Emoji

A shareable BAR widget with the original command and message wheels, followed by 36 curated emojis and four BAR award icons. Seven pages, eight slots per page. Full-color map artwork has saved size and zoom settings.

See [installation and controls](package/README.md). All 40 image options and the ping-ring texture are bundled in the package; it does not override BAR's chat module or rely on its image catalog.

## Build and verify

Run from this directory with Lua 5.1 and PowerShell 7:

```powershell
lua tests/test.lua
./build.ps1
```

The build syntax-checks all packaged Lua files, creates a SHA-256 file manifest, builds `dist/Ping-Wheel+Emoji.zip`, verifies every archived file against its source hash, and writes `dist/Ping-Wheel+Emoji.zip.sha256`. The ZIP contains the contents of `package/` directly, so `LuaUI/` is at its root.

Only the curated images are included. No game configuration, player data, logs, or unrelated widgets are packaged. The installed widget was confirmed working in-game before packaging; automated tests run against the standalone package.

## Source and extensions

- `package/LuaUI/Widgets/gui_emoji_wheel.lua`: widget source.
- `package/LuaUI/Include/emoji_wheel_catalog.lua`: ordered emoji list and custom BAR artwork tail.
- `package/LuaUI/Include/emoji_wheel_pings.lua`: original ping labels and colors.
- `package/LuaUI/Include/emoji_wheel_images.lua`: standalone texture helper.
- `tests/test.lua`: engine-mocked behavior and real-asset checks.

Append future BAR-only artwork to the catalog's `bar` list with a unique readable label and a bundled texture path. Unicode is optional for that group. Pages grow automatically and preserve the eight-slot layout.

Code is GPL-2.0-or-later. Artwork has separate licenses; see `package/ATTRIBUTION.md` and `package/LICENSES/`. Original ping labels and ring design derive from [SSJGabraham/Ping-Wheel](https://github.com/SSJGabraham/Ping-Wheel).

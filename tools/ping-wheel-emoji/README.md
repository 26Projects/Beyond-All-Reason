# Ping-Wheel + Emoji

A shareable BAR widget with the original command and message wheels, followed by 39 emojis and nine BAR award/unit icons. Eight pages, eight slots per page. Full-color map artwork has saved size and zoom settings. BAR icons also send traced native map drawings that players without the widget can see.

## Single-file install

Download **[`single-file/gui_emoji_wheel.lua`](single-file/gui_emoji_wheel.lua)** and copy only that file into BAR's `data/LuaUI/Widgets/`, replacing the previous `gui_emoji_wheel.lua` if present. Use GitHub's **Download raw file** control rather than saving the HTML page. Enable **Emoji Map Wheel** and reload LuaUI.

This file contains the full widget, catalog, original pings, native drawing traces, all 49 image assets, and complete license/attribution notices. Images are losslessly zlib-compressed and base64-encoded. On first initialization it writes verified image files to `LuaUI/Config/PingWheelEmoji/<asset-version>/`, which is inside BAR's permitted user-widget write area. Later loads reuse the cache; missing or corrupted images are repaired automatically. No downloads, external Lua includes, or copied image folders are required. The deliverable is one Lua file; runtime texture cache files are created automatically.

The existing multi-file ZIP remains available as an alternative. Both editions have the same widget name; install one edition at a time.

See [installation and controls](package/README.md). All 48 image options, their drawing traces, and the ping-ring texture are bundled in the package; it does not override BAR's chat module or rely on its image catalog.

## Build and verify

Run from this directory with Lua 5.1 and PowerShell 7.2 or newer:

```powershell
lua tests/test.lua
./build.ps1
lua tests/test.lua single-file/gui_emoji_wheel.lua
```

The build syntax-checks all packaged Lua files, creates a SHA-256 file manifest, builds `dist/Ping-Wheel+Emoji.zip`, verifies every archived file against its source hash, and writes `dist/Ping-Wheel+Emoji.zip.sha256`. It also rebuilds the committed single-file edition with `build-single-file.ps1`, independently round-trips every compressed asset, and syntax-checks that edition. The ZIP contains the contents of `package/` directly, so `LuaUI/` is at its root.

The standalone test variant runs the wheel behavior checks with no external runtime includes. It mocks BAR's filesystem, hash and zlib APIs, tests cache reuse/repair/failure paths, and compares every extracted image byte with the independently verified compression fixtures in `dist/standalone-fixtures/`. Two multi-file-only tests are explicitly skipped. The single-file edition still needs an in-game first-load check against BAR's real filesystem and renderer.

Only the curated images are included. No game configuration, player data, logs, or unrelated widgets are packaged. The installed widget was confirmed working in-game before packaging; automated tests run against the standalone package.

## Source and extensions

- `package/LuaUI/Widgets/gui_emoji_wheel.lua`: widget source.
- `package/LuaUI/Include/emoji_wheel_catalog.lua`: ordered emoji list and custom BAR artwork tail.
- `package/LuaUI/Include/emoji_wheel_pings.lua`: original ping labels and colors.
- `package/LuaUI/Include/emoji_wheel_images.lua`: standalone texture helper.
- `package/LuaUI/Include/emoji_wheel_traces.lua`: simplified native-drawing coordinates for all nine BAR icons.
- `trace-icons.ps1`: Windows PowerShell 7 contour generator, including corrected wind/unit silhouettes. It reads the bundled PNG and uncompressed DDS artwork, writes normalized polylines, and creates `dist/native-drawings.png` for review. Runtime clients do not need this generator or System.Drawing.
- `tests/test.lua`: engine-mocked behavior and real-asset checks.
- `standalone-bootstrap.lua`: allowed-cache extraction and verification template.
- `build-single-file.ps1`: deterministic single-file generator; do not edit the generated edition directly.

Append future BAR-only artwork to the catalog's `bar` list with a unique readable label and a bundled texture path. Add a matching alias to the trace data or extend the generator to enable native drawing for it; entries without traces continue to work as image markers. Unicode is optional for that group. Pages grow automatically and preserve the eight-slot layout.

Code is GPL-2.0-or-later. Artwork has separate licenses; see `package/ATTRIBUTION.md` and `package/LICENSES/`. Original ping labels and ring design derive from [SSJGabraham/Ping-Wheel](https://github.com/SSJGabraham/Ping-Wheel).

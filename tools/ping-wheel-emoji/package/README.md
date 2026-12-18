# Ping-Wheel + Emoji for Beyond All Reason

## Install

For the **single-file edition**, copy only `gui_emoji_wheel.lua` from the repository's `single-file/` directory into `data/LuaUI/Widgets/`. It embeds all code and images, then writes a verified texture cache under `LuaUI/Config/PingWheelEmoji/` on first load. Replace the previous widget file rather than keeping a second copy. The steps below are for the alternative ZIP edition.

1. Close BAR, or return to the lobby.
2. Extract this ZIP into your **BAR data directory**, merging its `LuaUI` folder with the existing one. For a typical Windows install this is `Beyond-All-Reason/data/`.
3. Confirm the widget is at `data/LuaUI/Widgets/gui_emoji_wheel.lua`, with its Include and Images folders beside Widgets.
4. Start a match, allow custom widgets, and enable **Emoji Map Wheel** in the widget selector. If already in a match, reload LuaUI after copying the files.
5. Disable any separately installed original **Ping Wheel** widget; this widget supplies the same `ping_wheel_on` action and mouse controls.

Copy the complete `LuaUI` folder, not just the widget file. All required emoji, BAR award, and ring images are included. BAR and its usual engine APIs are still required.

## Use

- Hold **Alt+F**, then hold **left mouse** for Commands or **right mouse** for Messages.
- While holding the mouse, **scroll** or press **Tab / Shift+Tab** to change pages. Move toward an option, then release the mouse to ping.
- **Mouse 4 / Mouse 5** open Commands / Messages directly. **Alt+Mouse 4 / 5** retains build-spacing controls.
- **Alt+E** opens Commands immediately; choose with a left click or drag and release.
- The marker stays at the map position where the wheel opened.
- **Escape**, releasing the held activation key, or choosing the center cancels. Right click cancels an already-open wheel.

## Pages

| Page | Options, clockwise from top |
| --- | --- |
| 1 | Attack, Com here, Defend, Radar pls, Wait, Reclaim, Stop, Air |
| 2 | D-gun!, Nice work, Thanks, Sorry!, On my way, T3 coming, Getting pushed, Nuking here |
| 3 | 💀 🗿 🤡 😭 😂 😤 🥵 🧢 |
| 4 | 🔥 💯 👀 🙏 🤫 🤯 😎 😏 |
| 5 | 😳 🤣 🤨 🤔 😐 😬 😵 💩 |
| 6 | 🫣 😈 🤪 👁 😅 👊 🐐 🗑 |
| 7 | 🤝 🍿 😔 🦍 🏎️ 🦴 😠, Golden Cow |
| 8 | Golden Fusion, Golden Bull, Golden Commander, Solar Panel, Wind Turbine, AFUS, Blitz, Grunt |

The racing car is captioned **Ptaq's Ferrari** in the wheel and on the map; its transmitted marker includes that name. BAR unit icons use the actual Armada Solar, Wind, AFUS, and Blitz portraits, plus the Cortex Grunt portrait. Custom BAR icons remain at the end of the list.

## Settings

Enter **`/emojiwheel`**, or press **S** while the wheel is open. Sliders control marker size (16–96 px), zoom shrink (0–2), and minimum size (4–24 px). Defaults are 36 px, normal shrink (1), and an 8 px minimum. Shrink 0 keeps size fixed; larger values shrink faster when zooming out. Settings save automatically. The panel includes previews and Reset. Click **Drawings: On/Off** in its header to toggle shared BAR line art; it is on by default.

Commands also work: `/emojiwheel size 48`, `/emojiwheel shrink 1.5`, `/emojiwheel minimum 6`, `/emojiwheel drawings on`, `/emojiwheel drawings off`, `/emojiwheel reset`.

Rebind with `/bind Ctrl+f ping_wheel_on` for hold-and-click, or `/bind Ctrl+q emoji_wheel` for immediate open. A custom binding replaces its corresponding Alt+F or Alt+E default. Use BAR's usual controls to save bindings.

## Sharing and visibility

**BAR line art is shared using ordinary native map-drawing strokes.** Players without this widget can see those outlines and the readable label, subject to their normal map-drawing, team, spectator, and ignore settings. These are simplified silhouettes and highlights, not invented Unicode characters or transmitted image files. Strokes use the engine's player/team drawing color, lie on the terrain, and scale naturally with camera distance. Marker size controls the initial drawing footprint; the image zoom-shrink slider does not rescale strokes that have already been placed.

Players with the widget retain the full-color image overlay as well. Disable shared drawings if you prefer image-only pings. Standard emoji options do not emit outlines. Each BAR icon uses 34–72 strokes, sent at up to 30 strokes per second and no more than four in one update. A complete drawing takes up to 2.4 seconds. All strokes stay within the native eraser's 100-unit radius around the marker; erasing or clearing cancels any unsent strokes.

Original text pings stay native. Map images follow the camera, respect team visibility and ignored players, and clear when marks are erased or cleared. They follow BAR's auto-eraser duration, or expire after 60 game seconds when it is unavailable. Native drawings follow the game's usual drawing/eraser behavior.

This is a BAR widget package. Code and artwork have separate licenses; see `ATTRIBUTION.md` and `LICENSES/`. `SHA256SUMS.txt` records each packaged file's SHA-256 hash.

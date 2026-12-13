# Spectator HUD development

## Scouter Standalone

### 1.1 — Performance Overhaul

Scouter reuses unchanged roster drawing, Player Details icons and badges,
visible Chat and Events rows, and shared panel backgrounds. Team Armies batches
its text and reuses label measurements. Replay preset buttons, roster readouts,
and the music background also reuse drawing. Late-game FPS validation is pending.

Edit the files in [`source/`](source). Shared window mechanics are in
`window.lua.inc`, calculation code is in `model/`, and layout presets and
profiles are in `layout/`. Each panel lives in `panels/`, with separate files
for the larger Chat, Unit Details, and roster panels. Widget takeover and
dispatch live in `runtime/`.

The Node.js build joins the fragments in the order listed in
[`build_standalone.cjs`](build_standalone.cjs). The fragments share Lua scope,
so run syntax checks on the assembled file. The single downloadable widget
is [`standalone/gui_scouter_spectator.lua`](standalone/gui_scouter_spectator.lua).
Rebuild that copy after editing the source:

```sh
node tools/spectator_hud/build_standalone.cjs tools/spectator_hud/standalone/gui_scouter_spectator.lua
```

The same command can build directly into BAR's data folder:

```sh
node tools/spectator_hud/build_standalone.cjs "<BAR data>/LuaUI/widgets/gui_scouter_spectator.lua"
```

Add `--check` before the output path to verify byte-for-byte that a copy matches
the assembled source.
Run `/luaui reload` in BAR after installing the widget and enable
**Scouter_Spectator** in the Widget Selector.

Scouter's Music toolbar uses the playback and fader API in this branch's
`luaui/Widgets/gui_advplayerslist_music_new.lua`. Run BAR with that game
source to use the draggable toolbar. BAR builds with the older music API
keep the native music controls and playback. Scouter saves the same per-resolution
Music window geometry and leaves BAR's music preferences and playlists with BAR.

When editing a panel, start in its `panels/` file. Chat and Unit Details keep
Scouter's window and toolbar code in their respective `window.lua.inc` files.
The Scouter Chat window uses `WG.chat.ExternalWindow` from this branch's
`luaui/Widgets/gui_chat.lua`.
Use `window.lua.inc` at the root of `source/` for behavior shared by multiple
panels. Events, Replay Controls, Team Armies, Player Details, Unit Details,
Chat, and the main Scouter roster use its shared window shell. Music uses the same placement and drag
controls with its compact playback toolbar.
Team Resign and Catching Up share minimap placement. Team Resign also uses
the shared drag controls.
Each panel supplies its own content and layout rules. If you add or move a
fragment, update the ordered list in the build script. The fragments share
locals across file boundaries.

For a source-only move, build to a temporary file first and run `--check`
against the existing download. For a behavior change, rebuild the download,
run `--check` against it, and run `luac -p` on the assembled file. Commit the
source and the rebuilt download together so the raw GitHub link stays current.

- Use **Scouter → Adjust UI → Windows** to hide or restore individual windows.
  The main Scouter header stays accessible when collapsed.
- **Export Layouts** writes or replaces `LuaUI/Config/scouter-layouts.json` in
  the BAR data folder. It includes saved resolution layouts and custom defaults,
  including the current arrangement.
- To transfer profiles, copy the JSON file into the same folder on the target
  installation and click **Import Layouts** in **Adjust UI**. Imported entries
  replace matching resolution entries. Other profiles are kept, and a profile
  for the current resolution is applied immediately.

### Code compaction TODOs

- [x] **Music** — Keep BAR's playlists and playback running behind Scouter's
  toolbar. The native toolbar resumes when Scouter releases it.
- [x] **Player-TV** — BAR owns tracking and camera settings. Scouter renders
  Player View, Player Camera, and TV using the toolbar API in
  `luaui/Widgets/camera_player_tv.lua`. Older BAR builds retain the native
  Player-TV controls.
- [x] **Catching Up** — BAR owns catch-up tracking and drawing. Scouter supplies
  the placement, preserves the bottom-docked Team Armies fallback, and keeps
  blur off. Older BAR builds keep their stock Catching Up window.
- [x] **Vote interface** — BAR owns Team Resign and other vote state, drawing,
  and buttons. Scouter supplies placement, dragging, and snapping, and keeps
  blur off. Older BAR builds keep the stock Vote interface.
- [x] **Chat** — BAR owns message handling, input, autocomplete, and emoji.
  Scouter owns its resizable window, history layout, timestamps, and scrolling.
  The external Chat window keeps blur off. Older BAR builds keep stock Chat.
- [x] **Unit Details** — BAR owns hover and selection cards. Scouter supplies
  the resizable window, card placement and styling, and keeps blur off. Older
  BAR builds retain the native Unit Details widget.

- [x] **Clear Map Markers** — BAR owns the eraser button, one-time clearing,
  and continuous clearing. Scouter supplies its toolbar position. Older BAR
  builds keep the stock eraser button.
- [ ] **Window adjustments** — Consolidate repeated Adjust UI button placement
  and hit bounds. Start with the font, opacity, and bold controls shared by
  Player Details and Team Armies. Keep their panel-specific buttons in place.
- [x] **Orientation and saved sizes** — Player Details and Team Armies share
  their orientation toggle drawing and per-mode size restore. They keep their
  own size limits and existing saved layouts.
- [x] **Built-in resolution layouts** — Share repeated settings across the
  three presets. The expanded tables matched the previous presets field for
  field, including window visibility and panel settings.

### Player Compare

Open **Team Armies → Adjust UI → Compare players** and choose the left and
right players. Scouter compares their in-game team IDs, so players sharing
control of a team also share its stats. The comparison includes estimated map
control and recent army losses. Use **Compare teams** to return to the saved
team pair.

### Event tracker TODOs

- [x] Track when each player first brings geothermal power, fusion, and
  advanced fusion (AFUS) online. Check that each milestone appears once.

### Performance TODOs

- [x] Record a late-game baseline. After advancing a replay at 4× until the
  machine was struggling, BAR's original UI ran at 35–47 FPS and Scouter ran
  at 19–21 FPS. This measures the UI swap under load. The replay timestamp
  and playback speed during the comparison were not recorded.

#### 1. Measure each window — Codex

- [x] Add a profiling switch that defaults to off. In a Scouter session run
  `/scouterprofile` for a ten-second sample. The report goes to the console
  and `infolog.txt`.
- [x] Fix bottom-docked Team Armies placing Catching Up offscreen. A simulated
  catch-up verified the fallback position and that the overlay clears once caught up.
- [x] Report panel draw and hit-test time, cache rebuild counts, game-frame range,
  and average FPS in one summary.
- [x] Capture all active standalone draw paths together in a live match.
- [ ] Capture with the pointer away from the Scouter switch to exercise panel hit tests.

- [x] Capture pregame and early-match draw time and cache rebuilds in the
  same spectator match at 3440 × 1440. Over two eight-second samples,
  draw time was 1.555 ms/frame pregame and 1.722 ms/frame at frames 150–389.
  Fixed pointer probes averaged 16.0 and 33.9 µs/call respectively.
  BAR made no natural `IsAbove` calls with the pointer idle.
- [ ] Measure allocation rates separately with BAR's widget profiler.

#### 2. Check the windows in a short replay — Codex

- [ ] **Main Scouter roster** — Switch layouts, scroll, and toggle a column.
- [ ] **Team Armies** — Switch comparison teams and toggle labels.
- [ ] **Player Details** — Switch players, scroll the unit icons, and click one.
- [ ] **Unit Details** — Hover two different units and check that the card updates.
- [ ] **Chat** — Scroll history and toggle timestamps.
- [ ] **Scouter Events** — Check that a new event appears and history scrolls.
- [ ] **Music** — Check that playback information updates.
- [ ] **Replay Controls** — Change speed, pause, and resume.
- [x] Verify BAR restores Vote interface and Rejoin progress when Scouter is toggled off.
- [ ] **Team Resign / Votes and Catch-up** — Check active overlays in-game.
- [ ] **Catching Up disappears** — Investigate why the progress window can
  disappear while the game is still catching up. Check whether it stays
  visible until catch-up finishes and whether it returns when Scouter is toggled.
- [ ] **Shared window behavior** — On a changed panel, check that it initially
  clears the minimap. Then test drag, resize, and font controls where supported.

#### 3. Improve the slowest window — Codex

- [x] Profile a live match and prioritize Team Armies and Player Details.
  Both were above 70 ms of draw callback time per second in the first capture.
- [ ] **Roster**, if it leads — Reuse rows when their displayed values stay the same.
- [x] **Team Armies** — Cache bar graphics and keep hover tooltips live.
  Observed 75.15 ms/s before and 32.27 ms/s after in separate live samples.
- [x] **Player Details** — Reuse the visible unit icons and count badges.
- [x] **Pregame placeholders** — The roster cache test verifies that values
  changing behind `?` and `Observing` do not rebuild the displayed rows, and
  that the first visible live values do rebuild them.
- [x] Record main roster cache rebuild counts in the matched capture.
  The profiler counted 15 in both phases across the roster and its toolbar.
- [ ] If pregame still feels slow, isolate roster row rebuilds from toolbar rebuilds
  in a warmed-up pregame sample.
- [x] **Player Details text** — Cache text widths and replay summary graphics
  between data or layout changes. Observed 70.84 ms/s before and 18.30 ms/s
  after in separate live samples.
- [x] **Music** — Cache control graphics and the track title at its scroll pauses.
  Observed 35.37 ms/s before and 24.00 ms/s after in separate live samples.
- [x] **Chat and Events** — Both already cache wrapped rows. Reuse Chat wraps
  on position-only and height-only moves and cache the Events timestamp width.
- [ ] Verify timestamps, emoji, and scroll position during a live resize.
- [ ] **Roster overlays** — Measure the live overlays separately from the
  cached rows. Check whether static portions can be replayed while hover
  and camera indicators still respond immediately.
- [ ] Repeat the changed window's short check. Compare draw time and allocations
  before and after with the full graphics enabled.

Live samples were taken at different points in the same match. They identify
where callback time moved. Overall FPS needs a matched replay comparison.

#### 4. Repeat the late-game comparison — When you have time

- [ ] Use a replay you're already running. At the slowdown, note the replay
  time and speed, then leave the camera still.
- [ ] With Scouter **on**, watch FPS for 10–15 seconds and capture the panel summary.
- [ ] Switch Scouter **off** and write down the FPS range over 10–15 seconds.
- [ ] Switch Scouter **on** again and write down the FPS range over 10–15 seconds.
- [ ] Save the three ranges and the profiler screenshot. One replay is enough
  for this pass.

#### 5. Follow up where it still feels slow — Codex

- [x] **Scouter off-state usage** — Cache the toolbar icon, skip panel work, and
  check the icon position and takeover state at most four times per second
  during steady idle. Only check the minimap for pointer hits on the icon.
- [ ] Recheck the off-state CPU and allocation rate in Widget Selector after
  the profiler settles. The earlier reading was 0.5% CPU and 74k allocations.
- [x] **Mouse hit testing** — Reject pointer misses outside the last drawn roster,
  Chat, Player Details, Team Armies, Music, Events, and Replay Controls bounds. Keep a live hit test for controls and other panels.
- [x] Compare fixed pointer checks in pregame and early match.
- [ ] Measure natural `IsAbove` calls while moving the pointer across windows.
- [x] **Initial minimap placement** — Snapshot the bounds before the first active
  draw and on viewport changes. Move windows under it after dragging while the
  minimap keeps input priority.
- [ ] Confirm initial placement, drag overlap, and click priority with live PiP.
- [ ] **Match data sampling** — Check the cost and frequency of roster unit
  scans and toolbar team counts. If they show up in the profile, reuse
  equivalent counts or spread independent refreshes across frames while
  preserving the sampling intervals used by Focus and army-loss tracking.
- [ ] If dragging or resizing causes a spike, measure it and try an outline preview.
- [ ] If Scouter is still much slower during normal viewing, use the report to
  pick the next window. Consider an optional Performance mode if the gap persists.

## Earlier Spectator HUD prototype

The `specatator-hud` branch develops Scouter and Cow Farmer toward a replacement
for Spectator HUD. They remain separate widgets while features are added and
tested in matches. The existing Spectator HUD is unchanged.

## Source files

- `luaui/Widgets/gui_scouter.lua`: player values, focus, team comparison bars and
  timestamped lab/commander events.
- `luaui/Widgets/gui_award_tracker.lua`: Cow Farmer's estimated award standings
  and cow icons, docked beside the current player panel.
- `luaui/Include/scouter_model.lua`, `scouter_team_bars.lua` and
  `award_tracker_model.lua`: calculations independent of drawing.
- `luaui/images/scouter/`: the eight team-bar icons currently displayed.
- `luaui/Widgets/gui_advplayerslist.lua`: exposes `GetVisiblePlayerRows()` so Cow
  Farmer can follow the actual player row positions, sorting and collapsed groups.

The rename-history API and clear-history button are outside this branch's scope.

## Running in BAR

Use this checkout as the game source, or copy the two widgets, three includes and
Scouter image directory into the equivalent `LuaUI` directories in BAR's writable
data folder. Cow Farmer also needs the player panel's `GetVisiblePlayerRows()`
addition from this branch.

Local widget files can override the checkout's versions. Check which copy you are
editing when testing; keep intentional local overrides in sync manually.

Reload with `/luaui reload`; enable **Scouter** and **Cow Farmer** in the F11
widget list as needed. `/scouter` and `/cowfarmer` toggle their panels.

Both update every five game seconds. Scouter's focus uses the last twenty game
seconds. Player view reads allies and observed enemies; full spectators see both
teams. Private enemy stores are unavailable in player view. Team comparison bars
require full spectator vision and exactly two alliances.

Scouter's **Adjust UI** controls scaling, transparency, vertical/horizontal
layout, team bars and **Detail Players**. Detail Players has a separate saved
setting for each layout. Horizontal layout places message history on the left,
then the first player list, comparison bars, and the second player list.

Cow Farmer initially shows placeholder cows; rankings appear after its first
update. Departed players retain their rankings. Its background transparency is
adjustable independently.

## Tests

From the repository root with Lua 5.1:

```sh
lua tools/spectator_hud/run_tests.lua
```

The runner executes the same assertion-based fixtures exposed as Busted specs
under `spec/luaui/Widgets/` and `spec/luaui/Include/`. It does not replace BAR's
full Busted suite, type checker, formatter, or in-engine testing. The fixtures
cover focus, fog restrictions, lab/commander events, persistence, storage bars,
identity settings, layout interactions, award rankings and player-panel docking.
They do not write preview images or change shared game globals.

Regenerate the icon PNGs from BAR assets with Node.js and `sharp` installed:

```sh
node tools/spectator_hud/generate_icons.cjs
```

The script also accepts an installed `sharp` module directory as its first argument.

## Current status

These are English-language prototypes imported from local widgets. The user has
been visually checking them in spectator games; thresholds and layout are still
being tuned. Before proposing an upstream replacement, integrate the remaining
player-panel features, route UI strings through BAR's translation catalog, and
complete the repository's pinned formatting, type and full-suite checks.

Keep gameplay estimation in the models and display work in the widgets. Changes
should include a focused regression fixture and an in-game check of the affected
layout. AI assistance was used for the initial implementation and test fixtures.

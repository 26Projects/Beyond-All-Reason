# Spectator HUD development

## Scouter Standalone

### Which build to install and test

The file in `standalone/` is the compact GitHub download. On stock BAR it
uses native Catching Up, Vote, music, and Player-TV
controls when the native Scouter integration APIs are unavailable. The stock
Chat fallback shows new parsed messages in Scouter's Chat window and uses
BAR's native editor for typing and autocomplete. To test the compact build with Scouter's versions of those
windows and controls, run the matching game source from this branch.

The older local compatibility widget bundles more of that behavior in
one file. A LuaUI reload loads whichever file is installed in BAR's data
folder. Record which artifact, game build, and native fallbacks were
active when taking profiler readings. Compare the installed file hash
against the generated download before attaching results to a release.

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

### Remaining TODOs

#### 1. Functionality and regression checks

- [x] **Scouter Chat in the stock BAR download** — Reuse native parsed messages
  in Scouter's Chat window without bundling BAR's chat implementation.
- [ ] Verify the stock Chat panel, native editor, scrolling, and off-state
  restoration in game using the release artifact. The stock fallback only
  collects messages received after Scouter attaches.

- [x] **Team Armies interface** — Give Teams and Players dedicated buttons and
  keep both side selectors and their open lists inside Adjust UI.
- [x] **Team Armies heading** — Remove the comparison heading in both modes and its
  extra row. The patch is installed in the local widget.
- [ ] Verify the comparison heading is gone in both layouts after reloading LuaUI.
- [ ] Verify the Team Armies comparison controls and drop-down placement in game
  in both orientations.


- [x] **Catching Up and votes** — Add fallback placement above bottom-docked
  Team Armies. Verify in Lua that Catching Up clears on completion and that
  native vote buttons send the expected commands across consecutive votes.
- [ ] Verify Catching Up through completion during a live rejoin with Team
  Armies docked at the bottom. Check the vote and Team Resign overlays when
  they next appear in game.
- [ ] **Minimap and shared windows** — Check initial placement and click priority
  with live PiP enabled and disabled. Verify manual drag overlap, resizing, and
  font controls where supported.
- [ ] **Roster and Team Armies** — Smoke-test both layouts, scrolling, roster
  toggles, team and player comparisons, and labels.
- [x] **Player Details color cleanup** — Keep labels and values white, with the
  player color in the title and summary markers and Focus colors next to durations.
- [x] Verify Player Details summary and Focus markers in the vertical layout
  during a live spectator match after LuaUI reload.
- [ ] Verify Player Details markers and spacing in the horizontal layout.
- [ ] **Player Details and Unit Details** — Switch players, scroll and click
  unit icons, and verify hover and selected unit cards update.
- [ ] **Chat and Events** — Check timestamps, emoji, and scroll position during
  a resize. Verify Events history scrolling and that first geo, fusion, and AFUS
  appear once per player in game.
- [x] **Power milestone colors** — Verify distinct geo, fusion, and AFUS colors
  in Lua and install the milestone tracker and colors in the local widget.
- [x] Format player names in milestone fallback text, repair older saved
  placeholder text, and show the unit name when available.
- [ ] Verify names, units, and all three colors in the live Events panel.
- [ ] **Music and Replay Controls** — Verify track updates and exercise speed,
  pause, and resume in a short replay.

#### 2. Performance measurements

- [x] Load the exact compact GitHub artifact in a stock BAR replay. The log
  confirms Scouter loaded, took over Replay Controls, and retained the native
  widget fallbacks.
- [ ] Verify the compact artifact's visible panels and on/off button in stock
  BAR, then test full integration with the matching branch game source.

- [ ] **Intermittent usage spikes** — In-game readings fluctuate from 3–5% CPU
  and roughly 400 kB–1 MB/s of allocations to 8–12% CPU and sometimes over 2 MB/s.
  One screenshot captured 8.7% CPU and 1855 kB/s. Compare Widget Selector
  **Show data** readings in both ranges and note the visible panels and pointer
  location to identify which callbacks account for the change.
  The swings repeat rhythmically. Two captures showed 7.4% CPU at 654 kB/s and
  9.2% CPU at 2336 kB/s. Time several cycles with a fixed camera and pointer,
  then compare the interval with scheduled refreshes and cache rebuilds.
- [x] Extend `/scouterprofile` with per-panel Update and GameFrame totals,
  peak duration, and mean spacing between calls taking at least 1 ms.
- [ ] Capture an updated `/scouterprofile` report while the cycling is visible.
- [ ] **Live pointer and allocations** — Move the pointer across panels away
  from the Scouter switch. Capture natural IsAbove calls and use Widget Selector
  for allocation rates. Measure roster overlays separately from cached rows.
- [ ] **Late-game comparison, when a replay is already running** — At a slowdown,
  record replay time and speed. Keep the camera fixed, sample FPS for 10–15 seconds
  each with Scouter on, off, and back on, and save the profiler screenshot.

#### 3. Cleanup and follow-ups

- [ ] **Compare individual players across teams** — Let each side pick a
  player within a specific team in multi-team matches such as 4v4v4v4.
  Show team affiliation and distinguish player stats from shared team stats.
- [ ] **Team Armies horizontal wrapping** — Let team entries wrap in horizontal
  mode. Verify in game with many teams, narrow and wide windows, and resizing.

- [x] **Adjust UI** — Share font and opacity slider drawing and use the same
  Bold bounds for drawing and clicks in Player Details and Team Armies.
- [x] Group Opacity and Font size in Adjust UI, and add Bold to Events and
  Replay Controls. Music and timer windows keep their existing interfaces.
- [ ] Verify the grouped Adjust UI controls in game at narrow and wide panel sizes.
- [x] **Default layout fallback** — Verify the three presets against the saved
  defaults and use the closest preset for panels missing from a saved layout.
- [ ] Visually check the 1366 × 768, 1920 × 1080, and 3440 × 1440 presets in game.
- [ ] **Target the measured bottleneck** — If pregame remains slow, split roster row
  and toolbar rebuild measurements. If roster overlays or match-data scans are
  costly, reduce their work while preserving Focus and army-loss sampling. Repeat
  the affected panel's checks with full graphics and compare draw time and allocations.
- [ ] **Conditional improvements** — If drag or resize spikes, measure an outline
  preview. Consider an optional Performance mode if the matched replay still shows
  a substantial gap.

#### 4. Low-priority concepts

##### Spec Chatter

- [ ] Explore a spectator window for predictions posted
  through chat, such as `!sc <player> is going to build an AFUS`. Consider
  letting spectators vote Yes or No or react to a prediction in another way.

##### Golden Cow Farmer integration

- [ ] Reuse the golden reward icons and
  place each category icon beside its first-place player in the Scouter roster.
  Show the cow icons when one player leads all three categories. Limit Scouter
  to these leader icons and leave out the separate displays and per-player stat tracking.

### Completed code compaction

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
  The external Chat window keeps blur off. Older BAR builds use the Scouter
  history panel with BAR’s native editor.
- [x] **Unit Details** — Scouter uses BAR's public Lua API for hover and
  selected-unit stats. Multi-unit selections show total metal, energy and build
  power, with clickable groups by unit type. The shared shell handles positioning,
  resizing and settings with blur off.

- [x] **Clear Map Markers** — Scouter draws the toolbar eraser and uses BAR's
  marker clearing command and effects hook. Ctrl-click toggles continuous
  clearing. BAR's native eraser returns when Scouter is off.
- [x] **Orientation and saved sizes** — Player Details and Team Armies share
  their orientation toggle drawing and per-mode size restore. They keep their
  own size limits and existing saved layouts.
- [x] **Built-in resolution layouts** — Share repeated settings across the
  three presets. The expanded tables matched the previous presets field for
  field, including window visibility and panel settings.

### Player Compare

Open **Team Armies → Adjust UI → Players** and choose the left and
right players. Scouter compares their in-game team IDs, so players sharing
control of a team also share its stats. The comparison includes estimated map
control and recent army losses. Use **Teams** to return to the saved
team pair.

### Event tracker milestones

- [x] Track when each player first brings geothermal power, fusion, and
  advanced fusion (AFUS) online. Check that each milestone appears once.

### Performance work and results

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

- [x] Capture pregame and early-match draw time and cache rebuilds in the
  same spectator match at 3440 × 1440. Over two eight-second samples,
  draw time was 1.555 ms/frame pregame and 1.722 ms/frame at frames 150–389.
  Fixed pointer probes averaged 16.0 and 33.9 µs/call respectively.
  BAR made no natural `IsAbove` calls with the pointer idle.

#### 2. Check the windows in a short replay — Codex

- [x] Verify BAR restores Vote interface and Rejoin progress when Scouter is toggled off.

#### 3. Improve the slowest window — Codex

- [x] Profile a live match and prioritize Team Armies and Player Details.
  Both were above 70 ms of draw callback time per second in the first capture.
- [x] **Team Armies** — Cache bar graphics and keep hover tooltips live.
  Observed 75.15 ms/s before and 32.27 ms/s after in separate live samples.
- [x] **Player Details** — Reuse the visible unit icons and count badges.
- [x] **Pregame placeholders** — The roster cache test verifies that values
  changing behind `?` and `Observing` do not rebuild the displayed rows, and
  that the first visible live values do rebuild them.
- [x] Record main roster cache rebuild counts in the matched capture.
  The profiler counted 15 in both phases across the roster and its toolbar.
- [x] **Player Details text** — Cache text widths and replay summary graphics
  between data or layout changes. Observed 70.84 ms/s before and 18.30 ms/s
  after in separate live samples.
- [x] **Music** — Cache control graphics and the track title at its scroll pauses.
  Observed 35.37 ms/s before and 24.00 ms/s after in separate live samples.
- [x] **Chat and Events** — Both already cache wrapped rows. Reuse Chat wraps
  on position-only and height-only moves and cache the Events timestamp width.

Live samples were taken at different points in the same match. They identify
where callback time moved. Overall FPS needs a matched replay comparison.

#### 4. Idle cost and input

- [x] **Scouter off-state usage** — Cache the toolbar icon, skip panel work, and
  check the icon position and takeover state at most four times per second
  during steady idle. Only check the minimap for pointer hits on the icon.
- [x] Verify off-state usage in Widget Selector. The idle patch measured
  0.2% CPU and 1k allocations, down from the recent baseline of 0.6% and 45k.
  The earlier baseline was 0.5% and 74k. The toolbar button turned Scouter
  back on, and the local Chat input fix was confirmed in game.
- [x] **Mouse hit testing** — Reject pointer misses outside the last drawn roster,
  Chat, Player Details, Team Armies, Music, Events, and Replay Controls bounds. Keep a live hit test for controls and other panels.
- [x] Compare fixed pointer checks in pregame and early match.
- [x] **Initial minimap placement** — Snapshot the bounds before the first active
  draw and on viewport changes. Move windows under it after dragging while the
  minimap keeps input priority.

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

# Spectator HUD development

## Scouter Standalone

### Which build to install and test

The file in `standalone/` is the compact GitHub download. On stock BAR it
uses native Catching Up, Vote, music, and Player-TV
controls when the native Scouter integration APIs are unavailable. Scouter
bundles the chat editor for attached input, autocomplete and emoji.

The older local compatibility widget bundles more of that behavior in
one file. A LuaUI reload loads whichever file is installed in BAR's data
folder. Record which artifact, game build, and native fallbacks were
active when taking profiler readings. Compare the installed file hash
against the generated download before attaching results to a release.

### Local follow-up — Scouter spectator list

The Scouter header has a Specs button between Erase and Hide. Click it to
replace the roster content with connected spectators, sorted by name; click
again to return to the roster without changing its page or scroll position.
The list uses the same window appearance, resizing and font settings, with a
right-side scrollbar for overflow. Vertical mode uses one list; Horizontal
mode fills down side-by-side columns like the player roster, keeping names
alphabetical. It refreshes when player information changes
and on the existing five-game-second reconciliation while open. Closing Specs
stops spectator-list sampling. The temporary view resets to the roster on reload.
Spectator rows show OpenSkill at the right using the player roster's formatting
and uncertainty/privacy markers. Click a name to follow that spectator's
camera through BAR's camera-lock API; Alt-click uses picture-in-picture and
Ctrl-click uses the normal ignore control. Spectator clicks do not change the
viewed player team. The currently followed spectator has an underline and the
same small camera icon as the player roster; both update immediately when the
follow target changes or following stops. OS changes invalidate the cached list drawing.
Automated assertions cover active-spectator filtering, list updates, ordering,
scrolling and button round trips. In-game visual verification remains pending.

In Team Armies player-comparison mode, the Left picker lists player team slots
in ascending order and the Right picker in descending order. Both use the
standard wheel direction: down advances down the visible list, up moves up.
The currently selected opposite player remains excluded from each picker.
Sorting affects the pickers only; bar calculations and Teams mode are unchanged.

Wrapped chat rows now retain the active text color, including spectator yellow,
team-chat colors, inline color changes and explicit color resets.

### v2.0 Stable Release — December 14, 2026

The single-file widget is labeled v2.0 Stable Release in the Widget Selector.
This build retains the verified shared panel controls, layout and performance
improvements, adds panel-specific Info windows and individual Team Armies bar
switches, and restores BAR's ally-chat colors in Scouter's custom chat window.
Team chat is green for the viewed alliance and peach for other alliances;
colors are recalculated when the viewed alliance changes, including history
and wrapped lines. All-chat and spectator colors retain their existing rules.

Validation: Lua 5.1 compilation, source-to-artifact equality and 28 standalone
regression assertions passed. The full pinned repository suite was unavailable.
In-game visual confirmation of the latest chat fix and bar switches remains
open. Further Armies tug-of-war display changes are a separate follow-up; the
checklist below retains the remaining checks rather than implying completion.

### 1.1 — Performance Overhaul

Scouter reuses unchanged roster drawing, Player Details icons and badges,
visible Chat and Events rows, and shared panel backgrounds. Team Armies batches
its text and reuses label measurements. Replay preset buttons, roster readouts,
and the music background also reuse drawing. The user reports late-game FPS
stayed between 56 and 62 with Scouter both on and off, with no noticeable
difference. Exact scene, speed, duration and profiler timings were not recorded.

The calculation help content and shared Info window live in
`source/panels/help.lua.inc`. Its shared menu-button helpers live in
`source/window.lua.inc`; no additional installation file is required.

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
The standalone Chat window includes its own copy of BAR's editor.
Use `window.lua.inc` at the root of `source/` for behavior shared by multiple
panels. Events, Replay Controls, Team Armies, Player Details, Unit Details,
Chat, and the main Scouter roster use its shared window shell. Music uses the same placement and drag
controls with its compact playback toolbar.
On stock BAR, Team Resign and Catching Up retain their native placement.
Optional placement/drag adapters exist for the branch-specific APIs, but custom
movement is not required or promised for the standalone stock BAR release.
Each panel supplies its own content and layout rules. If you add or move a
fragment, update the ordered list in the build script. The fragments share
locals across file boundaries.

Adjust UI menus group controls from top to bottom: sliders, switches, then
buttons and selection lists. Opacity and Font size occupy the first two rows.
Existing button-style toggles, such as Bold, remain in the button group; the
main roster's switch-style Bold remains with its other switches. Panels without
a control type omit that group. Drawing, tooltips and pointer bounds follow the
same positions. This ordering does not change toolbar order or saved settings.
Title bars use the shared compact scale independently of body font size or
window dimensions. Only Scouter reserves an additional toolbar row when its
readouts cannot fit on one row.
Adjust UI labels and buttons use one shared 12-unit font size. Layout actions
reserve their own rows rather than reducing individual button fonts. The
Army/Eco/BP switch invalidates roster drawing immediately when changed.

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

### Verification status — December 14, 2026

The current local test build is based on `985d8bd98a` plus the uncommitted
Adjust UI, title-bar, readability and roster-toggle fixes. It has been rebuilt
from the source fragments and installed with matching hashes. These local fixes
are not yet part of the GitHub download. The recent movement experiment for
Votes/Catching Up was removed without installation.

User verification establishes visible behavior on the tested setup. Automated
assertions establish the paths exercised by those fixtures; neither substitutes
for a matched performance comparison or an unobserved match event.

#### Addressed and verified

- [x] **Single-file stock BAR installation** — Keep the bundled Chat editor.
  Do not require the branch-only Chat/Info integration APIs or replacement
  native widget files. Native feature fallbacks remain in place.
- [x] **Shared window interactions** — The user reports resizing, buttons and
  displayed information functioning across the windows tested. Do not repeat
  the complete generic drag/resize/button checklist for every panel.
- [x] **Adjust UI ordering** — Sliders first, switches next, buttons/selectors
  last; drawing and pointer bounds follow the revised positions.
- [x] **Compact title bars** — Use shared sizing independent of body font size.
  Only Scouter reserves another row when the readouts require it. The user
  confirmed the larger toolbar text reads better.
- [x] **Adjust UI readability** — Use a shared larger menu font and give layout
  actions enough room. The user confirmed the reported readability issue is
  resolved at the lower resolution used for testing.
- [x] **Army/Eco/BP switch** — Invalidate cached roster drawing immediately.
  Regression assertions pass and the user confirmed the switch now works.
- [x] **Player Details** — The user completed the panel verification pass and
  reported it looks good. General statistics, sections and interactions are
  accepted on that tested setup; this is not independent numerical validation.
- [x] **Team Armies controls implemented** — Teams/Players buttons, paired
  selectors inside Adjust UI, and removal of the extra comparison heading.
- [x] **Individual player comparison implemented** — Compare engine team IDs;
  players sharing control of a team necessarily share those statistics.
- [x] **Votes and Catching Up information** — The user confirmed correct
  information display in previous checks.
- [x] **Votes/Catching Up movement decision** — Leave stock placement and
  behavior alone. Dragging, resizing and custom fixed placement are excluded
  from the stock single-file release checklist. Do not bundle duplicate native
  controllers just to provide movement.
- [x] **Automated local checks** — 27 standalone assertion cases pass, including
  menu geometry and immediate roster-toggle repaint. Lua 5.1 compilation and
  source-to-release assembly checks pass. This is not the full pinned Busted,
  formatting or type-checking suite.

- [x] **Events wheel direction** — Wheel down browses older entries and wheel up
  returns toward newest entries, matching the vertical scrollbar. Regression
  assertions pass; user visual confirmation of this fix remains pending.

#### Remaining release checks

- [ ] **Team Armies tug-of-war display methods** — Review and refine how the
  comparison bars present each metric, including the split, values and lead
  indicators. Agree on the desired changes before implementation and preserve
  the existing team/player and multi-team comparison options.
- [x] **Individual Team Armies bar controls** — Adjust UI has saved switches for
  metal/energy income, cumulative metal/energy production, Army Value, Build
  Power, damage, recent losses, Land, Air, Sea and map control. Hidden rows
  compact the display in both orientations and comparison modes. The existing
  Team bars group button preserves individual choices. Sliders → switches →
  buttons ordering is retained. Standalone assertions cover each switch,
  restored settings, the group button and the all-hidden state; in-game visual
  verification remains pending.
- [x] **Per-panel calculation Info** — Info buttons in Adjust UI open one shared
  explanation window for Scouter, Team Armies, Player Details, Events, Chat,
  Unit Details and Replay Controls. The window supports wrapped text, folding
  section headings, scrolling, dragging, resizing, font/opacity/Bold controls,
  and Close. Opening it closes the source Adjust UI menu. Its text documents
  calculation differences, units, shares, markers, refresh periods and visibility
  limits; content wrapping is cached and closed help performs no panel work.
- [ ] **Info window visual check** — Open each panel's topic, check readability
  and wrapping at small/large fonts, scroll/fold sections, resize/drag, and Close.
  Confirm each button opens the correct topic without changing source settings.
- [ ] **Takeover and restoration** — Check on/off/on with the current local
  artifact. Confirm stock panels return, Chat accepts input, and Scouter resumes
  without duplicate panels or messages. Earlier results do not certify the
  final artifact after later changes.
- [ ] **Match events** — Observe lab starts/completions, commander death,
  self-destruct/resurrection, and first geo/fusion/AFUS milestones when they
  naturally occur. Reload mid-match and verify no duplicate or lost history.
- [ ] **Multi-team edge cases** — Check stacked shares, team/player pairs,
  dropdown choices, recent losses and eliminated-alliance ordering in an actual
  multi-alliance match. General window checks do not establish these cases.
- [ ] **Native feature actions** — Confirm music playback/faders and camera
  following on stock BAR; exercise Replay Controls in a replay. Only test the
  features Scouter exposes on that game build. Stock fallback is acceptable.
- [ ] **Persistence and transfer** — Reload and change resolutions; verify saved
  settings and layouts. Export/import layouts and check custom defaults. At least
  spot-check the 1366x768, 1920x1080 and 3440x1440 layouts; lower-resolution UI
  readability has user confirmation, but all presets are not certified yet.
- [ ] **Clean installation** — Test the exact single downloadable file in stock
  BAR without branch-specific native files or old Scouter overrides.
- [ ] **Package the local fixes** — Review and commit the source, regression
  fixtures and rebuilt artifact together, then verify the installed/downloaded
  copy against that commit. Do not commit or push without user authorization.

#### Performance — late-game user check passed

- [x] Implement cached roster rows, visible Chat/Events rows, Player Details
  graphics, Team Armies bars, shared backgrounds and idle-state reductions.
  Historical measurements and their limitations are retained below.
- [x] Add `/scouterprofile` reporting for draw/hit paths and Update/GameFrame
  totals, peaks and slow-call spacing.
- [x] **Late-game on/off FPS check** — On December 14 the user reported both
  Scouter-on and Scouter-off FPS stayed between 56 and 62, with no noticeable
  difference. This passes the practical late-game FPS sanity check on that
  tested setup. Exact scene, playback speed, duration and frame-time/profiler
  samples were not recorded; the result does not establish zero overhead or
  a precise percentage difference.
- [ ] **Optional detailed benchmark** — If more precise evidence is needed,
  hold replay time, speed, camera, resolution and panel arrangement consistent
  for an on/off/on capture with FPS/frame times and profiler output. No further
  optimization is required solely on the basis of the older FPS report.
- [ ] **Conditional spike follow-up** — If the previously reported CPU/allocation
  cycles remain visible, capture them with the current artifact. Earlier
  screenshots do not establish a current regression, and allocation throughput
  alone is not proof of a memory leak.
- [ ] **Optional live pointer profile** — Include natural pointer movement across
  panels in any detailed capture; fixed probes do not cover all hit-test behavior.

#### Optional follow-ups, not release blockers

- [ ] Team Armies wrapping improvements for unusually large horizontal layouts,
  if real matches show content cannot be reached through the existing scrolling.
- [ ] Additional team-affiliation/shared-control labeling in player comparisons.
- [ ] More source consolidation only where measured duplication warrants it.
  Do not trade away stock BAR compatibility or verified behavior for file size.
- [ ] Further performance changes only after identifying a remaining bottleneck.
- [ ] Spec Chatter predictions and reactions.
- [ ] Golden Cow leader icons in the Scouter roster; Cow Farmer remains separate.

### Completed code compaction

- [x] **Music** — Keep BAR's playlists and playback running behind Scouter's
  toolbar. The native toolbar resumes when Scouter releases it.
- [x] **Player-TV** — BAR owns tracking and camera settings. Scouter renders
  Player View, Player Camera, and TV using the toolbar API in
  `luaui/Widgets/camera_player_tv.lua`. Older BAR builds retain the native
  Player-TV controls.
- [x] **Catching Up** — BAR owns catch-up tracking and drawing. Stock BAR keeps
  its native window and placement. The development-branch adapter remains
  optional and is not required for release.
- [x] **Vote interface** — BAR owns Team Resign and other vote state, drawing,
  and buttons. Stock BAR keeps its native window and placement. The branch-only
  placement/drag adapter is optional; custom movement is out of scope.
- [x] **Chat** — Scouter bundles BAR's editor, autocomplete and emoji in its
  resizable Chat window with timestamps and scrolling. Blur stays off.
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

---
name: scouter-widget-development
description: Develop, refactor, profile, or install the Scouter Spectator LuaUI widget for Beyond All Reason. Use for widget-only changes, code compaction, shared window behavior, and in-game performance verification.
---

# Scouter Spectator Widget Development

## Test the deployable artifact

- Use the exact widget intended for deployment in normal local play and
  verification. Before interpreting a live result, compare the installed file's
  hash with the generated or published artifact and confirm BAR loaded it.
  For a published build, record the branch and commit or GitHub blob SHA.
- Verify the supporting BAR game build and native APIs too. Test the deployed
  file on its supported stock BAR build and with the matching branch source
  for branch-only integrations. Record which native fallbacks were active.
  A log entry confirms loading. Visual behavior, input, and performance each
  need evidence from their own checks.
- Flag a mismatch as soon as it is found. Explain the installed and intended
  builds, why they differ, which features or fallbacks differ, and which test
  results still apply. Include the resolution plan and any user decision that
  affects it. Repeat the distinction in the handoff so it is visible later.
- If testing the deployed artifact is blocked, report the exact blocker and
  leave verification open. A legacy copy, local-only port, or diagnostic build
  can isolate an issue, but its results do not verify the deployed artifact.
  Keep a verified recovery copy before changing the installed file.

## Scope and ownership

- Treat Scouter as an unsynced LuaUI widget running inside BAR and Recoil. Full game source is useful for understanding the native interface. The task and available runtime determine which files and APIs can change.
- Check which game build the user actually runs. A repository widget and the installed user widget can have different implementations. A single-file download can still rely on native APIs that exist only on the development branch.
- Prefer a supported BAR API through `WG` or Spring for features BAR already owns. Good examples are music playback, Player-TV camera tracking, catch-up progress, votes, chat, marker clearing, and unit cards. Reuse the native feature whenever the required API exists. Let the native UI handle the feature when the API is unavailable, or preserve a proven compatibility path in the installed version.
- Keep ownership explicit. Scouter owns panel appearance, placement, input hit areas, and layout preferences. The native widget should retain its feature state and actions where possible. Check initialization order, optional API availability, and what happens on disable and LuaUI reload. Release text ownership, placement providers, call-in hooks, and display lists when their owner exits.

## Keep the source approachable

- Edit the fragments in `tools/spectator_hud/source/`. Use `window.lua.inc` for shared window geometry, drawing, and pointer behavior. Put panel-specific content in `panels/`, calculations in `model/`, resolution profiles in `layout/`, and takeover and dispatch in `runtime/`.
- Share the window shell first, then migrate one panel at a time. Keep actual differences in the panel. Share rectangle calculations between drawing and hit testing so resize, orientation, and dropdowns use the same coordinates. Keep related Adjust UI controls together. Add settings only to windows in scope.
- Split by responsibility and keep large files navigable. Inspect the diff and source-file line counts for new duplication. Track the generated download size separately from the size of any one source file. Compact code through reuse and clearer ownership. Keep readable names and useful comments.
- Compose existing helpers and put related state in small tables when it reduces captured variables. Lua 5.1 permits 60 upvalues per function and 200 active locals per function. The fragments share scope when assembled, so check the generated widget against a Lua 5.1-compatible compiler or the actual engine whenever possible.
- Preserve saved config keys, custom defaults, exact-resolution overrides, and both layout modes. For rearrangements and refactors, check the old interaction paths, including scrolling, mouse capture, text editing, snapping, and native restoration. Keep blur off where Scouter excludes it.

## Scouter window style

- Reuse the shared FlowUI-based shell and the existing panel hierarchy. Use the
  dark, translucent panel body and compact title bar with the title at left
  and Hide/Show and Adjust UI at right. Match header and button scaling
  across panels at the same height, using the shared compact toolbar scale
  independently of content font size. Only Scouter may reserve a second toolbar
  row when needed. Keep the title bar visible when body
  opacity reaches zero, and keep background blur off.
- Scale text, toolbar controls, and functional icons with the window. Check
  compact and wide sizes, including both orientations where supported. Keep
  horizontal scrollbars at the bottom and vertical scrollbars at the right.
  Use the shared drag and resize behavior, including both lower grips where
  resizing is supported, existing snapping, and initial minimap clearance.
- Group controls by type in Adjust UI. Keep Opacity and Font size together,
  and place related toggles and action buttons together. Use the shared
  10–24 font range, bold by default, and reserve space for dropdowns inside
  their parent popup. Preserve each resolution’s layout and display settings.
  Keep compact toolbars such as Music and timer overlays lean.
- Use white for dense labels and values. Use player or category color for
  identity, swatches, and the graphics that encode values. Keep duration or
  count text legible over fills. Match team selector swatches to their bar
  colors, and use labels as well so color is not the only identifier.


## Reduce work before dropping graphics

- Measure individual call-ins and panels before changing refresh cadence. `DrawScreen`, `IsAbove`, `Update`, and `GameFrame` have different causes. Look at both time and allocation rate. An allocation rate is throughput, so a higher reading alone does not establish memory growth.
- Cache stable draw output, text widths, and visible icon or badge data. Rebuild on a displayed value, font, geometry, or style change. Keep hover, selection, scrolling, and click targets current when replaying cached graphics. Batch labels within a panel and reuse temporary tables in hot paths where ownership is clear. Release cached GL lists on invalidation and shutdown.
- Reject pointer misses using the last drawn bounds before computing layout or querying a live API. Keep priority-sensitive hit checks for controls and the minimap. Read minimap placement when first drawing and when viewport changes require it, consistent with the current panel behavior.
- Separate data sampling from drawing. Prefer existing events for exact changes
  and keep periodic scans as reconciliation for data the events cannot cover.
  Track what changed and reuse the previous snapshot or display list when the
  visible result is identical. Compare rendered values for placeholders like
  `?` and `Observing` so changes behind them do not invalidate the roster.
- Inspect repeated `GetAllUnits`, `GetTeamUnits`, factory-queue reads, sorting,
  string formatting, and width measurement before adjusting a timer. Share a
  scan only when the consumers need the same visibility, data, and cadence.
  If timers align, measure peak work and consider staggering independent scans
  or spreading a scan over frames. Preserve the sampling windows and visibility
  semantics used for Focus, army losses, and match events.
- Put invalidation on layout, visibility, and actual data changes where
  possible. Keep closed controls and hidden content out of drawing work.
  Before pausing a hidden panel’s updates, check whether other panels use its
  data or whether it must keep tracking history. Separate live overlays from
  cached static rows so hover and camera indicators respond immediately.
- In the icon-off state, skip panel work, cache the icon, and keep lightweight checks for reactivation and placement. Verify the icon can switch the native UI back to Scouter. Avoid putting slow idle polling on the click path.
- For rhythmic spikes, capture low and high Widget Selector **Show data** with the same camera and pointer position. Compare the callback breakdown with `/scouterprofile` and the timers in the build being tested. The roster has a five-game-second scan, Team Armies has a five-second refresh, and Player Details has a half-second poll. These are leads. Use timing evidence to attribute the spike.
- Keep full graphics during optimization unless the user asks for a lower-detail mode. For overall FPS, compare on, off, and on again at the same replay time, speed, camera position, and visible panels. Distinguish profiled draw cost, allocation rate, and game FPS in results.

## Performance review thresholds

Flag a plan before implementation if it adds an every-frame or repeated
pointer-path unit scan, queue read, text measurement, allocation loop, or
layout rebuild. Also flag a faster sampling cadence, background panel work
while Scouter is off, or a feature whose cost scales with every unit,
player, or team when only visible results are needed. Briefly name the
hot path, the expected cost, and how to measure or contain it.

Use these provisional review thresholds for a repeatable before/after
comparison on the same setup. Flag the result if any threshold is crossed.

| Metric | Flag a sustained or reproducible increase |
| --- | --- |
| Scouter draw time | At least 0.5 ms/frame, or at least 10% and 0.2 ms/frame |
| Update or GameFrame spikes | At least 1 ms of additional peak callback time at a recurring refresh |
| Scouter allocation rate | At least 25% and 100 kB/s higher during comparable use |
| Overall frame rate | At least 5% lower in a matched replay segment |
| Scouter switched off | At least 0.2 percentage points more Widget Selector time share, or 10 kB/s more allocations |

- Compare at the same resolution, UI scale, camera, playback speed, match
  segment, visible panels, and pointer state. Let the profiler settle and
  sample across several refresh cycles. Use frame times or callback peaks
  to catch repeated hitches that a mean can hide. At 60 FPS a frame has
  about 16.7 ms for the entire game.
- Treat the numbers as review triggers. If a feature exceeds one, explain
  the tradeoff and the measured cost, then offer a way to reduce it while
  keeping the requested behavior. If the live comparison is unavailable,
  record the risk and leave the measurement open.


## Build, install, and verify

- Preserve the single Lua download at `tools/spectator_hud/standalone/gui_scouter_spectator.lua`. When moving source without changing behavior, make a backup and compare the assembly byte for byte before refactoring.
- Build with `node tools/spectator_hud/build_standalone.cjs tools/spectator_hud/standalone/gui_scouter_spectator.lua`. Re-run with `--check` before the output path. Run the relevant repo checks and focused regressions. A newer Lua syntax check does not certify Recoil compatibility.
- For authorized local installation, inspect the installed copy, back it up, and stage and validate the compatible build or the smallest patch against that copy. Preserve unrelated local fixes. Verify the installed file matches the staged file. Use the workspace's current authorization for writes outside the repo.
- Verify the behavior in BAR after `/luaui reload` when the appropriate scenario is available. If the game view stops updating, separate log evidence from visual evidence and leave the visual check open. A mock vote can verify command routing without casting a real match vote.
- Keep completed work and remaining live checks in the [Scouter development checklist](../../README.md). Keep the skill focused on repeatable lessons.

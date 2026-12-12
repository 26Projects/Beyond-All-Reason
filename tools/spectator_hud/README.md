# Spectator HUD development

## Scouter Standalone

The source for the standalone widget is
[`standalone/gui_scouter_spectator.lua`](standalone/gui_scouter_spectator.lua).
Node.js packages it as a single Lua file with no package dependencies. From the
repository root, build it into an existing folder:

```sh
node tools/spectator_hud/build_standalone.cjs "<BAR data>/LuaUI/widgets/gui_scouter_spectator.lua"
```

Add `--check` before the output path to verify that a copy matches the source.
Run `/luaui reload` in BAR after installing the widget and enable
**Scouter_Spectator** in the Widget Selector.

- Use **Scouter → Adjust UI → Windows** to hide or restore individual windows.
  The main Scouter header stays accessible when collapsed.
- **Export Layouts** writes or replaces `LuaUI/Config/scouter-layouts.json` in
  the BAR data folder. It includes saved resolution layouts and custom defaults,
  including the current arrangement.
- To transfer profiles, copy the JSON file into the same folder on the target
  installation and click **Import Layouts** in **Adjust UI**. Imported entries
  replace matching resolution entries. Other profiles are kept, and a profile
  for the current resolution is applied immediately.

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

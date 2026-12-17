# Source and license notices

## Widget code

The widget, catalog, image helper, and executable Lua code are licensed under **GPL-2.0-or-later**. Traced artwork coordinates retain the source artwork licenses described below. The full GNU GPL v2 text is included in `LICENSES/GPL-2.0-or-later.txt`; the SPDX identifier permits version 2 or a later version.

The command/message lists and original ring interaction derive from Errrrrrr / zxbc's Ping Wheel, maintained at [SSJGabraham/Ping-Wheel](https://github.com/SSJGabraham/Ping-Wheel). Emoji integration and configuration: 26Projects. The standalone texture helper preserves BAR's chat emoji inset of 0.01 without replacing the game's chat module.

## Emoji artwork

The 39 standard emoji images are **Twemoji** artwork, copyright Twitter, Inc. and other contributors, licensed under **CC BY 4.0**. Some were obtained through BAR's Twemoji image catalog and others from Twemoji v14.0.2. Images are unmodified. Source: [twitter/twemoji](https://github.com/twitter/twemoji), [v14.0.2 PNG assets](https://github.com/twitter/twemoji/tree/v14.0.2/assets/72x72). Full terms: `LICENSES/CC-BY-4.0.txt` and [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

All files below are in `LuaUI/Images/emoji_wheel/`:

- `skull.png`: Twemoji `1f480.png`.
- `moai.png`: Twemoji `1f5ff.png`.
- `clown.png`: Twemoji `1f921.png`.
- `sob.png`: Twemoji `1f62d.png`.
- `joy.png`: Twemoji `1f602.png`.
- `triumph.png`: Twemoji `1f624.png`.
- `hot_face.png`: Twemoji `1f975.png`.
- `billed_cap.png`: Twemoji `1f9e2.png`.
- `fire.png`: Twemoji `1f525.png`.
- `100.png`: Twemoji `1f4af.png`.
- `eyes.png`: Twemoji `1f440.png`.
- `pray.png`: Twemoji `1f64f.png`.
- `shushing.png`: Twemoji `1f92b.png`.
- `exploding_head.png`: Twemoji `1f92f.png`.
- `cool.png`: Twemoji `1f60e.png`.
- `smirk.png`: Twemoji `1f60f.png`.
- `flushed.png`: Twemoji `1f633.png`.
- `rofl.png`: Twemoji `1f923.png`.
- `raised_eyebrow.png`: Twemoji `1f928.png`.
- `thinking.png`: Twemoji `1f914.png`.
- `neutral_face.png`: Twemoji `1f610.png`.
- `grimacing.png`: Twemoji `1f62c.png`.
- `dizzy_face.png`: Twemoji `1f635.png`.
- `poop.png`: Twemoji `1f4a9.png`.
- `peeking_face.png`: Twemoji `1fae3.png`.
- `smiling_devil.png`: Twemoji `1f608.png`.
- `zany_face.png`: Twemoji `1f92a.png`.
- `eye.png`: Twemoji `1f441.png`.
- `sweat_smile.png`: Twemoji `1f605.png`.
- `fist.png`: Twemoji `1f44a.png`.
- `goat.png`: Twemoji `1f410.png`.
- `wastebasket.png`: Twemoji `1f5d1.png`.
- `gg.png`: Twemoji `1f91d.png`.
- `popcorn.png`: Twemoji `1f37f.png`.
- `pensive.png`: Twemoji `1f614.png`.
- `gorilla.png`: Twemoji `1f98d.png`.
- `racing_car.png`: Twemoji `1f3ce.png` (racing car, with the emoji presentation selector in its map label).
- `bone.png`: Twemoji `1f9b4.png`.
- `angry.png`: Twemoji `1f620.png`, copied from BAR's Twemoji catalog.

## BAR award artwork

These four images are **icexuick's** original BAR award artwork. BAR's `luarules/images/LICENSE_MANIFEST.md` records **LicenseRef-BAR-CLA-1.0** for each. Its complete text is included in `LICENSES/LicenseRef-BAR-CLA-1.0.txt`. These assets are for BAR and derivative BAR projects; this package is a BAR widget, not a general-purpose asset pack. Original images are unmodified; transparent margins are excluded only through texture coordinates when drawn.

| Packaged file | BAR source file |
| --- | --- |
| `golden_cow.png` | `LuaRules/Images/cow.png` |
| `golden_fusion.png` | `LuaRules/Images/fuscup.png` |
| `golden_bull.png` | `LuaRules/Images/bullcup.png` |
| `golden_commander.png` | `LuaRules/Images/comwreath.png` |

BAR source: [Beyond-All-Reason](https://github.com/beyond-all-reason/Beyond-All-Reason), [asset license manifest](https://github.com/beyond-all-reason/Beyond-All-Reason/blob/master/luarules/images/LICENSE_MANIFEST.md).

## BAR unit portraits

The following unmodified DDS portraits are copied from BAR's `unitpics/` directory. Author and license metadata match its `LICENSE_MANIFEST.md`:

| Packaged file | Source | Contributor | Recorded license |
| --- | --- | --- | --- |
| `bar_solar.dds` | `unitpics/armsolar.dds` | Cremuss | CC-BY-SA-4.0 |
| `bar_wind.dds` | `unitpics/armwin.dds` | Cremuss | CC-BY-SA-4.0 |
| `bar_afus.dds` | `unitpics/armafus.dds` | Cremuss | CC-BY-SA-4.0 |
| `bar_blitz.dds` | `unitpics/armflash.dds` | Beherith | LicenseRef-BAR-CLA-1.0 |
| `bar_grunt.dds` | `unitpics/corak.dds` | Mr Bob | awaiting license in the source manifest |

CC-BY-SA-4.0 terms are included in `LICENSES/CC-BY-SA-4.0.txt`. BAR-specific artwork remains for use within BAR and BAR-derived projects. The Grunt's source license status is preserved here rather than relabeled as CC or GPL.

## Traced drawing artwork

`LuaUI/Include/emoji_wheel_traces.lua` contains simplified outlines and highlight contours derived from the nine BAR images listed above, with manually corrected unit silhouettes where automatic segmentation loses detail. These coordinate drawings retain their respective source artwork licenses and credits; they are not all relicensed under the widget's code license. The contour-generation program itself is GPL-2.0-or-later. Preview strokes are shown in gold for contrast; in-game strokes use normal player/team map-drawing colors.

## Ring texture

`LuaUI/Images/emoji_wheel/ping_ring.dds` is an unmodified copy of BAR's `LuaUI/Images/enemyspotter.dds`. BAR's `luaui/images/LICENSE_MANIFEST.md` records **CC0-1.0**, contributor **public domain**. Full terms are in `LICENSES/CC0-1.0.txt`.

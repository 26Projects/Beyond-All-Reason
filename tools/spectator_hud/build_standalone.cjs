const fs = require("node:fs");
const path = require("node:path");

// Some fragments begin inside an existing factory and use locals from earlier fragments.
// Keep the order explicit and join the raw buffers so scope, line endings, and line numbers survive.
const sourceFiles = [
	// Widget metadata, common window controls, and calculations used by the roster.
	"widget.lua.inc",
	"window.lua.inc",
	"model/focus.lua.inc",
	"model/team_metrics.lua.inc",
	"panels/roster/state.lua.inc",
	"panels/roster/layout.lua.inc",
	"panels/roster/draw_and_input.lua.inc",
	"panels/toolbar_readouts.lua.inc",
	"panels/catch_up.lua.inc",
	"panels/music_window.lua.inc",
	"panels/player_camera.lua.inc",
	"panels/clear_markers.lua.inc",
	// Unit Details draws a compact card inside the shared shell.
	"panels/unit_details/card.lua.inc",
	"panels/unit_details/window.lua.inc",
	// The standalone release includes BAR's chat editor in the Scouter shell.
	"panels/chat/window.lua.inc",
	// Scouter-specific panels and their shared army graphics.
	"panels/toolbar_indicators.lua.inc",
	"model/player_details.lua.inc",
	"panels/army_graphics.lua.inc",
	"panels/team_armies.lua.inc",
	"panels/player_details.lua.inc",
	"panels/events.lua.inc",
	"panels/replay_controls.lua.inc",
	"panels/votes.lua.inc",
	"panels/help.lua.inc",
	// Profiles and takeover code run after all panel factories are defined.
	"runtime/components.lua.inc",
	"layout/defaults.lua.inc",
	"layout/profiles.lua.inc",
	"layout/transfer.lua.inc",
	"panels/team_metric_icons.lua.inc",
	"runtime/lifecycle.lua.inc",
	"runtime/toolbar.lua.inc",
	"runtime/dispatch.lua.inc",
];

const args = process.argv.slice(2);
const check = args[0] === "--check";
const [output] = check ? args.slice(1) : args;

if (!output || args.length !== (check ? 2 : 1)) {
	console.error("Usage: node tools/spectator_hud/build_standalone.cjs [--check] <output.lua>");
	process.exit(2);
}

try {
	const source = Buffer.concat(sourceFiles.map((file) => fs.readFileSync(path.join(__dirname, "source", file))));
	if (check) {
		// Checking a release or installed widget must leave that copy untouched.
		if (!source.equals(fs.readFileSync(output))) {
			throw new Error(`Standalone widget differs from source: ${output}`);
		}
	} else {
		fs.writeFileSync(output, source);
	}
} catch (error) {
	console.error(error.message);
	process.exitCode = 1;
}

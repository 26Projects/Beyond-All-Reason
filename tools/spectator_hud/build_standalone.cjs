const fs = require("node:fs");
const path = require("node:path");

const args = process.argv.slice(2);
const check = args[0] === "--check";
const [output] = check ? args.slice(1) : args;

if (!output || args.length !== (check ? 2 : 1)) {
	console.error("Usage: node tools/spectator_hud/build_standalone.cjs [--check] <output.lua>");
	process.exit(2);
}

try {
	const source = fs.readFileSync(path.join(__dirname, "standalone", "gui_scouter_spectator.lua"));
	if (check) {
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

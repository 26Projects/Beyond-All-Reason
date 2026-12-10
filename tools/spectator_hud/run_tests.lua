local specs = {
	"spec/luaui/Widgets/gui_scouter_spec.lua",
	"spec/luaui/Widgets/gui_award_tracker_spec.lua",
	"spec/luaui/Include/scouter_team_bars_spec.lua",
}

local passed = 0
local environment = setmetatable({
	describe = function(name, run)
		print(name)
		run()
	end,
	it = function(name, run)
		run()
		passed = passed + 1
		print("  PASS: " .. name)
	end,
}, { __index = _G })

for _, path in ipairs(specs) do
	local chunk = assert(loadfile(path))
	setfenv(chunk, environment)()
end

print(string.format("Passed %d spectator HUD fixture suites", passed))

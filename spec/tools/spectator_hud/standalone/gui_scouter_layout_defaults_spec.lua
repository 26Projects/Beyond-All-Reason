describe("Scouter layout defaults", function()
	it("fills missing panels from the closest preset while preserving saved preferences", function()
		local root = "tools/spectator_hud/source/layout/"
		local savedEvents = { x = 0.25, y = 0.65, width = 410, height = 210, hidden = true }
		local saved = { events = savedEvents, fontSizes = { events = 18 }, hiddenWindows = { music = true } }
		local applied = {}
		local env = setmetatable({
			S = { componentOrder = { "events", "teamArmy" }, children = {} },
			Spring = { GetConfigFloat = function() return 0.95 end },
		}, { __index = _G })
		for _, key in ipairs(env.S.componentOrder) do
			env.S.children[key] = {
				GetConfigData = function() return {} end,
				SetConfigData = function(_, config) applied[key] = config end,
			}
		end
		for _, name in ipairs({ "defaults", "profiles" }) do
			local file = assert(io.open(root .. name .. ".lua.inc", "rb"))
			local source = file:read("*a")
			file:close()
			local chunk = loadstring and setfenv(assert(loadstring(source)), env)
				or assert(load(source, name, "t", env))
			chunk()
		end
		local width, height = 1918, 1048
		local preset = env.S.defaultLayout(width, height)
		assert.equals(1920, preset.width)
		local expected = env.S.builtInLayout(preset, width, height, 0.95).teamArmy
		env.S.applyResolutionLayout(width, height, saved, true, true)
		assert.equals(expected.x, applied.teamArmy.x)
		assert.equals(expected.width, applied.teamArmy.width)
		assert.equals(expected.vertical, applied.teamArmy.vertical)
		assert.equals(savedEvents.width, applied.events.width)
		assert.is_true(applied.events.hidden)
		assert.equals(18, env.S.manualFontSizes.events)
		assert.is_true(env.S.hiddenWindows.music)
		assert.is_nil(saved.teamArmy)
	end)
end)

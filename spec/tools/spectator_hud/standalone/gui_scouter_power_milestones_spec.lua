local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter power milestones", function()
	it("announces each completed power type once per player and skips existing plants", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local definitions = assert(source:match("(S%.model = .-)S%.bars ="))
		local tracker = assert(source:match("(local function insertHistory.-)local function sample"))
		local history, units = {}, {}
		local teams = { { name = "Alpha" }, { name = "Bravo" }, { name = "Charlie" } }
		local function unit(name, geothermal)
			return { name = name, energyMake = 300, metalCost = 100, energyCost = 0, weapons = {},
				customParams = { geothermal = geothermal, unitgroup = "energy" } }
		end
		local env = setmetatable({
			S = {},
			UnitDefs = { unit("armgeo", 1), unit("coruwfus"), unit("legafus") },
			Spring = {
				GetUnitTeam = function(id) return units[id].team end,
				GetUnitDefID = function(id) return units[id].def end,
				GetUnitHealth = function(id) return 100, nil, nil, nil, units[id].progress end,
				GetGameFrame = function() return 300 end,
			},
			fullTeam = function() return true end,
			rowLayout = {},
			history = history,
			state = { units = {}, teams = teams },
			model = { observe = function()
				return nil, nil
			end },
			BAR = { I18N = function(key, data) return key .. ": " .. data.player end },
		}, { __index = _G })
		local code = table.concat({ definitions, tracker, "return observe" }, string.char(10))
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		local observe = chunk()
		env.definitions = env.S.model.definitions(env.UnitDefs, {})
		local function seen(id, def, team, progress, baseline, reason)
			units[id] = { def = def, team = team, progress = progress }
			assert.is_true(observe(id, baseline, reason))
		end
		seen(1, 1, 1, 0.99, false, "created")
		assert.equals(0, #history)
		seen(1, 1, 1, 1, false, "finished")
		seen(2, 1, 1, 1, false, "finished")
		seen(3, 2, 1, 1, false, "finished")
		seen(4, 3, 1, 1, false, "finished")
		seen(5, 1, 2, 1, false, "finished")
		seen(6, 3, 3, 1, true, "spotted")
		seen(7, 3, 3, 1, false, "finished")
		assert.equals(4, #history)
		assert.equals("ui.scouter.first_geo: Alpha", history[1].message)
		assert.equals("ui.scouter.first_fusion: Alpha", history[2].message)
		assert.equals("ui.scouter.first_afus: Alpha", history[3].message)
		assert.equals("ui.scouter.first_geo: Bravo", history[4].message)
	end)
end)

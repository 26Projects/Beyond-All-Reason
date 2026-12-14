local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter power milestones", function()
	it("announces each completed power type once per player and skips existing plants", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local definitions = assert(source:match("(S%.model = .-)S%.bars ="))
		local tracker = assert(source:match("(local function insertHistory.-)local function sample"))
		local history, units = {}, {}
		local teams = { { name = "Alpha%1" }, { name = "Bravo" }, { name = "Charlie" } }
		local function unit(name, geothermal)
			return { name = name, humanName = name, energyMake = 300, metalCost = 100, energyCost = 0, weapons = {},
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
			BAR = { I18N = function(key, data) return data.default end },
		}, { __index = _G })
		local code = table.concat({ definitions, tracker, "return observe, insertHistory" }, string.char(10))
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		local observe, insertHistory = chunk()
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
		assert.equals("Alpha%1 brought their first geothermal plant online (armgeo)", history[1].message)
		assert.equals("Alpha%1 brought their first fusion reactor online (coruwfus)", history[2].message)
		assert.equals("Alpha%1 brought their first advanced fusion reactor online (legafus)", history[3].message)
		assert.equals("Bravo brought their first geothermal plant online (armgeo)", history[4].message)

		local colorCode = assert(source:match("(local powerColors = .-)local function headerMetrics"))
		local colors = {}
		env.unpack = unpack or table.unpack
		env.font = {
			SetTextColor = function(_, r, g, b) colors[#colors + 1] = string.format("%.2f %.2f %.2f", r, g, b) end,
		}
		colorCode = colorCode .. "return eventColor"
		local colorChunk = loadstring and setfenv(assert(loadstring(colorCode)), env)
			or assert(load(colorCode, path, "t", env))
		local paintColor = colorChunk()
		for _, event in ipairs(history) do
			paintColor(event)
		end
		assert.equals(colors[1], colors[4])
		assert.is_true(colors[1] ~= colors[2] and colors[1] ~= colors[3] and colors[2] ~= colors[3])
		insertHistory({ team = 1, frame = 301, kind = "power_milestone", message = "%{player} brought their first fusion reactor online" })
		assert.equals("Alpha%1 brought their first fusion reactor online", history[5].message)
	end)
end)

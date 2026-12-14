local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter player comparison", function()
	it("compares individual engine teams even when they share an alliance", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local bars = assert(source:match("(S%.bars = .-end%)%(%))"))
		local players = assert(source:match("(S%.playerModel = .-end%)%(%))"))
		local env = setmetatable({ S = {} }, { __index = _G })
		local code = bars .. "\n" .. players
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local spring = {
			GetSpectatingState = function() return true, true end,
			GetGaiaTeamID = function() return 99 end,
			GetTeamList = function() return { 1, 2, 3, 99 } end,
			GetTeamInfo = function(team)
				return team, team, false, false, "", team == 3 and 1 or 0
			end,
			GetTeamUnits = function(team) return { team } end,
			GetTeamResources = function(team) return 0, 0, 0, team * 10 end,
			GetTeamResourceStats = function(team) return 0, team * 100 end,
			GetTeamStatsHistory = function(team, first)
				if first then return { { damageDealt = team * 1000 } } end
				return 1
			end,
			GetAllUnits = function() return { 1, 2, 3 } end,
			GetUnitTeam = function(unit) return unit end,
			GetUnitDefID = function(unit) return unit end,
			GetUnitHealth = function() return 100, 100, 0, 0, 1 end,
			GetUnitPosition = function(unit) return (unit - 1) * 1024, 0, 0 end,
			GetUnitIsCloaked = function() return false end,
		}
		local definitions = {}
		for id = 1, 3 do
			definitions[id] = { metal = id * 100, army = true, buildPower = id, territoryPower = 10,
				armyDomain = "Land", armyCost = id * 100 }
		end
		local teams = env.S.bars.collect(spring, definitions, true, 4096, 1024)
		local playersBars = env.S.bars.collect(spring, definitions, true, 4096, 1024, true)
		assert.equals(2, #teams)
		assert.equals(30, teams[1].values.metalIncome)
		assert.equals(50, teams[1].values.mapControl)
		assert.equals(3, #playersBars)
		assert.equals(10, playersBars[1].values.metalIncome)
		assert.equals(20, playersBars[2].values.metalIncome)
		assert.equals(2000, playersBars[2].values.damageDealt)
		assert.equals(25, playersBars[2].values.mapControl)
		local armies = env.S.playerModel.teamArmies(spring, definitions, true)
		assert.equals(100, armies[1].army.Land.value)
		assert.equals(200, armies[2].army.Land.value)
	end)
end)

describe("Scouter Player Details unit grid", function()
	it("excludes commander effigies and decorations from icons and the total", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local code = assert(source:match("(S%.playerModel = .-end%)%(%))"))
		local env = setmetatable({ S = {} }, { __index = _G })
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()

		local model = env.S.playerModel
		local definitions = model.definitions({
			{ name = "legcomlvl2", customParams = { effigy = "comeffigylvl1" } },
			{ name = "comeffigylvl1", customParams = { iseffigy = "1" } },
			{ name = "decoration", customParams = { decoration = "1" } },
		})
		local player = model.collect({
			GetSpectatingState = function() return true, true end,
			GetTeamInfo = function() return 1 end,
			GetMyAllyTeamID = function() return 0 end,
			GetTeamResources = function() return 0, 0, 0, 0 end,
			GetTeamUnits = function() return { 1, 2, 3 } end,
			GetUnitDefID = function(unit) return unit end,
			GetUnitResources = function() return 0, 0, 0 end,
		}, definitions, 1)
		assert.equals(1, player.totalUnits)
		assert.equals(1, #player.units)
		assert.equals("legcomlvl2", player.units[1].name)
	end)
end)

describe("Scouter Player Details summary colors", function()
	it("draws white values with the player and Focus markers immediately before them", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local code = assert(source:match("(local function drawValueMarker.-)function widget:DrawScreen"))
		local texts, markers, color = {}, {}, nil
		local function noop() end
		local entry = { name = "Arming", duration = "0:15", color = { 0.9, 0.3, 0.1 } }
		local env = setmetatable({
			panel = { scale = 1, left = 0, right = 440, summaryWidth = 440, offset = 0, fontSize = 11, bodyBottom = 0 },
			rows = {},
			gl = {
				Texture = noop,
				Color = function(red, green, blue) color = { red, green, blue } end,
				Rect = function(left, _, right) markers[#markers + 1] = { right = right, color = color } end,
			},
			text = function(value, x, _, size, align, white)
				texts[value] = { left = align == "or" and x - #value * size / 2 or x, white = white }
			end,
			measuredWidth = function(value) return #value / 2 end,
			drawFocusFill = noop,
			finishPlayerHits = noop,
		}, { __index = _G })
		code = code .. "return drawSummary"
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		local drawSummary = chunk()
		for _, kind in ipairs({ "focusState", "focusList" }) do
			env.rows = {
				{ kind = "summaryStats", y = 0, height = 24, values = { { "M/s ", "120" } } },
				{ kind = kind, y = 24, height = 18, name = entry.name, duration = entry.duration,
					color = entry.color, columns = 1, entries = { entry } },
			}
			markers = {}
			drawSummary(100, 0.1, 0.2, 0.8)
			assert.is_true(texts["M/s "].white and texts["120"].white and texts["0:15"].white)
			assert.equals(2, #markers)
			assert.equals(0.8, markers[1].color[3])
			assert.equals(0.9, markers[2].color[1])
			assert.is_true(markers[1].right < texts["120"].left)
			assert.is_true(markers[2].right < texts["0:15"].left)
		end
	end)
end)

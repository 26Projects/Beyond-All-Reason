describe("Scouter team comparisons", function()
	it("preserves the model and widget behavior across a fixture match", function()
		local bars = dofile("luaui/Include/scouter_team_bars.lua")
		local defs = bars.definitions({
			[1] = { metalCost = 100, power = 10, speed = 50, weapons = { {} }, customParams = {} },
			[2] = { metalCost = 200, power = 10, speed = 0, weapons = {}, canAssist = true, buildSpeed = 100, customParams = {} },
			[3] = { metalCost = 300, power = 10, speed = 0, weapons = { {} }, customParams = { unitgroup = "energy" } },
			[4] = { metalCost = 500, power = 1, speed = 50, weapons = { {} }, canAssist = true, buildSpeed = 300,
				customParams = { iscommander = true } },
		})
		local units = {
			{ team = 0, def = 1, progress = 1 }, { team = 0, def = 1, progress = 0.9 },
			{ team = 0, def = 2, progress = 1 }, { team = 1, def = 3, progress = 1 },
			{ team = 0, def = 4, progress = 1 }, { team = 2, def = 1, progress = 1 },
			{ team = 99, def = 1, progress = 1 },
		}
		local reads, extraAlly, missing = 0, false, false
		local spring = {
			GetGaiaTeamID = function() return 99 end,
			GetTeamList = function() return { 0, 1, 2, 99 } end,
			GetTeamInfo = function(id) return id, id, false, id == 2, "", extraAlly and id or (id == 1 and 1 or 0) end,
			GetTeamResources = function(id)
				reads = reads + 1
				if missing and id == 2 then return end
				return 0, 0, 0, (id + 1) * 10
			end,
			GetTeamResourceStats = function(id) return 0, (id + 1) * 100, (id + 1) * 2 end,
			GetTeamStatsHistory = function(id, first) return first and { { damageDealt = (id + 1) * 1000 } } or 1 end,
			GetAllUnits = function() return { 1, 2, 3, 4, 5, 6, 7 } end,
			GetUnitTeam = function(id) return units[id].team end,
			GetUnitDefID = function(id) return units[id].def end,
			GetUnitHealth = function(id) return 100, 100, 0, 0, units[id].progress end,
		}
		assert(bars.collect({}, defs, false) == nil, "no API access without full spectator vision")
		local sides = bars.collect(spring, defs, true)
		assert(#sides == 2 and sides[1].id == 0 and #sides[1].members == 2, "AI included, Gaia excluded, stable alliance grouping")
		local a, b = sides[1].values, sides[2].values
		assert(a.metalIncome == 40 and b.metalIncome == 20 and a.energyIncome == 40)
		assert(a.metalProduced == 400 and b.energyProduced == 200)
		assert(a.damageDealt == 4000)
		assert(a.armyValue == 200 and b.armyValue == 0, "finished mobile armed units only; no commanders or unfinished units")
		assert(a.buildPower == 400, "commander and factory build power")
		local share, lead = bars.balance(200, 100)
		assert(math.abs(share - 2 / 3) < 1e-9 and lead == "100%")
		share, lead = bars.balance(0, 0); assert(share == 0.5 and lead == "0%")
		share, lead = bars.balance(100, 0); assert(share == 1 and lead == "∞")
		share, lead = bars.balance(nil, 0); assert(share == 0.5 and lead == "?")
		share, lead = bars.balance(10000, 1); assert(lead == "999+%")
		missing = true
		sides = bars.collect(spring, defs, true)
		assert(sides[1].values.metalIncome == nil and sides[1].values.metalProduced == 400, "missing team data does not present a partial sum as complete")
		extraAlly = true; reads = 0
		assert(bars.collect(spring, defs, true) == nil and reads == 0, "unsupported alliance counts do not query resources")

		extraAlly, missing = false, false
		spring.GetUnitPosition = function(id)
			if id == 4 then return 1500, 0, 100 end
			return 100, 0, 100
		end
		spring.GetUnitIsCloaked = function() return false end
		assert(defs[1].territoryPower == 10 and defs[2].territoryPower == 30 and defs[4].territoryPower == 1000,
			"Dominion definition weights are preserved")
		sides = bars.collect(spring, defs, true, 2048, 2048)
		assert(sides[1].values.mapControl == 25 and sides[2].values.mapControl == 25, "empty grid cells remain neutral")
		spring.GetUnitPosition = function() return 100, 0, 100 end
		sides = bars.collect(spring, defs, true, 2048, 2048)
		assert(sides[1].values.mapControl == 25 and sides[2].values.mapControl == 0, "Dominion power determines contested cell winner")
		spring.GetAllUnits = function() return { 1, 4 } end
		units[4].def = 1
		sides = bars.collect(spring, defs, true, 2048, 2048)
		assert(sides[1].values.mapControl == 0 and sides[2].values.mapControl == 0, "equally contested cells remain neutral")
		spring.GetUnitIsCloaked = function(id) return id == 4 end
		sides = bars.collect(spring, defs, true, 2048, 2048)
		assert(sides[1].values.mapControl == 25 and sides[2].values.mapControl == 0, "cloaked presence uses Dominion's minimum influence")
		spring.GetModOptions = function() return { deathmode = "dominion" } end
		spring.GetGameRulesParam = function(key) return key:find("ally_0", 1, true) and 2 or 1 end
		sides = bars.collect(spring, defs, true, 2048, 2048)
		assert(sides[1].values.mapControl == 50 and sides[2].values.mapControl == 25, "Dominion matches use actual captured-territory counts")

	end)
end)

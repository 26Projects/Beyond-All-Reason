S.bars = (function()
local bars = {}
bars.metrics = {
	{ key = "metalIncome", label = "M/s", description = "Metal income per second" },
	{ key = "energyIncome", label = "E/s", description = "Energy income per second" },
	{ key = "metalProduced", label = "MP", description = "Total metal produced" },
	{ key = "energyProduced", label = "EP", description = "Total energy produced" },
	{ key = "armyValue", label = "AV", description = "Army value" },
	{ key = "buildPower", label = "BP", description = "Build power" },
	{ key = "damageDealt", label = "Dmg", description = "Total damage dealt" },
	{ key = "mapControl", label = "Map", description = "Estimated map control", percent = true },
}

function bars.definitions(unitDefs)
	local result = {}
	for id, def in pairs(unitDefs) do
		local cp = def.customParams or {}
		result[id] = { metal = def.metalCost,
			-- Dominion's capture strength: static units x3, commanders x1000.
			territoryPower = not (cp.objectify or cp.cannot_capture_territory) and def.power
				and def.power * (def.speed == 0 and 3 or 1) * (cp.iscommander and 1000 or 1) or nil,
			canFly = def.canFly,
			army = #def.weapons > 0 and def.speed > 0 and not cp.iscommander,
			buildPower = def.canAssist and def.buildSpeed or 0 }
	end
	return result
end

function bars.balance(left, right)
	if left == nil or right == nil then return 0.5, "?" end
	local total = left + right
	local share = total > 0 and left / total or 0.5
	local smaller, larger = math.min(left, right), math.max(left, right)
	if larger == 0 then return share, "0%" end
	if smaller == 0 then return share, "∞" end
	local lead = math.floor((larger - smaller) / smaller * 100)
	return share, lead > 999 and "999+%" or (lead .. "%")
end

-- Spectator HUD semantics: full vision, finished units valued in metal.
function bars.collect(spring, definitions, fullView, mapSizeX, mapSizeZ, comparePlayers)
	if not fullView then return nil end
	local sides, sideOf, teams = {}, {}, {}
	local grid = {}
	local gridX, gridZ = mapSizeX and math.ceil(mapSizeX / 1024), mapSizeZ and math.ceil(mapSizeZ / 1024)
	local gaia = spring.GetGaiaTeamID()
	for _, id in ipairs(spring.GetTeamList()) do
		if id ~= gaia then
			local _, _, _, _, _, ally = spring.GetTeamInfo(id, false)
			if ally ~= nil then
				local sideID = comparePlayers and id or ally
				local side = sideOf[sideID]
				if not side then
					side = { id = sideID, teamID = id, values = {}, known = {}, members = {} }
					for _, metric in ipairs(bars.metrics) do side.values[metric.key], side.known[metric.key] = 0, true end
					sideOf[sideID], sides[#sides + 1] = side, side
				end
				teams[id], side.members[#side.members + 1] = side, id
			end
		end
	end
	if #sides < 2 then return nil end
	table.sort(sides, function(a, b) return a.id < b.id end)
	local function add(side, key, value)
		if value == nil then side.known[key] = false
		else side.values[key] = side.values[key] + math.max(0, value) end
	end
	for id, side in pairs(teams) do
		add(side, "metalIncome", select(4, spring.GetTeamResources(id, "metal")))
		add(side, "energyIncome", select(4, spring.GetTeamResources(id, "energy")))
		local _, metal = spring.GetTeamResourceStats(id, "m")
		local _, energy = spring.GetTeamResourceStats(id, "e")
		add(side, "metalProduced", metal)
		add(side, "energyProduced", energy)
		local count = spring.GetTeamStatsHistory(id)
		local history = count and count > 0 and spring.GetTeamStatsHistory(id, count, count)
		local stats = history and history[1]
		add(side, "damageDealt", stats and stats.damageDealt)
	end
	for _, unitID in ipairs(spring.GetAllUnits()) do
		local side = teams[spring.GetUnitTeam(unitID)]
		if side then
			local def = definitions[spring.GetUnitDefID(unitID)]
			local health, _, _, _, progress = spring.GetUnitHealth(unitID)
			if def and health and progress and progress >= 1 then
				if def.army then add(side, "armyValue", def.metal) end
				add(side, "buildPower", def.buildPower)
				if gridX and gridZ and def.territoryPower then
					local x, y, z = spring.GetUnitPosition(unitID)
					if x and z and x >= 0 and z >= 0 and x < mapSizeX and z < mapSizeZ then
						local power = def.territoryPower
						if def.canFly and y > spring.GetGroundHeight(x, z) + 10 then power = power * 0.1 end
						if spring.GetUnitIsCloaked(unitID) then power = 0 end
						local cellID = math.floor(x / 1024) * gridZ + math.floor(z / 1024)
						local cell = grid[cellID] or {}
						grid[cellID] = cell
						cell[side.id] = (cell[side.id] or 0) + math.max(3, power)
					end
				end
			end
		end
	end
	-- Empty and equally contested cells stay neutral; no extrapolation beyond occupied cells.
	for _, cell in pairs(grid) do
		local winner, strongest, tied = nil, 0, false
		for _, side in ipairs(sides) do
			local power = cell[side.id] or 0
			if power > strongest then winner, strongest, tied = side, power, false
			elseif power == strongest then tied = true end
		end
		if winner and not tied then winner.values.mapControl = winner.values.mapControl + 1 end
	end
	local dominion = spring.GetModOptions and spring.GetModOptions().deathmode == "dominion"
	if dominion and not comparePlayers then
		for _, side in ipairs(sides) do
			local captured = spring.GetGameRulesParam("dominion_ally_" .. side.id .. "_territoryCount")
			if captured then side.values.mapControl = captured end
		end
	end
	for _, side in ipairs(sides) do
		if gridX and gridZ then
			side.values.mapControl = side.values.mapControl * 100 / (gridX * gridZ)
		else side.known.mapControl = false end
		for _, metric in ipairs(bars.metrics) do if not side.known[metric.key] then side.values[metric.key] = nil end end
	end
	return sides
end

return bars

end)()


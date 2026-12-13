S.playerModel = (function()
local model = {}
model.armyDomains = { "Land", "Sea", "Air" }
model.energyCategories = { "Solar", "Adv Solar", "Fusion", "Adv Fusion", "Tidal", "Wind", "Other" }

function model.definitions(unitDefs, armyDefinitions, classes)
	local definitions = {}
	for id, definition in pairs(unitDefs) do
		local name = (definition.name or ""):lower()
		local custom = definition.customParams or {}
		local category
		if (definition.windGenerator or 0) > 0 or name:match("win$") then category = "Wind"
		elseif (definition.tidalGenerator or 0) > 0 or name:find("tide", 1, true) then category = "Tidal"
		elseif name:find("advsol", 1, true) then category = "Adv Solar"
		elseif name:find("solar", 1, true) then category = "Solar"
		elseif name:find("afus", 1, true) then category = "Adv Fusion"
		elseif name:find("fus", 1, true) then category = "Fusion" end
		local army = armyDefinitions and armyDefinitions[id]
		local domain
		if army and army.category == "army" then
			domain = definition.canFly and "Air" or
				(definition.moveDef and classes and definition.moveDef.smClass == classes.Ship and "Sea" or "Land")
		end
		definitions[id] = { energy = category, name = definition.translatedHumanName or definition.humanName or definition.name or tostring(id),
			factory = definition.isFactory and #(definition.buildOptions or {}) > 0, options = definition.buildOptions or {},
			group = custom.unitgroup, decoration = custom.decoration, effigy = custom.iseffigy,
			armyDomain = domain, armyCost = army and army.cost or 0 }
	end
	return definitions
end

function model.collect(api, definitions, team)
	local spectator, fullView = api.GetSpectatingState()
	local _, _, _, _, _, teamAlly = api.GetTeamInfo(team, false)
	local allied = teamAlly == api.GetMyAllyTeamID()
	local private = spectator and fullView or allied
	local data = { army = {}, armyValue = 0, team = team, units = {}, factories = {}, energy = {}, totalUnits = 0, generation = 0, private = private }
	for _, category in ipairs(model.energyCategories) do data.energy[category] = { count = 0, output = 0 } end
	for _, domain in ipairs(model.armyDomains) do data.army[domain] = { count = 0, value = 0, share = 0 } end
	if private then
		data.metalIncome = select(4, api.GetTeamResources(team, "metal"))
		data.energyIncome = select(4, api.GetTeamResources(team, "energy"))
	end
	local function visible(unit)
		if private then return true end
		local los = api.GetUnitLosState(unit, api.GetMyAllyTeamID(), true)
		return type(los) == "table" and los.los or type(los) == "number" and los % 2 == 1
	end
	local groups = {}
	for _, unit in ipairs(api.GetTeamUnits(team) or {}) do
		if visible(unit) then
			local definitionID = api.GetUnitDefID(unit)
			local definition = definitions[definitionID]
			if definition and not definition.decoration and not definition.effigy then
				data.totalUnits = data.totalUnits + 1
				if definition.armyDomain then
					local _, _, _, _, progress = api.GetUnitHealth(unit)
					local value = definition.armyCost * math.max(0, math.min(1, progress or 1))
					local domain = data.army[definition.armyDomain]
					domain.count, domain.value = domain.count + 1, domain.value + value
					data.armyValue = data.armyValue + value
				end

				local group = groups[definitionID] or { def = definitionID, name = definition.name, count = 0, units = {} }
				groups[definitionID] = group
				group.count = group.count + 1; group.units[#group.units + 1] = unit
				local _, _, energy = api.GetUnitResources(unit)
				energy = math.max(0, energy or 0)
				if definition.energy or energy > 0 then
					local category = data.energy[definition.energy or "Other"]
					category.count, category.output = category.count + 1, category.output + energy
					data.generation = data.generation + energy
				end
				if definition.factory then
					local _, _, _, _, progress = api.GetUnitHealth(unit)
					local factory = { unit = unit, def = definitionID, name = definition.name,
						progress = progress or 1, options = definition.options, queue = private and {} or nil }
					if private then
						local queue = api.GetFullBuildQueue(unit)
						if queue then
							-- BuildBar aggregates repeated entries of the same unit in GetFullBuildQueue.
							for _, entry in ipairs(queue) do
								local id, count = next(entry)
								if id and type(count) == "number" then factory.queue[id] = (factory.queue[id] or 0) + count end
							end
						else factory.queue = nil end
					end
					local building = api.GetUnitIsBuilding(unit)
					if building and visible(building) then
						factory.building = api.GetUnitDefID(building)
						local _, _, _, _, buildProgress = api.GetUnitHealth(building)
						factory.buildProgress = buildProgress
					end
					data.factories[#data.factories + 1] = factory
				end
			end
		end
	end
	for _, group in pairs(groups) do data.units[#data.units + 1] = group end
	table.sort(data.units, function(a, b) return a.name < b.name or a.name == b.name and a.def < b.def end)
	table.sort(data.factories, function(a, b) return a.def < b.def or a.def == b.def and a.unit < b.unit end)
	for _, category in pairs(data.energy) do category.share = data.generation > 0 and category.output / data.generation or 0 end
	for _, domain in pairs(data.army) do domain.share = data.armyValue > 0 and domain.value / data.armyValue or 0 end
	return data
end

function model.teamArmies(api, definitions, comparePlayers)
	local spectator, full = api.GetSpectatingState()
	if not (spectator and full) then return {} end
	local sides = {}
	for _, team in ipairs(api.GetTeamList()) do
		if team ~= api.GetGaiaTeamID() then
			local _, _, _, _, _, ally = api.GetTeamInfo(team, false)
			local sideID = comparePlayers and team or ally
			local side = sides[sideID]
			if not side then
				side = { ally = sideID, teamID = team, army = {}, armyValue = 0 }
				for _, domain in ipairs(model.armyDomains) do side.army[domain] = { count = 0, value = 0, share = 0 } end
				sides[sideID] = side
			end
			for _, unit in ipairs(api.GetTeamUnits(team) or {}) do
				local definition = definitions[api.GetUnitDefID(unit)]
				if definition and definition.armyDomain then
					local _, _, _, _, progress = api.GetUnitHealth(unit)
					local value = definition.armyCost * math.max(0, math.min(1, progress or 1))
					local domain = side.army[definition.armyDomain]
					domain.count, domain.value = domain.count + 1, domain.value + value
					side.armyValue = side.armyValue + value
				end
			end
		end
	end
	local result = {}
	for _, side in pairs(sides) do
		for _, domain in pairs(side.army) do domain.share = side.armyValue > 0 and domain.value / side.armyValue or 0 end
		result[#result + 1] = side
	end
	table.sort(result, function(a, b) return a.ally < b.ally end)
	return result
end

return model

end)()


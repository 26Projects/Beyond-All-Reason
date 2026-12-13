S.model = (function()
local model = {}
local categories = { "army", "eco", "bp", "tech", "defense" }
local labels = { army = "Arming", eco = "Scaling", bp = "Adding BP", tech = "Teching", defense = "Fortifying" }
local armedGroups = { weapon = true, aa = true, sub = true, emp = true, explo = true,
	weaponaa = true, weaponsub = true, nuke = true, antinuke = true }
local SPAM_SHARE, SPAM_UNITS, SPAM_LABS, SPAM_ECO = 0.50, 4, 2, 6000
local BP_MIN_INVESTMENT = 200

local function domain(def, classes)
	if def.canFly then return "Air" end
	local movement = def.moveDef and def.moveDef.smClass
	if movement == classes.Ship then return "Naval" end
	if movement == classes.Hover then return "Hovercraft" end
	if movement == classes.KBot then return "Bots" end
	if movement == classes.Tank then return "Vehicles" end
end

function model.definitions(unitDefs, classes)
	local definitions = {}
	for id, def in pairs(unitDefs) do
		local cp = def.customParams or {}
		local group = cp.unitgroup
		local tech = math.max(1, math.floor(tonumber(cp.techlevel) or 1))
		local category
		if not cp.iscommander then
			if def.isFactory then category = tech >= 2 and "tech" or "bp"
			elseif def.isBuilder then category = "bp"
			elseif group == "energy" or group == "metal" then category = "eco"
			elseif #def.weapons > 0 or armedGroups[group] or cp.islrpc then
				category = def.speed == 0 and "defense" or "army"
			end
		end
		local lab
		if def.isFactory and #def.buildOptions > 0 then
			local votes = {}
			for _, productID in ipairs(def.buildOptions) do
				local product = unitDefs[productID]
				local family = product and domain(product, classes)
				if family then votes[family] = (votes[family] or 0) + 1 end
			end
			local family, most = "Units", 0
			for _, candidate in ipairs({ "Air", "Naval", "Hovercraft", "Bots", "Vehicles" }) do
				if (votes[candidate] or 0) > most then family, most = candidate, votes[candidate] end
			end
			lab = "T" .. tech .. " " .. family
			if tech == 3 then lab = (def.minWaterDepth or 0) > 0 and "T3 Amphib Gantry" or "T3 Gantry" end
		end
		local name = (def.name or ""):lower()
		local powerMilestone
		if (def.energyMake or 0) > 0 then
			if cp.geothermal then powerMilestone = "geo"
			elseif name:match("afus$") then powerMilestone = "afus"
			elseif name:match("fus$") then powerMilestone = "fusion" end
		end
		definitions[id] = { cost = def.metalCost + def.energyCost / 60, category = category, lab = lab, powerMilestone = powerMilestone,
			buildPower = (def.isBuilder or def.isFactory) and def.buildSpeed or 0, tech = tech, isFactory = def.isFactory }
	end
	return definitions
end

function model.new(definitions, gameSpeed)
	return { definitions = definitions, units = {}, teams = {}, window = 20 * gameSpeed,
		warmup = 10 * gameSpeed, sampleFrame = nil }
end

function model.addTeam(state, id, name, ally, frame)
	local team = state.teams[id]
	if not team then
		team = { name = name, ally = ally, started = frame, labs = {}, history = {}, pending = {},
			army = 0, eco = 0, buildPower = 0, focus = "Observing", lastSeen = nil, production = {}, focusFrames = {} }
		state.teams[id] = team
	else
		team.name, team.ally = name, ally
	end
	return team
end

function model.observe(state, id, defID, teamID, progress, frame, baseline)
	local def, team = state.definitions[defID], state.teams[teamID]
	if not def or not team then return end
	progress = math.max(0, math.min(1, progress))
	local old = state.units[id]
	if old and old.team == teamID and old.def == defID and old.visible and not baseline and def.category then
		local increase = math.max(0, progress - old.progress) * def.cost
		team.pending[def.category] = (team.pending[def.category] or 0) + increase
		if def.category == "army" and def.tech == 1 then
			team.pending.t1Army = (team.pending.t1Army or 0) + increase
		end
	end
	state.units[id] = { team = teamID, def = defID, progress = progress, visible = true, frame = frame,
		factory = old and old.team == teamID and old.def == defID and old.factory,
		producedLogged = old and old.team == teamID and old.producedLogged }
	team.lastSeen = frame
	if def.isFactory and def.tech >= 2 and progress >= 1 then team.advanced = true end
	if def.lab then
		local lab = team.labs[def.lab] or { frame = frame, unitDefID = defID }
		local started = def.tech >= 2 and progress < 1 and not lab.started and not lab.completed
		if started then lab.started = true end
		local completed = progress >= 1 and not lab.completed
		if completed then lab.completed = true end
		team.labs[def.lab] = lab
		return completed and def.lab or nil, started and def.lab or nil
	end
end

function model.produced(state, unitID, factoryID, frame)
	local unit = state.units[unitID]
	if not unit then return end
	factoryID = factoryID or unit.factory
	local factory = state.units[factoryID]
	if not factory or not unit.visible or not factory.visible or unit.team ~= factory.team then return end
	local def, lab = state.definitions[unit.def], state.definitions[factory.def]
	if def.category ~= "army" or def.tech ~= 1 or not lab.isFactory or lab.tech ~= 1 then return end
	-- Remember the source while building, so completion need not wait for factory exit.
	unit.factory = factoryID
	if unit.producedLogged or unit.progress < 1 then return end
	unit.producedLogged = true
	local output = state.teams[unit.team].production
	output[#output + 1] = { frame = frame, factory = factoryID }
end

function model.hide(state, id)
	if state.units[id] then state.units[id].visible = false end
end

function model.remove(state, id)
	state.units[id] = nil
end

function model.sample(state, frame, fullTeam)
	for _, team in pairs(state.teams) do
		team.army, team.eco, team.buildPower, team.unseen = 0, 0, 0, 0
	end
	for _, unit in pairs(state.units) do
		local team, def = state.teams[unit.team], state.definitions[unit.def]
		if team and def then
			if def.category == "army" then team.army = team.army + def.cost * unit.progress end
			if def.category == "eco" then team.eco = team.eco + def.cost * unit.progress end
			if unit.progress >= 1 then team.buildPower = team.buildPower + def.buildPower end
			if not unit.visible then team.unseen = team.unseen + 1 end
		end
	end
	for id, team in pairs(state.teams) do
		if team.focusFrame and frame > team.focusFrame then
			team.focusFrames[team.focus] = (team.focusFrames[team.focus] or 0) + frame - team.focusFrame
		end
		team.focusFrame = math.max(team.focusFrame or frame, frame)
		team.estimated = not fullTeam(id)
		local pending = team.pending
		pending.frame = frame
		pending.bpChange = team.previousBP and (team.buildPower - team.previousBP) or 0
		team.previousBP = team.buildPower
		team.history[#team.history + 1] = pending
		team.pending = {}
		local total, highest, top = 0, 0, nil
		local t1Army, bpChange = 0, 0
		local totals = {}
		for i = #team.history, 1, -1 do
			local sample = team.history[i]
			if frame - sample.frame >= state.window then table.remove(team.history, i)
			else
				for _, key in ipairs(categories) do totals[key] = (totals[key] or 0) + (sample[key] or 0) end
				t1Army = t1Army + (sample.t1Army or 0)
				bpChange = bpChange + (sample.bpChange or 0)
			end
		end
		for _, key in ipairs(categories) do
			local value = totals[key] or 0
			total = total + value
			if value > highest then highest, top = value, key end
		end
		team.investment = total
		local labs, labCount = {}, 0
		for i = #team.production, 1, -1 do
			local production = team.production[i]
			if frame - production.frame >= state.window then table.remove(team.production, i)
			elseif not labs[production.factory] then
				labs[production.factory], labCount = true, labCount + 1
			end
		end
		local spamming = total >= 50 and t1Army / total >= SPAM_SHARE
			and #team.production >= SPAM_UNITS and labCount >= SPAM_LABS
			and (team.advanced or team.eco >= SPAM_ECO)
		if team.estimated and (not team.lastSeen or frame - team.lastSeen >= state.window) then
			team.focus = team.lastSeen and "Last seen" or "Unseen"
		elseif frame - team.started < state.warmup then team.focus = "Observing"
		elseif total < 50 then team.focus = "Quiet"
		elseif spamming then team.focus = "Spamming"
		elseif highest / total >= 0.55 and (top ~= "bp" or (highest >= BP_MIN_INVESTMENT and bpChange > 0)) then
			team.focus = labels[top]
		else team.focus = "Mixed" end
	end
	state.sampleFrame = frame
end

return model

end)()


S.privateGlobals.core = {  }
S.clearGlobals.core = function()

end

-- Bundled BAR component: gui_scouter.lua
S.factories.core = function(widget)
local layout

function widget:GetInfo()
	return { name = "Scouter", desc = "Army, economy, build power and observed player focus. /scouter toggles the panel.",
		author = "26Projects, Codex", date = "December 2026", license = "GNU GPL, v2 or later",
		layer = 0, enabled = true }
end

local model = S.model
local definitions = model.definitions(UnitDefs, Game.speedModClasses)
local playerIconWidth = 0
local flagCache = {}
local connectionLevels = {
	{ 0.15, 0.25, 0.82, 0.25 }, { 0.3, 0.45, 0.75, 0.33 },
	{ 0.7, 0.75, 0.75, 0.33 }, { 1.5, 0.85, 0.33, 0.33 }, { math.huge, 1, 0.2, 0.35 },
}
local rowLayout = { height = 20, headerHeight = 41, baseline = 57, headerBaseline = 38, scroll = { offset = 0, maximum = 0 } }
rowLayout.showResources, rowLayout.showValues, rowLayout.showFocus = true, true, true
rowLayout.adjustHeight = 260
rowLayout.actionHits = {}
rowLayout.paintDirty = true
rowLayout.spectators = { list = {}, offset = 0, paint = {} }
rowLayout.display, rowLayout.missingCenters = {}, {}
rowLayout.removalOrder = { "nameMode", "resources", "flag", "skill", "rank", "ping", "focus" }
rowLayout.nameModes = { vertical = "Full", horizontal = "Full" }
rowLayout.identityByMode = {
	vertical = { ping = true, flag = true, rank = true, skill = true },
	horizontal = { ping = true, flag = true, rank = true, skill = true },
}
local interval = 5 * Game.gameSpeed
local state, perspective, fullView, allyTeam
local commanderEvents = {}
local headerSlots, headerAPI = {}, nil
local headerExtra = 0
local order = {}
local history = {}
local VERTICAL_TOOLBAR_WIDTH = 486
local boldY
local columns = { player = 8, army = 146, eco = 190, bp = 230, focus = 240 }
local headers = { { "Army", "army", "or" }, { "Eco", "eco", "or" },
	{ "BP", "bp", "or" }, { "Focus", "focus", "o" } }
local nextFrame, ended = 0, false
local visible = true
local anchorX, anchorY, page = 0.04, 0.88, 1
local left, bottom, right, top, scale, pageSize = 0, 0, 0, 0, 1, 12
local shell, rosterWindow = S.windowShell, {}
local headerButtonFallback = { 0.2, 0.24, 0.28, 1 }
local scaleMultiplier = 1
local bold = true
local fontSize = 11
local windowWidths, windowHeights = {}, {}
local minimumWidth, minimumHeight = 0, 0
local toggleLeft
local adjusting, controlsHeight = false, 0
local transparency, transparencyDragging = 0.2, false
local transparencyY, panelWidth = 0, 320
local vertical = true
local groupWidth, groups, rowPositions, verticalY = 320, {}, {}, 0
local restored, font
local textColor = { 1, 1, 1, 1 }
local unknownFocusColor = { 0.7, 0.72, 0.75, 1 }
S.focusColors = {
	Scaling = { 0.95, 0.80, 0.30, 1 }, ["Arming"] = { 1, 0.53, 0.40, 1 },
	["Adding BP"] = { 0.42, 0.88, 0.82, 1 }, Teching = { 0.60, 0.75, 1, 1 },
	Fortifying = { 0.83, 0.69, 0.96, 1 }, Mixed = { 0.85, 0.91, 0.75, 1 },
	Spamming = { 1, 0.65, 0.25, 1 },
	Quiet = unknownFocusColor, Observing = unknownFocusColor, Unseen = unknownFocusColor, ["Last seen"] = unknownFocusColor,
}

local focusColors = S.focusColors

local function getPerspective()
	local spectator, full = Spring.GetSpectatingState()
	return spectator and full and "global" or "los:" .. Spring.GetMyAllyTeamID()
end

local function fullTeam(teamID)
	return fullView or Spring.GetTeamAllyTeamID(teamID) == allyTeam
end

function S.shortPlayerName(name, suffix)
	local characters = {}
	for character in name:gsub("\255...", ""):gmatch("[\1-\127\194-\244][\128-\191]*") do
		characters[#characters + 1] = character
	end
	if #characters > 10 then return table.concat(characters, "", 1, 10) .. (suffix or "...") end
	return table.concat(characters)
end

local function playerName(team)
	if team.missing then return "-" end
	if rowLayout.display.nameMode == "Color" then return "■" end
	if rowLayout.display.nameMode == "Short" then return team.displayName or S.shortPlayerName(team.name, "") end
	return team.name
end

local function playerSkill(options)
	options = options or {}
	local skill = tostring(options.skill or "")
	local rating = tonumber(skill:match("-?%d+%.?%d*"))
	local uncertainty = tonumber(options.skilluncertainty)
	local inferred = skill:find(")", 1, true)
	local privacy = not inferred and skill:find("~", 1, true) and "*" or ""
	local formatted = "?"
	if rating then
		formatted = privacy .. ((inferred or (uncertainty and uncertainty <= 6.65)) and tostring(math.floor(rating + 0.5)) or "??")
	end
	return formatted, inferred ~= nil
end

local function playerIdentity(name, country, rank, options, active, ping)
	local formatted, inferred = playerSkill(options)
	local flag
	if country and country:match("^%a%a$") then
		country = country:upper()
		if flagCache[country] == nil then
			local path = "LuaUI/Images/advplayerslist/flags/" .. country .. ".png"
			flagCache[country] = VFS.FileExists(path) and path or false
		end
		flag = flagCache[country] or nil
	end
	local connectionColor = { 0.5, 0.5, 0.5, 1 }
	if active ~= false and type(ping) == "number" and ping >= 0 then
		for _, level in ipairs(connectionLevels) do
			if ping < level[1] then connectionColor = { level[2], level[3], level[4], 1 }; break end
		end
	end
	return { name = name, flag = flag, country = country, rank = rank, skill = formatted,
		active = active, ping = ping, connectionColor = connectionColor,
		skillColor = inferred and { 190 / 255, 140 / 255, 140 / 255, 1 } or { 0.87, 0.87, 0.87, 1 } }
end

local function roster()
	rowLayout.paintDirty = true
	local activeAllies, allies, allyCount = {}, {}, 0
	for _, teamID in ipairs(Spring.GetTeamList()) do
		local _, leader, dead, ai, _, ally = Spring.GetTeamInfo(teamID, false)
		if teamID ~= Spring.GetGaiaTeamID() and ally ~= nil then
			if not allies[ally] then allies[ally], allyCount = true, allyCount + 1 end
			local resigned = not ai and leader and leader >= 0 and select(3, Spring.GetPlayerInfo(leader)) == true
			if not dead and not resigned then activeAllies[ally] = true end
		end
		if teamID ~= Spring.GetGaiaTeamID() and not ai then
			local names, identity, primaryPlayer = {}, nil, nil
			for _, playerID in ipairs(Spring.GetPlayerList(teamID, false)) do
				local name, active, spectator, _, _, ping, _, country, rank, _, options = Spring.GetPlayerInfo(playerID)
				if name and not spectator then
					names[#names + 1] = name
					primaryPlayer = primaryPlayer or playerID
					identity = identity or playerIdentity(name, country, rank, options, active, ping)
				end
			end
			local previous = state.teams[teamID]
			local name = #names > 0 and table.concat(names, " + ") or (previous and previous.name or "Player slot " .. teamID)
			local team = model.addTeam(state, teamID, name, ally, Spring.GetGameFrame())
			team.displayName = S.shortPlayerName(team.name, "")
			team.identity, team.missing = identity, #names == 0
			team.playerID = primaryPlayer
			if not dead and #names > 0 then activeAllies[ally] = true end
		end
	end
	order = {}
	for teamID in pairs(state.teams) do order[#order + 1] = teamID end
	table.sort(order, function(a, b)
		local x, y = state.teams[a].ally, state.teams[b].ally
		if allyCount > 2 and activeAllies[x] ~= activeAllies[y] then return activeAllies[x] == true end
		return x < y or (x == y and a < b)
	end)
end

local function insertHistory(event)
	if event.kind == "power_milestone" and event.message:find("%{player}", 1, true) then
		local team = state.teams[event.team]
		local name = team and team.name or BAR.I18N("ui.scouter.unknown_player", { default = "Unknown player" })
		event.message = event.message:gsub("%%{player}", function() return name end)
	end
	local position = #history + 1
	while position > 1 and history[position - 1].frame > event.frame do position = position - 1 end
	table.insert(history, position, event)
end

local function notify(teamID, lab, reason)
	local message
	local suffix = lab:sub(-6) == "Gantry" and "" or " lab"
	if reason == "online" then message = state.teams[teamID].name .. " has come online with " .. lab
	elseif reason == "started" then message = state.teams[teamID].name .. " started " .. lab .. suffix
	elseif reason == "construction" then message = "Spotted " .. state.teams[teamID].name .. "'s " .. lab .. suffix .. " under construction"
	else message = "Spotted " .. state.teams[teamID].name .. "'s " .. lab .. suffix end
	local event = { message = message, team = teamID, frame = Spring.GetGameFrame(), kind = reason }
	insertHistory(event)
end

local function observeCommander(unitID, defID, teamID, baseline, reason)
	if not UnitDefs[defID].customParams.iscommander then return end
	local record = commanderEvents[unitID]
	if not record then
		record = { createdFrame = reason == "created" and Spring.GetGameFrame() or nil }
		commanderEvents[unitID] = record
	end
	if baseline then record.resurrectionHandled = true end
	if not record.resurrectionHandled and Spring.GetUnitRulesParam(unitID, "resurrected") == 1 then
		record.resurrectionHandled = true
		local name = state.teams[teamID].name
		insertHistory({ team = teamID, frame = record.createdFrame or Spring.GetGameFrame(), kind = "commander_resurrected",
			message = record.createdFrame and (name .. " resurrected a commander") or ("Spotted " .. name .. "'s resurrected commander") })
	end
end

rowLayout.powerMilestones = {}
rowLayout.powerMessages = {
	geo = { key = "ui.scouter.first_geo", default = "%{player} brought their first geothermal plant online" },
	fusion = { key = "ui.scouter.first_fusion", default = "%{player} brought their first fusion reactor online" },
	afus = { key = "ui.scouter.first_afus", default = "%{player} brought their first advanced fusion reactor online" },
}

function rowLayout.observePowerMilestone(teamID, milestone, defID, announce)
	if not milestone then return end
	local seen = rowLayout.powerMilestones[teamID]
	if not seen then
		seen = {}
		rowLayout.powerMilestones[teamID] = seen
	end
	if seen[milestone] then return end
	seen[milestone] = true
	if announce then
		local text, definition = rowLayout.powerMessages[milestone], UnitDefs[defID]
		local name = state.teams[teamID].name
		local fallback = text.default:gsub("%%{player}", function() return name end)
		local message = BAR.I18N(text.key, { player = name, default = fallback })
		local unitName = definition.translatedHumanName or definition.humanName
		if unitName and unitName ~= "" then message = message .. " (" .. unitName .. ")" end
		insertHistory({ team = teamID, unitDefID = defID, frame = Spring.GetGameFrame(),
			kind = "power_milestone", milestone = milestone, message = message })
	end
end

local function observe(unitID, baseline, reason)
	local teamID = Spring.GetUnitTeam(unitID)
	if not teamID or not state.teams[teamID] then return false end
	if not fullTeam(teamID) then
		local los = Spring.GetUnitLosState(unitID, allyTeam, true)
		if not los or los % 2 ~= 1 then return false end
	end
	local defID = Spring.GetUnitDefID(unitID)
	if not defID or not definitions[defID] then return false end
	local health, _, _, _, progress = Spring.GetUnitHealth(unitID)
	if not health or not progress then return false end
	local old = state.units[unitID]
	local watchedConstruction = old and old.visible and old.team == teamID and old.def == defID and old.progress < 1
	if not state.teams[teamID].lastSeen then rowLayout.paintDirty = true end
	local lab, started = model.observe(state, unitID, defID, teamID, progress, Spring.GetGameFrame(), baseline)
	if started and not baseline then notify(teamID, started, reason == "created" and "started" or "construction") end
	if lab and not baseline then notify(teamID, lab, (reason == "finished" or watchedConstruction) and "online" or "spotted") end
	if progress >= 1 then
		rowLayout.observePowerMilestone(teamID, definitions[defID].powerMilestone, defID,
			not baseline and (reason == "finished" or watchedConstruction))
	end
	observeCommander(unitID, defID, teamID, baseline, reason)
	return true
end

local function sample(baseline)
	roster()
	local seen = {}
	for _, unitID in ipairs(Spring.GetAllUnits()) do
		if observe(unitID, baseline, "spotted") then seen[unitID] = true end
	end
	for unitID, unit in pairs(state.units) do
		if not seen[unitID] then
			if fullTeam(unit.team) then model.remove(state, unitID); commanderEvents[unitID] = nil
			else model.hide(state, unitID) end
		end
	end
	model.sample(state, Spring.GetGameFrame(), fullTeam)
	for teamID, team in pairs(state.teams) do
		team.resources = nil
		if fullTeam(teamID) then
			local metal, metalStorage = Spring.GetTeamResources(teamID, "metal")
			local energy, energyStorage = Spring.GetTeamResources(teamID, "energy")
			if metal and metalStorage and energy and energyStorage then
				team.resources = { metal = math.max(0, math.min(metal, metalStorage)), metalStorage = metalStorage,
					energy = math.max(0, math.min(energy, energyStorage)), energyStorage = energyStorage }
			end
		end
	end
	nextFrame = Spring.GetGameFrame() + interval
end

local function reset()
	perspective = getPerspective()
	fullView = perspective == "global"
	allyTeam = Spring.GetMyAllyTeamID()
	state = model.new(definitions, Game.gameSpeed)
	order, history, page = {}, {}, 1
	commanderEvents = {}
	roster()
end

function rowLayout.refreshSpectators()
	if not rowLayout.showSpectators then return end
	local list = {}
	for _, playerID in ipairs(Spring.GetPlayerList()) do
		local name, active, spectator, _, _, _, _, _, _, _, options = Spring.GetPlayerInfo(playerID, true)
		if name and active and spectator then
			name = WG.playernames and WG.playernames.getPlayername and WG.playernames.getPlayername(playerID) or name
			local skill, inferred = playerSkill(options)
			list[#list + 1] = { id = playerID, name = name:gsub("\255...", ""), skill = skill, inferred = inferred }
		end
	end
	table.sort(list, function(a, b)
		local first, second = a.name:lower(), b.name:lower()
		if first == second then return a.id < b.id end
		return first < second
	end)
	local previous = rowLayout.spectators.list
	local changed = #previous ~= #list
	for index, player in ipairs(list) do
		if not previous[index] or previous[index].id ~= player.id or previous[index].name ~= player.name
			or previous[index].skill ~= player.skill or previous[index].inferred ~= player.inferred then changed = true; break end
	end
	if changed then rowLayout.spectators.list = list end
end

function rowLayout.overSpecs(x, y)
	local toolbarScale = rowLayout.toolbarScale
	return y > top - 22 * toolbarScale and y <= top
		and x >= right - 188 * toolbarScale and x <= right - 140 * toolbarScale
end

function rowLayout.toggleSpectators()
	rowLayout.showSpectators = not rowLayout.showSpectators
	rowLayout.refreshSpectators()
	rowLayout.spectators.contentScrollbar = nil
	layout()
end

function widget:Initialize()
	reset()
	if restored and restored.gameID == Game.gameID and type(restored.powerMilestones) == "table" then
		for teamID, seen in pairs(restored.powerMilestones) do
			if type(teamID) == "number" and type(seen) == "table" then
				rowLayout.powerMilestones[teamID] = { geo = seen.geo == true, fusion = seen.fusion == true, afus = seen.afus == true }
			end
		end
	end
	if restored and restored.gameID == Game.gameID and restored.perspective == perspective then
		for teamID, labs in pairs(restored.labs) do
			if state.teams[teamID] then
				for key, lab in pairs(labs) do
					local def = type(lab) == "table" and definitions[lab.unitDefID]
					local canonical = def and def.lab or key
					local saved = state.teams[teamID].labs[canonical]
					if not saved then state.teams[teamID].labs[canonical] = lab
					elseif type(lab) == "table" and type(saved) == "table" then
						saved.started = saved.started or lab.started
						saved.completed = saved.completed or lab.completed
					end
					if def and def.isFactory and def.tech >= 2 and lab.completed then state.teams[teamID].advanced = true end
				end
			end
		end
		for _, event in ipairs(restored.history or {}) do insertHistory(event) end
		if type(restored.focusFrames) == "table" then
			for teamID, team in pairs(state.teams) do
				local frames = restored.focusFrames[teamID]
				if type(frames) == "table" then
					for focus, duration in pairs(frames) do
						if type(duration) == "number" and duration > 0 and duration <= team.started then
							team.focusFrames[focus] = duration
						end
					end
				end
			end
		end
	end
	restored = nil
	sample(true)
	headerAPI = { GetHeaderSlot = function(section)
		layout()
		if section == "music" and WG.scouterMusicWindow then return WG.scouterMusicWindow.GetPosition() end
		if visible and not S.coreMinimapBlocked and not Spring.IsGUIHidden() then
			if rowLayout.hidden and (section == "gameinfo" or section == "unittotals" or section == "indicators") then return end
			return headerSlots[section]
		end
	end, IsPlayerListHidden = function() return visible and Spring.GetSpectatingState() end }
	headerAPI.IsSelectionUIHidden = headerAPI.IsPlayerListHidden
	headerAPI.GetUnitInfoPosition = function(panelWidth, panelHeight)
		if not headerAPI.IsSelectionUIHidden() then return end
		local width, height = Spring.GetViewGeometry()
		local topbar = WG.topbar
		local area = topbar and topbar.GetButtonsPosition and topbar.GetButtonsPosition()
		if not area and topbar and topbar.GetPosition then area = topbar.GetPosition() end
		local gap = WG.FlowUI and WG.FlowUI.elementPadding or 4
		return math.max(0, math.min((area and area[3] or width) - panelWidth, width - panelWidth)),
			math.max(0, math.min((area and area[2] or height) - gap - panelHeight, height - panelHeight))
	end
	headerAPI.GetPosition = function() layout(); return { top, left, bottom, right, scale } end
	headerAPI.IsHorizontal = function() return not vertical end
	WG.spectatorHUD = headerAPI
end

function widget:GetEventHistory()
	return history
end

function widget:GetFocusTime(teamID)
	if perspective == getPerspective() then
		local team = state.teams[teamID]
		return team and team.focusFrames
	end
end

function widget:Shutdown()
	S.deletePaintCache(rowLayout.spectators.paint)
	if rowLayout.paintList then gl.DeleteList(rowLayout.paintList) end
	if WG.spectatorHUD == headerAPI then WG.spectatorHUD = nil end
end

function widget:PlayerAdded()
	rowLayout.refreshSpectators()
end

function widget:PlayerChanged()
	rowLayout.refreshSpectators()
	if ended then return end
	if perspective ~= getPerspective() then reset(); sample(true) else roster() end
end

function widget:TeamDied()
	if not ended then roster() end
end

function widget:GameFrame(frame)
	if not ended and frame >= nextFrame then
		rowLayout.refreshSpectators()
		if perspective ~= getPerspective() then reset(); sample(true) else sample(false) end
	end
end

function widget:UnitCreated(unitID, unitDefID, teamID, builderID)
	if ended then return end
	if perspective ~= getPerspective() then widget:PlayerChanged() end
	if observe(unitID, false, "created") and builderID and observe(builderID, false, "spotted") then
		model.produced(state, unitID, builderID, Spring.GetGameFrame())
	end
end

function widget:UnitEnteredLos(unitID)
	if ended then return end
	if perspective ~= getPerspective() then widget:PlayerChanged() end
	observe(unitID, false, "spotted")
end

function widget:UnitLeftLos(unitID)
	if state and not ended then model.hide(state, unitID) end
end

function widget:UnitDestroyed(unitID, unitDefID, teamID, attackerID, attackerDefID, attackerTeam, weaponDefID)
	if not state or ended then return end
	local unit = state.units[unitID]
	if unit then
		unitDefID, teamID = unitDefID or unit.def, teamID or unit.team
		local visibleNow = fullTeam(teamID)
		if not visibleNow and unit.visible then
			local los = Spring.GetUnitLosState(unitID, allyTeam, true)
			visibleNow = los and los % 2 == 1
		end
		if visibleNow and UnitDefs[unitDefID].customParams.iscommander
			and not Spring.GetUnitRulesParam(unitID, "unit_evolved")
			and not Spring.GetUnitRulesParam(unitID, "muteDestructionNotification") then
			local causes = Game.envDamageTypes or {}
			local selfD = weaponDefID ~= nil and (weaponDefID == causes.SelfD or weaponDefID == causes.Kamikaze)
			if weaponDefID and weaponDefID == causes.KilledByLua and (not attackerTeam or attackerID == unitID) and fullTeam(teamID) then
				selfD = (Spring.GetUnitSelfDTime(unitID) or 0) > 0
			end
			insertHistory({ team = teamID, frame = Spring.GetGameFrame(),
				kind = selfD and "commander_selfd" or "commander_died",
				message = state.teams[teamID].name .. (selfD and "'s commander self-destructed" or "'s commander was destroyed") })
		end
	end
	commanderEvents[unitID] = nil
	model.remove(state, unitID)
end

function widget:UnitFinished(unitID)
	if not ended and observe(unitID, false, "finished") then
		model.produced(state, unitID, nil, Spring.GetGameFrame())
	end
end

function widget:UnitFromFactory(unitID, unitDefID, teamID, factoryID)
	if ended then return end
	if perspective ~= getPerspective() then widget:PlayerChanged() end
	if observe(factoryID, false, "spotted") and observe(unitID, false, "spotted") then
		model.produced(state, unitID, factoryID, Spring.GetGameFrame())
	end
end

function widget:UnitGiven(unitID)
	if not ended then observe(unitID, true) end
end

function widget:UnitTaken(unitID)
	if not ended then model.remove(state, unitID) end
end

function widget:GameOver()
	rowLayout.paintDirty = true
	model.sample(state, Spring.GetGameFrame(), fullTeam)
	ended = true
end


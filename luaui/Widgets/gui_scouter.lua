local widget = widget ---@type Widget

function widget:GetInfo()
	return { name = "Scouter", desc = "Army, economy, build power and observed player focus. /scouter toggles the panel.",
		author = "26Projects, Codex", date = "December 2026", license = "GNU GPL, v2 or later",
		layer = -11, enabled = true }
end

local model = VFS.Include("LuaUI/Include/scouter_model.lua", nil, VFS.RAW_FIRST)
local definitions = model.definitions(UnitDefs, Game.speedModClasses)
local teamBarModel = VFS.Include("LuaUI/Include/scouter_team_bars.lua", nil, VFS.RAW_FIRST)
local teamBarDefinitions = teamBarModel.definitions(UnitDefs)
local teamBars, barsHeight = nil, 0
local teamBarsEnabled = true
local teamBarsY
local playerIconsY, playerIconWidth = 0, 0
local playerIconsHorizontal, playerIconsVertical = true, false
local flagCache = {}
local barsLeft, barContentHeight = 0, 0
local interval = 5 * Game.gameSpeed
local state, perspective, fullView, allyTeam
local commanderEvents = {}
local order = {}
local history, historyOffset = {}, 0
local historyRows, historyHeight, historyLineHeight = 5, 88, 14
local historyPanelWidth, historyDisplayHeight, historyRight = 288, 88, 0
local historyLines, historyWidth, historyFont, historyCount = {}, nil, nil, 0
local historyScroller, scrollerOwner
local columns = { player = 8, army = 146, eco = 190, bp = 230, focus = 240 }
local headers = { { "Player", "player", "o" }, { "Army", "army", "or" }, { "Eco", "eco", "or" },
	{ "BP", "bp", "or" }, { "Focus", "focus", "o" } }
local nextFrame, ended = 0, false
local visible = true
local anchorX, anchorY, page = 0.04, 0.88, 1
local left, bottom, right, top, scale, pageSize = 0, 0, 0, 0, 1, 12
local dragX, dragY, dragging
local scaleMultiplier = 1
local pendingScale
local scaleLeft, scaleRight, scaleY
local adjusting, controlsHeight = false, 0
local transparency, transparencyDragging = 0.2, false
local transparencyY, panelWidth = 0, 320
local vertical = true
local groupWidth, groups, rowPositions, verticalY = 320, {}, {}, 0
local restored, font
local textColor = { 1, 1, 1, 1 }
local focusColors = {
	Scaling = { 0.95, 0.80, 0.30, 1 }, ["Army buildup"] = { 1, 0.53, 0.40, 1 },
	["Expanding BP"] = { 0.42, 0.88, 0.82, 1 }, Teching = { 0.60, 0.75, 1, 1 },
	Fortifying = { 0.83, 0.69, 0.96, 1 }, Mixed = { 0.85, 0.91, 0.75, 1 },
	Spamming = { 1, 0.65, 0.25, 1 },
}

local function getPerspective()
	local spectator, full = Spring.GetSpectatingState()
	return spectator and full and "global" or "los:" .. Spring.GetMyAllyTeamID()
end

local function fullTeam(teamID)
	return fullView or Spring.GetTeamAllyTeamID(teamID) == allyTeam
end

local function shortName(name)
	local characters = {}
	for character in name:gsub("\255...", ""):gmatch("[\1-\127\194-\244][\128-\191]*") do
		characters[#characters + 1] = character
	end
	if #characters > 10 then return table.concat(characters, "", 1, 10) .. "..." end
	return table.concat(characters)
end

local function showPlayerIcons()
	if vertical then return playerIconsVertical end
	return playerIconsHorizontal
end

local function playerName(team)
	return showPlayerIcons() and team.name or (team.displayName or shortName(team.name))
end

local function playerIdentity(name, country, rank, options)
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
	local flag
	if country and country:match("^%a%a$") then
		country = country:upper()
		if flagCache[country] == nil then
			local path = "LuaUI/Images/advplayerslist/flags/" .. country .. ".png"
			flagCache[country] = VFS.FileExists(path) and path or false
		end
		flag = flagCache[country] or nil
	end
	return { name = name, flag = flag, country = country, rank = rank, skill = formatted,
		skillColor = inferred and { 190 / 255, 140 / 255, 140 / 255, 1 } or { 0.87, 0.87, 0.87, 1 } }
end

local function roster()
	for _, teamID in ipairs(Spring.GetTeamList()) do
		local _, _, _, ai, _, ally = Spring.GetTeamInfo(teamID, false)
		if teamID ~= Spring.GetGaiaTeamID() and not ai then
			local names, identity = {}, nil
			for _, playerID in ipairs(Spring.GetPlayerList(teamID, false)) do
				local name, _, spectator, _, _, _, _, country, rank, _, options = Spring.GetPlayerInfo(playerID)
				if name and not spectator then
					names[#names + 1] = name
					identity = identity or playerIdentity(name, country, rank, options)
				end
			end
			if #names > 0 then
				local team = model.addTeam(state, teamID, table.concat(names, " + "), ally, Spring.GetGameFrame())
				team.displayName = shortName(team.name)
				team.identity = identity
			end
		end
	end
	order = {}
	for teamID in pairs(state.teams) do order[#order + 1] = teamID end
	table.sort(order, function(a, b)
		local x, y = state.teams[a].ally, state.teams[b].ally
		return x < y or (x == y and a < b)
	end)
end

local function insertHistory(event)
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
	local lab, started = model.observe(state, unitID, defID, teamID, progress, Spring.GetGameFrame(), baseline)
	if started and not baseline then notify(teamID, started, reason == "created" and "started" or "construction") end
	if lab and not baseline then notify(teamID, lab, (reason == "finished" or watchedConstruction) and "online" or "spotted") end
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
	teamBars = teamBarsEnabled and teamBarModel.collect(Spring, teamBarDefinitions, fullView, Game.mapSizeX, Game.mapSizeZ) or nil
	nextFrame = Spring.GetGameFrame() + interval
end

local function reset()
	perspective = getPerspective()
	fullView = perspective == "global"
	allyTeam = Spring.GetMyAllyTeamID()
	state = model.new(definitions, Game.gameSpeed)
	order, history, historyOffset, page = {}, {}, 0, 1
	historyLines, historyWidth = {}, nil
	teamBars = nil
	commanderEvents = {}
	roster()
end

function widget:Initialize()
	reset()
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
	end
	restored = nil
	sample(true)
end

function widget:PlayerChanged()
	if ended then return end
	if perspective ~= getPerspective() then reset(); sample(true) else roster() end
end

function widget:GameFrame(frame)
	if not ended and frame >= nextFrame then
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
	model.sample(state, Spring.GetGameFrame(), fullTeam)
	teamBars = teamBarsEnabled and teamBarModel.collect(Spring, teamBarDefinitions, fullView, Game.mapSizeX, Game.mapSizeZ) or nil
	ended = true
end

local function color(r, g, b, a)
	textColor = type(r) == "table" and r or { r, g, b, a or 1 }
	gl.Color(unpack(textColor))
end

local function printText(value, x, y, size, options)
	if font then
		font:Begin(true)
		font:SetTextColor(unpack(textColor)); font:SetOutlineColor(0, 0, 0, 1)
		font:Print(tostring(value), x, y, size * scale, options or "o")
		font:End()
	else gl.Text(tostring(value), x, y, size * scale, options or "o") end
end

local function fit(value, size, maxWidth)
	value = value:gsub("\255...", "")
	local measure = font and function(s) return font:GetTextWidth(s) end or gl.GetTextWidth
	if measure(value) * size <= maxWidth then return value end
	while #value > 0 and measure(value .. "...") * size > maxWidth do value = value:sub(1, -2) end
	return value .. "..."
end

local function compact(value)
	if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
	if value >= 1000 then return string.format("%.1fk", value / 1000) end
	return tostring(math.floor(value + 0.5))
end

local function wrapMessage(message, maxWidth)
	local lines, line = {}, ""
	local measure = font and function(s) return font:GetTextWidth(s) end or gl.GetTextWidth
	for word in message:gsub("\255...", ""):gmatch("%S+") do
		local joined = line == "" and word or line .. " " .. word
		if measure(joined) * 10 <= maxWidth then
			line = joined
		else
			if line ~= "" then lines[#lines + 1], line = line, "" end
			for character in word:gmatch("[\1-\127\194-\244][\128-\191]*") do
				if line ~= "" and measure(line .. character) * 10 > maxWidth then
					lines[#lines + 1], line = line, ""
				end
				line = line .. character
			end
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return lines
end

local function layoutHistory()
	if historyWidth ~= historyPanelWidth or historyFont ~= font or historyCount ~= #history then
		local anchor = historyOffset > 0 and historyLines[historyOffset + 1]
		historyLines = {}
		for index = #history, 1, -1 do
			local event = history[index]
			for part, line in ipairs(wrapMessage(event.message, historyPanelWidth - 80)) do
				historyLines[#historyLines + 1] = { event = event, part = part, text = line }
				if anchor and event == anchor.event and part == anchor.part then historyOffset = #historyLines - 1 end
			end
		end
		historyWidth, historyFont, historyCount = historyPanelWidth, font, #history
	end
	historyOffset = math.max(0, math.min(historyOffset, #historyLines - historyRows))
end

local function layout()
	local width, height = Spring.GetViewGeometry()
	local nameWidth = vertical and 72 or 92
	for _, team in pairs(state.teams) do
		local name = playerName(team)
		local measured = font and font:GetTextWidth(name) or gl.GetTextWidth(name)
		nameWidth = math.max(nameWidth, measured * 11)
	end
	playerIconWidth = 0
	if showPlayerIcons() then
		playerIconWidth = 34
		for _, team in pairs(state.teams) do
			local skill = team.identity and team.identity.skill or "?"
			local measured = font and font:GetTextWidth(skill) or gl.GetTextWidth(skill)
			playerIconWidth = math.max(playerIconWidth, 34 + measured * 10)
		end
	end
	local extra = nameWidth - 92 - (vertical and 12 or 0) + playerIconWidth
	local resourceWidth = 32
	local columnTightening = vertical and 0 or 6
	columns.player = 8 + playerIconWidth
	columns.storage = columns.player + nameWidth + 4
	groupWidth = 320 + extra + resourceWidth - 2 * columnTightening
	groups = { {} }
	if vertical then
		groups[1] = order
	else
		local lastAlly
		for _, teamID in ipairs(order) do
			local ally = state.teams[teamID].ally
			if lastAlly ~= nil and ally ~= lastAlly then groups[#groups + 1] = {} end
			groups[#groups][#groups[#groups] + 1] = teamID
			lastAlly = ally
		end
	end
	panelWidth = groupWidth * #groups + (vertical and 0 or 288) + ((teamBars and not vertical) and 288 or 0)
	historyPanelWidth = vertical and panelWidth or 288
	local bottomHistoryHeight = vertical and historyHeight or 0
	local rowCount = 0
	for _, group in ipairs(groups) do rowCount = math.max(rowCount, #group) end
	controlsHeight = adjusting and 116 or 0
	barContentHeight = teamBars and (20 + 18 * #teamBarModel.metrics) or 0
	barsHeight = vertical and barContentHeight or 0
	columns.army, columns.eco = 146 + extra + resourceWidth, 190 + extra + resourceWidth - columnTightening
	columns.bp, columns.focus = 230 + extra + resourceWidth - 2 * columnTightening, 240 + extra + resourceWidth - 2 * columnTightening
	scale = math.min(math.max(0.4, Spring.GetConfigFloat("ui_scale", 1) * scaleMultiplier),
		width / (panelWidth + 20), height / (41 + bottomHistoryHeight + controlsHeight + math.max(barContentHeight, historyHeight) + 28))
	pageSize = math.max(1, math.min(16, math.floor((height / scale - 41 - bottomHistoryHeight - controlsHeight - barsHeight) / (vertical and 28 or 20))))
	local pages = math.max(1, math.ceil(rowCount / pageSize))
	page = math.max(1, math.min(page, pages))
	rowPositions = {}
	local contentHeight = 0
	for column, group in ipairs(groups) do
		local offset, previousAlly = 0, nil
		for index = (page - 1) * pageSize + 1, math.min(page * pageSize, #group) do
			local teamID = group[index]
			local ally = state.teams[teamID].ally
			local separator = previousAlly ~= nil and previousAlly ~= ally
			if separator then offset = offset + 8 end
			rowPositions[#rowPositions + 1] = { teamID = teamID, column = column, offset = offset, separator = separator }
			offset, previousAlly = offset + 20, ally
		end
		contentHeight = math.max(contentHeight, offset)
	end
	if not vertical then contentHeight = math.max(contentHeight, barContentHeight, historyHeight) end
	historyDisplayHeight = vertical and historyHeight or (15 + contentHeight)
	historyRows = math.max(1, math.floor((historyDisplayHeight - 18) / historyLineHeight))
	local panelHeight = (41 + bottomHistoryHeight + controlsHeight + barsHeight + contentHeight) * scale
	left = math.max(0, math.min(anchorX * width, width - panelWidth * scale))
	top = math.min(height, math.max(panelHeight, anchorY * height))
	right, bottom = left + panelWidth * scale, top - panelHeight
	barsLeft = left + (vertical and 0 or 288 + groupWidth) * scale
	historyRight = left + historyPanelWidth * scale
	scaleLeft, scaleRight, scaleY = left + 94 * scale, right - 50 * scale, top - 56 * scale
	transparencyY = scaleY + 20 * scale
	verticalY = scaleY - 24 * scale
	teamBarsY = verticalY - 22 * scale
	playerIconsY = teamBarsY - 22 * scale
	layoutHistory()
	local scroller = WG.FlowUI and WG.FlowUI.Scroller
	if scrollerOwner ~= scroller then historyScroller, scrollerOwner = nil, scroller end
	if scroller and scroller.new then
		historyScroller = historyScroller or scroller.new(function()
			return #historyLines * historyLineHeight * scale, historyOffset * historyLineHeight * scale,
				math.max(0, #historyLines - historyRows)
		end)
		historyScroller:setRect(left + 6 * scale, bottom + 4 * scale,
			left + 6 * scale + scroller.width(scale), bottom + (historyDisplayHeight - 18) * scale)
	end
end

local function panel(x1, y1, x2, y2)
	gl.Texture(false)
	local opacity = 1 - transparency
	if opacity <= 0 then return end
	if WG.FlowUI and WG.FlowUI.Draw.Element then
		WG.FlowUI.Draw.Element(x1, y1, x2, y2, 1, 1, 1, 1, 1, 1, 1, 1, opacity)
	else color(0.05, 0.05, 0.05, opacity); gl.Rect(x1, y1, x2, y2) end
end

local function available()
	return not Spring.IsGUIHidden() and not (WG.topbar and WG.topbar.showingQuit and WG.topbar.showingQuit())
end

local function timestamp(frame)
	local seconds = math.floor(frame / Game.gameSpeed)
	return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function eventColor(event)
	if event.kind == "commander_died" then color(0.95, 0.45, 0.40, 1)
	elseif event.kind == "commander_selfd" then color(1, 0.65, 0.25, 1)
	elseif event.kind == "commander_resurrected" then color(0.9, 0.5, 1, 1)
	elseif event.kind == "started" or event.kind == "construction" then color(0.35, 0.95, 0.45, 1)
	else color(0.96, 0.85, 0.4, 1) end
end

local function drawHistory()
	panel(left + 5 * scale, bottom + 4 * scale, historyRight - 5 * scale, bottom + (historyDisplayHeight - 1) * scale)
	if historyScroller then
		local x, y = Spring.GetMouseState()
		historyScroller:draw(historyScroller:isOverThumb(x, y))
	end
	for row = 1, historyRows do
		local line = historyLines[historyOffset + row]
		if line then
			local event = line.event
			local y = bottom + (historyDisplayHeight - 20 - (row - 1) * historyLineHeight) * scale
			color(0.78, 0.82, 0.86, 1)
			if line.part == 1 or row == 1 then printText(timestamp(event.frame), left + 22 * scale, y, 10) end
			eventColor(event)
			printText(line.text, left + 66 * scale, y, 10)
		end
	end
end

local function drawSlider(label, value, fraction, y)
	color(0.9, 0.93, 0.96, 1)
	printText(label, left + 8 * scale, y - 3 * scale, 10)
	printText(math.floor(value * 100 + 0.5) .. "%", right - 8 * scale, y - 3 * scale, 10, "or")
	local knobX = scaleLeft + (scaleRight - scaleLeft) * fraction
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Slider and draw.SliderKnob then
		draw.Slider(scaleLeft, y - 2 * scale, scaleRight, y + 2 * scale)
		draw.SliderKnob(knobX, y, 5 * scale)
	else
		color(0.35, 0.35, 0.35, 1)
		gl.Rect(scaleLeft, y - 2 * scale, scaleRight, y + 2 * scale)
		color(0.85, 0.85, 0.85, 1)
		gl.Rect(knobX - 3 * scale, y - 6 * scale, knobX + 3 * scale, y + 6 * scale)
	end
end

local function drawToggle(label, value, y)
	color(0.9, 0.93, 0.96, 1)
	printText(label, left + 8 * scale, y - 3 * scale, 10)
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Toggle then
		local mx, my = Spring.GetMouseState()
		draw.Toggle(scaleLeft, y - 7 * scale, scaleLeft + 36 * scale, y + 7 * scale,
			value, mx >= scaleLeft and mx <= scaleLeft + 36 * scale and math.abs(my - y) <= 7 * scale)
	else
		color(value and 0.3 or 0.35, value and 0.75 or 0.35, 0.35, 1)
		gl.Rect(scaleLeft, y - 7 * scale, scaleLeft + 36 * scale, y + 7 * scale)
	end
	color(0.9, 0.93, 0.96, 1)
	printText(value and "On" or "Off", scaleLeft + 44 * scale, y - 3 * scale, 10)
end

local function drawTeamBars()
	if not teamBars then return end
	local mouseX, mouseY = Spring.GetMouseState()
	local x1 = barsLeft + 32 * scale
	local x2 = vertical and right - 8 * scale or barsLeft + 280 * scale
	local y = top - (36 + controlsHeight) * scale
	if not vertical then
		color(0.7, 0.7, 0.7, 0.4)
		gl.Rect(barsLeft - 0.5 * scale, bottom + 4 * scale,
			barsLeft + 0.5 * scale, top - (26 + controlsHeight) * scale)
	end
	for index, side in ipairs(teamBars) do
		color(Spring.GetTeamColor(side.teamID))
		printText("Team " .. (side.id + 1), index == 1 and x1 or x2, y, 10, index == 1 and "o" or "or")
	end
	for index = 1, #teamBarModel.metrics do
		local metric = teamBarModel.metrics[index]
		local a, b = teamBars[1].values[metric.key], teamBars[2].values[metric.key]
		local share, lead = teamBarModel.balance(teamBars[1].values[metric.comparison or metric.key],
			teamBars[2].values[metric.comparison or metric.key])
		local cy = y - index * 18 * scale
		local split = x1 + (x2 - x1) * share
		local leftEnd, rightStart = split, split
		if metric.percent then
			leftEnd, rightStart = x1 + (x2 - x1) * (a or 0) / 100, x2 - (x2 - x1) * (b or 0) / 100
		end
		panel(x1, cy - 4 * scale, x2, cy + 11 * scale)
		color(0.12, 0.12, 0.12, 1)
		gl.Rect(x1, cy - 3 * scale, x2, cy + 10 * scale)
		for sideIndex, bounds in ipairs({ { x1, leftEnd }, { rightStart, x2 } }) do
			local r, g, blue = Spring.GetTeamColor(teamBars[sideIndex].teamID)
			color(r * 0.6, g * 0.6, blue * 0.6, 1)
			gl.Rect(bounds[1], cy - 3 * scale, bounds[2], cy + 10 * scale)
		end
		color(1, 1, 1, 1)
		gl.Texture(metric.icon)
		gl.TexRect(barsLeft + 7 * scale, cy - 5 * scale, barsLeft + 25 * scale, cy + 13 * scale)
		gl.Texture(false)
		if WG.tooltip and mouseX >= barsLeft + 7 * scale and mouseX <= x2
			and mouseY >= cy - 5 * scale and mouseY < cy + 13 * scale then
			WG.tooltip.ShowTooltip("scouter_team_bar", metric.description)
		end
		printText(a and (metric.percent and string.format("%.0f%%", a) or compact(a)) or "?", x1 + 4 * scale, cy, 10)
		printText(b and (metric.percent and string.format("%.0f%%", b) or compact(b)) or "?", x2 - 4 * scale, cy, 10, "or")
		printText(lead, (x1 + x2) / 2, cy, 9, "oc")
	end
end

local function groupLeft(column)
	local offset = (column - 1) * groupWidth + (vertical and 0 or 288)
	if teamBars and not vertical and column > 1 then offset = offset + 288 end
	return left + offset * scale
end

local function drawPlayerIdentity(team, x, y)
	local identity = team.identity
	if playerIconWidth == 0 or not identity then return end
	x = x + 8 * scale
	color(1, 1, 1, 1)
	if identity.flag then
		gl.Texture(identity.flag)
		gl.TexRect(x + 16 * scale, y - scale, x + 30 * scale, y + 9 * scale)
	end
	local rank = tonumber(identity.rank)
	if rank and rank >= 0 and rank <= 7 and rank == math.floor(rank) then
		gl.Texture(":lc:LuaUI/Images/advplayerslist/ranks/" .. (rank + 1) .. ".png")
		gl.TexRect(x, y - 3 * scale, x + 14 * scale, y + 12 * scale)
	end
	gl.Texture(false)
	color(identity.skillColor)
	printText(identity.skill, x + 32 * scale, y, 10)
	local mx, my = Spring.GetMouseState()
	if WG.tooltip and mx >= x and mx <= x + playerIconWidth * scale and my >= y - 4 * scale and my <= y + 13 * scale then
		local offset = (mx - x) / scale
		local description = offset < 15 and ("Chevron rank: " .. (rank and tostring(rank + 1) or "Unknown"))
			or offset < 31 and ("Country: " .. (identity.country or "Unknown"))
			or ("OpenSkill: " .. identity.skill)
		WG.tooltip.ShowTooltip("scouter_player_identity", identity.name .. "\n" .. description)
	end
end

local function drawPlayerResources(team, x, y)
	x = x + columns.storage * scale
	local resources = team.resources
	for index, key in ipairs({ "metal", "energy" }) do
		local cy = y + (index == 1 and 7 or 3) * scale
		local capacity = resources and resources[key .. "Storage"]
		local fraction = capacity and capacity > 0 and resources[key] / capacity or 0
		color(1, 1, index == 1 and 1 or 0, 0.18)
		gl.Texture(":lc:LuaUI/Images/advplayerslist/resbarBg.png")
		gl.TexRect(x, cy - scale, x + 24 * scale, cy + scale)
		if resources then
			color(1, 1, index == 1 and 1 or 0, 1)
			gl.Texture(":lc:LuaUI/Images/advplayerslist/resbar.png")
			gl.TexRect(x, cy - scale, x + 24 * scale * fraction, cy + scale)
		end
	end
	gl.Texture(false)
	if not resources then
		color(0.7, 0.72, 0.75, 1)
		printText("?", x + 12 * scale, y, 9, "oc")
	end
	local mx, my = Spring.GetMouseState()
	if WG.tooltip and mx >= x and mx <= x + 24 * scale and my >= y - 2 * scale and my <= y + 11 * scale then
		local message = resources and ("Metal: " .. compact(resources.metal) .. " / " .. compact(resources.metalStorage)
			.. "\nEnergy: " .. compact(resources.energy) .. " / " .. compact(resources.energyStorage)) or "Current stores unavailable"
		WG.tooltip.ShowTooltip("scouter_player_resources", team.name .. "\n" .. message)
	end
end

function widget:DrawScreen()
	if not available() then return end
	font = WG.fonts and WG.fonts.getFont(2, 1, 0.2, 2)
	layout()
	if visible then
		panel(left, bottom, right, top)
		panel(left, top - 22 * scale, right, top)
		color(0.95, 0.95, 0.95, 1)
		printText("Scouter", left + 8 * scale, top - 15 * scale, 12)
		color(0.75, 0.8, 0.85, 1)
		printText(fullView and "Full vision" or "Allies + scouted", left + 80 * scale, top - 15 * scale, 9)
		local draw = WG.FlowUI and WG.FlowUI.Draw
		if draw and draw.Button then
			color(1, 1, 1, 1)
			draw.Button(right - 72 * scale, top - 20 * scale, right - 2 * scale, top - 2 * scale)
		else
			color(0.2, 0.24, 0.28, 1)
			gl.Rect(right - 72 * scale, top - 20 * scale, right - 2 * scale, top - 2 * scale)
		end
		color(adjusting and 1 or 0.9, adjusting and 0.85 or 0.93, adjusting and 0.4 or 0.96, 1)
		printText("Adjust UI", right - 37 * scale, top - 15 * scale, 9, "oc")
		if adjusting then
			drawSlider("Transparency", transparency, transparency, transparencyY)
			local multiplier = pendingScale or scaleMultiplier
			drawSlider("Scale", multiplier, (multiplier - 0.75) / 0.75, scaleY)
			drawToggle("Vertical", vertical, verticalY)
			drawToggle("Team bars", teamBarsEnabled, teamBarsY)
			drawToggle("Detail Players", showPlayerIcons(), playerIconsY)
		end
		drawTeamBars()
		for column in ipairs(groups) do
			if column > 1 or not vertical then
				local x = groupLeft(column)
				color(0.7, 0.7, 0.7, 0.4)
				gl.Rect(x - 0.5 * scale, bottom + (vertical and historyHeight or 4) * scale,
					x + 0.5 * scale, top - (26 + controlsHeight + barsHeight) * scale)
			end
			color(0.95, 0.95, 0.95, 1)
			for _, header in ipairs(headers) do
				printText(header[1], groupLeft(column) + columns[header[2]] * scale,
					top - (38 + controlsHeight + barsHeight) * scale, 10, header[3])
			end
		end
		for _, position in ipairs(rowPositions) do
			local teamID = position.teamID
			local team = state.teams[teamID]
			local x = groupLeft(position.column)
			local y = top - (57 + controlsHeight + barsHeight + position.offset) * scale
			if position.separator then
				color(0.7, 0.7, 0.7, 0.4)
				gl.Rect(x + 5 * scale, y + 16 * scale, x + (groupWidth - 5) * scale, y + 17 * scale)
			end
			drawPlayerIdentity(team, x, y)
			color(Spring.GetTeamColor(teamID))
			printText(playerName(team), x + columns.player * scale, y, 11)
			drawPlayerResources(team, x, y)
			local prefix = team.estimated and "~" or ""
			color(0.95, 0.95, 0.95, 1)
			printText(team.lastSeen and prefix .. compact(team.army) or "?", x + columns.army * scale, y, 10, "or")
			printText(team.lastSeen and prefix .. compact(team.eco) or "?", x + columns.eco * scale, y, 10, "or")
			printText(team.lastSeen and prefix .. compact(team.buildPower) or "?", x + columns.bp * scale, y, 10, "or")
			color(focusColors[team.focus] or { 0.7, 0.72, 0.75, 1 })
			printText(fit(team.focus, 10, 72), x + columns.focus * scale, y, 10)
		end
		drawHistory()
	end
	color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if not visible or not available() then return false end
	layout()
	return x >= left and x <= right and y >= bottom and y <= top
end

function widget:GetTooltip(x, y)
	if not widget:IsAbove(x, y) then return "" end
	if y > top - 22 * scale and x >= right - 72 * scale and x <= right - 2 * scale then
		return adjusting and "Close UI adjustments" or "Open transparency, scale and layout controls"
	end
	if adjusting and math.abs(y - verticalY) <= 9 * scale then
		return "Vertical: On stacks teams; Off places history on the left, team bars between the player lists."
	end
	if adjusting and math.abs(y - transparencyY) <= 9 * scale then
		return "Background transparency: 0% opaque, 100% transparent. Text and numbers stay visible."
	end
	if adjusting and math.abs(y - scaleY) <= 10 * scale then
		return "Scouter scale: 75%-150% of BAR's standard UI scale. Release the slider to resize. Saved independently; limited to fit the screen."
	end
	if adjusting and math.abs(y - teamBarsY) <= 9 * scale then
		return "Team comparison bars: shown with full spectator vision and two opposing teams."
	end
	if adjusting and math.abs(y - playerIconsY) <= 9 * scale then
		return "Show country flag, OpenSkill rating and rank chevron. Saved separately for horizontal and vertical layouts."
	end
	if teamBars and x >= barsLeft and x <= (vertical and right or barsLeft + 288 * scale)
		and y <= top - (22 + controlsHeight) * scale
		and y > top - (22 + controlsHeight + barContentHeight) * scale then
		local index = math.floor((top - (36 + controlsHeight) * scale - y + 11 * scale) / (18 * scale))
		local metric = teamBarModel.metrics[index]
		return metric and (metric.description .. ". Center: percentage lead over the other team.") or "Team comparison"
	end
	return "Scouter: observed information only. Army = mobile combat unit value; Eco = resource structure value.\n"
		.. "Values use metal + energy/60 and include partial construction. Commanders and static defenses are excluded from Army.\n"
		.. "BP = completed builders and labs, including commanders; capacity, not current spending.\n"
		.. "Focus estimates recent construction progress, not combat losses. Transfers and first sightings are not new spending.\n"
		.. "Expanding BP requires 200+ metal-equivalent BP investment, a 55%+ share, and a net gain in completed BP over 20 seconds.\n"
		.. "Focus uses the last 20 game seconds. Spamming: 50%+ investment in T1 combat, 4+ completions from 2+ T1 labs in 20s, after a completed T2 lab or 6k Eco value.\n"
		.. "Enemy ~ totals retain last seen units; unseen losses cannot be known. Quiet does not prove inactivity.\n"
		.. "Lab alerts announce the first completed factory of each tech/family as online. Existing completed labs first discovered later are spotted.\n"
		.. "Green messages announce first T2/T3 lab starts or sightings under construction. Completion messages stay gold.\n"
		.. "Existing labs at widget load are recorded silently. Messages appear only in Lab history."
		.. "\nLab history is newest first and remains for this match. Scroll inside it to browse. Times are game time."
end

local function setPendingScale(x)
	local fraction = math.max(0, math.min(1, (x - scaleLeft) / (scaleRight - scaleLeft)))
	pendingScale = math.floor((0.75 + 0.75 * fraction) * 100 + 0.5) / 100
end

local function setTransparency(x)
	transparency = math.max(0, math.min(1, (x - scaleLeft) / (scaleRight - scaleLeft)))
end

function widget:MousePress(x, y, button)
	if button ~= 1 or not widget:IsAbove(x, y) then return false end
	if historyScroller and x >= historyScroller.px and x <= historyScroller.sx
		and y >= historyScroller.py and y <= historyScroller.sy then
		local offset = historyScroller:press(y)
		if offset then historyOffset = offset end
	elseif adjusting and math.abs(y - verticalY) <= 9 * scale and x >= scaleLeft and x <= scaleLeft + 36 * scale then
		vertical, page = not vertical, 1
		layout()
	elseif adjusting and math.abs(y - teamBarsY) <= 9 * scale and x >= scaleLeft and x <= scaleLeft + 36 * scale then
		teamBarsEnabled = not teamBarsEnabled
		teamBars = teamBarsEnabled and teamBarModel.collect(Spring, teamBarDefinitions, fullView, Game.mapSizeX, Game.mapSizeZ) or nil
		layout()
	elseif adjusting and math.abs(y - playerIconsY) <= 9 * scale and x >= scaleLeft and x <= scaleLeft + 36 * scale then
		if vertical then playerIconsVertical = not playerIconsVertical else playerIconsHorizontal = not playerIconsHorizontal end
		layout()
	elseif adjusting and math.abs(y - transparencyY) <= 8 * scale and x >= scaleLeft - 6 * scale and x <= scaleRight + 6 * scale then
		transparencyDragging = true
		setTransparency(x)
	elseif adjusting and math.abs(y - scaleY) <= 8 * scale and x >= scaleLeft - 6 * scale and x <= scaleRight + 6 * scale then
		setPendingScale(x)
	elseif y > top - 22 * scale then
		if x >= right - 72 * scale and x <= right - 2 * scale then
			adjusting = not adjusting
			pendingScale, transparencyDragging, dragging = nil, false, false
			layout()
		else dragging, dragX, dragY = true, x - left, y - top end
	end
	return true
end

function widget:MouseMove(x, y)
	if historyScroller and historyScroller:isDragging() then
		local offset = historyScroller:drag(y, true)
		if offset then historyOffset = offset end
	elseif transparencyDragging then setTransparency(x)
	elseif pendingScale then setPendingScale(x)
	elseif dragging then
		local width, height = Spring.GetViewGeometry()
		anchorX, anchorY = (x - dragX) / width, (y - dragY) / height
	end
end

function widget:MouseRelease()
	if historyScroller then historyScroller:drag(0, false) end
	if pendingScale then scaleMultiplier, pendingScale = pendingScale, nil; layout() end
	dragging, transparencyDragging = false, false
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not widget:IsAbove(x, y) then return false end
	if x <= historyRight and y <= bottom + historyDisplayHeight * scale then
		historyOffset = historyOffset + (up and 1 or -1)
	else page = page + (up and -1 or 1) end
	layout()
	return true
end

function widget:TextCommand(command)
	if command == "scouter" then visible = not visible; return true end
end

function widget:GetConfigData()
	local labs = {}
	if state then for teamID, team in pairs(state.teams) do labs[teamID] = team.labs end end
	return { visible = visible, x = anchorX, y = anchorY, scaleMultiplier = scaleMultiplier, transparency = transparency, vertical = vertical,
		teamBarsEnabled = teamBarsEnabled,
		playerIconsHorizontal = playerIconsHorizontal, playerIconsVertical = playerIconsVertical,
		gameID = Game.gameID, perspective = perspective, labs = labs, history = history }
end

function widget:SetConfigData(data)
	if type(data) ~= "table" then return end
	visible = data.visible ~= false
	vertical = data.vertical ~= false
	teamBarsEnabled = data.teamBarsEnabled ~= false
	playerIconsHorizontal = data.playerIconsHorizontal ~= false
	playerIconsVertical = data.playerIconsVertical == true
	if state then teamBars = teamBarsEnabled and teamBarModel.collect(Spring, teamBarDefinitions, fullView, Game.mapSizeX, Game.mapSizeZ) or nil end
	if type(data.transparency) == "number" then transparency = math.max(0, math.min(1, data.transparency)) end
	if type(data.scaleMultiplier) == "number" then scaleMultiplier = math.max(0.75, math.min(1.5, data.scaleMultiplier)) end
	if type(data.x) == "number" then anchorX = math.max(0, math.min(1, data.x)) end
	if type(data.y) == "number" then anchorY = math.max(0, math.min(1, data.y)) end
	if Game.gameID and data.gameID == Game.gameID and type(data.labs) == "table" then
		local valid = true
		for teamID, labs in pairs(data.labs) do
			if type(teamID) ~= "number" or type(labs) ~= "table" then valid = false end
		end
		if data.history ~= nil then
			if type(data.history) ~= "table" then valid = false
			else
				for _, event in ipairs(data.history) do
					if type(event) ~= "table" or type(event.message) ~= "string"
						or type(event.frame) ~= "number" or event.frame < 0 then valid = false end
				end
			end
		end
		if valid then restored = data end
	end
end

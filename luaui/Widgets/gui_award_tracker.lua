local widget = widget ---@type Widget

function widget:GetInfo()
	return {
		name = "Cow Farmer",
		desc = "Estimated award ranks beside the player menu, refreshed every 5 seconds. /cowfarmer toggles the panel.",
		author = "26Projects, Codex",
		date = "December 2026",
		license = "GNU GPL, v2 or later",
		layer = -10,
		enabled = true,
	}
end

local model = VFS.Include("LuaUI/Include/award_tracker_model.lua", nil, VFS.RAW_FIRST)
local definitions = model.classify(UnitDefs)
local interval = 5 * Game.gameSpeed
local teams, rows, snapshot = {}, {}, {}
local scope, nextFrame, startedFrame
local visible, ended = true, false
local anchorX, anchorY = 0.32, 0.78
local left, bottom, right, top, scale = 0, 0, 0, 0, 1
local dragging, dragX, dragY
local transparency = 0.25
local sliding = false
local adjusting = false
local sliderLeft, sliderRight, sliderY
local controlsLeft, controlsBottom, controlsRight, controlsTop
local attached, attachedRows = false, nil
local font
local textColor = { 1, 1, 1, 1 }
local cowTexture = ":l:LuaRules/Images/cow.png"
local pulseTime = 0
local hasDataUpdate = false
local restored
local categories = {
	{ key = "combat", label = "Combat", color = { 0.90, 0.27, 0.25, 1 } },
	{ key = "economy", label = "Eco", color = { 0.96, 0.70, 0.20, 1 } },
	{ key = "efficiency", label = "Eff", color = { 0.28, 0.65, 0.96, 1 } },
}

local function getScope()
	local spectator, fullView = Spring.GetSpectatingState()
	if spectator and fullView then return "global" end
	return "allies:" .. Spring.GetMyAllyTeamID()
end

local function refreshRoster(preserveScope)
	local newScope = preserveScope and scope or getScope()
	if scope ~= newScope then
		if scope and newScope == "global" then
			snapshot = {}
		else
			teams, snapshot = {}, {}
			startedFrame = Spring.GetGameFrame()
		end
		scope = newScope
	end
	rows = {}
	for _, id in ipairs(Spring.GetTeamList()) do
		local _, _, _, ai, _, ally = Spring.GetTeamInfo(id, false)
		if id ~= Spring.GetGaiaTeamID() and not ai
			and (scope == "global" or ally == Spring.GetMyAllyTeamID()) then
			local team = teams[id]
			local members = team and team.members or {}
			local known = {}
			for _, member in ipairs(members) do known[member.id] = member end
			for _, playerID in ipairs(Spring.GetPlayerList(id, false)) do
				local name, _, spectator = Spring.GetPlayerInfo(playerID, false)
				if known[playerID] then
					known[playerID].name = name or known[playerID].name
				elseif name and not spectator then
					members[#members + 1] = { id = playerID, name = name }
				end
			end
			if #members > 0 then
				team = team or { all = 0, combat = 0, economy = 0 }
				team.players, team.members, team.ally = #members, members, ally
				teams[id] = team
			end
		end
	end
	-- Keep the match roster even after the engine stops listing a player or team.
	for id, team in pairs(teams) do
		for _, member in ipairs(team.members) do
			rows[#rows + 1] = { id = member.id, name = member.name, team = id, ally = team.ally or -1 }
		end
	end
	table.sort(rows, function(a, b)
		if a.ally ~= b.ally then return a.ally < b.ally end
		if a.team ~= b.team then return a.team < b.team end
		return a.id < b.id
	end)
end

local function sample(preserveScope, initial)
	refreshRoster(preserveScope)
	for id, team in pairs(teams) do
		local count = Spring.GetTeamStatsHistory(id)
		local history = count and count > 0 and Spring.GetTeamStatsHistory(id, count, count)
		local stats = history and history[1]
		if stats then
			team.used = stats.energyUsed + 60 * stats.metalUsed
			team.produced = stats.energyProduced + 60 * stats.metalProduced
		end
	end
	snapshot = model.snapshot(teams, snapshot)
	if not initial then hasDataUpdate = true end
end

function widget:Initialize()
	if restored and restored.gameID == Game.gameID and restored.scope == getScope()
		and restored.frame <= Spring.GetGameFrame() then
		for id, saved in pairs(restored.teams) do
			if type(saved.members) == "table" and type(saved.players) == "number" then
				teams[id] = saved
			end
		end
		scope, startedFrame = restored.scope, restored.startedFrame
	end
	restored = nil
	hasDataUpdate = false
	sample(false, true)
	nextFrame = Spring.GetGameFrame() + interval
end

function widget:PlayerChanged()
	if ended then return end
	sample(false, true)
	nextFrame = Spring.GetGameFrame() + interval
end

-- BAR's visibility-filtered proxy supplies attacker team attribution to LuaUI.
function widget:UnitDestroyedByTeam(unitID, unitDefID, unitTeam, attackerTeam)
	if getScope() ~= scope then widget:PlayerChanged() end
	local team, def = teams[attackerTeam], definitions[unitDefID]
	if ended or not team or not def or not unitTeam or Spring.AreTeamsAllied(unitTeam, attackerTeam) then return end
	team.all = team.all + def.cost
	if def.category then team[def.category] = team[def.category] + def.cost end
end

function widget:GameFrame(frame)
	if not ended and frame >= nextFrame then
		sample()
		nextFrame = frame + interval
	end
end

function widget:GameOver()
	sample(true)
	ended = true
end

local function layout()
	local width, height = Spring.GetViewGeometry()
	local panel = WG.advplayerlist_api
	local position = panel and panel.GetPosition and panel.GetPosition()
	attached = position and panel.GetVisiblePlayerRows and position[1] > position[3] or false
	if attached then
		scale = position[5]
		right, top, bottom = position[2], position[1] + 43 * scale, position[3]
		left = right - 153 * scale
		attachedRows = panel.GetVisiblePlayerRows()
		if left < 0 or top > height or top - bottom < 81 * scale then attached = false end
	end
	if not attached then
		scale = math.max(0.55, math.min(Spring.GetConfigFloat("ui_scale", 1), width / 500, height / (104 + #rows * 29)))
		local panelWidth, panelHeight = 470 * scale, (84 + #rows * 29) * scale
		left = math.max(0, math.min(anchorX * width, width - panelWidth))
		top = math.min(height, math.max(panelHeight, anchorY * height))
		right, bottom = left + panelWidth, top - panelHeight
	end
	controlsLeft, controlsRight = left, right
	controlsBottom, controlsTop = top, top + 38 * scale
	if controlsTop > height then
		controlsRight = left
		controlsLeft = math.max(0, left - (right - left))
		controlsTop, controlsBottom = top, top - 38 * scale
		if controlsRight - controlsLeft < 120 * scale then
			controlsLeft, controlsRight = left, right
		end
	end
	sliderLeft, sliderRight, sliderY = controlsLeft + 14 * scale, controlsRight - 14 * scale, controlsBottom + 10 * scale
end

local function color(r, g, b, a)
	textColor = type(r) == "table" and r or { r, g, b, a or 1 }
	gl.Color(unpack(textColor))
end

local function text(value, x, y, size, options)
	if font then
		font:Begin(true)
		font:SetTextColor(unpack(textColor))
		font:SetOutlineColor(0, 0, 0, 1)
		font:Print(tostring(value), x, y, size * scale, options or "o")
		font:End()
	else
		gl.Text(value, x, y, size * scale, options or "o")
	end
end

local function panelRect(x1, y1, x2, y2, lower, upper)
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Element then
		if lower[4] > 0 then
			draw.Element(x1, y1, x2, y2, 1, attached and 0 or 1, attached and 0 or 1, 1,
				1, attached and 0 or 1, attached and 0 or 1, 1, lower[4])
		end
	elseif draw and draw.RectRound then
		draw.RectRound(x1, y1, x2, y2, 3 * scale, 1, attached and 0 or 1,
			attached and 0 or 1, 1, lower, upper)
	else
		color(lower)
		gl.Rect(x1, y1, x2, y2)
	end
end

local function circle(x, y, radius)
	gl.BeginEnd(GL.TRIANGLE_FAN, function()
		gl.Vertex(x, y)
		for i = 0, 32 do
			local angle = i * math.pi / 16
			gl.Vertex(x + math.cos(angle) * radius, y + math.sin(angle) * radius)
		end
	end)
end

local function arrowShape(x, y, direction, padding, rowScale)
	local iconScale = rowScale * 0.9
	if direction == 0 then
		gl.Rect(x - (4 + padding) * iconScale, y - (1 + padding) * iconScale,
			x + (4 + padding) * iconScale, y + (1 + padding) * iconScale)
		return
	end
	gl.BeginEnd(GL.TRIANGLES, function()
		gl.Vertex(x, y + direction * (6 + padding) * iconScale)
		gl.Vertex(x - (5 + padding) * iconScale, y - direction * (2 + padding) * iconScale)
		gl.Vertex(x + (5 + padding) * iconScale, y - direction * (2 + padding) * iconScale)
	end)
	gl.Rect(x - (1.5 + padding) * iconScale, y - (5 + padding) * iconScale,
		x + (1.5 + padding) * iconScale, y + (5 + padding) * iconScale)
end

local function arrow(x, y, direction, rowScale)
	color(0, 0, 0, 1)
	arrowShape(x, y, direction, 1, rowScale)
	if direction > 0 then color(0.30, 1, 0.48, 1)
	elseif direction < 0 then color(1, 0.32, 0.30, 1)
	else color(0.88, 0.90, 0.93, 1) end
	arrowShape(x, y, direction, 0, rowScale)
end

local function shown()
	return not Spring.IsGUIHidden()
		and not (WG.topbar and WG.topbar.showingQuit and WG.topbar.showingQuit())
end

local function aboveToggle(x, y)
	return x >= right - 29 * scale and x <= right - 4 * scale
		and y >= top - 24 * scale and y <= top - scale
end

local function aboveAdjust(x, y)
	return x >= right - 89 * scale and x <= right - 31 * scale
		and y >= top - 23 * scale and y <= top - 2 * scale
end

local function toggle()
	visible = not visible
	dragging, sliding = false, false
end

local function drawToggle()
	if not visible then
		panelRect(right - 30 * scale, top - 25 * scale, right - 3 * scale, top,
			{ 0.04, 0.04, 0.04, 1 - transparency }, { 0.18, 0.18, 0.18, 1 - transparency })
	end
	color(1, 1, 1, 1)
	gl.Texture(cowTexture)
	gl.TexRect(right - 28 * scale, top - 23 * scale, right - 5 * scale, top - 2 * scale)
	gl.Texture(false)
end

local function drawRanks(teamID, y, size, rowScale)
	rowScale = rowScale or scale
	local row = snapshot[teamID]
	local sweep = hasDataUpdate and row and row.leaders.combat and row.leaders.economy and row.leaders.efficiency
	for column, category in ipairs(categories) do
		local x = left + (attached and (19 + (column - 1) * 47) or (216 + (column - 1) * 86)) * scale
		if not hasDataUpdate or (row and row.leaders[category.key]) then
			local pulse = sweep and (0.5 + 0.5 * math.sin(pulseTime * math.pi)) or 1
			local brightness = sweep and (0.65 + 0.35 * pulse) or 1
			local iconSize = size * (sweep and (1 + 0.06 * pulse) or 1)
			color(brightness, brightness, brightness, 1)
			gl.Texture(cowTexture)
			gl.TexRect(x - iconSize * 1.15, y - iconSize, x + iconSize * 1.15, y + iconSize)
			gl.Texture(false)
		else
			color(0, 0, 0, 1)
			circle(x, y, size + math.min(rowScale, size * 0.15))
			color(category.color)
			circle(x, y, size)
			color(0.02, 0.02, 0.02, 1)
			text(row and row.ranks[category.key] or "-", x, y - size * 0.5, size / scale * 1.55, "c")
		end
		arrow(x + (attached and 17 or 23) * scale, y, row and row.trends[category.key] or 0, rowScale)
	end
end

function widget:Update(dt)
	pulseTime = (pulseTime + dt) % 2
end

local function drawSlider()
	local opacity = 1 - transparency
	panelRect(controlsLeft, controlsBottom, controlsRight, controlsTop,
		{ 0.04, 0.04, 0.04, opacity }, { 0.18, 0.18, 0.18, opacity })
	color(0.95, 0.95, 0.95, 1)
	local labelSize = attached and 9 or 10
	local labelY = sliderY + (attached and 10 or 12) * scale
	text("Transparency", sliderLeft, labelY, labelSize)
	text(math.floor(transparency * 100 + 0.5) .. "%", sliderRight, labelY, labelSize, "or")
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Slider and draw.SliderKnob then
		draw.Slider(sliderLeft, sliderY - 2 * scale, sliderRight, sliderY + 2 * scale)
		draw.SliderKnob(sliderLeft + (sliderRight - sliderLeft) * transparency, sliderY, 5 * scale)
	else
		color(0.35, 0.35, 0.35, 1)
		gl.Rect(sliderLeft, sliderY - 2 * scale, sliderRight, sliderY + 2 * scale)
		color(0.8, 0.8, 0.8, 1)
		circle(sliderLeft + (sliderRight - sliderLeft) * transparency, sliderY, 5 * scale)
	end
end

function widget:DrawScreen()
	if not shown() then return end
	layout()
	if not visible then drawToggle(); return end
	font = WG.fonts and WG.fonts.getFont(2, 1, 0.25, 3)
	gl.Texture(false)
	local opacity = 1 - transparency
	panelRect(left, bottom, right, top, { 0.04, 0.04, 0.04, opacity }, { 0.18, 0.18, 0.18, opacity })
	panelRect(left + scale, top - 25 * scale, right - scale, top - scale,
		{ 0.04, 0.04, 0.04, opacity }, { 0.18, 0.18, 0.18, opacity })
	drawToggle()
	local draw = WG.FlowUI and WG.FlowUI.Draw
	color(1, 1, 1, 1)
	if draw and draw.Button then
		draw.Button(right - 89 * scale, top - 23 * scale, right - 31 * scale, top - 2 * scale)
	else
		color(0.2, 0.24, 0.28, 1)
		gl.Rect(right - 89 * scale, top - 23 * scale, right - 31 * scale, top - 2 * scale)
	end
	color(adjusting and 1 or 0.9, adjusting and 0.85 or 0.93, adjusting and 0.4 or 0.96, 1)
	text("Adjust UI", right - 60 * scale, top - 16 * scale, 9, "oc")
	color(0.9, 0.9, 0.9, 1)
	text("Cow Farmer", left + (attached and 5 or 10) * scale, top - 17 * scale, attached and 10 or 12)
	if attached then
		for column, category in ipairs(categories) do
			color(0.95, 0.95, 0.95, 1)
			text(category.label, left + (24 + (column - 1) * 47) * scale,
				top - 38 * scale, 10, "oc")
		end
		local previousRow
		for _, row in ipairs(attachedRows) do
			if teams[row.teamID] and row.y > bottom then
				if previousRow and teams[previousRow.teamID].ally ~= teams[row.teamID].ally then
					local separatorY = (previousRow.y - previousRow.height / 2 + row.y + row.height / 2) / 2
					color(0.7, 0.7, 0.7, 0.4)
					gl.Rect(left + 5 * scale, separatorY - 0.5 * scale, right - 5 * scale, separatorY + 0.5 * scale)
				end
				local rowScale = math.min(scale, row.height / 18)
				drawRanks(row.teamID, row.y, 7.6 * rowScale, rowScale)
				previousRow = row
			end
		end
		if adjusting then drawSlider() end
		color(1, 1, 1, 1)
		return
	end
	color(0.66, 0.73, 0.80, 1)
	text(scope == "global" and "SPECTATOR / ESTIMATES" or "ALLIES / ESTIMATES",
		right - 12 * scale, top - 35 * scale, 10, "or")
	text("Player", left + 12 * scale, top - 52 * scale, 11)
	for index, category in ipairs(categories) do
		color(category.color)
		text(category.label, left + (221 + (index - 1) * 86) * scale, top - 52 * scale, 11, "oc")
	end
	for index, player in ipairs(rows) do
		local y = top - (72 + (index - 1) * 29) * scale
		if index > 1 and rows[index - 1].ally ~= player.ally then
			color(0.7, 0.7, 0.7, 0.4)
			gl.Rect(left + 5 * scale, y + 14 * scale, right - 5 * scale, y + 15 * scale)
		end
		if index % 2 == 0 then
			color(1, 1, 1, 0.035 * opacity)
			gl.Rect(left + 5 * scale, y - 13 * scale, right - 5 * scale, y + 14 * scale)
		end
		color(Spring.GetTeamColor(player.team))
		gl.Rect(left + 10 * scale, y - 7 * scale, left + 13 * scale, y + 8 * scale)
		local name = player.name:gsub("\255...", "")
		while #name > 0 and gl.GetTextWidth(name) * 12 > 169 do name = name:sub(1, -2) end
		color(Spring.GetTeamColor(player.team))
		text(name, left + 21 * scale, y - 4 * scale, 12)
		drawRanks(player.team, y, 11 * scale)
	end
	color(0.66, 0.73, 0.80, 1)
	local seconds = ended and 0 or math.max(0, math.ceil((nextFrame - Spring.GetGameFrame()) / Game.gameSpeed))
	local status = ended and "Final estimate" or ("Refresh in " .. seconds .. "s")
	text(status .. "  |  " .. (startedFrame > 0 and "Tracked since " .. math.floor(startedFrame / Game.gameSpeed) .. "s" or "Tracked from start"),
		left + 12 * scale, bottom + 10 * scale, 10)
	if adjusting then drawSlider() end
	color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if not shown() then return false end
	layout()
	return aboveToggle(x, y) or (visible and (x >= left and x <= right and y >= bottom and y <= top
		or adjusting and x >= controlsLeft and x <= controlsRight and y >= controlsBottom and y <= controlsTop))
end

function widget:GetTooltip(x, y)
	if not widget:IsAbove(x, y) then return "" end
	if aboveToggle(x, y) then return visible and "Close Cow Farmer" or "Open Cow Farmer" end
	if aboveAdjust(x, y) then return adjusting and "Close UI adjustments" or "Show transparency controls. Rank rows remain aligned with the player menu." end
	if adjusting and math.abs(y - sliderY) < 9 * scale then
		return "Background transparency: drag left for opaque, right for transparent. Text and ranks stay visible."
	end
	return "Cow Farmer - estimated standings (" .. (scope == "global" and "all players" or "allies only") .. ").\n"
		.. "Red: combat kill value. Gold: economy kill value. Blue: efficiency.\n"
		.. "Number = rank; equal scores share rank. Green = gaining, red = losing ground, dash = steady.\n"
		.. "All slots show plain cows until the first data update. Afterwards, positive outright leads show cows; leading all three makes them pulse.\n"
		.. "Compared with the next higher player; leaders compare with second place. Updated every 5 game seconds.\n"
		.. "Efficiency needs resource history and enough kills; allies mode uses allied totals only.\n"
		.. "Kills use energy cost + 60 x metal cost, not damage. Shared armies share ranks.\n"
		.. "Only observed, attributed kills count. Late starts miss earlier kills. /cowfarmer toggles.\n"
		.. (attached and "Rows follow the player menu, including hidden groups and sorting."
			or "Drag the title to move. Enable the local player menu to attach the rank columns.")
end

local function setSlider(x)
	transparency = math.max(0, math.min(1, (x - sliderLeft) / (sliderRight - sliderLeft)))
end

function widget:MousePress(x, y, button)
	if button ~= 1 or not widget:IsAbove(x, y) then return false end
	if aboveToggle(x, y) then
		toggle()
	elseif aboveAdjust(x, y) then
		adjusting = not adjusting
		dragging, sliding = false, false
	elseif adjusting and x >= sliderLeft - 6 * scale and x <= sliderRight + 6 * scale and math.abs(y - sliderY) <= 9 * scale then
		sliding = true
		setSlider(x)
	elseif not attached and y >= top - 25 * scale then
		dragging, dragX, dragY = true, x - left, y - top
	end
	return true
end

function widget:MouseMove(x, y)
	if sliding then
		setSlider(x)
	elseif dragging then
		local width, height = Spring.GetViewGeometry()
		anchorX, anchorY = (x - dragX) / width, (y - dragY) / height
	end
end

function widget:MouseRelease()
	dragging, sliding = false, false
end

function widget:TextCommand(command)
	if command == "cowfarmer" or command == "awardtracker" then toggle(); return true end
end

function widget:GetConfigData()
	return { visible = visible, x = anchorX, y = anchorY, transparency = transparency, gameID = Game.gameID, scope = scope,
		frame = Spring.GetGameFrame(), startedFrame = startedFrame, teams = teams }
end

function widget:SetConfigData(data)
	if type(data) ~= "table" then return end
	visible = data.visible ~= false
	if type(data.transparency) == "number" then transparency = math.max(0, math.min(1, data.transparency)) end
	if type(data.x) == "number" then anchorX = math.max(0, math.min(1, data.x)) end
	if type(data.y) == "number" then anchorY = math.max(0, math.min(1, data.y)) end
	if Game.gameID and type(data.teams) == "table" and type(data.frame) == "number"
		and type(data.startedFrame) == "number" then
		local valid = true
		for id, team in pairs(data.teams) do
			if type(id) ~= "number" or type(team) ~= "table" or type(team.all) ~= "number"
				or type(team.combat) ~= "number" or type(team.economy) ~= "number" then valid = false end
		end
		if valid then restored = data end
	end
end

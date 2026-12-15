S.factories.teamArmy = function(widget)
local window = { width = 480, height = 92, hidden = false, fontSize = 11, bold = true,
	opacity = Spring.GetConfigFloat("ui_opacity", 0.7) }
window.showMetrics = S.preferences.teamBarsEnabled ~= false
window.showLabels = true
window.vertical = true
window.orientationSizes = {}
local domainOrder = { "Land", "Air", "Sea" }
window.barControls = {
	{ key = "metalIncome", label = "Metal income" }, { key = "energyIncome", label = "Energy income" },
	{ key = "metalProduced", label = "Metal produced" }, { key = "energyProduced", label = "Energy produced" },
	{ key = "armyValue", label = "Army value" }, { key = "buildPower", label = "Build power" },
	{ key = "damageDealt", label = "Damage dealt" }, { key = "armyLosses", label = "Recent losses" },
	{ key = "Land", label = "Land" }, { key = "Air", label = "Air" },
	{ key = "Sea", label = "Sea" }, { key = "mapControl", label = "Map control" },
}
window.barVisibility, window.visibleDomains = {}, {}
window.barControlsHeight = 22 * math.ceil(#window.barControls / 2)
window.boldDrop, window.infoDrop = 85 + window.barControlsHeight, 85 + window.barControlsHeight
local shell = S.windowShell
local header = { title = "Team armies", titleDrop = 17, buttonDrop = 16 }
local fade = { left = 66, width = 80, drop = 14 }
local sides, hits, elapsed = {}, {}, 5
local drawText = { entries = {}, count = 0, widths = {} }
local colors, comparisonColors, comparisonNames, comparisonBars = {}, {}, {}, {}
local metricHits, metricHitCount, colorRevision = {}, 0, 0

function drawText:GetTextWidth(value)
	local width = self.widths[value]
	if width == nil then
		width = self.font:GetTextWidth(value)
		self.widths[value] = width
	end
	return width
end

function drawText.queue(value, x, y, size, options)
	local index = drawText.count + 1
	local entry = drawText.entries[index] or {}
	drawText.entries[index], drawText.count = entry, index
	entry.value, entry.x, entry.y, entry.size, entry.options = value, x, y, size, options or "o"
end

function drawText.flush()
	if drawText.count == 0 then return end
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	local font = drawText.font
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	for index = 1, drawText.count do
		local entry = drawText.entries[index]
		font:Print(entry.value, entry.x, entry.y, entry.size, entry.options)
	end
	font:End()
	drawText.count = 0
end

function drawText.label(value, x, y, size, options)
	drawText.queue(value, x, y, size * window.scale, options)
end

function drawText.metricLabel(value, x, y, size, options)
	drawText.label(value, x, y, size + window.fontSize - 11, options)
end

function drawText.toolbarLabel(value, x, y, size, options)
	drawText.queue(value, x, y, S.windowShell.adjustTextSize() * window.toolbarScale, options)
end

local function teamColor(teamID)
	local color = colors[teamID]
	if not color then
		color = {}
		colors[teamID] = color
	end
	return color
end
local teamBarModel, metricBars = S.bars, nil
local metricDefinitions = teamBarModel.definitions(UnitDefs)
local neutralWhenEmpty = { armyValue = true, armyLosses = true, damageDealt = true }
local primaryMetrics, secondaryMetrics, mapMetrics = {}, {}, {}
local lossMetric = {
	key = "armyLosses", label = BAR.I18N("ui.scouter.army_losses_short", { default = "Loss" }),
	description = BAR.I18N("ui.scouter.army_losses_tooltip", {
		default = "Combat unit value lost in the last 60 game seconds. Lower losses are better.",
	}),
	lowerIsBetter = true,
}
for _, metric in ipairs(teamBarModel.metrics) do
	if metric.key == "mapControl" then
		mapMetrics[1] = metric
	elseif metric.key == "damageDealt" then
		secondaryMetrics[#secondaryMetrics + 1] = metric
	else
		primaryMetrics[#primaryMetrics + 1] = metric
	end
end
secondaryMetrics[#secondaryMetrics + 1] = lossMetric
local metricCount = #primaryMetrics + #secondaryMetrics + #mapMetrics
local metricGroups = { primaryMetrics, secondaryMetrics, mapMetrics }
local availableMetricGroups = metricGroups

function window.filterBars()
	local filtered = { {}, {}, {} }
	metricCount = 0
	for index, metrics in ipairs(availableMetricGroups) do
		for _, metric in ipairs(metrics) do
			if window.barVisibility[metric.key] ~= false then
				filtered[index][#filtered[index] + 1] = metric
				metricCount = metricCount + 1
			end
		end
	end
	primaryMetrics, secondaryMetrics, mapMetrics = filtered[1], filtered[2], filtered[3]
	metricGroups = filtered
	window.visibleDomains = {}
	for _, domain in ipairs(domainOrder) do
		if window.barVisibility[domain] ~= false then window.visibleDomains[#window.visibleDomains + 1] = domain end
	end
	window.barRevision = (window.barRevision or 0) + 1
	window.offset, drawText.widest, hits = 0, nil, {}
	metricHitCount = 0
end
window.filterBars()

local definitions = S.playerModel.definitions(UnitDefs, S.model.definitions(UnitDefs, Game.speedModClasses), Game.speedModClasses)

local lossFrames, playerLossFrames = {}, {}

local function recordLoss(history, frame, side, cost)
	local losses = history[frame]
	if not losses then
		losses = {}
		history[frame] = losses
	end
	losses[side] = (losses[side] or 0) + cost
end

function widget:UnitDestroyed(unitID, unitDefID, teamID)
	local definition = definitions[unitDefID]
	if not definition or not definition.armyDomain then return end
	local spectator, full = Spring.GetSpectatingState()
	if not spectator or not full or teamID == Spring.GetGaiaTeamID() then return end
	local ally = Spring.GetTeamAllyTeamID(teamID)
	if ally == nil then return end
	local frame = Spring.GetGameFrame()
	local _, _, _, _, progress = Spring.GetUnitHealth(unitID)
	local cost = definition.armyCost * (progress or 1)
	recordLoss(lossFrames, frame, ally, cost)
	recordLoss(playerLossFrames, frame, teamID, cost)
end

local function sampleLosses(history, active)
	local frame = Spring.GetGameFrame()
	local cutoff = frame - 60 * Game.gameSpeed
	local totals = {}
	for lossFrame, losses in pairs(history) do
		if type(lossFrame) ~= "number" or lossFrame <= cutoff or lossFrame > frame or type(losses) ~= "table" then
			history[lossFrame] = nil
		else
			for ally, amount in pairs(losses) do
				if type(amount) == "number" then totals[ally] = (totals[ally] or 0) + amount end
			end
		end
	end
	if active then
		for _, side in ipairs(metricBars or {}) do side.values.armyLosses = totals[side.id] or 0 end
	end
end

local function sample()
	drawText.widths = {}
	sides = S.playerModel.teamArmies(Spring, definitions, window.comparePlayers)
	metricBars = window.showMetrics and teamBarModel.collect(Spring, metricDefinitions, select(2, Spring.GetSpectatingState()), Game.mapSizeX, Game.mapSizeZ, window.comparePlayers) or nil
	sampleLosses(lossFrames, not window.comparePlayers)
	sampleLosses(playerLossFrames, window.comparePlayers)
end

local function teamName(side)
	if window.comparePlayers then
		local _, leader = Spring.GetTeamInfo(side.teamID, false)
		local name = leader and Spring.GetPlayerInfo(leader, false)
		if name and name ~= "" then return name end
		return BAR.I18N("ui.scouter.player_compare_team", { default = "Player team" }) .. " " .. side.teamID
	end
	return "Team " .. (side.ally + 1)
end

local function selectionKeys()
	if window.comparePlayers then return "leftPlayerTeam", "rightPlayerTeam" end
	return "leftAlly", "rightAlly"
end

local function selectedPair()
	local leftKey, rightKey = selectionKeys()
	local a, b
	for _, side in ipairs(sides) do
		if side.ally == window[leftKey] then a = side end
		if side.ally == window[rightKey] then b = side end
	end
	a = a or sides[1]
	if b == a then b = nil end
	if not b then for _, side in ipairs(sides) do if side ~= a then b = side; break end end end
	window[leftKey], window[rightKey] = a and a.ally, b and b.ally
	return a, b
end

local function allTeams()
	return not window.comparePlayers and (window.viewMode == "stacked" or (window.viewMode ~= "comparison" and #sides > 2))
end

local function compact(value)
	if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
	if value >= 1000 then return string.format("%.1fk", value / 1000) end
	return tostring(math.floor(value + 0.5))
end


local function drawTeamBars(teamBars, metrics, left, right, metricTop, label, font, labelWidth)
	if not teamBars then return end
	local scale = window.scale
	local x1, x2 = left + labelWidth, right
	local y = metricTop
	local barRowHeight = window.rowHeight
	for index, metric in ipairs(metrics) do
		local cy = y - index * barRowHeight * scale
		if #teamBars > 2 then
			local total, known = 0, true
			for _, side in ipairs(teamBars) do
				local value = side.values[metric.key]
				if value == nil then known = false else total = total + value end
			end
			gl.Color(0.025, 0.025, 0.025, 1)
			gl.Rect(x1 - scale, cy - 4 * scale, x2 + scale, cy + window.fontSize * scale)
			gl.Color(0.14, 0.15, 0.16, 1)
			gl.Rect(x1, cy - 3 * scale, x2, cy + (window.fontSize - 1) * scale)
			local start = x1
			for _, side in ipairs(teamBars) do
				local value = side.values[metric.key]
				local share = known and (total > 0 and value / total or (neutralWhenEmpty[metric.key] and 0 or 1 / #teamBars)) or 0
				local finish = start + (x2 - x1) * share
				local r, g, b = unpack(teamColor(side.teamID))
				gl.Color(r * 0.4, g * 0.4, b * 0.4, 1)
				gl.Rect(start, cy - 3 * scale, finish, cy + (window.fontSize - 1) * scale)
				gl.Color(r * 0.7, g * 0.7, b * 0.7, 1)
				gl.Rect(start, cy + scale, finish, cy + (window.fontSize - 5) * scale)
				if finish - start >= 48 * scale then
					gl.Color(1, 1, 1, 1)
					label("T" .. (side.id + 1) .. " " .. (metric.percent and string.format("%.0f%%", value) or compact(value)),
						(start + finish) / 2, cy, 9, "oc")
				end
				start = finish
			end
			if not known then gl.Color(1, 1, 1, 1); label("?", (x1 + x2) / 2, cy, 10, "oc") end
		else
			local a, b = teamBars[1].values[metric.key], teamBars[2].values[metric.key]
			local share, lead = teamBarModel.balance(teamBars[1].values[metric.comparison or metric.key],
				teamBars[2].values[metric.comparison or metric.key])
			local split = x1 + (x2 - x1) * share
			local leftEnd, rightStart = split, split
			if metric.percent then
				leftEnd, rightStart = x1 + (x2 - x1) * (a or 0) / 100, x2 - (x2 - x1) * (b or 0) / 100
			end
			gl.Color(0.025, 0.025, 0.025, 1)
			gl.Rect(x1 - scale, cy - 4 * scale, x2 + scale, cy + window.fontSize * scale)
			gl.Color(0.14, 0.15, 0.16, 1)
			gl.Rect(x1, cy - 3 * scale, x2, cy + (window.fontSize - 1) * scale)
			for sideIndex = 1, 2 do
				local start = sideIndex == 1 and x1 or rightStart
				local finish = sideIndex == 1 and leftEnd or x2
				local value = teamBars[sideIndex].values[metric.key]
				local r, g, blue = unpack(teamColor(teamBars[sideIndex].teamID))
				if neutralWhenEmpty[metric.key] and (not value or value <= 0) then r, g, blue = unpack(neutralArmyColor) end
				gl.Color(r * 0.4, g * 0.4, blue * 0.4, 1)
				gl.Rect(start, cy - 3 * scale, finish, cy + (window.fontSize - 1) * scale)
				gl.Color(r * 0.7, g * 0.7, blue * 0.7, 1)
				gl.Rect(start, cy + scale, finish, cy + (window.fontSize - 5) * scale)
			end
			local aText = a and (metric.percent and string.format("%.0f%%", a) or compact(a)) or "?"
			local bText = b and (metric.percent and string.format("%.0f%%", b) or compact(b)) or "?"
			local endWidth = math.min((x2 - x1) * 0.32, math.max(42,
				math.max(font:GetTextWidth(aText), font:GetTextWidth(bText)) * (window.fontSize - 1) + 8) * scale)
			local knobWidth = math.min((x2 - x1) * 0.15, math.max(20, font:GetTextWidth(lead) * (window.fontSize - 2) / 2 + 4) * scale)
			local ar, ag, ab = unpack(teamColor(teamBars[1].teamID))
			local br, bg, bb = unpack(teamColor(teamBars[2].teamID))
			if neutralWhenEmpty[metric.key] then
				if a == nil then ar, ag, ab = unpack(neutralArmyColor) end
				if b == nil then br, bg, bb = unpack(neutralArmyColor) end
			end
			S.drawArmyBadge(scale, x1, cy - 4 * scale, x1 + endWidth, cy + window.fontSize * scale, ar, ag, ab)
			S.drawArmyBadge(scale, x2 - endWidth, cy - 4 * scale, x2, cy + window.fontSize * scale, br, bg, bb)
			local knobCenter = math.max(x1 + endWidth + knobWidth + scale, math.min(x2 - endWidth - knobWidth - scale, split))
			local kr, kg, kb = 0.45, 0.45, 0.45
			if a and b and a ~= b then
				local leftAhead = (a < b) == (metric.lowerIsBetter == true)
				kr, kg, kb = unpack(teamColor(teamBars[leftAhead and 1 or 2].teamID))
			end
			S.drawArmyBadge(scale, knobCenter - knobWidth, cy - 4 * scale, knobCenter + knobWidth, cy + window.fontSize * scale, kr, kg, kb)
			gl.Color(1, 1, 1, 1)
			label(aText, x1 + 4 * scale, cy, 10)
			label(bText, x2 - 4 * scale, cy, 10, "or")
			label(lead, knobCenter, cy, 9, "oc")
		end
		gl.Color(1, 1, 1, 1)
		S.drawMetricIcon(metric, left, cy - 4 * scale, left + 18 * scale, cy + 14 * scale)
		if window.showLabels and metric.label then label(metric.label, left + 22 * scale, cy, 10) end
		metricHitCount = metricHitCount + 1
		local hit = metricHits[metricHitCount] or {}
		metricHits[metricHitCount] = hit
		hit.left, hit.right = left, x2
		hit.bottom, hit.top = cy - 5 * scale, cy + math.max(14, window.fontSize) * scale
		hit.metric, hit.bars = metric, teamBars

	end
end

local function paneWidths(vertical)
	if vertical then return 360, 480 end
	return 720, 880
end

local function setVertical(enabled)
	local _, referenceWidth = paneWidths(enabled)
	shell.setOrientation(window, enabled, referenceWidth, 92)
	window.teamMenu = nil
end

function window.barSwitchBounds(index)
	local column = (index - 1) % 2
	local y = window.controlsTop - (85 + 22 * math.floor((index - 1) / 2)) * window.toolbarScale
	local left = window.left + (183 + 227 * column) * window.multiTeamScale
	return left, y - 7 * window.toolbarScale, left + 36 * window.multiTeamScale, y + 7 * window.toolbarScale,
		window.left + (8 + 227 * column) * window.multiTeamScale, y
end

function window.barSwitchAt(x, y)
	for index, control in ipairs(window.barControls) do
		local left, bottom, right, top = window.barSwitchBounds(index)
		if x >= left and x <= right and y >= bottom and y <= top then return control end
	end
end

local function comparisonBounds()
	local scale = window.multiTeamScale
	local top = window.controlsTop
	return window.left, top, scale, window.toolbarScale
end

local function comparisonControl(x, y)
	local left, top, rowScale, scale = comparisonBounds()
	local column, row = (x - left) / rowScale, (top - y) / scale - window.barControlsHeight
	if row >= 109 and row <= 131 then
		if not window.comparePlayers and column >= 230 and column <= 446 then return "view" end
	elseif row >= 135 and row <= 157 then
		if column >= 8 and column <= 224 then return "teams" end
		if column >= 230 and column <= 446 then return "players" end
	elseif row >= 161 and row <= 183 then
		if column >= 8 and column <= 224 then return "left" end
		if column >= 230 and column <= 446 then return "right" end
	end
end

local function layout()
	local width, height = Spring.GetViewGeometry()
	local minWidth, referenceWidth = paneWidths(window.vertical)
	window.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / minWidth)
	window.w = math.min(width, math.max(minWidth, window.width) * window.scale)
	window.fontSize = S.manualFontSizes.teamArmy or S.scaledFontSize(window.w / window.scale, math.min(height / window.scale, window.height), referenceWidth, 92, 11)
	window.rowHeight = window.fontSize + 9
	local rows = #window.visibleDomains
	window.splitColumns = not window.vertical and metricBars and #primaryMetrics > 0 and (#secondaryMetrics + #mapMetrics + rows) > 0
	if metricBars then
		if not window.splitColumns then rows = rows + metricCount
		else rows = math.max(#primaryMetrics, #secondaryMetrics + #mapMetrics + rows) end
	end
	rows = math.max(1, rows)
	local toolbarScale = S.toolbarScale(window.scale, window.fontSize, 11, window.w, 360)
	window.toolbarScale = toolbarScale
	local contentHeight = 24 * toolbarScale + (8 + window.rowHeight * rows) * window.scale
	-- Saved height controls growth above the default height for the current number of rows.
	local preferredHeight = (32 + 20 * rows + window.height - 92) * window.scale
	window.h = math.min(height, math.max(contentHeight, preferredHeight))
	if not window.x then window.x, window.y = (width - window.w) / (2 * width), (height - 8 * window.scale) / height end
	selectedPair()
	local leftKey, rightKey = selectionKeys()
	local other = window.teamMenu == "left" and window[rightKey] or window[leftKey]
	if window.choiceSides ~= sides or window.choiceOther ~= other or window.choiceMenu ~= window.teamMenu then
		window.teamChoices = {}
		for _, side in ipairs(sides) do if side.ally ~= other then window.teamChoices[#window.teamChoices + 1] = side end end
		if window.comparePlayers then
			table.sort(window.teamChoices, function(a, b)
				if window.teamMenu == "right" then return a.teamID > b.teamID end
				return a.teamID < b.teamID
			end)
		end
		window.choiceSides, window.choiceOther, window.choiceMenu = sides, other, window.teamMenu
	end
	local adjustHeight = (220 + window.barControlsHeight) * toolbarScale
	window.teamMenuRows = math.min(8, #window.teamChoices,
		math.max(1, math.floor((height - adjustHeight) / (18 * toolbarScale))))
	window.menuOffset = math.max(0, math.min(window.menuOffset or 0, #window.teamChoices - window.teamMenuRows))
	local visibleHeight = window.hidden and 24 * toolbarScale or window.h
	window.menuHeight = window.teamMenu and window.teamMenuRows * 18 * toolbarScale or 0
	local avoidanceHeight = window.adjusting and adjustHeight + window.menuHeight or 0
	local anchorY = math.max(window.y, math.min(height, avoidanceHeight) / height)
	if not shell.place(window, width, height, window.w, window.h, visibleHeight, avoidanceHeight, nil, nil, anchorY) then return false end
	window.controlsTop, window.controlsBottom = window.header, window.top - adjustHeight - window.menuHeight
	shell.adjustBounds(window, fade)
	window.fadeY = window.controlsTop - 13 * toolbarScale
	local visibleRows = (window.h - 24 * toolbarScale) / window.scale - 8
	local contentRows = rows * window.rowHeight
	local viewport = math.max(1, visibleRows - (not window.vertical and contentRows > visibleRows and 12 or 0))
	window.offset = math.max(0, math.min(window.offset or 0, contentRows - viewport))
	window.bodyBottom = window.bottom + (not window.vertical and contentRows > viewport and 16 or 4) * window.scale
	S.setContentScrollbar(window, not window.vertical, window.left, window.bottom, window.right, window.controlsTop - 3 * window.scale,
		window.scale, viewport, math.max(0, contentRows - viewport))
	window.adjustLeft, window.adjustRight = window.right - 76 * toolbarScale, window.right - 2 * toolbarScale

	window.multiTeamScale = math.min(toolbarScale, window.w / 454)
	window.teamMenuLeft = window.left + (window.teamMenu == "left" and 8 or 230) * window.multiTeamScale
	window.teamMenuRight = window.left + (window.teamMenu == "left" and 224 or 446) * window.multiTeamScale
	window.teamMenuTop = window.controlsTop - (183 + window.barControlsHeight) * toolbarScale
	local scroller = WG.FlowUI.Scroller
	if scroller and not window.teamScroller then window.teamScroller = scroller.new(function()
		return #window.teamChoices * 18 * window.toolbarScale, window.menuOffset * 18 * window.toolbarScale, #window.teamChoices - window.teamMenuRows
	end) end
	if window.teamScroller then window.teamScroller:setRect(window.teamMenuRight - 10 * window.toolbarScale,
		window.teamMenuTop - window.teamMenuRows * 18 * window.toolbarScale, window.teamMenuRight - 3 * window.toolbarScale, window.teamMenuTop) end
	return true
end

local function layoutIfAvailable()
	local spectator, full = Spring.GetSpectatingState()
	if not (spectator and full) or #sides < 2 then return false end
	return layout()
end

local function position()
	if not layoutIfAvailable() then return end
	return { window.top, window.left, window.bottom, window.right, window.scale }
end

function widget:Initialize()
	sample()
	WG.scouterTeamArmy = { GetPosition = position }
end

function widget:Update(dt)
	elapsed = elapsed + dt
	if elapsed >= 5 then elapsed = 0; sample() end
end

local function overTeamMenu(x, y)
	return window.teamMenu and x >= window.teamMenuLeft and x <= window.teamMenuRight
		and y <= window.teamMenuTop and y >= window.teamMenuTop - window.teamMenuRows * 18 * window.toolbarScale
end

local function overAdjust(x, y)
	return window.adjusting and x >= window.left and x <= window.right and y >= window.controlsBottom and y <= window.controlsTop
end

local function drawSideColor(side, left, centerY, size)
	if not side then return end
	local red, green, blue = Spring.GetTeamColor(side.teamID)
	if not red then return end
	gl.Color(red, green, blue, 1)
	gl.Rect(left, centerY - size / 2, left + size, centerY + size / 2)
	gl.Color(1, 1, 1, 1)
end

local function drawAdjust(label, font)
	local scale, draw = window.toolbarScale, WG.FlowUI.Draw
	local extra = window.barControlsHeight or 0
	if window.adjusting then
		gl.Texture(false); gl.Color(1, 1, 1, 1)
		draw.Element(window.left, window.controlsBottom, window.right, window.controlsTop, 1, 1, 1, 1)
		if draw.Button then
			draw.Button(window.left + 218 * scale, window.controlsTop - (96 + extra) * scale, window.left + 282 * scale, window.controlsTop - (74 + extra) * scale)
			draw.Button(window.left + 286 * scale, window.controlsTop - (96 + extra) * scale, window.left + 354 * scale, window.controlsTop - (74 + extra) * scale)
		end
		label("Opacity", window.left + 8 * scale, window.fadeY - 4 * scale, 10)
		shell.drawBold(window, draw, label, 52, scale)
		label(BAR.I18N(window.showMetrics and "ui.scouter.team_metrics_on" or "ui.scouter.team_metrics_off", { default = window.showMetrics and "Team bars on" or "Team bars off" }), window.left + 320 * scale, window.controlsTop - (89 + extra) * scale, 10, "oc")
		label(BAR.I18N(window.showLabels and "ui.scouter.labels_on" or "ui.scouter.labels_off", { default = window.showLabels and "Labels on" or "Labels off" }), window.left + 250 * scale, window.controlsTop - (89 + extra) * scale, 10, "oc")
		local toggleY = window.controlsTop - 61 * scale
		label(BAR.I18N("ui.scouter.team_armies_vertical", { default = "Vertical" }), window.left + 8 * scale, toggleY - 3 * scale, 10)
		shell.drawOrientationToggle(draw, label, window.left + 94 * scale, toggleY, scale, window.vertical)
		local mouseX, mouseY = Spring.GetMouseState()
		for index, control in ipairs(window.barControls or {}) do
			local left, bottom, right, top, labelLeft, y = window.barSwitchBounds(index)
			local enabled = window.barVisibility[control.key] ~= false
			label(control.label, labelLeft, y - 3 * scale, 12)
			if draw.Toggle then
				draw.Toggle(left, bottom, right, top, enabled, mouseX >= left and mouseX <= right and mouseY >= bottom and mouseY <= top)
			elseif draw.Button then
				draw.Button(left, bottom, right, top)
				label(enabled and "On" or "Off", (left + right) / 2, y - 3 * scale, 12, "oc")
			end
		end
		local a, b = selectedPair()
		local leftName, rightName = a and teamName(a) or "", b and teamName(b) or ""
		local left, top, rowScale = comparisonBounds()
		local function button(first, last, drop, text, selected)
			local buttonTop = top - (drop + extra) * scale
			if draw.Button then draw.Button(left + first * rowScale, buttonTop - 22 * scale, left + last * rowScale, buttonTop) end
			local size = math.min(10, (last - first - (drop == 161 and 40 or 12)) * rowScale / (scale * math.max(1, font:GetTextWidth(text))))
			label(selected and "\255\165\245\170" .. text or text,
				left + (first + last) * rowScale / 2, buttonTop - 15 * scale, size, "oc")
		end
		gl.Texture(false)
		gl.Color(0.7, 0.7, 0.7, 0.4)
		gl.Rect(left + 8 * rowScale, top - (103 + extra) * scale,
			left + 446 * rowScale, top - (102 + extra) * scale)
		gl.Color(1, 1, 1, 1)
		local multiTeamLabel = BAR.I18N("ui.scouter.multi_team_tool", { default = "Multi Team Tool" })
		label(multiTeamLabel, left + 8 * rowScale, top - (124 + extra) * scale,
			math.min(10, 100 * rowScale / (scale * math.max(1, font:GetTextWidth(multiTeamLabel)))))
		button(8, 224, 135, BAR.I18N("ui.scouter.comparison_teams", { default = "Teams" }), not window.comparePlayers)
		button(230, 446, 135, BAR.I18N("ui.scouter.comparison_players", { default = "Players" }), window.comparePlayers)
		if not window.comparePlayers then
			button(230, 446, 109, allTeams() and "All teams" or "Compare")
		end
		button(8, 224, 161, BAR.I18N("ui.scouter.comparison_left", { name = leftName, default = "Left: " .. leftName }), window.teamMenu == "left")
		button(230, 446, 161, BAR.I18N("ui.scouter.comparison_right", { name = rightName, default = "Right: " .. rightName }), window.teamMenu == "right")

		drawSideColor(a, left + 14 * rowScale, top - (172 + extra) * scale, 9 * rowScale)
		drawSideColor(b, left + 236 * rowScale, top - (172 + extra) * scale, 9 * rowScale)

		drawText.flush()
		shell.drawSliders(window, "teamArmy", window.controlsTop - 37 * scale, 4)
		shell.drawInfoButton(window, draw, label, scale)
	end

	if window.teamMenu then
		gl.Texture(false); gl.Color(0.1, 0.12, 0.14, 1)
		gl.Rect(window.teamMenuLeft, window.teamMenuTop - window.teamMenuRows * 18 * scale, window.teamMenuRight, window.teamMenuTop)
		for row = 1, window.teamMenuRows do
			local side = window.teamChoices[window.menuOffset + row]
			local top = window.teamMenuTop - (row - 1) * 18 * scale
			if draw.Button then draw.Button(window.teamMenuLeft, top - 18 * scale, window.teamMenuRight, top) end
			drawSideColor(side, window.teamMenuLeft + 6 * scale, top - 9 * scale, 9 * scale)
			local name = teamName(side)
			local nameSize = math.min(10, (window.teamMenuRight - window.teamMenuLeft - 32 * scale)
				/ (scale * math.max(1, font:GetTextWidth(name))))
			label(name, window.teamMenuLeft + 20 * scale, top - 13 * scale, nameSize)
		end
		drawText.flush()
		if window.teamScroller then window.teamScroller:draw(false) end
	end
	gl.Color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if not layoutIfAvailable() then return false end
	return overTeamMenu(x, y) or overAdjust(x, y)
		or (x >= window.left and x <= window.right and y >= window.bottom and y <= window.top)
end

function widget:GetTooltip(x, y)
	if window.adjusting and shell.overInfoButton(window, x, y, window.toolbarScale) then return "Open this panel's explanations and calculations." end
	if overTeamMenu(x, y) then return BAR.I18N("ui.scouter.comparison_picker_hint", { default = "Choose a side for the comparison. Scroll for more options." }) end
	if overAdjust(x, y) then
		local row = (window.controlsTop - y) / window.toolbarScale
		local bar = window.barSwitchAt(x, y)
		if bar then return "Show or hide the " .. bar.label .. " bar. This preference is saved." end
		if math.abs(row - 13) <= 8 then return "Team-army background opacity" end
		if math.abs(row - 37) <= 8 then return "Select team-army font size" end
		if math.abs(row - 61) <= 9 then return BAR.I18N("ui.scouter.team_armies_vertical_hint", { default = "Switch between one column and two columns" }) end
		if shell.overBold(window, x, y, 52, window.toolbarScale) then return "Switch regular/bold team-army fonts" end
		if math.abs(row - window.boldDrop) <= 11 then
			if x >= window.left + 286 * window.toolbarScale then return BAR.I18N("ui.scouter.team_metrics", { default = "Team comparison bars" }) end
			if x >= window.left + 218 * window.toolbarScale then return BAR.I18N("ui.scouter.labels_hint", { default = "Show or hide army and metric labels" }) end
		end
		return "All teams: stacked shares. Compare: choose distinct left and right teams for tug-of-war bars."
	end
	if y >= window.header and x >= window.adjustLeft and x <= window.adjustRight then return "Open/close team-army UI adjustments" end
	if y >= window.header then return "Drag to move team armies. Hide/Show keeps the header available." end
	if S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize team armies" end
	if not window.hidden and y >= window.bodyBottom then
		for index = 1, #window.visibleDomains do
			local hit = hits[index]
			if hit and hit.text and x >= hit[1] and x <= hit[3] and y >= hit[2] and y <= hit[4] then return hit.text end
		end
	end
	return "Team army makeup: Land / Sea / Air"
end

local function drawTeamContent(a, b, stacked, selectedBars)
	local scale = window.scale
	metricHitCount = 0
	local labelWidth = 24 * scale
	if window.showLabels then
		if not drawText.widest then
			local widest = 0
			for _, domain in ipairs(window.visibleDomains) do widest = math.max(widest, drawText:GetTextWidth(domain)) end
			for _, metrics in ipairs(metricGroups) do
				for _, metric in ipairs(metrics) do widest = math.max(widest, drawText:GetTextWidth(metric.label or "")) end
			end
			drawText.widest = widest
		end
		labelWidth = (28 + drawText.widest * (window.fontSize - 1)) * scale
	end
	local bars = selectedBars
	local left, right = window.left + 8 * scale, window.right - 8 * scale
	local rowPitch = window.rowHeight * scale
	local metricTop = window.controlsTop + window.offset * scale

	local domainTop = metricTop
	local domainLeft = left
	if bars then
		if not window.splitColumns then
			drawTeamBars(bars, primaryMetrics, left, right, metricTop, drawText.metricLabel, drawText, labelWidth)
			local secondaryTop = metricTop - #primaryMetrics * rowPitch
			drawTeamBars(bars, secondaryMetrics, left, right, secondaryTop, drawText.metricLabel, drawText, labelWidth)
			domainTop = secondaryTop - #secondaryMetrics * rowPitch
			drawTeamBars(bars, mapMetrics, left, right, domainTop - #window.visibleDomains * rowPitch, drawText.metricLabel, drawText, labelWidth)
		else
			local center = (left + right) / 2
			domainLeft = center + 8 * scale
			drawTeamBars(bars, primaryMetrics, left, center - 8 * scale, metricTop, drawText.metricLabel, drawText, labelWidth)
			drawTeamBars(bars, secondaryMetrics, domainLeft, right, metricTop, drawText.metricLabel, drawText, labelWidth)
			local mapTop = metricTop - #secondaryMetrics * rowPitch
			drawTeamBars(bars, mapMetrics, domainLeft, right, mapTop, drawText.metricLabel, drawText, labelWidth)
			domainTop = mapTop - #mapMetrics * rowPitch
		end
	end

	if not stacked then
		comparisonColors[1], comparisonColors[2] = teamColor(a.teamID), teamColor(b.teamID)
	end
	for index, domain in ipairs(window.visibleDomains) do
		local y = domainTop - index * rowPitch
		local hit = hits[index] or {}
		local skipTooltip = hit.text and hit.sides == sides and hit.stacked == stacked and hit.a == a and hit.b == b
		local tooltip
		if stacked then
			tooltip = S.drawArmyStacked(domain, sides, domainLeft, right,
				y, drawText, window.fontSize, scale, colors, drawText.label, labelWidth, window.showLabels, skipTooltip)
		else
			tooltip = S.drawArmyComparison(domain, a.army[domain], b.army[domain], domainLeft, right,
				y, drawText, window.fontSize, scale, comparisonColors, drawText.label, comparisonNames, labelWidth, window.showLabels, skipTooltip)
		end
		hit[1], hit[2], hit[3], hit[4] = domainLeft, y - 4 * scale, right, y + window.fontSize * scale
		hit.text, hit.sides, hit.stacked, hit.a, hit.b = tooltip or hit.text, sides, stacked, a, b
		hits[index] = hit
	end
	if #window.visibleDomains == 0 and (not bars or metricCount == 0) then
		drawText.label("No bars selected", left, metricTop - rowPitch, window.fontSize)
	end
	drawText.flush()
end

local function showMetricTooltip()
	if not WG.tooltip or metricHitCount == 0 then return end
	local x, y = Spring.GetMouseState()
	if y < window.bodyBottom or y >= window.controlsTop then return end
	for index = 1, metricHitCount do
		local hit = metricHits[index]
		if x >= hit.left and x <= hit.right and y >= hit.bottom and y < hit.top then
			local metric, bars = hit.metric, hit.bars
			local description = metric.description
			if #bars > 2 then
				for _, side in ipairs(bars) do
					local value = side.values[metric.key]
					description = description .. "\nTeam " .. (side.id + 1) .. ": "
						.. (value and (metric.percent and string.format("%.0f%%", value) or compact(value)) or "?")
				end
			end
			WG.tooltip.ShowTooltip("scouter_team_bar", description)
		end
	end
end

local function refreshTeamColor(teamID)
	local color = teamColor(teamID)
	local r, g, b = Spring.GetTeamColor(teamID)
	if color[1] ~= r or color[2] ~= g or color[3] ~= b then
		color[1], color[2], color[3] = r, g, b
		colorRevision = colorRevision + 1
	end
end

function widget:DrawScreen()
	if not layoutIfAvailable() then return end
	local hitBottom = window.bottom
	if window.adjusting then hitBottom = math.min(hitBottom, window.controlsBottom) end
	if window.teamMenu then hitBottom = math.min(hitBottom, window.teamMenuTop - window.teamMenuRows * 18 * window.toolbarScale) end
	S.recordWindow(self, window.left, window.bottom, window.right, window.top, hitBottom)
	local scale, draw = window.scale, WG.FlowUI.Draw
	local font = WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
	if drawText.font ~= font then
		drawText.font, drawText.widths, drawText.widest = font, {}, nil
	end
	local toolbarLabel = drawText.toolbarLabel
	gl.Texture(false); gl.Color(1, 1, 1, 1)
	shell.drawFrame(window, draw, true)
	shell.drawHeading(window, header, font)
	if window.hidden then
		drawAdjust(toolbarLabel, drawText)
		return
	end
	local a, b = selectedPair()
	local stacked = allTeams()
	for _, side in ipairs(sides) do refreshTeamColor(side.teamID) end
	if metricBars then
		for _, side in ipairs(metricBars) do refreshTeamColor(side.teamID) end
	end
	local bars = metricBars
	if bars and not stacked then
		local first, second
		for _, side in ipairs(bars) do
			if side.id == a.ally then first = side end
			if side.id == b.ally then second = side end
		end
		comparisonBars[1], comparisonBars[2] = first, second
		bars = first and second and comparisonBars
	end
	if not stacked then comparisonNames[1], comparisonNames[2] = teamName(a), teamName(b) end
	gl.Scissor(math.floor(window.left), math.floor(window.bodyBottom), math.floor(window.w), math.max(0, math.floor(window.controlsTop - window.bodyBottom)))
	S.cachedPaint(self.paintCache, "bars", drawTeamContent, a, b, stacked, bars,
		sides, metricBars, colorRevision, comparisonNames[1], comparisonNames[2], window.left, window.right,
		window.controlsTop, window.offset, window.scale, window.fontSize, window.vertical, window.showLabels, font, window.barRevision)
	gl.Scissor(false)
	showMetricTooltip()
	S.drawContentScrollbar(window)
	gl.Color(0.75, 0.77, 0.8, 1)
	S.drawCornerGrips(window.left, window.bottom, window.right, scale)
	gl.Color(1, 1, 1, 1)
	drawAdjust(toolbarLabel, drawText)
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then
		if button == 1 then window.teamMenu = nil end
		return false
	end
	if button ~= 1 then return true end
	local previousMenu = window.teamMenu
	if window.teamMenu then
		if overTeamMenu(x, y) then
			local bar = window.teamScroller
			if bar and x >= bar.px and x <= bar.sx and y >= bar.py and y <= bar.sy then
				local offset = bar:press(y); if offset then window.menuOffset = offset end
				return true
			end
			local row = math.min(window.teamMenuRows, 1 + math.floor((window.teamMenuTop - y) / (18 * window.toolbarScale)))
			local side = window.teamChoices[window.menuOffset + row]
			local leftKey, rightKey = selectionKeys()
			window[window.teamMenu == "left" and leftKey or rightKey] = side.ally
			if not window.comparePlayers then window.viewMode = "comparison" end
			window.teamMenu = nil
			layout(); return true
		end
		window.teamMenu = nil
	end
	if overAdjust(x, y) then
		if shell.pressInfoButton(window, "teamArmy", x, y) then window.teamMenu = nil; return true end
		if shell.pressOpacity(window, x, y, 8) then return true end
		local bar = window.barSwitchAt(x, y)
		if bar then
			if window.barVisibility[bar.key] == false then window.barVisibility[bar.key] = nil
			else window.barVisibility[bar.key] = false end
			window.filterBars()
			layout()
			return true
		end
		local scale = window.toolbarScale
		local control = comparisonControl(x, y)
		if control == "teams" or control == "players" then
			local comparePlayers = control == "players"
			if comparePlayers ~= (window.comparePlayers == true) then
				window.comparePlayers = comparePlayers
				window.offset = 0
				sample()
			end
		elseif control == "view" then
			window.viewMode = allTeams() and "comparison" or "stacked"
		elseif control then
			if control ~= previousMenu then window.teamMenu, window.menuOffset = control, 0 end
		elseif x >= window.left + 94 * scale and x <= window.left + 130 * scale
			and math.abs(y - (window.controlsTop - 61 * scale)) <= 9 * scale then
			setVertical(not window.vertical)
		elseif math.abs(y - (window.controlsTop - window.boldDrop * scale)) <= 11 * scale then
			if x >= window.left + 286 * scale and x <= window.left + 354 * scale then
				window.showMetrics = not window.showMetrics
				sample()
			elseif x >= window.left + 218 * scale and x <= window.left + 282 * scale then
				window.showLabels = not window.showLabels
			elseif shell.overBold(window, x, y, 52, scale) then window.bold = not window.bold end
		end
		layout()
		return true
	end
	if y >= window.header then
		shell.pressHeader(window, x, y, 2)
	elseif S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
		shell.beginResize(window, x, y)
	elseif not window.hidden then S.pressContentScrollbar(window, x, y)
	end
	return true
end

function widget:MouseMove(x, y)
	if window.teamScroller and window.teamScroller:isDragging() then
		local offset = window.teamScroller:drag(y, true); if offset then window.menuOffset = offset end
	elseif S.dragContentScrollbar(window, x, y, true) then return true
	else
		local minWidth, referenceWidth = paneWidths(window.vertical)
		shell.move(window, self, x, y, minWidth, 92, referenceWidth, 92)
	end
	layout()
end

function widget:MouseRelease()
	if window.teamScroller then window.teamScroller:drag(0, false) end
	shell.release(window)
	S.dragContentScrollbar(window, 0, 0, false)
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) then return false end
	if overTeamMenu(x, y) then
		window.menuOffset = math.max(0, math.min(#window.teamChoices - window.teamMenuRows, window.menuOffset + (up and -1 or 1)))
	elseif not window.hidden and not overAdjust(x, y) then
		window.offset = math.max(0, math.min(window.contentScrollbar.maximum, window.offset + (up and -window.rowHeight or window.rowHeight)))
	end
	return true
end

function widget:GetConfigData()
	return { layoutVersion = 2, x = window.x, y = window.y, width = window.width, height = window.height, hidden = window.hidden,
		bold = window.bold, opacity = window.opacity, gameID = Game.gameID,
		vertical = window.vertical, orientationSizes = window.orientationSizes,
		showMetrics = window.showMetrics, showLabels = window.showLabels, barVisibility = window.barVisibility, lossFrames = lossFrames, viewMode = window.viewMode, leftAlly = window.leftAlly, rightAlly = window.rightAlly,
		comparePlayers = window.comparePlayers, leftPlayerTeam = window.leftPlayerTeam, rightPlayerTeam = window.rightPlayerTeam,
		playerLossFrames = playerLossFrames }
end

function widget:SetConfigData(config)
	if type(config.x) == "number" and type(config.y) == "number" then window.x, window.y = config.x, config.y end
	local savedHeight = tonumber(config.height) or 92
	if not config.layoutVersion and (savedHeight == 108 or savedHeight == 106) then savedHeight = 92 end
	window.vertical = config.vertical ~= false
	window.orientationSizes = type(config.orientationSizes) == "table" and config.orientationSizes or {}
	local minWidth, referenceWidth = paneWidths(window.vertical)
	window.width, window.height = math.max(minWidth, tonumber(config.width) or referenceWidth), math.max(92, savedHeight)
	window.hidden = config.hidden == true
	window.showLabels = config.showLabels ~= false
	window.barVisibility = {}
	for _, control in ipairs(window.barControls) do
		if type(config.barVisibility) == "table" and config.barVisibility[control.key] == false then
			window.barVisibility[control.key] = false
		end
	end
	window.filterBars()
	if config.showMetrics ~= nil then window.showMetrics = config.showMetrics ~= false end
	window.bold = config.bold ~= false
	window.opacity = math.max(0, math.min(1, tonumber(config.opacity) or Spring.GetConfigFloat("ui_opacity", 0.7)))
	window.adjusting, window.teamMenu = false, nil
	window.viewMode, window.leftAlly, window.rightAlly = nil, nil, nil
	window.leftPlayerTeam, window.rightPlayerTeam = nil, nil
	window.comparePlayers = config.comparePlayers == true or nil
	lossFrames = Game.gameID and config.gameID == Game.gameID and type(config.lossFrames) == "table" and config.lossFrames or {}
	playerLossFrames = Game.gameID and config.gameID == Game.gameID and type(config.playerLossFrames) == "table" and config.playerLossFrames or {}
	if config.gameID == Game.gameID then
		window.leftPlayerTeam = tonumber(config.leftPlayerTeam)
		window.rightPlayerTeam = tonumber(config.rightPlayerTeam)
		window.viewMode = config.viewMode == "comparison" and "comparison" or config.viewMode == "stacked" and "stacked" or nil
		window.leftAlly = type(config.leftAlly) == "number" and config.leftAlly or nil
		window.rightAlly = type(config.rightAlly) == "number" and config.rightAlly or nil
	end
	if #sides > 0 then sample() end
end

function widget:Shutdown()
	WG.scouterTeamArmy = nil
end

end


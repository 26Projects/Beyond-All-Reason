S.factories.player = function(widget)
local panel = { x = 0.64, y = 0.76, width = 440, height = 360, offset = 0, hidden = false,
	fontSize = 11, bold = true, defaultPlaced = false, opacity = Spring.GetConfigFloat("ui_opacity", 0.7), showLabs = true, showUnits = true }
panel.vertical, panel.orientationSizes, panel.nameMode = true, {}, "Full"
panel.unitScroll = { offset = 0, maximum = 0 }
local definitions = S.playerModel.definitions(UnitDefs, S.model.definitions(UnitDefs, Game.speedModClasses), Game.speedModClasses)
local data, rows, apm, expanded = nil, {}, {}, {}
local hits, hitCount = {}, 0
local iconGrid = { cells = {}, count = 0 }
local shell = S.windowShell
local header = { titleDrop = 17, buttonDrop = 16 }
local fade = { left = 66, width = 80, drop = 13 }

local function addPlayerHit(left, bottom, right, top, lab, army)
	hitCount = hitCount + 1
	local hit = hits[hitCount]
	if not hit then
		hit = {}
		hits[hitCount] = hit
	end
	hit[1], hit[2], hit[3], hit[4] = left, bottom, right, top
	hit.lab, hit.army = lab, army
end

local function finishPlayerHits()
	for index = hitCount + 1, #hits do hits[index] = nil end
end
local font, UiUnit, cornerSize
local unitIcon, groups, unitGroup = {}, {}, {}
local glColor = gl.Color
local elapsed, sampledTeam, dirty = 1, nil, true
local clock, idleSince = 0, {}
local focusStyles = {
	{ "Quiet", "quiet", { 0.53, 0.55, 0.58, 1 } },
	{ "Scaling", "scaling" },
	{ "Arming", "arming" },
	{ "Adding BP", "adding_bp" },
	{ "Teching", "teching" },
	{ "Fortifying", "fortifying" },
	{ "Spamming", "spamming" },
	{ "Mixed", "mixed" },
	{ "Last seen", "last_seen", { 0.56, 0.51, 0.47, 1 } },
	{ "Unseen", "unseen", { 0.39, 0.40, 0.43, 1 } },
}

-- Native BuildBar icon drawing (jK and BAR contributors).
local function drawIcon(udid, rect, tex, color, zoom, isfactory, amount)
	glColor(1, 1, 1, 1)
	UiUnit(
		rect[1],
		rect[2],
		rect[3],
		rect[4],
		cornerSize,
		1,
		1,
		1,
		1,
		zoom,
		nil,
		nil,
		tex,
		(not isfactory and unitIcon[udid] or nil),
		groups[unitGroup[udid]],
		nil,
		amount
	)
end

local function number(value)
	if value == nil then return "—" end
	if value >= 10000 then return string.format("%.1fk", value / 1000) end
	return string.format("%.0f", value)
end

local function selectedTeam()
	local api = WG.advplayerlist_api
	return api and api.GetSelectedTeam and api.GetSelectedTeam() or Spring.GetLocalTeamID()
end

local function playerName(team)
	local names = {}
	for _, player in ipairs(Spring.GetPlayerList(team, false) or {}) do
		local name, _, spectator = Spring.GetPlayerInfo(player)
		if name and not spectator then names[#names + 1] = name end
	end
	return #names > 0 and table.concat(names, " + ") or "Team " .. tostring(team)
end

local PLAYER_FONT_BASE = 15

local function playerPaneWidths()
	if panel.vertical then return 180, 440 end
	return 600, 760
end

local function setPlayerVertical(enabled)
	panel.orientationSizes[panel.vertical and "vertical" or "horizontal"] = { width = panel.width, height = panel.height }
	panel.vertical = enabled
	local saved = panel.orientationSizes[enabled and "vertical" or "horizontal"]
	local _, referenceWidth = playerPaneWidths()
	panel.width, panel.height = saved and tonumber(saved.width) or referenceWidth, saved and tonumber(saved.height) or 360
	panel.offset, panel.unitScroll.offset, dirty = 0, 0, true
end

local function rebuild()
	rows = {}
	local offset, summaryHeight, onRight = 0, 0, false
	panel.unitScroll.maximum = 0
	local function add(row, height)
		if row.kind ~= "icons" then height = height + panel.fontSize - 11 end
		row.y, row.height, row.onRight = offset, height, onRight
		rows[#rows + 1], offset = row, offset + height
	end
	if not data then add({ kind = "text", text = "Select a player in Spectator Hud" }, 22)
	else
		add({ kind = "summaryStats", values = {
			{ "M/s ", number(data.metalIncome) },
			{ "E/s ", number(data.energyIncome) },
			{ "Avg APM ", number(apm[data.team]) },
		} }, 24)
		add({ kind = "energyHeader" }, 20)
		for _, category in ipairs(S.playerModel.energyCategories) do
			local source = data.energy[category]
			if source.count > 0 then
				add({ kind = "energy", name = category, count = tostring(source.count), output = number(source.output),
					share = string.format("%.1f%%", source.share * 100) }, 17)
			end
		end
		add({ kind = "text", text = "Army makeup" }, 22)
		add({ kind = "armyGraphic" }, 54 + 2 * math.max(0, panel.fontSize - 11))
		add({ kind = "text", text = BAR.I18N("ui.scouter.focus_time", { default = "Time in Focus states" }) }, 22)
		local focus = S.children.core:GetFocusTime(data.team)
		panel.focusTotal = 0
		local focusRows = {}
		for _, style in ipairs(focusStyles) do
			local frames = focus and focus[style[1]]
			if frames and frames > 0 then
				local seconds = math.floor(frames / Game.gameSpeed)
				focusRows[#focusRows + 1] = {
					kind = "focusState",
					frames = frames,
					name = BAR.I18N("ui.scouter.focus_states." .. style[2], { default = style[1] }),
					duration = string.format("%d:%02d", math.floor(seconds / 60), seconds % 60),
					color = style[3] or S.focusColors[style[1]],
				}
				panel.focusTotal = panel.focusTotal + frames
			end
		end
		if panel.focusTotal == 0 then
			add({ kind = "text", text = BAR.I18N("ui.scouter.focus_no_data", { default = "Observing…" }) }, 20)
		elseif panel.vertical then
			for _, row in ipairs(focusRows) do add(row, 18) end
		else
			local summaryWidth = panel.summaryWidth / panel.scale - 26
			local columns = math.max(1, math.min(2, math.floor(summaryWidth / (9 * panel.fontSize))))
			for index = 1, #focusRows, columns do
				local entries = {}
				for entry = index, math.min(index + columns - 1, #focusRows) do entries[#entries + 1] = focusRows[entry] end
				add({ kind = "focusList", entries = entries, columns = columns }, 18)
			end
		end
		if panel.split then
			summaryHeight, offset, onRight = offset, 0, true
		end
		local gridWidth = panel.split and panel.widthPixels - panel.summaryWidth or panel.widthPixels
		local columns = math.max(1, math.floor((gridWidth / panel.scale - 20) / panel.iconPitch))
		if panel.showLabs then
			add({ kind = "text", text = "Labs  (" .. #data.factories .. ")" }, 24)
			for _, factory in ipairs(data.factories) do
				local text = (expanded[factory.unit] == false and "+ " or "− ") .. factory.name
				if factory.progress < 1 then text = text .. "  " .. math.floor(factory.progress * 100) .. "%"
				elseif not factory.queue then text = text .. "  (queue unseen)"
				elseif factory.showIdle then text = text .. "  (idle)" end
				add({ kind = "lab", text = text, factory = factory }, 22)
				local icons = {}
				if expanded[factory.unit] ~= false then
					for _, id in ipairs(factory.options) do
						icons[#icons + 1] = { def = id, amount = factory.queue and factory.queue[id],
							progress = id == factory.building and factory.buildProgress, unit = factory.unit, option = true }
					end
				end
				for index = 1, #icons, columns do
					local cells = {}; for cell = index, math.min(index + columns - 1, #icons) do cells[#cells + 1] = icons[cell] end
					add({ kind = "icons", cells = cells }, panel.iconPitch)
				end
			end
		end
		if panel.showUnits then
			add({ kind = "text", text = "Units  (" .. data.totalUnits .. ")" }, 24)
			local rowLength = columns
			if not panel.vertical then
				rowLength = math.max(columns, math.ceil(#data.units / 2))
				panel.unitScroll.columns = columns
				panel.unitScroll.maximum = rowLength - columns
				panel.unitScroll.offset = math.min(panel.unitScroll.offset, panel.unitScroll.maximum)
			end
			for index = 1, #data.units, rowLength do
				local cells = {}
				for item = index, math.min(index + rowLength - 1, #data.units) do
					local group = data.units[item]
					cells[#cells + 1] = { def = group.def, amount = group.count, units = group.units }
				end
				add({ kind = "icons", cells = cells, horizontalUnits = not panel.vertical }, panel.iconPitch)
			end
		end
	end
	panel.contentHeight, dirty = math.max(summaryHeight, offset), false
end

local function layout()
	local width, height = Spring.GetViewGeometry()
	local minWidth, referenceWidth = playerPaneWidths()
	panel.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / math.max(380, minWidth), height / 240)
	if not panel.defaultPlaced then
		local music = WG.scouterMusicWindow and WG.scouterMusicWindow.GetPosition()
		local buttons = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		if music or buttons then
			local x, y, w = music and music[2] or buttons[1], music and music[3] or buttons[2],
				music and music[4] - music[2] or buttons[3] - buttons[1]
			panel.x, panel.y, panel.width = x / width, (y - 4 * panel.scale) / height, w / panel.scale
			panel.defaultPlaced = true
		end
	end
	panel.widthPixels = math.min(width, math.max(minWidth, panel.width) * panel.scale)
	local requestedHeight = math.min(height, math.max(220 * panel.scale, panel.height * panel.scale))
	local size = S.manualFontSizes.player or S.scaledFontSize(panel.widthPixels / panel.scale, requestedHeight / panel.scale, referenceWidth, 360, PLAYER_FONT_BASE)
	panel.iconSize = math.max(44, math.min(80, 48 + (size - 11) * 2.5))
	panel.iconPitch = panel.iconSize + 4
	local split = not panel.vertical and (panel.showLabs or panel.showUnits)
	if panel.split ~= split then panel.split, dirty = split, true end
	local preferredSummaryWidth = (120 + 14 * size) * panel.scale
	panel.summaryWidth = split and math.min(panel.widthPixels * 0.56, math.max(preferredSummaryWidth, panel.widthPixels * 0.40)) or panel.widthPixels
	local toolbarFontSize = S.scaledFontSize(nil, requestedHeight / panel.scale, 300, 220, 11)
	local toolbarScale = S.toolbarScale(panel.scale, toolbarFontSize, 11, panel.widthPixels, 180)
	panel.toolbarScale = toolbarScale
	if panel.fontSize ~= size or panel.lastWidth ~= panel.widthPixels or panel.lastGridScale ~= panel.scale then
		panel.fontSize, panel.lastWidth, panel.lastGridScale, dirty = size, panel.widthPixels, panel.scale, true
	end
	if dirty then rebuild() end
	panel.heightPixels = requestedHeight
	panel.adjustScale = math.min(toolbarScale, panel.widthPixels / 360)
	local visibleHeight = panel.hidden and 24 * toolbarScale or panel.heightPixels
	local avoidanceHeight = panel.adjusting and 24 * toolbarScale + 76 * panel.adjustScale or 0
	if not shell.place(panel, width, height, panel.widthPixels, panel.heightPixels, visibleHeight, avoidanceHeight) then return false end
	panel.bottom = panel.top - panel.heightPixels
	panel.controlsTop = panel.header
	panel.controlsBottom = panel.header - 76 * panel.adjustScale
	shell.adjustBounds(panel, fade, panel.adjustScale)
	local available = (panel.heightPixels - 24 * toolbarScale) / panel.scale - 8
	local hasUnitScrollbar = not panel.vertical and panel.unitScroll.maximum > 0
	panel.viewport = math.max(1, available - (hasUnitScrollbar and 12 or 0))
	panel.maximum = math.max(0, panel.contentHeight - panel.viewport)
	panel.offset = math.max(0, math.min(panel.offset, panel.maximum))
	panel.bodyBottom = panel.bottom + (hasUnitScrollbar and 16 or 4) * panel.scale
	panel.scrollTarget = panel.vertical and panel or panel.unitScroll
	if panel.vertical then
		S.setContentScrollbar(panel, false, panel.left, panel.bottom, panel.right, panel.controlsTop - 3 * panel.scale,
			panel.scale, panel.viewport, panel.maximum)
	else
		S.setContentScrollbar(panel.unitScroll, true, panel.left + panel.summaryWidth, panel.bottom, panel.right, panel.controlsTop,
			panel.scale, panel.unitScroll.columns or 1, panel.unitScroll.maximum)
	end
	return true
end

function widget:Initialize()
	local iconTypes = VFS.Include("gamedata/icontypes.lua")
	local groupIcons = { energy = "energy", metal = "metal", builder = "builder", buildert2 = "buildert2", buildert3 = "buildert3",
		util = "util", weapon = "weapon", explo = "weaponexplo", weaponaa = "weaponaa", weaponsub = "weaponsub",
		aa = "aa", emp = "emp", sub = "sub", nuke = "nuke", antinuke = "antinuke" }
	for group, icon in pairs(groupIcons) do groups[group] = "LuaUI/Images/groupicons/" .. icon .. ".png" end
	for id, definition in pairs(UnitDefs) do
		local icon = iconTypes[definition.iconType]
		if icon and icon.bitmap then unitIcon[id] = ":l:" .. icon.bitmap end
		unitGroup[id] = (definition.customParams or {}).unitgroup
	end
	WG.scouterPlayer = { GetPosition = function() if not layout() then return end; return { panel.top, panel.left, panel.bottom, panel.right, panel.scale } end }
end

function widget:ApmEvent(team, value)
	if type(value) == "number" then apm[team], dirty = value, true end
end

function widget:Update(dt)
	elapsed = elapsed + dt
	clock = clock + dt
	local team = selectedTeam()
	if type(team) ~= "number" or team < 0 or team == Spring.GetGaiaTeamID() then team = nil end
	if sampledTeam ~= team or elapsed >= 0.5 then
		if sampledTeam ~= team then panel.offset, panel.unitScroll.offset, idleSince = 0, 0, {} end
		sampledTeam, elapsed = team, 0
		data = team and S.playerModel.collect(Spring, definitions, team) or nil
		local currentIdle = {}
		for _, factory in ipairs(data and data.factories or {}) do
			if factory.progress >= 1 and factory.queue and not factory.building then
				currentIdle[factory.unit] = idleSince[factory.unit] or clock
				factory.showIdle = clock - currentIdle[factory.unit] >= 1
			end
		end
		idleSince = currentIdle

		panel.name = team and playerName(team) or "Player"
		dirty = true
	end
end

function widget:IsAbove(x, y)
	if not layout() then return false end
	if panel.adjusting and x >= panel.left and x <= panel.right and y >= panel.controlsBottom and y <= panel.controlsTop then return true end
	return x >= panel.left and x <= panel.right and y <= panel.top
		and y >= (panel.hidden and panel.controlsTop or panel.bottom)
end

local function text(value, x, y, size, align, neutral)
	local r, g, b = 1, 1, 1
	if data and not neutral then r, g, b = Spring.GetTeamColor(data.team) end
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetTextColor(r, g, b, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(value, x, y, size * panel.scale, align or "o")
	font:End()
	font:SetTextColor(1, 1, 1, 1)
end

function iconGrid.deleteList()
	if iconGrid.list then
		gl.DeleteList(iconGrid.list)
		iconGrid.list = nil
	end
end

function iconGrid.paint()
	local iconInset = panel.iconSize / 38 * panel.scale
	for index = 1, iconGrid.count do
		local rect = iconGrid.cells[index]
		if UiUnit then
			drawIcon(rect.def, rect, rect.texture, nil, 0.03, rect.factory, nil)
		else
			gl.Color(1, 1, 1, 1)
			gl.Texture(rect.texture)
			gl.TexRect(rect[1], rect[2], rect[3], rect[4])
			gl.Texture(false)
		end
		if rect.progress then
			gl.Color(0.05, 0.1, 0.05, 1)
			gl.Rect(rect[1], rect[2], rect[3], rect[2] + 4 * iconInset)
			gl.Color(0.3, 0.95, 0.4, 1)
			gl.Rect(rect[1], rect[2], rect[1] + (rect[3] - rect[1]) * rect.progress, rect[2] + 4 * iconInset)
		end
		if rect.label then
			local width = font:GetTextWidth(rect.label)
			local size = math.min(panel.fontSize - 1, (panel.iconSize - 6) / math.max(1, width))
			local labelWidth = (width * size + 4) * panel.scale
			gl.Color(0.03, 0.04, 0.05, 0.9)
			gl.Rect(rect[3] - labelWidth, rect[2] + 4 * iconInset, rect[3], rect[2] + size * panel.scale + 7 * iconInset)
			text(rect.label, rect[3] - 2 * iconInset, rect[2] + 6 * iconInset, size, "or", true)
		end
	end
end

function iconGrid.refresh(bodyTop, renderer, flowHeight)
	local scale, fontSize = panel.scale, panel.fontSize
	local iconSize, iconPitch = panel.iconSize * scale, panel.iconPitch * scale
	local left = panel.left + 8 * scale
	local splitLeft = panel.left + panel.summaryWidth + 8 * scale
	local scroll = panel.unitScroll
	local styleChanged = UiUnit ~= renderer or iconGrid.font ~= font or iconGrid.fontSize ~= fontSize
		or iconGrid.scale ~= scale or iconGrid.flowHeight ~= flowHeight or iconGrid.iconSize ~= iconSize
	if not styleChanged and iconGrid.rows == rows and iconGrid.left == left and iconGrid.splitLeft == splitLeft
		and iconGrid.top == bodyTop and iconGrid.bottom == panel.bodyBottom and iconGrid.offset == panel.offset
		and iconGrid.scroll == scroll.offset and iconGrid.columns == scroll.columns then return end
	UiUnit, cornerSize = renderer, 1.2 * panel.iconSize / 38 * scale
	iconGrid.font, iconGrid.fontSize, iconGrid.scale, iconGrid.flowHeight = font, fontSize, scale, flowHeight
	iconGrid.iconSize, iconGrid.rows, iconGrid.left, iconGrid.splitLeft = iconSize, rows, left, splitLeft
	iconGrid.top, iconGrid.bottom, iconGrid.offset = bodyTop, panel.bodyBottom, panel.offset
	iconGrid.scroll, iconGrid.columns = scroll.offset, scroll.columns
	local count, changed = 0, styleChanged
	for _, row in ipairs(rows) do
		local top = bodyTop - (row.y - panel.offset) * scale
		if row.kind == "icons" and top - row.height * scale < bodyTop and top > panel.bodyBottom then
			local first = row.horizontalUnits and scroll.offset + 1 or 1
			local last = row.horizontalUnits and math.min(#row.cells, first + scroll.columns - 1) or #row.cells
			local rowLeft = row.onRight and splitLeft or left
			for index = first, last do
				count = count + 1
				local cell = row.cells[index]
				local rect = iconGrid.cells[count] or {}
				local x, y = rowLeft + (index - first) * iconPitch, top - scale
				local label = cell.amount and cell.amount > 0 and number(cell.amount) or nil
				if rect[1] ~= x or rect[4] ~= y or rect.def ~= cell.def or rect.factory ~= cell.factory
					or rect.progress ~= cell.progress or rect.label ~= label then changed = true end
				if rect.def ~= cell.def then rect.texture = "#" .. cell.def end
				rect[1], rect[2], rect[3], rect[4] = x, y - iconSize, x + iconSize, y
				rect.def, rect.factory, rect.progress, rect.label = cell.def, cell.factory, cell.progress, label
				-- A different set of units can have the same count and icon.
				rect.cell = cell
				iconGrid.cells[count] = rect
			end
		end
	end
	for index = iconGrid.count, count + 1, -1 do iconGrid.cells[index] = nil end
	changed = changed or count ~= iconGrid.count
	iconGrid.count = count
	if changed then
		iconGrid.deleteList()
		iconGrid.needsList = count > 0 and gl.CreateList and gl.CallList and gl.DeleteList
	end
end

function iconGrid.draw(bodyTop, draw)
	local flow = WG.FlowUI
	iconGrid.refresh(bodyTop, draw and not (flow and flow.shutdown) and draw.Unit, flow and flow.vsy)
	if iconGrid.needsList then
		local ready = true
		for index = 1, iconGrid.count do
			if gl.Texture(iconGrid.cells[index].texture) == false then ready = false end
		end
		gl.Texture(false)
		if ready then
			local list = gl.CreateList(iconGrid.paint)
			if list and list ~= 0 then iconGrid.list = list end
			iconGrid.needsList = false
		end
	end
	if iconGrid.list then gl.CallList(iconGrid.list)
	elseif iconGrid.count > 0 then iconGrid.paint() end
end

local function playerHitAt(x, y)
	if panel.hidden or y < panel.bodyBottom then return end
	for _, hit in ipairs(hits) do
		if x >= hit[1] and x <= hit[3] and y >= hit[2] and y <= hit[4] then return hit end
	end
	for index = 1, iconGrid.count do
		local hit = iconGrid.cells[index]
		if x >= hit[1] and x <= hit[3] and y >= hit[2] and y <= hit[4] then return hit end
	end
end

function header.drawTitle(titleFont, x, y, scale)
	if data and panel.nameMode == "Color" then return end
	local title = panel.name or "Player"
	if panel.nameMode == "Short" then title = S.shortPlayerName(title, "") end
	local size = math.min(S.headerTextSize(scale, 12), (panel.widthPixels / scale - 150) / math.max(1, titleFont:GetTextWidth(title)))
	if data then
		local r, g, b = Spring.GetTeamColor(data.team)
		titleFont:SetTextColor(r, g, b, 1)
	end
	titleFont:Print(title, x, y, size * scale, "o")
	titleFont:SetTextColor(1, 1, 1, 1)
end

local function drawAdjust()
	local scale, draw = panel.adjustScale, WG.FlowUI and WG.FlowUI.Draw
	if panel.adjusting then
		local function label(value, x, y, size, align)
			text(value, x, y, size * scale / panel.scale, align, true)
		end
		gl.Texture(false); gl.Color(1, 1, 1, 1)
		if draw and draw.Element then draw.Element(panel.left, panel.controlsBottom, panel.right, panel.controlsTop, 1, 1, 1, 1)
		else gl.Color(0.1, 0.12, 0.14, 1); gl.Rect(panel.left, panel.controlsBottom, panel.right, panel.controlsTop) end
		if draw and draw.Button then
			draw.Button(panel.left + 162 * scale, panel.controlsTop - 23 * scale, panel.left + 242 * scale, panel.controlsTop - 3 * scale)
			draw.Button(panel.left + 8 * scale, panel.controlsTop - 49 * scale, panel.left + 118 * scale, panel.controlsTop - 29 * scale)
			draw.Button(panel.left + 126 * scale, panel.controlsTop - 49 * scale, panel.left + 252 * scale, panel.controlsTop - 29 * scale)
			draw.Button(panel.left + 260 * scale, panel.controlsTop - 49 * scale, panel.left + 354 * scale, panel.controlsTop - 29 * scale)
		end
		label("Opacity", panel.left + 8 * scale, panel.controlsTop - 17 * scale, 10)
		label(panel.bold and "Bold On" or "Bold Off", panel.left + 202 * scale, panel.controlsTop - 17 * scale, 10, "oc")
		label(panel.showLabs and "Labs On" or "Labs Off", panel.left + 63 * scale, panel.controlsTop - 43 * scale, 10, "oc")
		label(panel.showUnits and "Total Units On" or "Total Units Off", panel.left + 189 * scale, panel.controlsTop - 43 * scale, 10, "oc")
		S.drawFontSlider("player", panel.left, panel.controlsBottom + 12 * scale, scale, panel.fontSize)
		local nameLabel = BAR.I18N("ui.scouter.player_names_" .. panel.nameMode:lower(), { default = "Names: " .. panel.nameMode })
		label(nameLabel, panel.left + 307 * scale, panel.controlsTop - 43 * scale,
			math.min(10, 84 / math.max(1, font:GetTextWidth(nameLabel))), "oc")
		local toggleLeft, toggleY = panel.left + 274 * scale, panel.controlsTop - 17 * scale
		label(BAR.I18N("ui.scouter.team_armies_vertical", { default = "Vertical" }), toggleLeft, toggleY - 3 * scale, 10, "o")
		local mx, my = Spring.GetMouseState()
		if draw and draw.Toggle then
			draw.Toggle(toggleLeft + 44 * scale, toggleY - 7 * scale, toggleLeft + 80 * scale, toggleY + 7 * scale,
				panel.vertical, mx >= toggleLeft + 44 * scale and mx <= toggleLeft + 80 * scale and math.abs(my - toggleY) <= 7 * scale)
		elseif draw and draw.Button then
			draw.Button(toggleLeft + 44 * scale, toggleY - 9 * scale, toggleLeft + 80 * scale, toggleY + 9 * scale)
			label(BAR.I18N(panel.vertical and "ui.scouter.menu_on" or "ui.scouter.menu_off"), toggleLeft + 62 * scale, toggleY - 4 * scale, 9, "oc")
		end
		shell.drawOpacity(panel, scale, 4)
	end
	gl.Color(1, 1, 1, 1)
end


local function drawFocusFill(left, right, bottom, top, entry)
	gl.Texture(false)
	gl.Color(0.05, 0.06, 0.08, 0.75)
	gl.Rect(left, bottom, right, top)
	local red, green, blue = unpack(entry.color)
	gl.Color(red * 0.65, green * 0.65, blue * 0.65, 0.85)
	gl.Rect(left, bottom, left + (right - left) * entry.frames / panel.focusTotal, top)
end

local function measuredWidth(value)
	local cache = panel.textWidths
	if not cache or panel.textWidthFont ~= font or panel.textWidthCount >= 256 then
		cache = {}
		panel.textWidths, panel.textWidthFont, panel.textWidthCount = cache, font, 0
	end
	local width = cache[value]
	if width == nil then
		width = font:GetTextWidth(value)
		cache[value] = width
		panel.textWidthCount = panel.textWidthCount + 1
	end
	return width
end

local function drawSummary(bodyTop, r, g, b)
	local scale = panel.scale
	hitCount = 0
	if panel.split then
		local divider = panel.left + panel.summaryWidth
		gl.Color(1, 1, 1, 0.18)
		gl.Rect(divider, panel.bodyBottom, divider + scale, bodyTop)
	end
	for _, row in ipairs(rows) do
		local top = bodyTop - (row.y - panel.offset) * scale
		local rowBottom = top - row.height * scale
		if rowBottom < bodyTop and top > panel.bodyBottom then
			local columnLeft = row.onRight and panel.left + panel.summaryWidth or panel.left
			local columnRight = row.onRight and panel.right or panel.left + panel.summaryWidth
			local columnWidth = columnRight - columnLeft
			local left = columnLeft + 8 * scale
			if row.kind == "summaryStats" then
				local usable = columnWidth - 24 * scale
				local start = left
				for index, value in ipairs(row.values) do
					local width = usable * (index == 3 and 0.40 or 0.30)
					local labelWidth = measuredWidth(value[1])
					local combinedWidth = labelWidth + measuredWidth(value[2])
					local size = math.min(panel.fontSize, (width - 4 * scale) / (math.max(1, combinedWidth) * scale))
					local y = top - (15 + panel.fontSize - 11) * scale
					text(value[1], start, y, size)
					text(value[2], start + labelWidth * size * scale, y, size, "o", true)
					start = start + width
				end
			elseif row.kind == "text" or row.kind == "lab" then
				local size = math.min(panel.fontSize, (columnWidth / scale - 30) / math.max(1, measuredWidth(row.text)))
				text(row.text, left, top - (15 + panel.fontSize - 11) * scale, size)
				if row.factory then addPlayerHit(left, rowBottom, columnRight - 8 * scale, top, row.factory.unit) end
			elseif row.kind == "energyHeader" or row.kind == "energy" then
				local header = row.kind == "energyHeader"
				local y = top - (13 + panel.fontSize - 11) * scale
				local usable = columnWidth - 26 * scale
				local source = header and "Energy source" or row.name
				local count = header and "Count" or row.count
				local output = header and "E/s" or row.output
				local share = header and "% E" or row.share
				local countRight, outputRight = left + usable * 0.58, left + usable * 0.80
				local sourceSize = math.min(panel.fontSize - (header and 1 or 0), usable * 0.36 / (math.max(1, measuredWidth(source)) * scale))
				local valueSize = math.min(panel.fontSize - 1,
					usable * 0.17 / (math.max(1, measuredWidth(count), measuredWidth(output), measuredWidth(share)) * scale))
				text(source, left, y, sourceSize)
				text(count, countRight, y, valueSize, "or", not header)
				text(output, outputRight, y, valueSize, "or", not header)
				text(share, left + usable, y, valueSize, "or", not header)
			elseif row.kind == "armyGraphic" then
				local color = { r, g, b, 1 }
				local chartRight = columnRight - 18 * scale
				local tooltip = S.drawArmyGraphic(data, left, top, chartRight, font, panel.fontSize, scale, color)
				addPlayerHit(left, rowBottom, chartRight, top, nil, tooltip)
			elseif row.kind == "focusList" then
				local size = panel.fontSize - 1
				local y = top - (size + 3) * scale
				local cellWidth = (columnRight - 18 * scale - left) / row.columns
				gl.Texture(false)
				for index, entry in ipairs(row.entries) do
					local cellLeft = left + (index - 1) * cellWidth
					local nameX = cellLeft + 10 * scale
					local durationRight = cellLeft + cellWidth - 4 * scale
					local durationWidth = measuredWidth(entry.duration) * size * scale
					local nameSize = math.min(size, (durationRight - durationWidth - nameX - 5 * scale)
						/ (math.max(1, measuredWidth(entry.name)) * scale))
					local barRight = cellLeft + cellWidth - 2 * scale
					drawFocusFill(cellLeft, barRight, y - 3 * scale, top - scale, entry)
					gl.Color(entry.color[1], entry.color[2], entry.color[3], 1)
					gl.Rect(cellLeft + 2 * scale, y + 2 * scale, cellLeft + 8 * scale, y + 8 * scale)
					text(entry.name, nameX, y, nameSize, "o", true)
					text(entry.duration, durationRight, y, size, "or", true)
				end
			elseif row.kind == "focusState" then
				local size = panel.fontSize - 1
				local y = top - (size + 3) * scale
				local barRight = columnRight - 18 * scale
				local durationRight = barRight - 5 * scale
				local nameX = left + 5 * scale
				local durationWidth = measuredWidth(row.duration) * size * scale
				local nameSize = math.min(size, (durationRight - durationWidth - nameX - 6 * scale) /
					(math.max(1, measuredWidth(row.name)) * scale))
				drawFocusFill(left, barRight, y - 3 * scale, top - scale, row)
				text(row.name, nameX, y, nameSize, "o", true)
				text(row.duration, durationRight, y, size, "or", true)

			end
		end
	end
	finishPlayerHits()
end

function widget:DrawScreen()
	if not layout() then return end
	font = WG.fonts.getFont(panel.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
	local scale, draw = panel.scale, WG.FlowUI and WG.FlowUI.Draw
	local toolbarScale = panel.toolbarScale
	local bottom = panel.hidden and panel.controlsTop or panel.bottom
	S.recordWindow(self, panel.left, bottom, panel.right, panel.top,
		panel.adjusting and math.min(bottom, panel.controlsBottom) or bottom)
	gl.Texture(false); gl.Color(1, 1, 1, 1)
	shell.drawFrame(panel, draw, true)
	if data and panel.nameMode == "Color" then
		local r, g, b = Spring.GetTeamColor(data.team)
		gl.Color(r, g, b, 1)
		gl.Rect(panel.left + 8 * toolbarScale, panel.top - 18 * toolbarScale,
			panel.left + 20 * toolbarScale, panel.top - 6 * toolbarScale)
	end
	shell.drawHeading(panel, header, font)
	if panel.hidden then drawAdjust(); return end
	local bodyTop = panel.controlsTop - 4 * scale
	gl.Scissor(math.floor(panel.left), math.floor(panel.bodyBottom), math.floor(panel.widthPixels), math.max(0, math.floor(bodyTop - panel.bodyBottom)))
	local r, g, b
	if data then r, g, b = Spring.GetTeamColor(data.team) end
	S.cachedPaint(self.paintCache, "summary", drawSummary, bodyTop, r, g, b,
		rows, font, panel.fontSize, scale, panel.left, panel.right, panel.bodyBottom, panel.summaryWidth, panel.split, panel.offset)
	iconGrid.draw(bodyTop, draw)
	gl.Scissor(false)
	S.drawContentScrollbar(panel.scrollTarget)
	gl.Color(0.75, 0.77, 0.8, 1)
	S.drawCornerGrips(panel.left, panel.bottom, panel.right, scale)
	gl.Color(1, 1, 1, 1)
	drawAdjust()
end

function widget:GetTooltip(x, y)
	if panel.adjusting and x >= panel.left and x <= panel.right and y >= panel.controlsBottom and y <= panel.controlsTop then
		if y < panel.controlsTop - 26 * panel.adjustScale then
			if x >= panel.left + 260 * panel.adjustScale then
				return BAR.I18N("ui.scouter.player_names_hint", { default = "Cycle between full names, short names, and team-color squares." })
			end
			return x < panel.left + 122 * panel.adjustScale and "Show/hide labs and production queues" or "Show/hide total unit inventory"
		end
		if x >= panel.left + 318 * panel.adjustScale then return BAR.I18N("ui.scouter.team_armies_vertical_hint", { default = "Switch between one column and two columns" }) end
		if x >= panel.left + 162 * panel.adjustScale and x <= panel.left + 242 * panel.adjustScale then return "Switch between regular and bold player-panel fonts" end
		return "Player-panel opacity: " .. math.floor(panel.opacity * 100 + 0.5) .. "%"
	end
	if y >= panel.controlsTop and x >= panel.right - 76 * panel.toolbarScale and x <= panel.right - 2 * panel.toolbarScale then return "Open/close player UI adjustments" end
	if y >= panel.controlsTop then
		if panel.nameMode ~= "Full" and x < panel.right - 134 * panel.toolbarScale and panel.name then return panel.name end
		return "Drag to move player details. Drag either lower corner to resize."
	end
	local hit = playerHitAt(x, y)
	if hit then
		if hit.army then return hit.army end
		if hit.lab then return "Expand/collapse this lab's build options and queue" end
		local cell = hit.cell
		return (definitions[cell.def] and definitions[cell.def].name or "Unit")
			.. (cell.amount and "\n" .. (cell.option and "Queued: " or "Count: ") .. cell.amount or "")
			.. (cell.progress and string.format("\nBuild progress: %.0f%%", cell.progress * 100) or "")
	end
	return "Scroll for labs and unit inventory. % E is each source's share of generated energy."
end

function widget:MousePress(x, y, button)
	local over = self:IsAbove(x, y)
	if not over then return false end
	if button ~= 1 then return true end
	local scale = panel.scale
	if panel.adjusting and x >= panel.left and x <= panel.right and y >= panel.controlsBottom and y <= panel.controlsTop then
		local adjustScale = panel.adjustScale
		if y < panel.controlsTop - 26 * adjustScale then
			if x >= panel.left + 8 * adjustScale and x <= panel.left + 118 * adjustScale then panel.showLabs, dirty = not panel.showLabs, true
			elseif x >= panel.left + 126 * adjustScale and x <= panel.left + 252 * adjustScale then panel.showUnits, dirty = not panel.showUnits, true
			elseif x >= panel.left + 260 * adjustScale and x <= panel.left + 354 * adjustScale then
				panel.nameMode = panel.nameMode == "Full" and "Short" or panel.nameMode == "Short" and "Color" or "Full"
			end
			layout()
		elseif x >= panel.left + 318 * adjustScale and x <= panel.left + 354 * adjustScale then setPlayerVertical(not panel.vertical)
		elseif x >= panel.left + 162 * adjustScale and x <= panel.left + 242 * adjustScale then panel.bold, dirty = not panel.bold, true
		else
			shell.pressOpacity(panel, x, y, nil, adjustScale)
		end
		return true
	end
	if y >= panel.header then
		shell.pressHeader(panel, x, y, 2)
	elseif S.cornerDirection(x, y, panel.left, panel.bottom, panel.right, scale) then
		shell.beginResize(panel, x, y)
	elseif S.pressContentScrollbar(panel.scrollTarget, x, y) then return true
	else
		local hit = playerHitAt(x, y)
		if hit and not hit.army then
			if hit.lab then expanded[hit.lab], dirty = expanded[hit.lab] == false, true
			elseif hit.cell.units then Spring.SelectUnitArray(hit.cell.units)
			elseif hit.cell.unit then Spring.SelectUnitArray({ hit.cell.unit }) end
		end
	end
	return true
end

function widget:MouseMove(x, y)
	if panel.resize then
		local minWidth, referenceWidth = playerPaneWidths()
		shell.move(panel, self, x, y, minWidth, 220, referenceWidth, 360, PLAYER_FONT_BASE, true)
		layout()
	elseif panel.fadeDragging or panel.dragX then
		shell.move(panel, self, x, y)
	else
		S.dragContentScrollbar(panel.scrollTarget, x, y, true)
	end
end

function widget:MouseRelease()
	shell.release(panel)
	if panel.scrollTarget then S.dragContentScrollbar(panel.scrollTarget, 0, 0, false) end
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) or panel.hidden then return false end
	if panel.adjusting and y >= panel.controlsBottom then return true end
	local units = panel.unitScroll
	if not panel.vertical and S.overContentScrollbar(units, x, y) then
		units.offset = math.max(0, math.min(units.maximum, units.offset + (up and -1 or 1)))
	else
		panel.offset = math.max(0, math.min(panel.maximum, panel.offset + (up and -28 or 28)))
	end
	return true
end

function widget:GetConfigData()
	return { x = panel.x, y = panel.y, width = panel.width, height = panel.height, hidden = panel.hidden, gameID = Game.gameID, apm = apm,
		placementVersion = panel.defaultPlaced and 1 or nil, vertical = panel.vertical, orientationSizes = panel.orientationSizes, bold = panel.bold, opacity = panel.opacity, showLabs = panel.showLabs, showUnits = panel.showUnits, nameMode = panel.nameMode }
end

function widget:SetConfigData(config)
	panel.x, panel.y = tonumber(config.x) or 0.64, tonumber(config.y) or 0.76
	panel.vertical = config.vertical ~= false
	panel.orientationSizes = type(config.orientationSizes) == "table" and config.orientationSizes or {}
	local minWidth, referenceWidth = playerPaneWidths()
	panel.width, panel.height = math.max(minWidth, tonumber(config.width) or referenceWidth), math.max(220, tonumber(config.height) or 360)
	dirty = true
	panel.hidden = config.hidden == true
	panel.defaultPlaced = config.placementVersion == 1
	panel.bold = config.bold ~= false
	panel.opacity = math.max(0, math.min(1, tonumber(config.opacity) or Spring.GetConfigFloat("ui_opacity", 0.7)))
	panel.showLabs, panel.showUnits = config.showLabs ~= false, config.showUnits ~= false
	panel.nameMode = config.nameMode == "Short" and "Short" or config.nameMode == "Color" and "Color" or "Full"
	if config.gameID and config.gameID == Game.gameID and type(config.apm) == "table" then apm = config.apm end
	dirty = true
end

function widget:Shutdown()
	iconGrid.deleteList()
end

end



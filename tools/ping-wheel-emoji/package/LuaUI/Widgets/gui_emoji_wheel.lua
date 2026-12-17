-- SPDX-License-Identifier: GPL-2.0-or-later
-- Interaction reference: https://github.com/SSJGabraham/Ping-Wheel
function widget:GetInfo()
	return {
		name = "Emoji Map Wheel",
		desc = "Alt+F plus left/right mouse opens original pings. Scroll for eight-slot emoji pages. /emojiwheel for settings.",
		author = "26Projects",
		layer = 1001,
		enabled = true,
	}
end

-- Rebind with /bind <key> emoji_wheel. A custom binding replaces Alt+E.
-- Unicode labels work with the native map-marker protocol; :aliases: are chat-only.
local entries = {}
local pages = {}
local entriesByText = {}
local mapEmojis = {}
local pendingDrawing
local maxMapEmojis = 256
local page, pageSize = 1, 8
local active, defaultHold = false, false
local armed, armedKey, holdKey = false, nil, 101
local centerX, centerY, radius = 0, 0, 140
local target, pressButton
local elapsed, nextPing = 0, 0
local emoji
local pi, sin, cos = math.pi, math.sin, math.cos
local floor, min, max = math.floor, math.min, math.max
local settings = { size = 36, shrink = 1, minimum = 8, drawings = true }
local settingsOpen, draggingSlider = false, nil
local settingRows = {
	{ key = "size", label = "Marker size", min = 16, max = 96, step = 1, default = 36, unit = " px" },
	{ key = "shrink", label = "Zoom shrink", min = 0, max = 2, step = 0.1, default = 1, unit = "" },
	{ key = "minimum", label = "Minimum size", min = 4, max = 24, step = 1, default = 8, unit = " px" },
}

local function setSetting(row, value)
	value = tonumber(value)
	if not value or value ~= value or math.abs(value) == math.huge then
		return false
	end
	settings[row.key] = max(row.min, min(row.max, floor(value / row.step + 0.5) * row.step))
	return true
end

function widget:GetConfigData()
	return { size = settings.size, shrink = settings.shrink, minimum = settings.minimum, drawings = settings.drawings }
end

function widget:SetConfigData(data)
	if type(data) ~= "table" then
		return
	end
	for _, row in ipairs(settingRows) do
		setSetting(row, data[row.key])
	end
	if type(data.drawings) == "boolean" then
		settings.drawings = data.drawings
	end
end

local function panelBounds()
	local width, height = Spring.GetViewGeometry()
	return (width - 460) / 2, (height - 390) / 2, (width + 460) / 2, (height + 390) / 2
end

local function sliderValue(rowIndex, x)
	local left, _, right = panelBounds()
	local row = settingRows[rowIndex]
	local fraction = max(0, min(1, (x - left - 180) / (right - left - 208)))
	setSetting(row, row.min + fraction * (row.max - row.min))
end

function widget:TextCommand(command)
	if command == "emojiwheel" then
		active, defaultHold, target = false, false, nil
		armed, armedKey = false, nil
		settingsOpen = not settingsOpen
		return true
	end
	local key, value = command:match("^emojiwheel%s+(%S+)%s*(.-)%s*$")
	if not key then
		return
	end
	if key == "reset" then
		settings.drawings = true
		for _, row in ipairs(settingRows) do
			settings[row.key] = row.default
		end
	elseif key == "drawings" and (value == "on" or value == "off") then
		settings.drawings = value == "on"
		if not settings.drawings then
			pendingDrawing = nil
		end
	else
		for _, row in ipairs(settingRows) do
			if key == row.key and setSetting(row, value) then
				return true
			end
		end
		Spring.Echo("[Emoji Map Wheel] /emojiwheel | size 16-96 | shrink 0-2 | minimum 4-24 | drawings on/off | reset")
	end
	return true
end

local function blocked()
	-- The handler routes keyboard input to text owners before widget call-ins.
	return Spring.IsGUIHidden()
		or (WG.chat and WG.chat.isInputActive and WG.chat.isInputActive())
		or (WG.chat and WG.chat.isMapDrawActive and WG.chat.isMapDrawActive())
end

local function close()
	active, defaultHold, target = false, false, nil
end

local function resize()
	local width, height = Spring.GetViewGeometry()
	radius = min(165, min(width, height) * 0.21)
	return width, height
end

local function open(isDefault, initialPage, allowPressed, triggerKey)
	if active then
		return true
	end
	if blocked() or #entries == 0 then
		return false
	end
	local mx, my, left, middle, right, outside = Spring.GetMouseState()
	if outside or (not allowPressed and (left or middle or right)) then
		return false
	end
	local kind, pos = Spring.TraceScreenRay(mx, my, true)
	if kind ~= "ground" or type(pos) ~= "table" or not pos[3] then
		return false
	end
	if pos[1] < 0 or pos[3] < 0 or pos[1] > Game.mapSizeX or pos[3] > Game.mapSizeZ then
		return false
	end
	target = { pos[1], pos[2], pos[3] }
	local width, height = resize()
	-- Keep all sectors visible near screen edges. The world target stays fixed.
	centerX = max(radius + 8, min(width - radius - 8, mx))
	centerY = max(radius + 36, min(height - radius - 8, my))
	active, defaultHold = true, isDefault
	holdKey = triggerKey or 101
	if initialPage then
		page = initialPage
	end
	settingsOpen = false
	return true
end

local function pageCount()
	return #pages
end

local function selection(mx, my)
	local dx, dy = mx - centerX, my - centerY
	local distance = dx * dx + dy * dy
	if distance < (radius * 0.33) ^ 2 or distance > (radius * 1.15) ^ 2 then
		return nil
	end
	local count = pageSize
	local angle = math.atan2(dx, dy)
	local index = floor((angle / (2 * pi) * count + 0.5) % count) + 1
	local entry = pages[page].entries[index]
	return entry, entry and index or nil
end

local function changePage(delta)
	page = (page - 1 + delta) % pageCount() + 1
end

local function action(_, _, _, _, isRepeat, release)
	if release then
		local wasActive = active
		close()
		return wasActive
	end
	if isRepeat then
		return active
	end
	return open(false, 1)
end

local function armAction(_, _, _, _, isRepeat, release)
	if release then
		armed, armedKey = false, nil
		close()
		return true
	end
	if blocked() then
		return false
	end
	if not isRepeat then
		armed, armedKey, settingsOpen = true, nil, false
	end
	return true
end

function widget:Initialize()
	local path = "LuaUI/Include/emoji_wheel_images.lua"
	if not VFS.FileExists(path) then
		Spring.Echo("[Ping Wheel + Emoji] Missing packaged image helper; reinstall the complete LuaUI folder.")
		widgetHandler:RemoveWidget(self)
		return
	end
	emoji = VFS.Include(path)
	local catalog = VFS.Include("LuaUI/Include/emoji_wheel_catalog.lua")
	local traces = VFS.Include("LuaUI/Include/emoji_wheel_traces.lua")
	local pings = VFS.Include("LuaUI/Include/emoji_wheel_pings.lua")
	pages = {
		{ title = "Commands", entries = {} },
		{ title = "Messages", entries = {} },
	}
	for p, list in ipairs({ pings.commands, pings.messages }) do
		for i, item in ipairs(list) do
			pages[p].entries[i] = { alias = item.name, text = item.name, color = item.color, ping = true }
		end
	end
	entries = {}
	entriesByText = {}
	for _, group in ipairs({ catalog.emojis, catalog.bar }) do
		for _, item in ipairs(group) do
			local entry = {
				alias = item.alias,
				text = item.text,
				meaning = item.meaning,
				caption = item.caption,
				strokes = traces[item.alias],
				markerText = item.caption and (item.text .. " " .. item.caption) or item.text,
				crop = item.crop,
				texture = item.texture or ":n:LuaUI/Images/emoji_wheel/" .. item.alias .. ".png",
			}
			entries[#entries + 1] = entry
			entriesByText[entry.text] = entry
			entriesByText[entry.markerText] = entry
			local slot = (#entries - 1) % pageSize + 1
			if slot == 1 then
				pages[#pages + 1] = { title = "Emojis", entries = {} }
			end
			pages[#pages].entries[slot] = entry
		end
	end
	page = 1
	widgetHandler.actionHandler:AddAction(self, "emoji_wheel", action, nil, "pRr")
	widgetHandler.actionHandler:AddAction(self, "ping_wheel_on", armAction, nil, "pRr")
	resize()
end

function widget:Shutdown()
	close()
	mapEmojis = {}
	pendingDrawing = nil
	armed, armedKey = false, nil
	settingsOpen, draggingSlider = false, nil
	widgetHandler.actionHandler:RemoveAction(self, "emoji_wheel")
	widgetHandler.actionHandler:RemoveAction(self, "ping_wheel_on")
end

local function ignored(playerID)
	return WG.ignoreList and WG.ignoreList.isPlayerIgnored(playerID)
end

local function visiblePlayer(playerID)
	if ignored(playerID) then
		return false
	end
	local name, _, spectator, team = Spring.GetPlayerInfo(playerID, false)
	if not name then
		return false
	end
	if Spring.GetSpectatingState() then
		return true
	end
	return not spectator and Spring.AreTeamsAllied(Spring.GetMyTeamID(), team)
end

local function mapEmojiLifetime()
	return WG.autoeraser and WG.autoeraser.getEraseTime and WG.autoeraser.getEraseTime() or 60
end

-- Receive normal map markers, so the image is shared through BAR's existing
-- marker visibility rules. Only clients running this widget replace the label.
function widget:MapDrawCmd(playerID, cmdType, x, y, z, label)
	if cmdType == "erase" then
		if not visiblePlayer(playerID) then
			return
		end
		local eraseRadius = type(label) == "number" and label or 100
		if pendingDrawing and (pendingDrawing.x - x) ^ 2 + (pendingDrawing.z - z) ^ 2 <= eraseRadius ^ 2 then
			pendingDrawing = nil
		end
		for i = #mapEmojis, 1, -1 do
			local mark = mapEmojis[i]
			if (mark.x - x) ^ 2 + (mark.z - z) ^ 2 <= eraseRadius ^ 2 then
				table.remove(mapEmojis, i)
			end
		end
		return
	end
	if cmdType ~= "point" or type(label) ~= "string" then
		return
	end
	local entry = entriesByText[label:gsub("\255...", "")]
	if not entry then
		return
	end
	if not visiblePlayer(playerID) or (WG.clearmapmarks and WG.clearmapmarks.continuous) then
		return true
	end
	if #mapEmojis >= maxMapEmojis then
		table.remove(mapEmojis, 1)
	end
	mapEmojis[#mapEmojis + 1] = {
		x = x,
		y = y,
		z = z,
		playerID = playerID,
		entry = entry,
		created = Spring.GetGameFrame() / 30,
	}
	return true -- Replace the native font glyph with the full-color texture.
end

function widget:ClearMapMarks()
	mapEmojis = {}
	pendingDrawing = nil
end

local function queueDrawing(entry, position)
	local vectors = Spring.GetCameraVectors()
	local right = vectors.right
	local length = math.sqrt(right[1] ^ 2 + right[3] ^ 2)
	local rx, rz = 1, 0
	if length > 0.001 then
		rx, rz = right[1] / length, right[3] / length
	end
	-- Stay within the native eraser's 100-unit radius around the point marker.
	local size = max(48, min(140, settings.size * 2))
	local segments = {}
	local function project(x, y)
		local worldX = max(0, min(Game.mapSizeX, position[1] + size * (x * rx + y * rz)))
		local worldZ = max(0, min(Game.mapSizeZ, position[3] + size * (x * rz - y * rx)))
		return { worldX, Spring.GetGroundHeight(worldX, worldZ), worldZ }
	end
	for _, stroke in ipairs(entry.strokes) do
		local a, b = project(stroke[1], stroke[2]), project(stroke[3], stroke[4])
		if (a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2 >= 1 then
			segments[#segments + 1] = { a[1], a[2], a[3], b[1], b[2], b[3] }
		end
	end
	pendingDrawing = { segments = segments, cursor = 1, credit = 0, x = position[1], z = position[3] }
	return #segments / 30
end

local function flushDrawing(dt)
	if not pendingDrawing then
		return
	end
	local drawing = pendingDrawing
	drawing.credit = min(4, drawing.credit + max(0, dt) * 30)
	while drawing.credit >= 1 and drawing.cursor <= #drawing.segments do
		local line = drawing.segments[drawing.cursor]
		Spring.MarkerAddLine(line[1], line[2], line[3], line[4], line[5], line[6], false)
		drawing.cursor = drawing.cursor + 1
		drawing.credit = drawing.credit - 1
	end
	if drawing.cursor > #drawing.segments then
		pendingDrawing = nil
	end
end

function widget:KeyPress(key, mods, isRepeat)
	if settingsOpen and key == 27 then
		settingsOpen, draggingSlider = false, nil
		return true
	end
	if armed and key == 27 then
		armed, armedKey = false, nil
		close()
		return true
	end
	if active then
		if key == 27 then
			close()
			return true
		end
		if key == 115 then
			close()
			armed, armedKey = false, nil
			settingsOpen = true
			return true
		end
		if key == 9 then
			changePage(mods.shift and -1 or 1)
			return true
		end
	end
	if key == 102 and mods.alt and not mods.ctrl and not mods.meta and not mods.shift then
		if blocked() or #(Spring.GetActionHotKeys("ping_wheel_on") or {}) > 0 then
			return
		end
		armed, armedKey, settingsOpen = true, 102, false
		return true
	end
	if key == 101 and mods.alt and not mods.ctrl and not mods.meta and not mods.shift then
		if #(Spring.GetActionHotKeys("emoji_wheel") or {}) > 0 then
			return
		end
		if isRepeat then
			return active
		end
		return open(true, 1)
	end
end

function widget:KeyRelease(key)
	if armedKey == key then
		armed, armedKey = false, nil
		close()
		return true
	end
	if active and defaultHold and key == holdKey then
		close()
		return true
	end
end

function widget:Update(dt)
	elapsed = elapsed + dt -- Real time: cooldown also expires while the game is paused.
	flushDrawing(dt)
	local now = Spring.GetGameFrame() / 30
	local lifetime = mapEmojiLifetime()
	for i = #mapEmojis, 1, -1 do
		local mark = mapEmojis[i]
		if not visiblePlayer(mark.playerID) or now - mark.created >= lifetime then
			table.remove(mapEmojis, i)
		end
	end
	local _, _, _, _, _, outside = Spring.GetMouseState()
	local alt = Spring.GetModKeyState()
	if armed and (blocked() or outside or (armedKey and (not alt or not Spring.GetKeyState(armedKey)))) then
		armed, armedKey = false, nil
		close()
	end
	if not active then
		return
	end
	if blocked() or outside or (defaultHold and (not alt or not Spring.GetKeyState(holdKey))) then
		close()
	end
end

function widget:ViewResize()
	resize()
	armed, armedKey = false, nil
	close()
end

function widget:MousePress(mx, my, button)
	if settingsOpen then
		local left, bottom, right, top = panelBounds()
		if button ~= 1 or mx < left or mx > right or my < bottom or my > top then
			settingsOpen, draggingSlider = false, nil
		elseif my > top - 38 and mx > right - 45 then
			settingsOpen = false
		elseif my > top - 38 and mx > right - 190 then
			settings.drawings = not settings.drawings
			if not settings.drawings then
				pendingDrawing = nil
			end
		elseif my < bottom + 40 and mx < left + 120 then
			settings.drawings = true
			for _, row in ipairs(settingRows) do
				settings[row.key] = row.default
			end
		else
			for i = 1, #settingRows do
				local y = top - 76 - (i - 1) * 55
				if mx >= left + 170 and mx <= right - 18 and math.abs(my - y) <= 16 then
					draggingSlider = i
					sliderValue(i, mx)
					break
				end
			end
		end
		return true
	end
	if not active then
		local alt = Spring.GetModKeyState()
		if (button == 4 or button == 5) and alt and not armed then
			Spring.SendCommands(button == 4 and "buildspacing inc" or "buildspacing dec")
			return true
		end
		if (armed and (button == 1 or button == 3)) or button == 4 or button == 5 then
			if open(armedKey ~= nil, (button == 3 or button == 5) and 2 or 1, true, armedKey) then
				pressButton = button
				return true
			end
		end
		return false
	end
	pressButton = button
	if button ~= 1 then
		close()
	end
	return true
end

function widget:MouseRelease(mx, my, button)
	if draggingSlider then
		sliderValue(draggingSlider, mx)
		draggingSlider = nil
		return
	end
	if button ~= pressButton then
		return
	end
	pressButton = nil
	if not active then
		return
	end
	local entry = selection(mx, my)
	if
		entry
		and target
		and not blocked()
		and elapsed >= nextPing
		and not (entry.strokes and settings.drawings and pendingDrawing)
	then
		local text = entry.markerText or entry.text
		if entry.ping then
			local color = entry.color or { Spring.GetTeamColor(Spring.GetMyTeamID()) }
			text = "\255"
				.. string.char(
					max(1, min(255, floor(color[1] * 255))),
					max(1, min(255, floor(color[2] * 255))),
					max(1, min(255, floor(color[3] * 255)))
				)
				.. text
		end
		Spring.MarkerAddPoint(target[1], target[2], target[3], text, false)
		local drawingDuration = 0
		if entry.strokes and settings.drawings then
			drawingDuration = queueDrawing(entry, target)
		end
		nextPing = elapsed + max(0.8, drawingDuration)
	end
	close()
end

function widget:MouseMove(mx)
	if draggingSlider then
		sliderValue(draggingSlider, mx)
	end
end

function widget:MouseWheel(up)
	if not active then
		return false
	end
	changePage(up and -1 or 1)
	return true
end

function widget:IsAbove()
	return active or armed or settingsOpen
end

local function sector(startAngle, endAngle, inner, outer)
	for step = 0, 16 do
		local angle = startAngle + (endAngle - startAngle) * step / 16
		gl.Vertex(centerX + sin(angle) * inner, centerY + cos(angle) * inner)
		gl.Vertex(centerX + sin(angle) * outer, centerY + cos(angle) * outer)
	end
end

local function markerSize(height, distance)
	local baseSize = settings.size * min(1, height / 900)
	local zoomScale = min(1, 1800 / max(1, distance)) ^ settings.shrink
	return max(min(settings.minimum, baseSize), baseSize * zoomScale)
end

local function drawEmoji(entry, x, y, size, inset, bottomAligned)
	local width, height = size, size
	local u1, v1, u2, v2 = inset, 1 - inset, 1 - inset, inset
	if entry.crop then
		local crop = entry.crop
		local aspect = (crop[3] - crop[1]) / (crop[4] - crop[2])
		width, height = size * min(1, aspect), size * min(1, 1 / aspect)
		u1, v1, u2, v2 = crop[1], crop[4], crop[3], crop[2]
	end
	local bottom = bottomAligned and y or y - height / 2
	gl.Color(1, 1, 1, 1)
	gl.Texture(entry.texture)
	gl.TexRect(x - width / 2, bottom, x + width / 2, bottom + height, u1, v1, u2, v2)
end

local function drawMapEmojis()
	if Spring.IsGUIHidden() or (WG.clearmapmarks and WG.clearmapmarks.continuous) then
		return
	end
	local width, height = Spring.GetViewGeometry()
	local cameraX, cameraY, cameraZ = Spring.GetCameraPosition()
	local inset = emoji.GetTexcoordInset()
	for _, mark in ipairs(mapEmojis) do
		local x, y, depth = Spring.WorldToScreenCoords(mark.x, mark.y + 12, mark.z)
		if depth and depth >= 0 and depth <= 1 and x >= 0 and x <= width and y >= 0 and y <= height then
			-- Shrink with camera distance instead of covering the map when zoomed out.
			local distance = math.sqrt((mark.x - cameraX) ^ 2 + (mark.y - cameraY) ^ 2 + (mark.z - cameraZ) ^ 2)
			local size = markerSize(height, distance)
			drawEmoji(mark.entry, x, y, size, inset, true)
			if mark.entry.caption then
				local fontSize = max(8, min(12, size * 0.35))
				gl.Texture(false)
				gl.Text(mark.entry.caption, x, y - fontSize - 2, fontSize, "oc")
			end
		end
	end
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
end

local function drawSettings()
	if Spring.IsGUIHidden() then
		return
	end
	local left, bottom, right, top = panelBounds()
	gl.Texture(false)
	gl.Color(0.035, 0.05, 0.07, 0.97)
	gl.Rect(left, bottom, right, top)
	gl.Color(0.12, 0.26, 0.34, 1)
	gl.Rect(left, top - 38, right, top)
	gl.Color(1, 1, 1, 1)
	gl.Text("Emoji map settings", left + 16, top - 26, 18, "o")
	gl.Text("X", right - 25, top - 26, 18, "oc")
	gl.Text(settings.drawings and "Drawings: On" or "Drawings: Off", right - 60, top - 25, 12, "or")
	for i, row in ipairs(settingRows) do
		local y = top - 76 - (i - 1) * 55
		local x1, x2 = left + 180, right - 28
		local fraction = (settings[row.key] - row.min) / (row.max - row.min)
		local knobX = x1 + fraction * (x2 - x1)
		gl.Color(1, 1, 1, 1)
		gl.Text(row.label, left + 16, y - 4, 14, "o")
		gl.Text(string.format(row.step < 1 and "%.1f%s" or "%.0f%s", settings[row.key], row.unit), x2, y + 13, 12, "or")
		gl.Color(0.22, 0.27, 0.31, 1)
		gl.Rect(x1, y - 3, x2, y + 3)
		gl.Color(0.3, 0.75, 1, 1)
		gl.Rect(x1, y - 3, knobX, y + 3)
		gl.Color(1, 1, 1, 1)
		gl.Rect(knobX - 4, y - 8, knobX + 4, y + 8)
	end
	gl.Color(0.8, 0.85, 0.9, 1)
	gl.Text("Shrink: 0 = fixed size, 1 = normal, 2 = faster", left + 16, bottom + 172, 12, "o")
	gl.Text("Zoom preview", left + 16, bottom + 78, 12, "o")
	local _, height = Spring.GetViewGeometry()
	local inset = emoji.GetTexcoordInset()
	for i, distance in ipairs({ 1800, 3600, 7200 }) do
		local size, x = markerSize(height, distance), left + 190 + (i - 1) * 95
		drawEmoji(entries[1], x, bottom + 62, size, inset, true)
		gl.Texture(false)
		gl.Text(({ "Close", "2x farther", "4x farther" })[i], x, bottom + 46, 11, "oc")
	end
	gl.Color(0.12, 0.26, 0.34, 1)
	gl.Rect(left + 12, bottom + 10, left + 112, bottom + 34)
	gl.Color(1, 1, 1, 1)
	gl.Text("Reset", left + 62, bottom + 17, 13, "oc")
	gl.Text("Saved automatically  |  Esc to close", right - 16, bottom + 17, 12, "or")
end

local function drawPingWheel(selectedIndex)
	gl.Color(0, 0, 0, 0.66)
	gl.Texture(":n:LuaUI/Images/emoji_wheel/ping_ring.dds")
	gl.TexRect(centerX - radius * 1.9, centerY - radius * 1.9, centerX + radius * 1.9, centerY + radius * 1.9)
	gl.Texture(false)
	gl.Color(1, 1, 1, 0.15)
	gl.BeginEnd(GL.LINES, function()
		for i = 1, pageSize do
			local angle = (i - 1.5) * 2 * pi / pageSize
			gl.Vertex(centerX + sin(angle) * radius * 0.9, centerY + cos(angle) * radius * 0.9)
			gl.Vertex(centerX + sin(angle) * radius * 1.1, centerY + cos(angle) * radius * 1.1)
		end
	end)
	for i, entry in ipairs(pages[page].entries) do
		local color = entry.color or { Spring.GetTeamColor(Spring.GetMyTeamID()) }
		gl.Color(color[1], color[2], color[3], i == selectedIndex and 1 or 0.75)
		local angle = (i - 1) * 2 * pi / pageSize
		gl.Text(
			entry.text,
			centerX + sin(angle) * radius * 1.1,
			centerY + cos(angle) * radius * 1.1,
			radius * (i == selectedIndex and 0.13 or 0.105),
			"cvos"
		)
	end
end

function widget:DrawScreen()
	if emoji then
		drawMapEmojis()
	end
	if settingsOpen and emoji then
		drawSettings()
		return
	end
	if blocked() then
		return
	end
	local mx, my = Spring.GetMouseState()
	if armed and not active then
		gl.Color(1, 1, 1, 1)
		gl.Text("L-click: Commands", mx - 15, my + 12, 12, "or")
		gl.Text("R-click: Messages", mx + 15, my + 12, 12, "o")
	end
	if not active then
		return
	end
	local selected, selectedIndex = selection(mx, my)
	local step = 2 * pi / pageSize
	if page <= 2 then
		drawPingWheel(selectedIndex)
	else
		gl.Texture(false)
		for i = 1, pageSize do
			if not pages[page].entries[i] then
				gl.Color(0.035, 0.04, 0.05, 0.65)
			elseif i == selectedIndex then
				gl.Color(0.22, 0.55, 0.75, 0.94)
			else
				gl.Color(0.055, 0.075, 0.10, 0.92)
			end
			gl.BeginEnd(
				GL.TRIANGLE_STRIP,
				sector,
				(i - 1.5) * step + 0.012,
				(i - 0.5) * step - 0.012,
				radius * 0.33,
				radius
			)
		end
		local inset = emoji.GetTexcoordInset()
		for i, entry in ipairs(pages[page].entries) do
			local angle = (i - 1) * step
			local x, y = centerX + sin(angle) * radius * 0.76, centerY + cos(angle) * radius * 0.76
			local halfSize = radius * (i == selectedIndex and 0.17 or 0.14)
			drawEmoji(entry, x, y, halfSize * 2, inset)
		end
	end
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	gl.Text(
		page <= 2 and pages[page].title
			or (selected and (selected.caption or selected.alias:gsub("_", " ")) or "Cancel"),
		centerX,
		centerY - 5,
		radius * 0.085,
		"oc"
	)
	local hint = pendingDrawing and "Drawing..." or (elapsed < nextPing and "Cooldown" or "Release to ping")
	gl.Text(
		pages[page].title .. "  " .. page .. "/" .. pageCount() .. "  |  " .. hint,
		centerX,
		centerY - radius - 18,
		radius * 0.075,
		"oc"
	)
	gl.Text(
		selected and selected.meaning or "Scroll / Tab: pages  |  S: settings",
		centerX,
		centerY - radius - 33,
		radius * 0.075,
		"oc"
	)
end

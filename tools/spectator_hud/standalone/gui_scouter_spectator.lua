-- Scouter standalone widget source. GPL-2.0-or-later.
-- Install this file in LuaUI/Widgets; enable Scouter_Spectator once, then use its top-menu icon.
local widget = widget
BAR = BAR or { Utilities = Spring.Utilities, I18N = Spring.I18N }
local S = { factories = {}, children = {}, saved = {}, privateGlobals = {}, clearGlobals = {}, enabledKey = "ScouterSpectatorEnabled" }
function widget:GetInfo()
	local version = "1.1"
	return { name = "Scouter_Spectator", version = version,
		desc = "v" .. version .. " Performance Overhaul. Spectator controls and analysis. Use the Scouter icon beside the top menu to switch on/off.",
		author = "26Projects, Codex; BAR controls by their original authors", date = "December 2026",
		license = "GNU GPL, v2 or later", layer = 0, enabled = false,
		replaces = Spring.GetSpectatingState() and Spring.GetConfigInt(S.enabledKey, 1) == 1 and {
			"Spectator HUD", "AdvPlayersList", "AdvPlayersList Game Info", "AdvPlayersList Unit Totals", "AdvPlayersList Music Player New",
			"Player-TV", "Clearmapmarks button", "Info", "Build menu", "Grid menu", "Order menu", "Scouter", "Ecostats", "Chat", "Top Bar", "Converter Usage", "Rejoin progress", "Vote interface",
			Spring.IsReplay() and "Replay buttons" or nil } or {} }
end

S.drawEpoch = 0
S.tidalReadoutWidth = 40

function S.mapTidalOutput(api, isLavaMap)
	if isLavaMap then return end
	local tidal = api.GetTidal()
	if not tidal or tidal <= 0 then return end
	local options = api.GetModOptions()
	local commands = options.debugcommands or ""
	if commands:find("invertmap", 1, true) then
		if commands:find("wet", 1, true) then return tidal end
		return
	end
	local _, _, minimum = api.GetGroundExtremes()
	-- Match the native top bar's 20-unit minimum water depth for tidal generators.
	if minimum and minimum - (tonumber(options.map_waterlevel) or 0) <= -20 then return tidal end
end

function S.recordWindow(component, left, bottom, right, top)
	local bounds = component.snapBounds
	if not bounds then
		bounds = {}
		component.snapBounds = bounds
	end
	bounds.left, bounds.bottom, bounds.right, bounds.top = left, bottom, right, top
	bounds.epoch = S.drawEpoch
end

local function nearerSnap(position, target, current, limit)
	local distance = math.abs(target - position)
	if distance < limit then return target, distance end
	return current, limit
end

local function snapAxis(start, size, last, otherStart, otherEnd, snapped, limit)
	if otherStart - size >= 0 then snapped, limit = nearerSnap(start, otherStart - size, snapped, limit) end
	if otherEnd <= last then snapped, limit = nearerSnap(start, otherEnd, snapped, limit) end
	if otherStart >= 0 and otherStart <= last then snapped, limit = nearerSnap(start, otherStart, snapped, limit) end
	if otherEnd - size >= 0 and otherEnd - size <= last then
		snapped, limit = nearerSnap(start, otherEnd - size, snapped, limit)
	end
	return snapped, limit
end

function S.snapWindow(component, left, top, width, height)
	local bounds = component.snapBounds
	if not bounds or bounds.epoch ~= S.drawEpoch then return left / width, top / height end
	local w, h = bounds.right - bounds.left, bounds.top - bounds.bottom
	local rightLimit, topLimit = math.max(0, width - w), math.max(0, height - h)
	local x = math.max(0, math.min(rightLimit, left))
	local y = math.max(0, math.min(topLimit, top - h))
	local threshold = math.max(8, math.min(24, 12 * Spring.GetConfigFloat("ui_scale", 1)))
	local sx, dx = nearerSnap(x, 0, x, threshold)
	sx, dx = nearerSnap(x, rightLimit, sx, dx)
	local sy, dy = nearerSnap(y, 0, y, threshold)
	sy, dy = nearerSnap(y, topLimit, sy, dy)
	for _, key in ipairs(S.drawOrder) do
		local other = S.children[key]
		local target = other and other.snapBounds
		if other ~= component and target and target.epoch == S.drawEpoch then
			if y + h + threshold >= target.bottom and y - threshold <= target.top then
				sx, dx = snapAxis(x, w, rightLimit, target.left, target.right, sx, dx)
			end
			if x + w + threshold >= target.left and x - threshold <= target.right then
				sy, dy = snapAxis(y, h, topLimit, target.bottom, target.top, sy, dy)
			end
		end
	end
	local mapX, mapY = S.minimapOffset(sx, sy, sx + w, sy + h, width, height)
	if mapX ~= 0 or mapY ~= 0 then return x / width, (y + h) / height end
	return sx / width, (sy + h) / height
end

function S.drawCornerGrips(left, bottom, right, scale)
	gl.Texture(false)
	gl.Color(0.75, 0.77, 0.8, 1)
	for index = 1, 3 do
		local inset, outer = 3 * scale, (3 + index * 3) * scale
		local y = bottom + index * 3 * scale
		gl.Rect(left + inset, y, left + outer, y + scale)
		gl.Rect(right - outer, y, right - inset, y + scale)
	end
	gl.Color(1, 1, 1, 1)
end

function S.cornerDirection(x, y, left, bottom, right, scale)
	local reach = 15 * scale
	if y < bottom or y > bottom + reach then return end
	if x >= left and x <= left + reach then return -1 end
	if x <= right and x >= right - reach then return 1 end
end

function S.beginCornerResize(x, y, left, bottom, right, scale, viewWidth, preferredHeight)
	local direction = x < (left + right) / 2 and -1 or 1
	return {
		x = x, y = y, left = left, right = right, direction = direction, scale = scale,
		width = (right - left) / scale, height = preferredHeight,
		maxWidth = (direction < 0 and right or viewWidth - left) / scale,
		maxHeight = preferredHeight + math.max(0, bottom) / scale,
	}
end

function S.cornerResize(start, x, y, minWidth, minHeight, referenceWidth, referenceHeight, baseSize, independentHeight)
	local width = math.min(start.maxWidth, start.width + start.direction * (x - start.x) / start.scale)
	local height = math.min(start.maxHeight, start.height + (start.y - y) / start.scale)
	if independentHeight then
		local cappedWidth = S.limitPanelResize(width, start.height, minWidth, minHeight,
			start.width, start.height, referenceWidth, referenceHeight, baseSize)
		return math.max(cappedWidth, math.min(start.width, width)), math.max(minHeight, height)
	end
	return S.limitPanelResize(width, height, minWidth, minHeight, start.width, start.height, referenceWidth, referenceHeight, baseSize)
end

function S.cornerAnchor(start, width, viewWidth)
	return (start.direction < 0 and start.right - width * start.scale or start.left) / viewWidth
end

function S.setContentScrollbar(owner, horizontal, left, bottom, right, top, scale, viewport, maximum)
	local bar = owner.contentScrollbar
	if not bar then bar = {}; owner.contentScrollbar = bar end
	bar.viewport, bar.maximum, bar.horizontal = viewport, maximum, horizontal
	if horizontal then
		bar.left, bar.bottom, bar.right, bar.top = left + 18 * scale, bottom + 4 * scale, right - 18 * scale, bottom + 11 * scale
	else
		bar.left, bar.bottom, bar.right, bar.top = right - 12 * scale, bottom + 18 * scale, right - 5 * scale, top
	end
	if maximum <= 0 then bar.grab = nil end
end

local function contentThumb(owner)
	local bar = owner.contentScrollbar
	local length = bar.horizontal and bar.right - bar.left or bar.top - bar.bottom
	if bar.maximum <= 0 or length <= 0 then return end
	local thumb = math.min(length, math.max(9, length * bar.viewport / (bar.viewport + bar.maximum)))
	return (length - thumb) * owner.offset / bar.maximum, thumb, length - thumb
end

function S.overContentScrollbar(owner, x, y)
	local bar = owner.contentScrollbar
	return bar and bar.maximum > 0 and x >= bar.left and x <= bar.right and y >= bar.bottom and y <= bar.top
end

function S.drawContentScrollbar(owner)
	local bar = owner.contentScrollbar
	if not bar then return end
	local start, thumb = contentThumb(owner)
	if not start then return end
	gl.Texture(false)
	gl.Color(0.12, 0.13, 0.14, 1)
	gl.Rect(bar.left, bar.bottom, bar.right, bar.top)
	gl.Color(0.65, 0.68, 0.72, 1)
	if bar.horizontal then gl.Rect(bar.left + start, bar.bottom, bar.left + start + thumb, bar.top)
	else gl.Rect(bar.left, bar.top - start - thumb, bar.right, bar.top - start) end
	gl.Color(1, 1, 1, 1)
end

function S.dragContentScrollbar(owner, x, y, held)
	local bar = owner.contentScrollbar
	if not bar or not bar.grab then return false end
	if not held then bar.grab = nil; return true end
	local _, _, travel = contentThumb(owner)
	if travel and travel > 0 then
		local cursor = bar.horizontal and x - bar.left or bar.top - y
		owner.offset = math.floor(math.max(0, math.min(1, (cursor - bar.grab) / travel)) * bar.maximum + 0.5)
	end
	return true
end

function S.pressContentScrollbar(owner, x, y)
	if not S.overContentScrollbar(owner, x, y) then return false end
	local bar = owner.contentScrollbar
	local start, thumb = contentThumb(owner)
	if not start then return false end
	local cursor = bar.horizontal and x - bar.left or bar.top - y
	bar.grab = cursor >= start and cursor <= start + thumb and cursor - start or thumb / 2
	return S.dragContentScrollbar(owner, x, y, true)
end

local MAX_PANEL_FONT_SIZE = 24
S.fontMultiplier = 1
S.hiddenWindows = {}

S.minimap = { revision = 0 }

function S.readMinimap()
	local x, y, width, height, minimized, maximized
	if Spring.GetMiniMapGeometry then x, y, width, height, minimized, maximized = Spring.GetMiniMapGeometry() end
	local minimap = WG and WG.minimap
	if minimap and minimap.getScreenBounds and minimap.isPipMinimapActive and minimap.isPipMinimapActive() then
		local left, bottom, right, top = minimap.getScreenBounds()
		if left and bottom and right and top then
			x, y, width, height = left, bottom, right - left, top - bottom
			minimized, maximized = minimap.isMinimized and minimap.isMinimized(), false
		end
	end
	if minimized or not x or not width or not height or width <= 0 or height <= 0 then x, y, width, height, maximized = nil, nil, nil, nil, false end
	local map = S.minimap
	if map.x ~= x or map.y ~= y or map.width ~= width or map.height ~= height or map.maximized ~= maximized then
		map.x, map.y, map.width, map.height, map.maximized = x, y, width, height, maximized
		map.revision = map.revision + 1
	end
end

function S.minimapOffset(left, bottom, right, top, viewWidth, viewHeight)
	local map = S.minimap
	if map.maximized then return nil end
	if not map.x then return 0, 0 end
	local padding = math.max(2, WG and WG.FlowUI and WG.FlowUI.elementPadding or 0)
	local mapLeft, mapBottom, mapRight, mapTop = map.x - padding, map.y - padding, map.x + map.width + padding, map.y + map.height + padding
	if left >= mapRight or right <= mapLeft or bottom >= mapTop or top <= mapBottom then return 0, 0 end

	local dx, dy, distance
	for side = 1, 4 do
		local x, y = 0, 0
		if side == 1 then x = mapRight - left
		elseif side == 2 then x = mapLeft - right
		elseif side == 3 then y = mapBottom - top
		else y = mapTop - bottom end
		if left + x >= 0 and right + x <= viewWidth and bottom + y >= 0 and top + y <= viewHeight then
			local length = math.abs(x) + math.abs(y)
			if not distance or length < distance then dx, dy, distance = x, y, length end
		end
	end
	return dx, dy
end

function S.eventWindowOffset(left, bottom, right, top, width, height)
	local dx, dy = S.minimapOffset(left, bottom, right, top, width, height)
	if not dx then return end
	local chat = S.visibleChild and S.visibleChild("chat")
	local bounds = chat and chat.snapBounds
	if not bounds or bounds.epoch ~= S.drawEpoch then return dx, dy end
	local padding = math.max(2, WG and WG.FlowUI and WG.FlowUI.elementPadding or 0)
	local chatLeft, chatBottom = bounds.left - padding, bounds.bottom - padding
	local chatRight, chatTop = bounds.right + padding, bounds.top + padding
	if left + dx >= chatRight or right + dx <= chatLeft or bottom + dy >= chatTop or top + dy <= chatBottom then
		return dx, dy
	end

	local horizontal = { 0, chatLeft - right, chatRight - left }
	local vertical = { 0, chatBottom - top, chatTop - bottom }
	local map = S.minimap
	local mapLeft, mapBottom, mapRight, mapTop
	if map.x then
		mapLeft, mapBottom = map.x - padding, map.y - padding
		mapRight, mapTop = map.x + map.width + padding, map.y + map.height + padding
		horizontal[4], horizontal[5] = mapLeft - right, mapRight - left
		vertical[4], vertical[5] = mapBottom - top, mapTop - bottom
	end

	local bestX, bestY, bestDistance
	for _, x in ipairs(horizontal) do
		for _, y in ipairs(vertical) do
			local l, b, r, t = left + x, bottom + y, right + x, top + y
			if l >= 0 and b >= 0 and r <= width and t <= height
				and (l >= chatRight or r <= chatLeft or b >= chatTop or t <= chatBottom)
				and (not mapLeft or l >= mapRight or r <= mapLeft or b >= mapTop or t <= mapBottom) then
				local distance = math.abs(x) + math.abs(y)
				if not bestDistance or distance < bestDistance then
					bestX, bestY, bestDistance = x, y, distance
				end
			end
		end
	end
	return bestX, bestY
end

function S.minimapPopupOffset(left, bottom, right, top, width, height)
	if right - left > width or top - bottom > height then return end
	local dx = math.max(0, -left) + math.min(0, width - right)
	local dy = math.max(0, -bottom) + math.min(0, height - top)
	local mapDX, mapDY = S.minimapOffset(left + dx, bottom + dy, right + dx, top + dy, width, height)
	if not mapDX then return end
	return dx + mapDX, dy + mapDY
end

function S.overMinimap(x, y)
	local map = S.minimap
	return map.maximized or (map.x and x >= map.x and x <= map.x + map.width and y >= map.y and y <= map.y + map.height)
end

function S.minimapFreeViewport(width, height, panelWidth, panelHeight)
	local map = S.minimap
	if not map.x or map.maximized then return end
	local best, bestLeft, bestBottom, bestWidth, bestHeight = 0
	for side = 1, 4 do
		local left, bottom, right, top = 0, 0, width, height
		if side == 1 then top = map.y - 2
		elseif side == 2 then left = map.x + map.width + 2
		elseif side == 3 then right = map.x - 2
		else bottom = map.y + map.height + 2 end
		local w, h = right - left, top - bottom
		local ratio = math.min(w / panelWidth, h / panelHeight)
		if ratio > best then best, bestLeft, bestBottom, bestWidth, bestHeight = ratio, left, bottom, w, h end
	end
	return bestLeft, bestBottom, bestWidth, bestHeight
end

function S.toolbarScale(scale, fontSize, baseSize, width, controlsWidth)
	local factor = math.min(1.5, math.max(0.8, fontSize / baseSize))
	return math.min(scale * factor, width / controlsWidth)
end

function S.limitPanelResize(width, height, minWidth, minHeight, currentWidth, currentHeight,
	referenceWidth, referenceHeight, baseSize)
	width, height = math.max(width, minWidth), math.max(height, minHeight)
	-- Font selection rounds to the nearest integer, so the maximum begins just below 24.
	local maxRatio = (MAX_PANEL_FONT_SIZE - 0.5 + 1e-6) / baseSize
	local maxArea = math.max(minWidth * minHeight, referenceWidth * referenceHeight * maxRatio * maxRatio)
	if width * height <= maxArea then return width, height end

	local startWidth = math.min(width, math.max(minWidth, currentWidth))
	local startHeight = math.min(height, math.max(minHeight, currentHeight))
	if startWidth * startHeight > maxArea * (1 + 1e-12) then startWidth, startHeight = minWidth, minHeight end

	-- Limit growth along the drag direction and keep any dimension that already shrank.
	local growWidth, growHeight = width - startWidth, height - startHeight
	local remainingArea = math.max(0, maxArea - startWidth * startHeight)
	local linearGrowth = startHeight * growWidth + startWidth * growHeight
	local fraction = 2 * remainingArea / (linearGrowth + math.sqrt(linearGrowth * linearGrowth
		+ 4 * growWidth * growHeight * remainingArea))
	return startWidth + growWidth * fraction, startHeight + growHeight * fraction
end

function S.scaledFontSize(width, height, referenceWidth, referenceHeight, baseSize)
	local widthRatio = (width or referenceWidth) / referenceWidth
	local heightRatio = (height or referenceHeight) / referenceHeight
	local multiplier = S.fontMultiplier
	return math.max(9, math.min(math.floor(MAX_PANEL_FONT_SIZE * multiplier), math.floor(baseSize * multiplier * math.sqrt(widthRatio * heightRatio) + 0.5)))
end

function S.headerTextSize(toolbarScale, nominalSize)
	if S.headerTextEpoch ~= S.drawEpoch then
		local events = S.children and S.children.events
		S.headerReferenceScale = events and events.GetHeaderTextScale and events:GetHeaderTextScale()
		S.headerTextEpoch = S.drawEpoch
	end
	local reference = S.headerReferenceScale or toolbarScale
	return nominalSize * math.min(1.2, reference / toolbarScale)
end

function S.cachedPaint(cache, key, painter, ...)
	if not cache or not gl.CreateList or not gl.CallList or not gl.DeleteList then
		painter(...)
		return
	end
	local entry = cache[key]
	if not entry then
		entry = {}
		cache[key] = entry
	end
	local count = select("#", ...)
	local changed = entry.painter ~= painter or entry.count ~= count
	if not changed then
		for index = 1, count do
			if entry[index] ~= select(index, ...) then changed = true; break end
		end
	end
	if changed then
		if entry.list then gl.DeleteList(entry.list) end
		for index = 1, count do entry[index] = select(index, ...) end
		for index = count + 1, entry.count or count do entry[index] = nil end
		entry.painter, entry.count = painter, count
		local list = gl.CreateList(painter, ...)
		entry.list = list and list ~= 0 and list or nil
	end
	if entry.list then gl.CallList(entry.list) else painter(...) end
end

function S.deletePaintCache(cache)
	if not cache then return end
	for _, entry in pairs(cache) do
		if entry.list then gl.DeleteList(entry.list) end
	end
end

function S.paintPanelBackground(left, bottom, right, top, opacity, element)
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	if element then
		element(left, bottom, right, top, 1, 1, 1, 1, 1, 1, 1, 1, opacity)
	else
		gl.Color(0.08, 0.09, 0.1, opacity)
		gl.Rect(left, bottom, right, top)
		gl.Color(1, 1, 1, 1)
	end
end

function S.drawPanelBackground(left, bottom, right, top, opacity, toolbar)
	if toolbar then opacity = math.max(0.2, opacity) end
	if opacity <= 0 or bottom >= top then return end
	local flow = WG.FlowUI
	local element = flow and flow.Draw and flow.Draw.Element
	local owner = S.paintOwner
	local cache = owner and owner.paintCache
	local index = S.paintIndex
	if owner then S.paintIndex = index + 1 end
	S.cachedPaint(cache, index, S.paintPanelBackground, left, bottom, right, top, opacity, element,
		flow and flow.vsx, flow and flow.vsy, flow and flow.scale, flow and flow.elementPadding,
		flow and flow.elementCorner, flow and flow.tileSize, flow and flow.tileOpacity)
end

S.manualFontSizes = {}
S.fontSliders = {}

function S.drawFontSlider(key, left, y, scale, automaticSize)
	local slider = S.fontSliders[key] or {}
	S.fontSliders[key] = slider
	slider.left, slider.right, slider.y, slider.scale, slider.epoch = left + 100 * scale, left + 202 * scale, y, scale, S.drawEpoch
	local value = S.manualFontSizes[key] or automaticSize
	local knob = slider.left + (slider.right - slider.left) * math.max(0, math.min(1, (value - 10) / 14))
	gl.Texture(false)
	gl.Color(0.4, 0.42, 0.44, 1)
	gl.Rect(slider.left, y - scale, slider.right, y + scale)
	gl.Color(0.8, 0.82, 0.84, 1)
	gl.Rect(knob - 2 * scale, y - 5 * scale, knob + 2 * scale, y + 5 * scale)
	gl.Color(1, 1, 1, 1)
	local label = BAR.I18N("ui.scouter.font_size", { default = "Font size" }) .. " " .. value
	local font = WG.fonts.getFont("fonts/exo2/Exo2-Bold.ttf")
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(label, left + 8 * scale, y - 3 * scale,
		math.min(10, 86 / math.max(1, font:GetTextWidth(label))) * scale, "o")
	font:End()
end

function S.overFontSlider(key, x, y)
	local slider = S.fontSliders[key]
	return slider and slider.epoch == S.drawEpoch and math.abs(y - slider.y) <= 8 * slider.scale
		and x >= slider.left - 4 * slider.scale and x <= slider.right + 4 * slider.scale
end

function S.setManualFontSize(key, value)
	if S.manualFontSizes[key] == value then return end
	S.manualFontSizes[key] = value
	if key == "info" and S.children.info and S.children.info.ViewResize then S.children.info:ViewResize() end
end

function S.dragFontSlider(x)
	local drag = S.fontSliderDrag
	local fraction = math.max(0, math.min(1, (x - drag.left) / (drag.right - drag.left)))
	S.setManualFontSize(drag.key, 10 + math.floor(14 * fraction + 0.5))
end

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
		definitions[id] = { cost = def.metalCost + def.energyCost / 60, category = category, lab = lab,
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
function bars.collect(spring, definitions, fullView, mapSizeX, mapSizeZ)
	if not fullView then return nil end
	local sides, sideOf, teams = {}, {}, {}
	local grid = {}
	local gridX, gridZ = mapSizeX and math.ceil(mapSizeX / 1024), mapSizeZ and math.ceil(mapSizeZ / 1024)
	local gaia = spring.GetGaiaTeamID()
	for _, id in ipairs(spring.GetTeamList()) do
		if id ~= gaia then
			local _, _, _, _, _, ally = spring.GetTeamInfo(id, false)
			if ally ~= nil then
				local side = sideOf[ally]
				if not side then
					side = { id = ally, teamID = id, values = {}, known = {}, members = {} }
					for _, metric in ipairs(bars.metrics) do side.values[metric.key], side.known[metric.key] = 0, true end
					sideOf[ally], sides[#sides + 1] = side, side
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
	if dominion then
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
rowLayout.adjustHeight = 188
rowLayout.actionHits = {}
rowLayout.paintDirty = true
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
local dragX, dragY, dragging
local scaleMultiplier = 1
local bold = true
local fontSize = 11
local windowWidths, windowHeights = {}, {}
local resize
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

local function playerIdentity(name, country, rank, options, active, ping)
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
	if not state.teams[teamID].lastSeen then rowLayout.paintDirty = true end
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
	if rowLayout.paintList then gl.DeleteList(rowLayout.paintList) end
	if WG.spectatorHUD == headerAPI then WG.spectatorHUD = nil end
end

function widget:PlayerChanged()
	if ended then return end
	if perspective ~= getPerspective() then reset(); sample(true) else roster() end
end

function widget:TeamDied()
	if not ended then roster() end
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
	rowLayout.paintDirty = true
	model.sample(state, Spring.GetGameFrame(), fullTeam)
	ended = true
end

local function color(r, g, b, a)
	if type(r) == "table" then r, g, b, a = unpack(r) end
	textColor[1], textColor[2], textColor[3], textColor[4] = r, g, b, a or 1
	gl.Color(r, g, b, a or 1)
end

local function printText(value, x, y, size, options)
	if font then
		font:Begin(true)
		font:SetTextColor(unpack(textColor)); font:SetOutlineColor(0, 0, 0, 1)
		font:Print(tostring(value), x, y, (size + fontSize - 11) * scale, options or "o")
		font:End()
	else gl.Text(tostring(value), x, y, (size + fontSize - 11) * scale, options or "o") end
end

local function measureText(value)
	return font and font:GetTextWidth(value) or gl.GetTextWidth(value)
end

local function compact(value)
	if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
	if value >= 1000 then return string.format("%.1fk", value / 1000) end
	return tostring(math.floor(value + 0.5))
end

local function referencePanelSize()
	return vertical and 350 or 1366, vertical and 360 or 200
end

local function updateLayoutFont(layoutKey, viewHeight, uiScale, rowCount)
	local w, h = referencePanelSize()
	local savedHeight = windowHeights[layoutKey]
	local size = S.scaledFontSize(nil, savedHeight, w, h, 11)
	if not vertical and viewHeight > 768 and savedHeight and rowCount > 0 then
		local viewportFactor = math.min(1, (viewHeight - 768) / 312)
		local availableHeight = math.min(savedHeight, viewHeight / math.max(0.4, uiScale * scaleMultiplier))
		local rows = math.min(16, rowCount)
		-- Leave room for the toolbar and roster heading before enlarging the rows.
		local fitSize = 11 + math.floor((availableHeight - 56 - 20 * rows) / (2 * (rows + 1)))
		local boostedSize = math.floor(size + 9 * viewportFactor * S.fontMultiplier + 0.5)
		size = math.max(size, math.min(boostedSize, fitSize, math.floor(24 * S.fontMultiplier)))
	end
	fontSize = S.manualFontSizes.core or size
end

local function layoutHeaderSlots()
	local toolbarScale = rowLayout.toolbarScale
	headerSlots = {}
	local cameraRight = right - 166 * toolbarScale
	local cameraScale = math.min(toolbarScale, (cameraRight - left - 74 * toolbarScale) / 246)
	local cameraLeft = cameraRight - 246 * cameraScale
	if cameraScale > 0 then
		headerSlots.camera = { top - 2 * toolbarScale, cameraLeft, top - 20 * toolbarScale, cameraRight, cameraScale }
	end
	local readoutLeft = left + 74 * toolbarScale
	local readoutRight = cameraLeft - 4 * toolbarScale
	local readoutTop = top - 2 * toolbarScale
	local tidalWidth = S.tidalOutput and S.tidalReadoutWidth or 0
	local readoutWidth = 460 + tidalWidth
	if vertical or readoutRight - readoutLeft < readoutWidth * toolbarScale then
		readoutLeft, readoutRight = left + 4 * toolbarScale, right - 4 * toolbarScale
		readoutTop = top - (vertical and 27 or 24) * toolbarScale
	end
	local readoutScale = math.min(toolbarScale, (readoutRight - readoutLeft) / readoutWidth)
	local readoutBottom = readoutTop - 20 * readoutScale
	local indicatorsRight = readoutLeft + (108 + tidalWidth) * readoutScale
	local clockLeft = readoutRight - 192 * readoutScale
	local unitsWidth = 158 * readoutScale
	local unitsLeft = math.max(indicatorsRight,
		math.min((left + right - unitsWidth) / 2, clockLeft - unitsWidth))
	headerSlots.indicators = { readoutTop, readoutLeft, readoutBottom, indicatorsRight, readoutScale,
		tidalLeft = S.tidalOutput and readoutLeft + 70 * readoutScale,
		commanderLeft = readoutLeft + (70 + tidalWidth) * readoutScale }
	headerSlots.unittotals = { readoutTop, unitsLeft, readoutBottom, unitsLeft + unitsWidth, readoutScale }
	headerSlots.gameinfo = { readoutTop, clockLeft, readoutBottom, readoutRight, readoutScale }
	local clearTop = top - 2 * scale
	headerSlots.clearmapmarks = { clearTop, right - 162 * toolbarScale, clearTop - 22 * toolbarScale, right - 140 * toolbarScale, toolbarScale }
end

local function measureRosterColumns(display, width, layoutKey, uiScale)
	local fullNameWidth, shortNameWidth, skillWidth = 0, 0, 0
	for _, team in pairs(state.teams) do
		if not team.missing then
			fullNameWidth = math.max(fullNameWidth, measureText(team.name) * fontSize)
			shortNameWidth = math.max(shortNameWidth, measureText(team.displayName or S.shortPlayerName(team.name, "")) * fontSize)
			skillWidth = math.max(skillWidth, measureText(team.identity and team.identity.skill or "?") * (fontSize - 1))
		end
	end
	local focusWidth = measureText(headers[#headers][1])
	for label in pairs(focusColors) do focusWidth = math.max(focusWidth, measureText(label)) end
	local iconScale = fontSize / 11
	rowLayout.identityScale, rowLayout.resourceScale = iconScale, iconScale
	local columnPadding = math.max(0, fontSize - 11) * 4
	local columnTightening = vertical and 0 or 6
	local valueWidth = measureText("~999.9k") * (fontSize - 1)
	local visibleGroups = math.min(#groups, 2)
	local sidePadding = vertical and 12 or 0
	local function placeColumns()
		display.flagX = display.ping and 14 or 0
		display.rankX = display.flagX + (display.flag and 16 or 0)
		display.skillX = display.rankX + (display.rank and 16 or 0)
		playerIconWidth = display.skillX * iconScale + (display.skill and skillWidth + 2 * iconScale or 0)
		local nameWidth = display.nameMode == "Color" and fontSize
			or math.max(vertical and 72 or 92, display.nameMode == "Short" and shortNameWidth or fullNameWidth)
		rowLayout.resourceWidth = display.resources and 24 * iconScale or 0
		local resourceSlot = display.resources and 32 or 0
		local extra = nameWidth - 92 - (vertical and 12 or 0) + playerIconWidth
		columns.player = 8 + playerIconWidth
		columns.storage = columns.player + nameWidth + 4
		local minimumArmyX = columns.storage + rowLayout.resourceWidth + 6 + valueWidth
		columns.army = math.max(146 + extra + resourceSlot, minimumArmyX)
		columns.eco = columns.army + 44 - columnTightening + columnPadding
		columns.bp = columns.eco + 40 - columnTightening + columnPadding
		columns.focus = columns.bp + 10 + columnPadding
		return display.focus and columns.focus + math.max(80, focusWidth * (fontSize - 1) + 12) or columns.bp + 20
	end

	local options = rowLayout.identity
	display.nameMode = rowLayout.nameMode == "Color" and "Color" or "Short"
	display.resources, display.flag, display.skill, display.rank, display.ping, display.focus = false, false, false, false, false, false
	minimumWidth = placeColumns() * visibleGroups + sidePadding

	display.nameMode = rowLayout.nameMode
	display.resources, display.focus = rowLayout.showResources, rowLayout.showFocus
	display.ping, display.flag, display.rank, display.skill = options.ping, options.flag, options.rank, options.skill
	local requestedWidth = windowWidths[layoutKey]
	local availableWidth = requestedWidth and math.min(requestedWidth, width / math.max(0.4, uiScale * scaleMultiplier))
	local budget = availableWidth and math.max(0, (availableWidth - sidePadding) / visibleGroups) or math.huge
	local measuredWidth = placeColumns()
	for _, field in ipairs(rowLayout.removalOrder) do
		if measuredWidth <= budget then break end
		if field == "nameMode" then
			if display.nameMode == "Full" then display.nameMode = "Short" end
		else
			display[field] = false
		end
		measuredWidth = placeColumns()
	end
	return measuredWidth
end

local function layoutGeometry(width, height, uiScale, viewLeft, viewBottom, screenWidth, screenHeight)
	local layoutKey = vertical and "vertical" or "horizontal"
	rowLayout.nameMode = rowLayout.nameModes[layoutKey]
	rowLayout.identity = rowLayout.identityByMode[layoutKey]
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
	local cameraSpace = 0
	local utilities = WG.playertv or WG.scouterIndicators
	local rowCount = 0
	for _, group in ipairs(groups) do rowCount = math.max(rowCount, #group) end
	local separatorHeight = 0
	if vertical then
		for index = 2, #order do
			if state.teams[order[index]].ally ~= state.teams[order[index - 1]].ally then separatorHeight = separatorHeight + 8 end
		end
	end
	updateLayoutFont(layoutKey, screenHeight or height, uiScale, rowCount)
	local fontPadding = math.max(0, fontSize - 11)
	rowLayout.height, rowLayout.headerHeight = 20 + 2 * fontPadding, 41 + 2 * fontPadding
	rowLayout.baseline, rowLayout.headerBaseline = 57 + 2 * fontPadding, 38 + fontPadding
	groupWidth = measureRosterColumns(rowLayout.display, width, layoutKey, uiScale)
	panelWidth = groupWidth * #groups + (vertical and 12 or 0)
	if vertical and not windowWidths[layoutKey] then panelWidth = math.max(VERTICAL_TOOLBAR_WIDTH, panelWidth) end
	local scrollColumns = not vertical and #groups > 2
	if scrollColumns then
		local standardScale = math.max(0.4, uiScale * scaleMultiplier)
		panelWidth = math.min(panelWidth, math.max(minimumWidth, windowWidths.horizontal or math.min(width / standardScale, 1366)))
	end
	minimumWidth = math.min(minimumWidth, panelWidth)
	local extraSize = scrollColumns and 0 or math.max(0, (windowWidths[layoutKey] or panelWidth) - panelWidth) / #groups
	groupWidth, panelWidth = groupWidth + extraSize, panelWidth + extraSize * #groups
	local toolbarFactor = S.toolbarScale(1, fontSize, 11, panelWidth, vertical and VERTICAL_TOOLBAR_WIDTH or 300)
	local extraWidth = not vertical and not windowWidths[layoutKey] and not scrollColumns
		and math.min(width, 1366) * math.min(1, scaleMultiplier) / math.min(math.max(0.4, uiScale * scaleMultiplier), width / panelWidth) or 0
	local readoutBreakpoint = 950 + (S.tidalOutput and S.tidalReadoutWidth or 0)
	local readoutsNeedRow = vertical or math.max(panelWidth, extraWidth) < readoutBreakpoint * toolbarFactor
	headerExtra = (not vertical and 4 or 0) + (readoutsNeedRow and (vertical and 28 or 22) * toolbarFactor or 0)
	controlsHeight = headerExtra + 22 * (toolbarFactor - 1)
	scale = math.min(math.max(0.4, uiScale * scaleMultiplier),
		width / (panelWidth + (vertical and 20 or 0)), height / (rowLayout.headerHeight + controlsHeight + cameraSpace + 28))
	if vertical then
		scale = math.min(scale, height / (rowLayout.headerHeight + controlsHeight + math.min(16, rowCount) * rowLayout.height + separatorHeight))
	end
	if not vertical and not windowWidths[layoutKey] and not scrollColumns then
		local extraWidth = math.max(0, math.min(width, 1366) * math.min(1, scaleMultiplier) / scale - panelWidth) / #groups
		groupWidth = groupWidth + extraWidth
		panelWidth = panelWidth + extraWidth * #groups
		extraSize = extraWidth
	end
	columns.storage = columns.storage + extraSize
	columns.army, columns.eco = columns.army + extraSize, columns.eco + extraSize
	columns.bp, columns.focus = columns.bp + extraSize, columns.focus + extraSize
	rowLayout.scroll.maximum = scrollColumns and math.max(0, groupWidth * #groups - panelWidth) or 0
	rowLayout.scroll.offset = math.max(0, math.min(rowLayout.scroll.offset, rowLayout.scroll.maximum))
	local scrollHeight = rowLayout.scroll.maximum > 0 and 16 or 0
	minimumHeight = scrollHeight + rowLayout.headerHeight + controlsHeight + separatorHeight
		+ rowLayout.height
	local availableHeight = math.min(height / scale, math.max(minimumHeight, windowHeights[layoutKey] or height / scale))
	local rowLimit = vertical and windowHeights[layoutKey] and rowCount or 16
	pageSize = math.max(1, math.min(rowLimit, math.floor((availableHeight - scrollHeight - cameraSpace - rowLayout.headerHeight - controlsHeight - separatorHeight + 0.001) / rowLayout.height)))
	if not vertical and scrollHeight == 0 and rowCount > pageSize then
		scrollHeight = 16
		minimumHeight = minimumHeight + scrollHeight
		availableHeight = math.min(height / scale, math.max(minimumHeight, windowHeights[layoutKey] or height / scale))
		pageSize = math.max(1, math.min(16, math.floor((availableHeight - scrollHeight - cameraSpace - rowLayout.headerHeight - controlsHeight - separatorHeight + 0.001) / rowLayout.height)))
	end
	local pages = math.max(1, vertical and rowCount - pageSize + 1 or math.ceil(rowCount / pageSize))
	page = math.max(1, math.min(page, pages))
	rowPositions = {}
	local contentHeight = 0
	for column, group in ipairs(groups) do
		local offset, previousAlly = 0, nil
		local firstRow = vertical and page or (page - 1) * pageSize + 1
		for index = firstRow, math.min(firstRow + pageSize - 1, #group) do
			local teamID = group[index]
			local ally = state.teams[teamID].ally
			local separator = previousAlly ~= nil and previousAlly ~= ally
			if separator then offset = offset + 8 end
			rowPositions[#rowPositions + 1] = { teamID = teamID, column = column, offset = offset, separator = separator }
			offset, previousAlly = offset + rowLayout.height, ally
		end
		contentHeight = math.max(contentHeight, offset)
	end
	if windowHeights[layoutKey] then
		contentHeight = math.max(contentHeight, availableHeight - scrollHeight - rowLayout.headerHeight - controlsHeight)
	end

	local panelHeight = (rowLayout.hidden and 22 * toolbarFactor + headerExtra or scrollHeight + rowLayout.headerHeight + controlsHeight + contentHeight) * scale
	left = math.max(0, math.min(anchorX * (screenWidth or width) - (viewLeft or 0), width - panelWidth * scale)) + (viewLeft or 0)
	top = math.min(height - cameraSpace * scale, math.max(panelHeight, anchorY * (screenHeight or height) - (viewBottom or 0))) + (viewBottom or 0)
	right, bottom = left + panelWidth * scale, top - panelHeight
	local adjustBottom = adjusting and top - (22 + controlsHeight) * scale - rowLayout.adjustHeight * toolbarFactor * scale or bottom
	local lowerEdge = math.min(adjustBottom, bottom)
	local dx, dy = S.minimapOffset(left, lowerEdge, right, top, screenWidth or width, screenHeight or height)
	if not dx then return false, right - left, top - lowerEdge end
	left, right, bottom, top = left + dx, right + dx, bottom + dy, top + dy
	if rowLayout.scroll.maximum > 0 then
		local bar = rowLayout.scroll
		bar.left, bar.right, bar.bottom, bar.top = left + 20 * scale, right - 20 * scale, bottom + 4 * scale, bottom + 12 * scale
		bar.thumbWidth = math.min(bar.right - bar.left, math.max(24 * scale, (bar.right - bar.left) * panelWidth / (groupWidth * #groups)))
		bar.thumbLeft = bar.left + (bar.right - bar.left - bar.thumbWidth) * bar.offset / bar.maximum
	end

	rowLayout.pager = rowLayout.pager or { offset = 0 }
	rowLayout.pager.offset = page - 1
	local pageMaximum = not rowLayout.hidden and rowLayout.scroll.maximum == 0 and pages - 1 or 0
	local listTop = top - (rowLayout.headerHeight + controlsHeight) * scale
	S.setContentScrollbar(rowLayout.pager, not vertical, left, bottom, right, listTop, scale, vertical and pageSize or 1, pageMaximum)
	if vertical then rowLayout.pager.contentScrollbar.bottom = bottom + 8 * scale end

	rowLayout.toolbarScale = toolbarFactor * scale
	rowLayout.toolbarBottom = top - (22 + controlsHeight) * scale
	layoutHeaderSlots()
	toggleLeft, transparencyY = left + 94 * rowLayout.toolbarScale, rowLayout.toolbarBottom - 14 * rowLayout.toolbarScale
	verticalY = transparencyY - 24 * rowLayout.toolbarScale
	boldY = verticalY - 22 * rowLayout.toolbarScale
	rowLayout.layoutButtonLeft = left + math.min((right - left) / 2, 180 * rowLayout.toolbarScale) + 8 * rowLayout.toolbarScale
	rowLayout.layoutButtonRight = math.min(right - 4 * rowLayout.toolbarScale, rowLayout.layoutButtonLeft + 128 * rowLayout.toolbarScale)
	local midpoint = (rowLayout.layoutButtonLeft + rowLayout.layoutButtonRight) / 2
	rowLayout.resetButtonRight, rowLayout.saveButtonLeft = midpoint - 2 * rowLayout.toolbarScale, midpoint + 2 * rowLayout.toolbarScale

	return true
end

local layoutCache = {}

layout = function()
	local width, height = Spring.GetViewGeometry()
	local uiScale = Spring.GetConfigFloat("ui_scale", 1)
	local layoutKey = vertical and "vertical" or "horizontal"
	rowLayout.identity = rowLayout.identityByMode[layoutKey]
	local utilities = not not (WG.playertv or WG.scouterIndicators)
	local music = not not WG.scouterMusicWindow
	local cache = layoutCache
	if cache.width ~= width or cache.height ~= height or cache.uiScale ~= uiScale
		or cache.font ~= font or cache.order ~= order or cache.vertical ~= vertical
		or cache.hidden ~= rowLayout.hidden or cache.page ~= page or cache.scroll ~= rowLayout.scroll.offset
		or rowLayout.nameMode ~= rowLayout.nameModes[layoutKey]
		or cache.anchorX ~= anchorX or cache.anchorY ~= anchorY or cache.scaleMultiplier ~= scaleMultiplier
		or cache.panelWidth ~= windowWidths[layoutKey] or cache.panelHeight ~= windowHeights[layoutKey]
		or cache.utilities ~= utilities
		or cache.music ~= music or cache.adjusting ~= adjusting
		or cache.minimapRevision ~= S.minimap.revision or cache.fontMultiplier ~= S.fontMultiplier
		or cache.manualFontSize ~= S.manualFontSizes.core
	then
		rowLayout.paintDirty = true
		local placed, panelPixels, panelHeight = layoutGeometry(width, height, uiScale)
		if not placed and not S.minimap.maximized then
			local x, y, w, h = S.minimapFreeViewport(width, height, panelPixels, panelHeight)
			if x then placed = layoutGeometry(w, h, uiScale, x, y, width, height) end
		end
		S.coreMinimapBlocked = not placed
		cache.adjusting, cache.minimapRevision, cache.fontMultiplier = adjusting, S.minimap.revision, S.fontMultiplier
		cache.manualFontSize = S.manualFontSizes.core
		cache.width, cache.height, cache.uiScale = width, height, uiScale
		cache.font, cache.order, cache.vertical = font, order, vertical
		cache.hidden, cache.page, cache.scroll = rowLayout.hidden, page, rowLayout.scroll.offset
		cache.anchorX, cache.anchorY, cache.scaleMultiplier = anchorX, anchorY, scaleMultiplier
		cache.panelWidth, cache.panelHeight = windowWidths[layoutKey], windowHeights[layoutKey]
		cache.utilities = utilities
		cache.music = music
	end
end

local function available()
	return not Spring.IsGUIHidden() and not (WG.topbar and WG.topbar.showingQuit and WG.topbar.showingQuit())
end

local function printControlText(value, x, y, size, options)
	printText(value, x, y, size * rowLayout.toolbarScale / scale + 11 - fontSize, options)
end

local function opacitySliderBounds()
	local toolbarScale = rowLayout.toolbarScale
	return left + 66 * toolbarScale, left + 146 * toolbarScale
end

local function drawOpacitySlider()
	local toolbarScale = rowLayout.toolbarScale
	local sliderLeft, sliderRight = opacitySliderBounds()
	local y = transparencyY
	local opacity = 1 - transparency
	color(0.9, 0.93, 0.96, 1)
	printControlText("Opacity", left + 8 * toolbarScale, y - 3 * toolbarScale, 10)
	printControlText(math.floor(opacity * 100 + 0.5) .. "%", sliderRight + 8 * toolbarScale, y - 3 * toolbarScale, 10)
	local knobX = sliderLeft + (sliderRight - sliderLeft) * opacity
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Slider and draw.SliderKnob then
		draw.Slider(sliderLeft, y - 2 * toolbarScale, sliderRight, y + 2 * toolbarScale)
		draw.SliderKnob(knobX, y, 5 * toolbarScale)
	else
		color(0.35, 0.35, 0.35, 1)
		gl.Rect(sliderLeft, y - 2 * toolbarScale, sliderRight, y + 2 * toolbarScale)
		color(0.85, 0.85, 0.85, 1)
		gl.Rect(knobX - 3 * toolbarScale, y - 6 * toolbarScale, knobX + 3 * toolbarScale, y + 6 * toolbarScale)
	end
end

local function overOpacitySlider(x, y)
	local toolbarScale = rowLayout.toolbarScale
	local sliderLeft, sliderRight = opacitySliderBounds()
	return adjusting and math.abs(y - transparencyY) <= 8 * toolbarScale
		and x >= sliderLeft - 4 * toolbarScale and x <= sliderRight + 4 * toolbarScale
end

local function overAdjust(x, y)
	local toolbarScale = rowLayout.toolbarScale
	return adjusting and x >= left and x <= right
		and y >= rowLayout.toolbarBottom - rowLayout.adjustHeight * toolbarScale and y <= rowLayout.toolbarBottom
end

local function toggleColumnOffset(column)
	local toolbarScale = rowLayout.toolbarScale
	return (column - 1) * math.min((right - left) / 2, 180 * toolbarScale)
end

local function toggleHit(x, y, rowY, column)
	local toolbarScale = rowLayout.toolbarScale
	local x1 = toggleLeft + toggleColumnOffset(column)
	return adjusting and math.abs(y - rowY) <= 9 * toolbarScale and x >= x1 and x <= x1 + 36 * toolbarScale
end

local function drawToggle(label, value, y, column)
	local toolbarScale = rowLayout.toolbarScale
	local offset = toggleColumnOffset(column)
	local x1 = toggleLeft + offset
	color(0.9, 0.93, 0.96, 1)
	printControlText(label, left + 8 * toolbarScale + offset, y - 3 * toolbarScale, 10)
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Toggle then
		local mx, my = Spring.GetMouseState()
		draw.Toggle(x1, y - 7 * toolbarScale, x1 + 36 * toolbarScale, y + 7 * toolbarScale,
			value, mx >= x1 and mx <= x1 + 36 * toolbarScale and math.abs(my - y) <= 7 * toolbarScale)
	else
		color(value and 0.3 or 0.35, value and 0.75 or 0.35, 0.35, 1)
		gl.Rect(x1, y - 7 * toolbarScale, x1 + 36 * toolbarScale, y + 7 * toolbarScale)
	end
end

local function drawLayoutButton(label, y, buttonLeft, buttonRight)
	local toolbarScale = rowLayout.toolbarScale
	local draw = WG.FlowUI and WG.FlowUI.Draw
	if draw and draw.Button then
		draw.Button(buttonLeft, y - 9 * toolbarScale, buttonRight, y + 9 * toolbarScale)
	end
	local size = math.min(10, (buttonRight - buttonLeft - 8 * toolbarScale) / (toolbarScale * math.max(1, measureText(label))))
	printControlText(label, (buttonLeft + buttonRight) / 2, y - 3 * toolbarScale, size, "oc")
end

local function drawLayoutActions()
	local toolbarScale = rowLayout.toolbarScale
	local hits = rowLayout.actionHits
	local index = 0
	local function button(label, y, x1, x2, action)
		index = index + 1
		local hit = hits[index] or {}
		hits[index] = hit
		hit.left, hit.right, hit.y, hit.action = x1, x2, y, action
		drawLayoutButton(label, y, x1, x2)
	end
	if rowLayout.windowControls then
		local leftEdge, rightEdge = left + 8 * toolbarScale, right - 8 * toolbarScale
		local middle = (leftEdge + rightEdge) / 2
		button(BAR.I18N("ui.scouter.layout_back", { default = "Back" }),
			rowLayout.toolbarBottom - 12 * toolbarScale, leftEdge, middle - 3 * toolbarScale, "windows")
		for item, entry in ipairs(S.windowControls) do
			local leftColumn = item % 2 == 1
			local y = rowLayout.toolbarBottom - (34 + 21 * math.floor((item - 1) / 2)) * toolbarScale
			local status = S.hiddenWindows[entry[1]] and BAR.I18N("ui.scouter.menu_off", { default = "Off" })
				or BAR.I18N("ui.scouter.menu_on", { default = "On" })
			button(BAR.I18N("ui.scouter." .. entry[2], { default = entry[3] }) .. "  " .. status, y,
				leftColumn and leftEdge or middle + 3 * toolbarScale,
				leftColumn and middle - 3 * toolbarScale or rightEdge, entry[1])
		end
	else
		local y = rowLayout.toolbarBottom - 176 * toolbarScale
		local first = left + 8 * toolbarScale
		local width = math.min(104 * toolbarScale, (right - first - 8 * toolbarScale) / 3)
		button(BAR.I18N("ui.scouter.layout_windows", { default = "Windows" }), y, first, first + width - 4 * toolbarScale, "windows")
		button(BAR.I18N("ui.scouter.layout_export", { default = "Export Layouts" }), y, first + width, first + width * 2 - 4 * toolbarScale, "export")
		button(BAR.I18N("ui.scouter.layout_import", { default = "Import Layouts" }), y, first + width * 2, first + width * 3 - 4 * toolbarScale, "import")
	end
	for extra = #hits, index + 1, -1 do hits[extra] = nil end
end

local function groupLeft(column)
	return left + ((column - 1) * groupWidth - rowLayout.scroll.offset) * scale
end

local function inPlayerArea(x)
	return rowLayout.scroll.maximum == 0 or (x >= left and x <= right)
end

local function missingRowCenters(column)
	local cached = rowLayout.missingCenters[column]
	if cached then return cached end
	local centers = {
		(columns.player + columns.storage - 4) / 2, columns.storage + rowLayout.resourceWidth / 2,
		(columns.storage + rowLayout.resourceWidth + columns.army) / 2,
		(columns.army + columns.eco) / 2, (columns.eco + columns.bp) / 2,
		(columns.focus + groupWidth - 8) / 2,
	}
	local sums, count = {}, 0
	for _, position in ipairs(rowPositions) do
		local team = state.teams[position.teamID]
		if position.column == column and not team.missing then
			local prefix = team.estimated and "~" or ""
			local entries = {
				{ "player", playerName(team), 11, 1 },
				{ "army", team.lastSeen and prefix .. compact(team.army) or "?", 10, -1 },
				{ "eco", team.lastSeen and prefix .. compact(team.eco) or "?", 10, -1 },
				{ "bp", team.lastSeen and prefix .. compact(team.buildPower) or "?", 10, -1 },
				{ "focus", team.focus, 10, 1 },
			}
			count = count + 1
			for index, entry in ipairs(entries) do
				local measured = font and font:GetTextWidth(entry[2]) or gl.GetTextWidth(entry[2])
				local center = columns[entry[1]] + measured * (entry[3] + fontSize - 11) * entry[4] / 2
				local slot = index == 1 and 1 or index + 1
				sums[slot] = (sums[slot] or 0) + center
			end
		end
	end
	if count > 0 then
		for index, sum in pairs(sums) do centers[index] = sum / count end
	end
	rowLayout.missingCenters[column] = centers
	return centers
end

local function drawPlayerIdentity(team, x, y)
	local identity = team.identity
	if playerIconWidth == 0 or not identity then return end
	x = x + 8 * scale
	local iconScale = scale * rowLayout.identityScale
	color(1, 1, 1, 1)
	local options = rowLayout.display
	if options.flag and identity.flag then
		gl.Texture(identity.flag)
		gl.TexRect(x + options.flagX * iconScale, y - iconScale, x + (options.flagX + 14) * iconScale, y + 9 * iconScale)
	end
	local rank = tonumber(identity.rank)
	if options.rank and rank and rank >= 0 and rank <= 7 and rank == math.floor(rank) then
		gl.Texture(":lc:LuaUI/Images/advplayerslist/ranks/" .. (rank + 1) .. ".png")
		gl.TexRect(x + options.rankX * iconScale, y - 3 * iconScale, x + (options.rankX + 14) * iconScale, y + 12 * iconScale)
	end
	if options.ping then
		color(identity.connectionColor)
		gl.Texture(":lc:LuaUI/Images/advplayerslist/ping.dds")
		gl.TexRect(x, y - 3 * iconScale, x + 12 * iconScale, y + 11 * iconScale)
	end
	gl.Texture(false)
	if options.skill then
		color(identity.skillColor)
		printText(identity.skill, x + options.skillX * iconScale, y, 10)
	end
end

function rowLayout.identityTooltip(team, x, y, mx, my)
	local identity = team.identity
	if playerIconWidth == 0 or not identity then return end
	x = x + 8 * scale
	local iconScale = scale * rowLayout.identityScale
	local options = rowLayout.display
	local rank = tonumber(identity.rank)
	if mx >= x and mx <= x + playerIconWidth * scale and my >= y - 4 * iconScale and my <= y + 13 * iconScale then
		local offset = (mx - x) / iconScale
		local description
		if options.ping and offset < 13 then
			if options.ping then
				description = identity.active == false and "Disconnected" or (type(identity.ping) == "number"
					and ("Connection: " .. math.floor(identity.ping * 1000 + 0.5) .. " ms") or "Connection: Unknown")
			end
		elseif options.flag and offset >= options.flagX and offset < options.flagX + 15 then
			if options.flag then description = "Country: " .. (identity.country or "Unknown") end
		elseif options.rank and offset >= options.rankX and offset < options.rankX + 15 then
			if options.rank then description = "Chevron rank: " .. (rank and tostring(rank + 1) or "Unknown") end
		elseif options.skill and offset >= options.skillX then
			description = "OpenSkill: " .. identity.skill
		end
		if description then WG.tooltip.ShowTooltip("scouter_player_identity", identity.name .. "\n" .. description) end
	end
end

local function drawPlayerResources(team, x, y)
	x = x + columns.storage * scale
	local barScale = rowLayout.resourceScale * scale
	local barWidth = rowLayout.resourceWidth * scale
	local resources = team.resources
	for index = 1, 2 do
		local metal = index == 1
		local cy = y + (metal and 7 or 3) * barScale
		local capacity = resources and (metal and resources.metalStorage or resources.energyStorage)
		local fraction = capacity and capacity > 0 and (metal and resources.metal or resources.energy) / capacity or 0
		color(1, 1, index == 1 and 1 or 0, 0.18)
		gl.Texture(":lc:LuaUI/Images/advplayerslist/resbarBg.png")
		gl.TexRect(x, cy - barScale, x + barWidth, cy + barScale)
		if resources then
			color(1, 1, index == 1 and 1 or 0, 1)
			gl.Texture(":lc:LuaUI/Images/advplayerslist/resbar.png")
			gl.TexRect(x, cy - barScale, x + barWidth * fraction, cy + barScale)
		end
	end
	gl.Texture(false)
	if not resources then
		color(0.7, 0.72, 0.75, 1)
		printText("?", x + barWidth / 2, y, 9, "oc")
	end
end

function rowLayout.resourceTooltip(team, x, y, mx, my)
	x = x + columns.storage * scale
	local barScale, barWidth = rowLayout.resourceScale * scale, rowLayout.resourceWidth * scale
	local resources = team.resources
	if mx >= x and mx <= x + barWidth and my >= y - 2 * barScale and my <= y + 11 * barScale then
		local message = resources and ("Metal: " .. compact(resources.metal) .. " / " .. compact(resources.metalStorage)
			.. "\nEnergy: " .. compact(resources.energy) .. " / " .. compact(resources.energyStorage)) or "Current stores unavailable"
		WG.tooltip.ShowTooltip("scouter_player_resources", team.name .. "\n" .. message)
	end
end

local function overHorizontalBar(x, y)
	local bar = rowLayout.scroll
	return bar.maximum > 0 and x >= bar.left and x <= bar.right and y >= bottom and y <= bar.top + 4 * scale
end

local function dragHorizontalBar(x)
	local bar = rowLayout.scroll
	local travel = bar.right - bar.left - bar.thumbWidth
	if travel > 0 then bar.offset = math.max(0, math.min(bar.maximum, (x - bar.grab - bar.left) / travel * bar.maximum)) end
end

function rowLayout.drawRoster()
	for column in ipairs(groups) do
		if column > 1 or not vertical then
			local x = groupLeft(column)
			color(0.7, 0.7, 0.7, 0.4)
			gl.Rect(x - 0.5 * scale, bottom + 4 * scale,
				x + 0.5 * scale, top - (26 + controlsHeight) * scale)
		end
		color(0.95, 0.95, 0.95, 1)
		for _, header in ipairs(headers) do
			if (header[2] == "focus" and rowLayout.display.focus) or (header[2] ~= "focus" and rowLayout.showValues) then
				printText(header[1], groupLeft(column) + columns[header[2]] * scale,
					top - (rowLayout.headerBaseline + controlsHeight) * scale, 10, header[3])
			end
		end
	end
	for column = 1, #groups do rowLayout.missingCenters[column] = nil end
	for _, position in ipairs(rowPositions) do
		local teamID = position.teamID
		local team = state.teams[teamID]
		local x = groupLeft(position.column)
		local y = top - (rowLayout.baseline + controlsHeight + position.offset) * scale
		if position.separator then
			color(0.7, 0.7, 0.7, 0.4)
			gl.Rect(x + 5 * scale, y + (rowLayout.height - 4) * scale, x + (groupWidth - 5) * scale, y + (rowLayout.height - 3) * scale)
		end
		if team.missing then
			color(0.65, 0.67, 0.7, 1)
			for index, center in ipairs(missingRowCenters(position.column)) do
				if index == 1 or (index == 2 and rowLayout.display.resources) or (index == 6 and rowLayout.display.focus)
					or (index > 2 and index < 6 and rowLayout.showValues) then
					printText("—", x + center * scale, y, 12, "oc")
				end
			end
		else
			drawPlayerIdentity(team, x, y)
			color(Spring.GetTeamColor(teamID))
			printText(playerName(team), x + columns.player * scale, y, 11)
			if rowLayout.display.resources then drawPlayerResources(team, x, y) end
			if rowLayout.showValues then
				local prefix = team.estimated and "~" or ""
				color(0.95, 0.95, 0.95, 1)
				printText(team.lastSeen and prefix .. compact(team.army) or "?", x + columns.army * scale, y, 10, "or")
				printText(team.lastSeen and prefix .. compact(team.eco) or "?", x + columns.eco * scale, y, 10, "or")
				printText(team.lastSeen and prefix .. compact(team.buildPower) or "?", x + columns.bp * scale, y, 10, "or")
			end
			if rowLayout.display.focus then
				color(focusColors[team.focus] or unknownFocusColor)
				printText(team.focus, x + columns.focus * scale, y, 10)
			end
		end
	end
end

function rowLayout.rosterPaintValues()
	local display = rowLayout.display
	local values = {}
	local function add(...)
		for index = 1, select("#", ...) do
			local value = select(index, ...)
			if value == nil then value = false end
			values[#values + 1] = value
		end
	end
	add(left, bottom, right, top, scale, controlsHeight, groupWidth, #groups, vertical,
		fontSize, rowLayout.baseline, rowLayout.headerBaseline, rowLayout.height, rowLayout.scroll.offset,
		rowLayout.identityScale, rowLayout.resourceWidth, rowLayout.resourceScale, display.nameMode,
		display.resources, display.focus, rowLayout.showValues, display.flag, display.rank, display.ping, display.skill)
	add(columns.player, columns.storage, columns.army, columns.eco, columns.bp, columns.focus,
		playerIconWidth, display.flagX, display.rankX, display.skillX)
	for _, position in ipairs(rowPositions) do
		local team = state.teams[position.teamID]
		add(position.teamID, position.column, position.offset, position.separator, team.missing)
		if not team.missing then
			add(playerName(team))
			add(Spring.GetTeamColor(position.teamID))
			local identity = team.identity
			add(identity ~= nil)
			if identity then
				if display.flag then add(identity.flag) end
				if display.rank then add(identity.rank) end
				if display.ping then add(unpack(identity.connectionColor)) end
				if display.skill then add(identity.skill); add(unpack(identity.skillColor)) end
			end
			if display.resources then
				local resources = team.resources
				add(resources ~= nil)
				if resources then
					add(resources.metalStorage > 0 and resources.metal / resources.metalStorage or 0,
						resources.energyStorage > 0 and resources.energy / resources.energyStorage or 0)
				end
			end
			if rowLayout.showValues then
				local prefix = team.estimated and "~" or ""
				add(team.lastSeen and prefix .. compact(team.army) or "?",
					team.lastSeen and prefix .. compact(team.eco) or "?",
					team.lastSeen and prefix .. compact(team.buildPower) or "?")
			end
			if display.focus then add(team.focus) end
		end
	end
	return values
end

function rowLayout.drawCachedRoster()
	if rowLayout.paintDirty then
		rowLayout.paintDirty = false
		local values, previous = rowLayout.rosterPaintValues(), rowLayout.paintValues
		local changed = not previous or #values ~= #previous or rowLayout.paintFont ~= font
		if not changed then
			for index, value in ipairs(values) do
				if value ~= previous[index] then changed = true; break end
			end
		end
		if changed then
			if rowLayout.paintList then gl.DeleteList(rowLayout.paintList) end
			local list = gl.CreateList and gl.CreateList(rowLayout.drawRoster)
			rowLayout.paintList = list and list ~= 0 and list or nil
			rowLayout.paintValues, rowLayout.paintFont = values, font
		end
	end
	if rowLayout.paintList then gl.CallList(rowLayout.paintList) else rowLayout.drawRoster() end
end

function rowLayout.drawRosterOverlays()
	local watchedPlayer, watchedTeam
	if Spring.GetSpectatingState() then
		watchedPlayer = WG.lockcamera and WG.lockcamera.GetPlayerID and WG.lockcamera.GetPlayerID()
		if not watchedPlayer then
			local getTeam = Spring.GetLocalTeamID or Spring.GetMyTeamID
			watchedTeam = getTeam and getTeam()
		end
	end
	local mx, my = Spring.GetMouseState()
	local showTooltip = WG.tooltip and inPlayerArea(mx) and my >= bottom and my <= rowLayout.toolbarBottom
	if not showTooltip and watchedPlayer == nil and watchedTeam == nil then return end
	for _, position in ipairs(rowPositions) do
		local teamID = position.teamID
		local team = state.teams[teamID]
		if not team.missing then
			local x = groupLeft(position.column)
			local y = top - (rowLayout.baseline + controlsHeight + position.offset) * scale
			if (watchedPlayer and watchedPlayer == team.playerID) or (not watchedPlayer and watchedTeam == teamID) then
				local measured = measureText(playerName(team))
				local nameLeft = x + (columns.player - 3) * scale
				local nameRight = x + math.min(columns.storage - 2, columns.player + measured * fontSize + 3) * scale
				color(1, 1, 1, 0.75)
				gl.Rect(nameLeft, y - 3 * scale, nameRight, y - 2 * scale)
				color(1, 1, 1, 1)
				gl.Texture(":lc:LuaUI/Images/advplayerslist/camera.dds")
				gl.TexRect(x + (groupWidth - 16) * scale, y - 2 * scale,
					x + (groupWidth - 4) * scale, y + 10 * scale)
				gl.Texture(false)
			end
			if showTooltip then
				rowLayout.identityTooltip(team, x, y, mx, my)
				if rowLayout.display.resources then rowLayout.resourceTooltip(team, x, y, mx, my) end
			end
		end
	end
end

function widget:DrawScreen()
	if not available() then return end
	font = WG.fonts and WG.fonts.getFont(bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
	layout()
	if S.coreMinimapBlocked then return end
	if visible then
		S.recordWindow(self, left, bottom, right, top)
		local toolbarScale = rowLayout.toolbarScale
		if not rowLayout.hidden then S.drawPanelBackground(left, bottom, right, top, 1 - transparency) end
		S.drawPanelBackground(left, rowLayout.toolbarBottom, right, top, 1 - transparency, true)
		color(0.95, 0.95, 0.95, 1)
		printControlText("Scouter", left + 8 * toolbarScale, top - 15 * toolbarScale, S.headerTextSize(toolbarScale, 12))
		local draw = WG.FlowUI and WG.FlowUI.Draw
		if draw and draw.Button then
			color(1, 1, 1, 1)
			draw.Button(right - 76 * toolbarScale, top - 20 * toolbarScale, right - 2 * toolbarScale, top - 2 * toolbarScale)
		else
			color(0.2, 0.24, 0.28, 1)
			gl.Rect(right - 76 * toolbarScale, top - 20 * toolbarScale, right - 2 * toolbarScale, top - 2 * toolbarScale)
		end
		color(adjusting and 1 or 0.9, adjusting and 0.85 or 0.93, adjusting and 0.4 or 0.96, 1)
		printControlText("Adjust UI", right - 39 * toolbarScale, top - 15 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc")
		color(1, 1, 1, 1)
		if draw and draw.Button then draw.Button(right - 134 * toolbarScale, top - 20 * toolbarScale, right - 86 * toolbarScale, top - 2 * toolbarScale)
		else color(0.2, 0.24, 0.28, 1); gl.Rect(right - 134 * toolbarScale, top - 20 * toolbarScale, right - 86 * toolbarScale, top - 2 * toolbarScale) end
		color(1, 1, 1, 1)
		printControlText(rowLayout.hidden and "Show" or "Hide", right - 110 * toolbarScale, top - 15 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc")
		if S.drawToolbarReadouts then S.drawToolbarReadouts(rowLayout.hidden) end


		if not rowLayout.hidden then
		if rowLayout.scroll.maximum > 0 then
			gl.Scissor(math.floor(left), math.floor(bottom + 18 * scale), math.floor(right - left),
				math.max(0, math.floor(top - (22 + controlsHeight) * scale - bottom - 18 * scale)))
		end
		rowLayout.drawCachedRoster()
		rowLayout.drawRosterOverlays()

		if rowLayout.scroll.maximum > 0 then gl.Scissor(false) end
		if rowLayout.pager then S.drawContentScrollbar(rowLayout.pager) end
		if rowLayout.scroll.maximum > 0 then
			local bar = rowLayout.scroll
			color(0.12, 0.13, 0.14, 1); gl.Rect(bar.left, bar.bottom, bar.right, bar.top)
			color(0.65, 0.68, 0.72, 1); gl.Rect(bar.thumbLeft, bar.bottom, bar.thumbLeft + bar.thumbWidth, bar.top)
			color(0.85, 0.87, 0.9, 1); gl.Rect(bar.thumbLeft, bar.top - scale, bar.thumbLeft + bar.thumbWidth, bar.top)
		end
		color(0.75, 0.77, 0.8, 1)
		S.drawCornerGrips(left, bottom, right, scale)
		end
		if adjusting then
			gl.Texture(false)
			color(1, 1, 1, 1)
			if draw and draw.Element then
				draw.Element(left, rowLayout.toolbarBottom - rowLayout.adjustHeight * rowLayout.toolbarScale, right, rowLayout.toolbarBottom,
					1, 1, 1, 1, 1, 1, 1, 1, 1)
			else
				color(0.1, 0.12, 0.14, 1)
				gl.Rect(left, rowLayout.toolbarBottom - rowLayout.adjustHeight * toolbarScale, right, rowLayout.toolbarBottom)
			end
			drawLayoutActions()
			if not rowLayout.windowControls then
				drawOpacitySlider()
				drawLayoutButton(BAR.I18N("ui.scouter.reset_layout", { default = "Reset Layout" }),
					transparencyY, rowLayout.layoutButtonLeft, rowLayout.resetButtonRight)
				local saved = S.layoutDefaultSavedUntil and os.clock() < S.layoutDefaultSavedUntil
				local saveLabel = saved and BAR.I18N("ui.scouter.layout_default_saved", { default = "Saved" })
					or BAR.I18N("ui.scouter.save_layout_default", { default = "Save as Default" })
				drawLayoutButton(saveLabel, transparencyY, rowLayout.saveButtonLeft, rowLayout.layoutButtonRight)
				drawToggle("Vertical", vertical, verticalY, 1)
				local nameLabel = BAR.I18N("ui.scouter.player_names_" .. rowLayout.nameMode:lower(), { default = "Names: " .. rowLayout.nameMode })
				drawLayoutButton(nameLabel, verticalY, rowLayout.layoutButtonLeft, rowLayout.layoutButtonRight)
				drawToggle("Bold", bold, boldY, 1)
				drawToggle(BAR.I18N("ui.scouter.roster_resources", { default = "Resource bars" }), rowLayout.showResources, boldY, 2)
				local statsY = boldY - 22 * toolbarScale
				drawToggle(BAR.I18N("ui.scouter.roster_values", { default = "Army/Eco/BP" }), rowLayout.showValues, statsY, 1)
				drawToggle(BAR.I18N("ui.scouter.roster_focus", { default = "Focus" }), rowLayout.showFocus, statsY, 2)
				local identityY = statsY - 22 * toolbarScale
				drawToggle(BAR.I18N("ui.scouter.roster_ping", { default = "Ping" }), rowLayout.identity.ping, identityY, 1)
				drawToggle(BAR.I18N("ui.scouter.roster_flag", { default = "Flag" }), rowLayout.identity.flag, identityY, 2)
				drawToggle(BAR.I18N("ui.scouter.roster_rank", { default = "Chevron" }), rowLayout.identity.rank, identityY - 22 * toolbarScale, 1)
				drawToggle(BAR.I18N("ui.scouter.roster_skill", { default = "OpenSkill" }), rowLayout.identity.skill, identityY - 22 * toolbarScale, 2)
				S.drawFontSlider("core", left, rowLayout.toolbarBottom - 152 * toolbarScale, toolbarScale, fontSize)
			end

		end
	end
	color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if not visible or not available() then return false end
	layout()
	if S.coreMinimapBlocked then return false end
	return overAdjust(x, y) or (x >= left and x <= right and y >= bottom and y <= top)
end

function widget:GetTooltip(x, y)
	if not widget:IsAbove(x, y) then return "" end
	local toolbarScale = rowLayout.toolbarScale
	if not rowLayout.hidden and overHorizontalBar(x, y) then return "Drag or scroll sideways to view more teams" end

	if not rowLayout.hidden and not overAdjust(x, y) and S.cornerDirection(x, y, left, bottom, right, scale) then return "Drag to resize Scouter" end
	if y > top - 22 * toolbarScale and x >= right - 134 * toolbarScale and x <= right - 86 * toolbarScale then return rowLayout.hidden and "Show Scouter player lists" or "Hide Scouter player lists" end
	if y > top - 22 * toolbarScale and x >= right - 76 * toolbarScale and x <= right - 2 * toolbarScale then
		return adjusting and "Close UI adjustments" or "Open opacity and layout controls"
	end
	if toggleHit(x, y, verticalY, 1) then
		return "Vertical stacks the teams in one list. Turn it off to view teams side by side."
	end
	if adjusting and math.abs(y - verticalY) <= 9 * toolbarScale and x >= rowLayout.layoutButtonLeft and x <= rowLayout.layoutButtonRight then
		return BAR.I18N("ui.scouter.player_names_hint", { default = "Cycle between full names, short names, and team-color squares." })
	end
	if adjusting and math.abs(y - transparencyY) <= 9 * toolbarScale then
		if x >= rowLayout.layoutButtonLeft and x <= rowLayout.resetButtonRight then
			return BAR.I18N("ui.scouter.reset_layout_hint", { default = "Restore the default layout for this resolution." })
		elseif x >= rowLayout.saveButtonLeft and x <= rowLayout.layoutButtonRight then
			return BAR.I18N("ui.scouter.save_layout_default_hint", { default = "Save this window arrangement as the default for this resolution." })
		end
	end
	if overOpacitySlider(x, y) then
		return "Background opacity. At 0%, the toolbar stays visible."
	end

	if toggleHit(x, y, boldY, 1) then return "Switch between regular and bold Scouter fonts" end
	if overAdjust(x, y) then return "Spectator UI adjustments" end
	for _, position in ipairs(rowPositions) do
		local team = state.teams[position.teamID]
		local rowX = groupLeft(position.column)
		local rowY = top - (rowLayout.baseline + controlsHeight + position.offset) * scale
		if not rowLayout.hidden and inPlayerArea(x) and team.missing and x >= rowX and x < rowX + groupWidth * scale and y >= rowY - 3 * scale and y <= rowY + (fontSize + 2) * scale then
			return "Missing player: " .. team.name .. ". This match slot has no current player information."
		end
		if not rowLayout.hidden and inPlayerArea(x) and not team.missing and Spring.GetSpectatingState() and WG.advplayerlist_api and WG.advplayerlist_api.SelectPlayer
			and x >= rowX + columns.player * scale and x < rowX + (columns.storage - 4) * scale
			and y >= rowY - 3 * scale and y <= rowY + (fontSize + 2) * scale then
			return team.name .. "\nClick to select this player's view; double-click to follow their camera. Alt-click: picture-in-picture; Ctrl-click: ignore."
		end
	end
	return "Scouter: observed information only. Army = mobile combat unit value; Eco = resource structure value.\n"
		.. "Values use metal + energy/60 and include partial construction. Commanders and static defenses are excluded from Army.\n"
		.. "BP = completed builders and labs, including commanders; capacity, not current spending.\n"
		.. "Focus estimates recent construction progress, not combat losses. Transfers and first sightings are not new spending.\n"
		.. "Adding BP requires 200+ metal-equivalent BP investment, a 55%+ share, and a net gain in completed BP over 20 seconds.\n"
		.. "Focus uses the last 20 game seconds. Spamming: 50%+ investment in T1 combat, 4+ completions from 2+ T1 labs in 20s, after a completed T2 lab or 6k Eco value.\n"
		.. "Enemy ~ totals retain last seen units; unseen losses cannot be known. Quiet does not prove inactivity.\n"
		.. "Lab alerts announce the first completed factory of each tech/family as online. Existing completed labs first discovered later are spotted.\n"
		.. "Green messages announce first T2/T3 lab starts or sightings under construction. Completion messages stay gold.\n"
		.. "Existing labs at widget load are recorded silently. Messages appear only in Lab history."
		.. "\nLab history is newest first and remains for this match. Scroll inside it to browse. Times are game time."
end

local function setTransparency(x)
	local sliderLeft, sliderRight = opacitySliderBounds()
	transparency = 1 - math.max(0, math.min(1, (x - sliderLeft) / (sliderRight - sliderLeft)))
end

local function handlePanelControls(x, y)
	local toolbarScale = rowLayout.toolbarScale
	if overAdjust(x, y) then
		for _, hit in ipairs(rowLayout.actionHits) do
			if x >= hit.left and x <= hit.right and math.abs(y - hit.y) <= 9 * toolbarScale then
				if hit.action == "windows" then
					rowLayout.windowControls = not rowLayout.windowControls
				elseif hit.action == "export" then
					S.exportLayouts()
				elseif hit.action == "import" then
					S.importLayouts()
				else
					S.hiddenWindows[hit.action] = not S.hiddenWindows[hit.action] or nil
				end
				return true
			end
		end
		if rowLayout.windowControls then return true end
	end
	if toggleHit(x, y, verticalY, 1) then
		vertical, page, rowLayout.scroll.offset = not vertical, 1, 0
		layout()
	elseif adjusting and math.abs(y - verticalY) <= 9 * toolbarScale and x >= rowLayout.layoutButtonLeft and x <= rowLayout.layoutButtonRight then
		local mode = rowLayout.nameMode
		rowLayout.nameModes[vertical and "vertical" or "horizontal"] = mode == "Full" and "Short" or mode == "Short" and "Color" or "Full"
		layout()
	elseif toggleHit(x, y, boldY, 1) then
		bold = not bold
	elseif toggleHit(x, y, boldY, 2) then
		rowLayout.showResources = not rowLayout.showResources
		layoutCache.width = nil
	elseif toggleHit(x, y, boldY - 22 * toolbarScale, 1) then
		rowLayout.showValues = not rowLayout.showValues
	elseif toggleHit(x, y, boldY - 22 * toolbarScale, 2) then
		rowLayout.showFocus = not rowLayout.showFocus
		layoutCache.width = nil
	elseif toggleHit(x, y, boldY - 44 * toolbarScale, 1) then
		rowLayout.identity.ping = not rowLayout.identity.ping
		layoutCache.width = nil
	elseif toggleHit(x, y, boldY - 44 * toolbarScale, 2) then
		rowLayout.identity.flag = not rowLayout.identity.flag
		layoutCache.width = nil
	elseif toggleHit(x, y, boldY - 66 * toolbarScale, 1) then
		rowLayout.identity.rank = not rowLayout.identity.rank
		layoutCache.width = nil
	elseif toggleHit(x, y, boldY - 66 * toolbarScale, 2) then
		rowLayout.identity.skill = not rowLayout.identity.skill
		layoutCache.width = nil
	elseif adjusting and math.abs(y - transparencyY) <= 9 * toolbarScale and x >= rowLayout.layoutButtonLeft and x <= rowLayout.resetButtonRight then
		S.resetResolutionLayout()
	elseif adjusting and math.abs(y - transparencyY) <= 9 * toolbarScale and x >= rowLayout.saveButtonLeft and x <= rowLayout.layoutButtonRight then
		S.saveDefaultLayout()
	elseif overOpacitySlider(x, y) then
		transparencyDragging = true
		setTransparency(x)
	elseif overAdjust(x, y) then
		return true
	elseif y > top - 22 * toolbarScale then
		if x >= right - 134 * toolbarScale and x <= right - 86 * toolbarScale then
			rowLayout.hidden, adjusting = not rowLayout.hidden, false
			layout()
		elseif x >= right - 76 * toolbarScale and x <= right - 2 * toolbarScale then
			adjusting = not adjusting
			rowLayout.windowControls = false
			transparencyDragging, dragging = false, false
			layout()
		else dragging, dragX, dragY = true, x - left, y - top end
	end
end

function widget:MousePress(x, y, button)
	if button ~= 1 or not widget:IsAbove(x, y) then return false end
	if not rowLayout.hidden and not overAdjust(x, y) and overHorizontalBar(x, y) then
		local bar = rowLayout.scroll
		bar.grab = x >= bar.thumbLeft and x <= bar.thumbLeft + bar.thumbWidth and x - bar.thumbLeft or bar.thumbWidth / 2
		dragHorizontalBar(x); layout(); return true
	end

	if not rowLayout.hidden and not overAdjust(x, y) and rowLayout.pager and S.pressContentScrollbar(rowLayout.pager, x, y) then
		page = rowLayout.pager.offset + 1; layout(); return true
	end
	if not rowLayout.hidden and not overAdjust(x, y) and S.cornerDirection(x, y, left, bottom, right, scale) then
		local width, height = Spring.GetViewGeometry()
		anchorX, anchorY = left / width, top / height
		local key = vertical and "vertical" or "horizontal"
		resize = S.beginCornerResize(x, y, left, bottom, right, scale, width, windowHeights[key] or (top - bottom) / scale)
		return true
	end

	local music = not vertical and headerSlots.music
	if music and WG.music and (not WG.music.GetShowGui or WG.music.GetShowGui())
		and x >= music[2] and x <= music[4] and y >= music[3] and y <= music[1] then return false end
	if not rowLayout.hidden and not overAdjust(x, y) and inPlayerArea(x) and Spring.GetSpectatingState() and WG.advplayerlist_api and WG.advplayerlist_api.SelectPlayer then
		for _, position in ipairs(rowPositions) do
			local team = state.teams[position.teamID]
			local rowX = groupLeft(position.column)
			local rowY = top - (rowLayout.baseline + controlsHeight + position.offset) * scale
			if not team.missing and team.playerID and x >= rowX + columns.player * scale
				and x < rowX + (columns.storage - 4) * scale and y >= rowY - 3 * scale and y <= rowY + (fontSize + 2) * scale then
				WG.advplayerlist_api.SelectPlayer(team.playerID)
				return true
			end
		end
	end
	handlePanelControls(x, y)
	return true
end

function widget:MouseMove(x, y)
	if rowLayout.scroll.grab then dragHorizontalBar(x); layout()
	elseif resize then
		local width = Spring.GetViewGeometry()
		local key = vertical and "vertical" or "horizontal"
		local requestedWidth = resize.width + resize.direction * (x - resize.x) / resize.scale
		windowWidths[key] = math.max(minimumWidth, math.min(resize.maxWidth, requestedWidth))
		if y ~= resize.y or windowHeights[key] then
			if vertical then
				local requestedHeight = resize.height + (resize.y - y) / resize.scale
				windowHeights[key] = math.max(minimumHeight, math.min(resize.maxHeight, requestedHeight))
			else
				local referenceWidth, referenceHeight = referencePanelSize()
				local _, height = S.cornerResize(resize, resize.x, y, minimumWidth, minimumHeight,
					referenceWidth, referenceHeight, 11)
				windowHeights[key] = height
			end
		end
		anchorX = S.cornerAnchor(resize, windowWidths[key], width)
		layout()
	elseif rowLayout.pager and S.dragContentScrollbar(rowLayout.pager, x, y, true) then
		page = rowLayout.pager.offset + 1; layout()

	elseif transparencyDragging then setTransparency(x)
	elseif dragging then
		local width, height = Spring.GetViewGeometry()
		anchorX, anchorY = S.snapWindow(self, x - dragX, y - dragY, width, height)
	end
end

function widget:MouseRelease()
	rowLayout.scroll.grab = nil
	if rowLayout.pager then S.dragContentScrollbar(rowLayout.pager, 0, 0, false) end
	resize = nil
	dragging, transparencyDragging = false, false
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not widget:IsAbove(x, y) then return false end
	if overAdjust(x, y) then return true end
	if rowLayout.hidden then return true end
	if overHorizontalBar(x, y) then
		rowLayout.scroll.offset = math.max(0, math.min(rowLayout.scroll.maximum, rowLayout.scroll.offset + (up and -1 or 1) * 100))
		layout(); return true
	end

	local music = not vertical and headerSlots.music
	if music and WG.music and (not WG.music.GetShowGui or WG.music.GetShowGui())
		and x >= music[2] and x <= music[4] and y >= music[3] and y <= music[1] then return false end
	page = page + (up and -1 or 1)
	layout()
	return true
end

function widget:TextCommand(command)
	if command == "scouter" then visible = not visible; return true end
end

function widget:GetConfigData()
	local labs, focusFrames = {}, {}
	if state then
		for teamID, team in pairs(state.teams) do
			labs[teamID], focusFrames[teamID] = team.labs, team.focusFrames
		end
	end
	return { visible = visible, x = anchorX, y = anchorY, scaleMultiplier = scaleMultiplier, transparency = transparency, vertical = vertical, bold = bold,
		hidden = rowLayout.hidden, horizontalOffset = rowLayout.scroll.offset, windowWidths = windowWidths, windowHeights = windowHeights,
		playerIdentityOptions = rowLayout.identityByMode, rosterNameModes = rowLayout.nameModes,
		showResources = rowLayout.showResources, showValues = rowLayout.showValues, showFocus = rowLayout.showFocus,
		gameID = Game.gameID, perspective = perspective, labs = labs, history = history, focusFrames = focusFrames }
end

function widget:SetConfigData(data)
	if type(data) ~= "table" then return end
	layoutCache.width = nil
	rowLayout.scroll.offset = data.gameID == Game.gameID and math.max(0, tonumber(data.horizontalOffset) or 0) or 0
	rowLayout.hidden = data.hidden == true
	bold = data.bold ~= false
	windowWidths, windowHeights = {}, {}
	for _, key in ipairs({ "vertical", "horizontal" }) do
		local w = type(data.windowWidths) == "table" and data.windowWidths[key]
		local h = type(data.windowHeights) == "table" and data.windowHeights[key]
		if type(w) == "number" and w > 0 and w < math.huge then windowWidths[key] = w end
		if type(h) == "number" and h > 0 and h < math.huge then windowHeights[key] = h end
	end
	visible = data.visible ~= false
	vertical = data.vertical ~= false
	for mode, options in pairs(rowLayout.identityByMode) do
		local legacy = data[mode == "vertical" and "playerIconsVertical" or "playerIconsHorizontal"] ~= false
		local saved = type(data.playerIdentityOptions) == "table" and data.playerIdentityOptions[mode]
		for key in pairs(options) do
			local value = type(saved) == "table" and saved[key]
			if type(saved) == "table" and type(value) == "boolean" then
				options[key] = value
			else
				options[key] = legacy
			end
		end
		local nameMode = type(data.rosterNameModes) == "table" and data.rosterNameModes[mode]
		if nameMode == "Short" or nameMode == "Color" or nameMode == "Full" then
			rowLayout.nameModes[mode] = nameMode
		else
			rowLayout.nameModes[mode] = (options.ping or options.flag or options.rank or options.skill) and "Full" or "Short"
		end
	end
	rowLayout.showResources, rowLayout.showValues, rowLayout.showFocus =
		data.showResources ~= false, data.showValues ~= false, data.showFocus ~= false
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

return widget
end

local function toolbarReadout(section, text)
	if not text then return end
	local slot = WG.spectatorHUD.GetHeaderSlot(section)
	if not slot then return end
	local font = WG.fonts.getFont("fonts/exo2/Exo2-Bold.ttf")
	S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, section, S.paintToolbarReadout, text, font, unpack(slot))
end

function S.paintToolbarReadout(text, font, top, left, bottom, right, scale)
	local size = math.min(11 * scale, (right - left - 8 * scale) / math.max(1, font:GetTextWidth(text)))
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(text, left + 4 * scale, (top + bottom) / 2 - size * 0.35, size, "o")
	font:End()
end

S.factories.clock = function(widget)
	local elapsed, speedElapsed = 1, 0
	local frameStart, speed = Spring.GetGameFrame(), 1
	local text

	function widget:Initialize()
		WG.displayinfo = { GetPosition = function()
			return WG.spectatorHUD.GetHeaderSlot("gameinfo") or WG.spectatorHUD.GetPosition()
		end }
		Spring.SendCommands("fps 0")
		Spring.SendCommands("clock 0")
		Spring.SendCommands("speed 0")
	end

	function widget:Update(dt)
		elapsed, speedElapsed = elapsed + dt, speedElapsed + dt
		local frame = Spring.GetGameFrame()
		if speedElapsed >= 0.2 then
			speed = (frame - frameStart) / (speedElapsed * Game.gameSpeed)
			frameStart, speedElapsed = frame, 0
		end
		if elapsed >= 1 then
			elapsed = 0
			local seconds = math.floor(frame / Game.gameSpeed)
			text = string.format("%d:%02d   x%.2f   fps %d   %s",
				math.floor(seconds / 60), seconds % 60, speed, math.floor(Spring.GetFPS()), os.date("%H:%M"))
		end
	end

	function widget:DrawScreen()
		toolbarReadout("gameinfo", text)
	end

	function widget:Shutdown()
		WG.displayinfo = nil
	end
end

S.factories.totals = function(widget)
	local elapsed = 1
	local teams, text

	function widget:Initialize()
		teams = Spring.GetTeamList()
		WG.unittotals = { GetPosition = function()
			return WG.spectatorHUD.GetHeaderSlot("unittotals") or WG.spectatorHUD.GetPosition()
		end }
	end

	function widget:Update(dt)
		elapsed = elapsed + dt
		if elapsed < 1 then return end
		elapsed = 0
		local total = 0
		for _, team in ipairs(teams) do total = total + (Spring.GetTeamUnitCount(team) or 0) end
		local maxUnits, currentUnits = Spring.GetTeamMaxUnits(Spring.GetLocalTeamID())
		text = BAR.I18N("ui.unitTotals.totals", {
			titleColor = "\255\210\210\210", textColor = "\255\245\245\245",
			units = currentUnits or 0, maxUnits = maxUnits or 0, totalUnits = total,
		})
	end

	function widget:DrawScreen()
		toolbarReadout("unittotals", text)
	end

	function widget:Shutdown()
		WG.unittotals = nil
	end
end

S.privateGlobals.rejoin = {  }
S.clearGlobals.rejoin = function()

end

-- Bundled BAR component: gui_rejoinprogress.lua
S.factories.rejoin = function(widget)

function widget:GetInfo()
	return {
		name = "Rejoin progress",
		desc = "",
		author = "Floris",
		date = "April, 2023",
		license = "GNU GPL, v2 or later",
		layer = 9999,
		enabled = true,
	}
end

-- Localized functions for performance
local mathFloor = math.floor

-- Localized Spring API for performance
local spGetGameFrame = Spring.GetGameFrame

local showRejoinUI = false
local CATCH_UP_THRESHOLD = 11 * Game.gameSpeed -- only show the window if behind this much
local UPDATE_RATE_F = 5 -- frames
local UPDATE_RATE_S = UPDATE_RATE_F / Game.gameSpeed
local t = UPDATE_RATE_S

local ui_scale = tonumber(Spring.GetConfigFloat("ui_scale", 1) or 1)
local vsx, vsy = gl.GetViewSizes()
local widgetScale = 1
local noiseBackgroundTexture = ":g:LuaUI/Images/rgbnoise.png"
local stripesTexture = "LuaUI/Images/stripes.png"
local barGlowCenterTexture = ":l:LuaUI/Images/barglow-center.png"
local barGlowEdgeTexture = ":l:LuaUI/Images/barglow-edge.png"
local rejoinArea = {}
local gameStarted = (spGetGameFrame() > 0)
local isReplay = Spring.IsReplay()
local RectRound, TexturedRectRound, UiElement, font2
local dlistRejoinStatic, dlistRejoinGuishader, serverFrame
local posY = 0.22
local width, height
local currentCatchup = 0
local barHeight, barWidth, edgeWidth, addedSize, glowSize, fontsize, stripesTexScale

-- Reused tables to avoid per-update allocations while rebuilding display lists.
local barArea = { 0, 0, 0, 0 }
local colorBlack03 = { 0, 0, 0, 0.03 }
local colorDark20 = { 0.15, 0.15, 0.15, 0.2 }
local colorLight16 = { 0.8, 0.8, 0.8, 0.16 }
local colorWhite0 = { 1, 1, 1, 0 }
local colorWhite007 = { 1, 1, 1, 0.07 }
local colorWhite01 = { 1, 1, 1, 0.1 }
local colorWhite013 = { 1, 1, 1, 0.13 }
local colorZero0 = { 0, 0, 0, 0 }
local colorGreenDark = { 0, 0.55, 0, 1 }
local colorGreenBright = { 0, 1, 0, 1 }

local catchingUpText = BAR.I18N("ui.rejoin.catchingUp")
local lastGameTimeText = nil
local cachedTitleText = nil

local function deleteStaticDList()
	if dlistRejoinStatic ~= nil then
		gl.DeleteList(dlistRejoinStatic)
		dlistRejoinStatic = nil
	end
end

local function deleteGuiShaderDList()
	if dlistRejoinGuishader ~= nil then
		if WG.guishader then
			WG.guishader.RemoveDlist("rejoinprogress")
		end
		gl.DeleteList(dlistRejoinGuishader)
		dlistRejoinGuishader = nil
	end
end

local function RectQuad(px, py, sx, sy, offset)
	gl.TexCoord(offset, 1 - offset)
	gl.Vertex(px, py, 0)
	gl.TexCoord(1 - offset, 1 - offset)
	gl.Vertex(sx, py, 0)
	gl.TexCoord(1 - offset, offset)
	gl.Vertex(sx, sy, 0)
	gl.TexCoord(offset, offset)
	gl.Vertex(px, sy, 0)
end
local function DrawRect(px, py, sx, sy, zoom)
	gl.BeginEnd(GL.QUADS, RectQuad, px, py, sx, sy, zoom)
end

local function buildStaticRejoin()
	local area = rejoinArea

	if not dlistRejoinGuishader then
		dlistRejoinGuishader = gl.CreateList(function()
			RectRound(area[1], area[2], area[3], area[4], 5.5 * widgetScale, 0, 0, 1, 1)
		end)
		if WG.guishader then
			WG.guishader.InsertDlist(dlistRejoinGuishader, "rejoinprogress")
		end
	end

	deleteStaticDList()
	dlistRejoinStatic = gl.CreateList(function()
		UiElement(area[1], area[2], area[3], area[4], 1, 1, 1, 1)

		RectRound(
			barArea[1] - addedSize - edgeWidth,
			barArea[2] - addedSize - edgeWidth,
			barArea[3] + addedSize + edgeWidth,
			barArea[4] + addedSize + edgeWidth,
			barHeight * 0.33,
			1,
			1,
			1,
			1,
			colorBlack03,
			colorBlack03
		)
		RectRound(
			barArea[1] - addedSize,
			barArea[2] - addedSize,
			barArea[3] + addedSize,
			barArea[4] + addedSize,
			barHeight * 0.33,
			1,
			1,
			1,
			1,
			colorDark20,
			colorLight16
		)

		gl.Texture(noiseBackgroundTexture)
		gl.Color(1, 1, 1, 0.12)
		TexturedRectRound(
			barArea[1] - addedSize - edgeWidth,
			barArea[2] - addedSize - edgeWidth,
			barArea[3] + addedSize + edgeWidth,
			barArea[4] + addedSize + edgeWidth,
			barHeight * 0.33,
			barWidth * 0.6,
			0
		)
		gl.Texture(false)

		gl.Blending(GL.SRC_ALPHA, GL.ONE)
		RectRound(
			barArea[1] - addedSize,
			barArea[2] + addedSize,
			barArea[3] + addedSize,
			barArea[4] + addedSize,
			barHeight * 0.33,
			1,
			1,
			0,
			0,
			colorWhite0,
			colorWhite007
		)
		RectRound(
			barArea[1] - addedSize,
			barArea[2] - addedSize,
			barArea[3] + addedSize,
			barArea[2] + addedSize + addedSize + addedSize,
			barHeight * 0.2,
			0,
			0,
			1,
			1,
			colorWhite01,
			colorWhite0
		)
		gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
		gl.Color(1, 1, 1, 1)
	end)
end

local function updateGeometry()
	local area = rejoinArea
	local barHeightPadding = 1 + mathFloor(vsy * 0.007)
	barHeight = mathFloor((height * widgetScale / 7.5) + 0.5)
	barArea[1] = area[1] + barHeightPadding
	barArea[2] = area[2] + barHeightPadding
	barArea[3] = area[3] - barHeightPadding
	barArea[4] = area[2] + barHeight + barHeightPadding
	barWidth = barArea[3] - barArea[1]
	edgeWidth = math.max(1, mathFloor(vsy / 1100))
	addedSize = mathFloor(((barArea[4] - barArea[2]) * 0.15) + 0.5)
	glowSize = barHeight * 6
	fontsize = mathFloor(height * 0.34)
	stripesTexScale = barWidth * 0.22
end

local function updateRejoinText()
	local mins = mathFloor(serverFrame / 30 / 60)
	local secs = mathFloor(((serverFrame / 30 / 60) - mins) * 60)
	local gametime = mins .. ":" .. (secs < 10 and "0" .. secs or secs)
	if gametime ~= lastGameTimeText then
		lastGameTimeText = gametime
		cachedTitleText = "\255\225\255\225" .. catchingUpText .. " \255\166\166\166" .. gametime
	end
end

local function updateRejoinState()
	if showRejoinUI and serverFrame then
		currentCatchup = spGetGameFrame() / serverFrame
		updateRejoinText()
	end
end

local function drawRejoinDynamic()
	local valueWidth = currentCatchup * barWidth

	gl.Color(0, 1, 0, 1)
	RectRound(
		barArea[1],
		barArea[2],
		barArea[1] + valueWidth,
		barArea[4],
		barHeight * 0.2,
		1,
		1,
		1,
		1,
		colorGreenDark,
		colorGreenBright
	)

	gl.Texture(stripesTexture)
	gl.Color(1, 1, 1, 0.16)
	TexturedRectRound(
		barArea[1],
		barArea[2],
		barArea[1] + valueWidth,
		barArea[4],
		barHeight * 0.2,
		1,
		1,
		1,
		1,
		stripesTexScale,
		-os.clock() * 0.06
	)

	gl.Texture(noiseBackgroundTexture)
	gl.Color(1, 1, 1, 0.07)
	TexturedRectRound(barArea[1], barArea[2], barArea[1] + valueWidth, barArea[4], barHeight * 0.2, barWidth * 0.6, 0)
	gl.Texture(false)

	gl.Blending(GL.SRC_ALPHA, GL.ONE)
	RectRound(
		barArea[1],
		barArea[4] - ((barArea[4] - barArea[2]) / 1.5),
		barArea[1] + valueWidth,
		barArea[4],
		barHeight * 0.2,
		1,
		1,
		1,
		1,
		colorZero0,
		colorWhite013
	)
	RectRound(
		barArea[1],
		barArea[2],
		barArea[1] + valueWidth,
		barArea[2] + ((barArea[4] - barArea[2]) / 2),
		barHeight * 0.2,
		1,
		1,
		1,
		1,
		colorWhite013,
		colorZero0
	)

	gl.Color(0, 1, 0, 0.08)
	gl.Texture(barGlowCenterTexture)
	DrawRect(barArea[1], barArea[2] - glowSize, barArea[1] + valueWidth, barArea[4] + glowSize, 0.008)
	gl.Texture(barGlowEdgeTexture)
	DrawRect(barArea[1] - (glowSize * 2), barArea[2] - glowSize, barArea[1], barArea[4] + glowSize, 0.008)
	DrawRect(
		(barArea[1] + valueWidth) + (glowSize * 2),
		barArea[2] - glowSize,
		barArea[1] + valueWidth,
		barArea[4] + glowSize,
		0.008
	)
	gl.Texture(false)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
	gl.Color(1, 1, 1, 1)

	font2:Begin()
	font2:SetTextColor(0.92, 0.92, 0.92, 1)
	font2:SetOutlineColor(0, 0, 0, 1)
	font2:Print(
		cachedTitleText,
		rejoinArea[1] + ((rejoinArea[3] - rejoinArea[1]) / 2),
		rejoinArea[2] + barHeight * 2 + (fontsize * 0.89),
		fontsize,
		"cor"
	)
	font2:End()
end

function widget:Update(dt)
	-- rejoin
	if not isReplay and serverFrame then
		t = t - dt
		if t <= 0 then
			t = t + UPDATE_RATE_S

			if Spring.IsGameOver() then -- not sure if widget:GameOver() even works so I do this here as well
				widget._handler:RemoveWidget()
				return
			end

			local speedFactor, _, isPaused = Spring.GetGameSpeed()

			-- update/estimate serverFrame (because widget:GameProgress(n) only happens every 150 frames)
			if gameStarted and not isPaused then
				serverFrame = serverFrame + (speedFactor * UPDATE_RATE_F)
			end

			local framesLeft = serverFrame - spGetGameFrame()
			if framesLeft > CATCH_UP_THRESHOLD then
				if not showRejoinUI then
					showRejoinUI = true
					buildStaticRejoin()
				end
				updateRejoinState()
			elseif showRejoinUI then
				showRejoinUI = false
				deleteStaticDList()
				deleteGuiShaderDList()
			end
		end
	end
end

function widget:DrawScreen()
	if showRejoinUI and self.minimapRevision ~= S.minimap.revision then self:ViewResize() end
	if not self.minimapBlocked and dlistRejoinStatic and showRejoinUI then
		S.recordWindow(self, rejoinArea[1], rejoinArea[2], rejoinArea[3], rejoinArea[4])
		gl.Scissor(math.floor(rejoinArea[1]), math.floor(rejoinArea[2]), math.floor(rejoinArea[3] - rejoinArea[1]), math.floor(rejoinArea[4] - rejoinArea[2]))
		gl.CallList(dlistRejoinStatic)
		drawRejoinDynamic()
		gl.Scissor(false)
	end
end

function widget:ViewResize()
	vsx, vsy = gl.GetViewSizes()
	ui_scale = Spring.GetConfigFloat("ui_scale", 1)
	width = mathFloor(vsy * 0.23)
	height = mathFloor(vsy * 0.046)
	widgetScale = (vsy / height) * 0.0425
	widgetScale = widgetScale * ui_scale

	RectRound = WG.FlowUI.Draw.RectRound
	TexturedRectRound = WG.FlowUI.Draw.TexturedRectRound
	UiElement = WG.FlowUI.Draw.Element

	font2 = WG.fonts.getFont(2)

	local panel = WG.scouterTeamArmy and WG.scouterTeamArmy.GetPosition()
	local catchupTop = panel and panel[3] - 30 or vsy - 8 * ui_scale
	rejoinArea = {
		mathFloor(0.5 * vsx) - mathFloor(width * 0.5),
		(catchupTop - mathFloor(height * 0.5)) - mathFloor(height * 0.5),
		mathFloor(0.5 * vsx) + mathFloor(width * 0.5),
		(catchupTop - mathFloor(height * 0.5)) + mathFloor(height * 0.5),
	}
	self.minimapRevision = S.minimap.revision
	local dx, dy = S.minimapOffset(rejoinArea[1], rejoinArea[2], rejoinArea[3], rejoinArea[4], vsx, vsy)
	self.minimapBlocked = not dx
	if dx then
		rejoinArea[1], rejoinArea[3] = rejoinArea[1] + dx, rejoinArea[3] + dx
		rejoinArea[2], rejoinArea[4] = rejoinArea[2] + dy, rejoinArea[4] + dy
	end
	updateGeometry()
	deleteStaticDList()
	deleteGuiShaderDList()

	if showRejoinUI and serverFrame then
		buildStaticRejoin()
		updateRejoinState()
	end
end

-- used for rejoin progress functionality
function widget:GameProgress(n) -- happens every 150 frames
	serverFrame = n
end

function widget:GameOver()
	widget._handler:RemoveWidget()
end

function widget:GameStart()
	gameStarted = true
end

function widget:RecvLuaMsg(msg, playerID)
	if not serverFrame and msg:sub(1, 12) == "ServerFrame" then
		serverFrame = tonumber(msg:sub(13))
	end
end

function widget:Initialize()
	widget:ViewResize()
	WG.rejoin = {}
	WG.rejoin.showingRejoining = function()
		return showRejoinUI
	end
end

function widget:Shutdown()
	deleteStaticDList()
	deleteGuiShaderDList()
	WG.rejoin = nil
end

return widget
end

S.privateGlobals.music = { "__spectator_music_GadgetPlayMusicTrack", "__spectator_music_PlayNewTrack", "__spectator_music_appliedSpectatorThresholds", "__spectator_music_gameOverState", "__spectator_music_guishaderList", "__spectator_music_interludeTracks", "__spectator_music_prevMouseover", "__spectator_music_raptorTracks", "__spectator_music_scavTracks", "__spectator_music_showTrackname", "__spectator_music_uiBgTex", "__spectator_music_uiTex", "__spectator_music_victoryConditionAllyID" }
S.clearGlobals.music = function()
	__spectator_music_GadgetPlayMusicTrack = nil
	__spectator_music_PlayNewTrack = nil
	__spectator_music_appliedSpectatorThresholds = nil
	__spectator_music_gameOverState = nil
	__spectator_music_guishaderList = nil
	__spectator_music_interludeTracks = nil
	__spectator_music_prevMouseover = nil
	__spectator_music_raptorTracks = nil
	__spectator_music_scavTracks = nil
	__spectator_music_showTrackname = nil
	__spectator_music_uiBgTex = nil
	__spectator_music_uiTex = nil
	__spectator_music_victoryConditionAllyID = nil
end

-- Bundled BAR component: gui_advplayerslist_music_new.lua
S.factories.music = function(widget)

function widget:GetInfo()
	return {
		name = "AdvPlayersList Music Player New",
		desc = "Plays music and offers volume controls",
		author = "Damgam",
		date = "2021",
		license = "GNU GPL, v2 or later",
		layer = -12,
		enabled = true,
	}
end

-- Localized functions for performance
local mathCeil = math.ceil
local mathFloor = math.floor
local mathMax = math.max
local mathMin = math.min
local mathRandom = math.random

-- Localized Spring API for performance
local spGetGameFrame = Spring.GetGameFrame
local spGetMouseState = Spring.GetMouseState
local spGetViewGeometry = Spring.GetViewGeometry
local spGetSpectatingState = Spring.GetSpectatingState
local spGetConfigInt = Spring.GetConfigInt
local spSetConfigInt = Spring.SetConfigInt
local spGetGameRulesParam = Spring.GetGameRulesParam
local spGetTimer = Spring.GetTimer
local spDiffTimers = Spring.DiffTimers
local spSetSoundStreamVolume = Spring.SetSoundStreamVolume

local gameType = BAR.Utilities.Gametype
local isRaptors = gameType.IsRaptors()
local isScavengers = gameType.IsScavengers()


----------------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------------

local showGUI = true
local warLowLevel = 1000
local warHighLevel = 32500
local warMeterResetTime = 40 -- seconds
local interruptionMinimumTime = 20 -- seconds
local interruptionMaximumTime = 60 -- seconds
local songsSinceEvent = 5 -- start with higher number so event track can be played first

----------------------------------------------------------------------
----------------------------------------------------------------------

local function applySpectatorThresholds()
	warLowLevel = warLowLevel * 1.5
	warHighLevel = warHighLevel * 1.5
	__spectator_music_appliedSpectatorThresholds = true
end

if spGetSpectatingState() or Spring.IsReplay() then
	__spectator_music_victoryConditionAllyID = 999
else
	__spectator_music_victoryConditionAllyID = Spring.GetLocalAllyTeamID()
end

math.randomseed(os.clock())

local peaceTracks = {}
local warhighTracks = {}
local warlowTracks = {}
local victoryTracks = {}
local defeatTracks = {}
local gameoverTracks = {}
local bossFightTracks = {}
local bonusTracks = {}

local eventPeaceTracks = {}
local eventWarLowTracks = {}
local eventWarHighTracks = {}

local menuTracks = {}
local loadingTracks = {}

local currentTrack
local currentTrackDisplayName = ""
local trackScrollStarted = 0
local currentTrackSwitchKey
local nextMusicSwitchCheckFrame = 0
local peaceTracksPlayCounter, warhighTracksPlayCounter, warlowTracksPlayCounter, interludeTracksPlayCounter, bossFightTracksPlayCounter, victoryTracksPlayCounter, defeatTracksPlayCounter, gameoverTracksPlayCounter, eventPeaceTracksPlayCounter, eventWarLowTracksPlayCounter, eventWarHighTracksPlayCounter
local fadeOutSkipTrack = false
local interruptionEnabled
local useSoundtrackFades
local deviceLostSafetyCheck = 0
local interruptionTime = mathRandom(interruptionMinimumTime, interruptionMaximumTime)
local gameFrame = 0
local serverFrame = 0
local bossHasSpawned = false
local playInterlude = false
local isChangingTrack = false
local lastTrackAttemptTime = spGetTimer()

local function ReloadMusicPlaylists()
	-----------------------------------SETTINGS---------------------------------------

	interruptionEnabled = Spring.GetConfigInt("UseSoundtrackInterruption", 1) == 1
	useSoundtrackFades = Spring.GetConfigInt("UseSoundtrackFades", 1) == 1
	local newSoundtrackEnabled = Spring.GetConfigInt("UseSoundtrackNew", 1) == 1
	local customSoundtrackEnabled = Spring.GetConfigInt("UseSoundtrackCustom", 1) == 1

	if Spring.GetConfigInt("UseSoundtrackNew", 1) == 0 and Spring.GetConfigInt("UseSoundtrackOld", 0) == 1 then
		Spring.SetConfigInt("UseSoundtrackNew", 1)
		Spring.SetConfigInt("UseSoundtrackOld", 0)
	end

	deviceLostSafetyCheck = 0
	---------------------------------COLLECT MUSIC------------------------------------

	local allowedExtensions = "{*.ogg,*.mp3}"
	-- New Soundtrack List
	local musicDirNew = "music/original"
	local peaceTracksNew = VFS.DirList(musicDirNew .. "/peace", allowedExtensions)
	local warhighTracksNew = VFS.DirList(musicDirNew .. "/warhigh", allowedExtensions)
	local warlowTracksNew = VFS.DirList(musicDirNew .. "/warlow", allowedExtensions)
	local interludeTracksNew = VFS.DirList(musicDirNew .. "/interludes", allowedExtensions)
	local victoryTracksNew = VFS.DirList(musicDirNew .. "/victory", allowedExtensions)
	local defeatTracksNew = VFS.DirList(musicDirNew .. "/defeat", allowedExtensions)
	local gameoverTracksNew = VFS.DirList(musicDirNew .. "/gameover", allowedExtensions)
	local menuTracksNew = VFS.DirList(musicDirNew .. "/menu", allowedExtensions)
	local loadingTracksNew = VFS.DirList(musicDirNew .. "/loading", allowedExtensions)
	local bossFightTracksNew = {}
	bonusTracks = {}
	__spectator_music_scavTracks = {}
	__spectator_music_raptorTracks = {}

	-- Custom Soundtrack List
	local musicDirCustom = "music/custom"
	local peaceTracksCustom = VFS.DirList(musicDirCustom .. "/peace", allowedExtensions)
	local warhighTracksCustom = VFS.DirList(musicDirCustom .. "/warhigh", allowedExtensions)
	local warlowTracksCustom = VFS.DirList(musicDirCustom .. "/warlow", allowedExtensions)
	local warTracksCustom = VFS.DirList(musicDirCustom .. "/war", allowedExtensions)
	local interludeTracksCustom = VFS.DirList(musicDirCustom .. "/interludes", allowedExtensions)
	local victoryTracksCustom = VFS.DirList(musicDirCustom .. "/victory", allowedExtensions)
	local defeatTracksCustom = VFS.DirList(musicDirCustom .. "/defeat", allowedExtensions)
	local gameoverTracksCustom = VFS.DirList(musicDirCustom .. "/gameover", allowedExtensions)
	local menuTracksCustom = VFS.DirList(musicDirCustom .. "/menu", allowedExtensions)
	local loadingTracksCustom = VFS.DirList(musicDirCustom .. "/loading", allowedExtensions)
	local bossFightTracksCustom = VFS.DirList(musicDirCustom .. "/bossfight", allowedExtensions)

	-- Events
	eventPeaceTracks = {}
	eventWarLowTracks = {}
	eventWarHighTracks = {}

	peaceTracks = {}
	warhighTracks = {}
	warlowTracks = {}
	victoryTracks = {}
	defeatTracks = {}
	gameoverTracks = {}
	bossFightTracks = {}
	menuTracks = {}
	loadingTracks = {}
	__spectator_music_interludeTracks = {}

	if newSoundtrackEnabled then
		-- Raptors --------------------------------------------------------------------------------------------------------------------
		if BAR.Utilities.Gametype.IsRaptors() then
			table.append(eventPeaceTracks, VFS.DirList(musicDirNew .. "/events/raptors/peace", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/raptors/warlow", allowedExtensions))
			table.append(eventWarHighTracks, VFS.DirList(musicDirNew .. "/events/raptors/warhigh", allowedExtensions))
			table.append(__spectator_music_interludeTracks, VFS.DirList(musicDirNew .. "/events/raptors/interludes", allowedExtensions))
			table.append(bossFightTracks, VFS.DirList(musicDirNew .. "/events/raptors/bossfight", allowedExtensions))
		elseif Spring.GetConfigInt("UseSoundtrackRaptors", 0) == 1 then
			table.append(peaceTracksNew, VFS.DirList(musicDirNew .. "/events/raptors/peace", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/raptors/warlow", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/raptors/warhigh", allowedExtensions))
			table.append(__spectator_music_interludeTracks, VFS.DirList(musicDirNew .. "/events/raptors/interludes", allowedExtensions))
		end
		table.append(__spectator_music_raptorTracks, VFS.DirList(musicDirNew .. "/events/raptors/loading", allowedExtensions))
		table.append(__spectator_music_raptorTracks, VFS.DirList(musicDirNew .. "/events/raptors/peace", allowedExtensions))
		table.append(__spectator_music_raptorTracks, VFS.DirList(musicDirNew .. "/events/raptors/warlow", allowedExtensions))
		table.append(__spectator_music_raptorTracks, VFS.DirList(musicDirNew .. "/events/raptors/warhigh", allowedExtensions))
		table.append(__spectator_music_raptorTracks, VFS.DirList(musicDirNew .. "/events/raptors/interludes", allowedExtensions))
		table.append(__spectator_music_raptorTracks, VFS.DirList(musicDirNew .. "/events/raptors/bossfight", allowedExtensions))

		-- Scavengers --------------------------------------------------------------------------------------------------------------------
		if BAR.Utilities.Gametype.IsScavengers() then
			table.append(eventPeaceTracks, VFS.DirList(musicDirNew .. "/events/scavengers/peace", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/scavengers/warlow", allowedExtensions))
			table.append(
				eventWarHighTracks,
				VFS.DirList(musicDirNew .. "/events/scavengers/warhigh", allowedExtensions)
			)
			table.append(
				__spectator_music_interludeTracks,
				VFS.DirList(musicDirNew .. "/events/scavengers/interludes", allowedExtensions)
			)
			table.append(bossFightTracks, VFS.DirList(musicDirNew .. "/events/scavengers/bossfight", allowedExtensions))
		elseif Spring.GetConfigInt("UseSoundtrackScavengers", 0) == 1 then
			table.append(peaceTracksNew, VFS.DirList(musicDirNew .. "/events/scavengers/peace", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/scavengers/warlow", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/scavengers/warhigh", allowedExtensions))
			table.append(
				__spectator_music_interludeTracks,
				VFS.DirList(musicDirNew .. "/events/scavengers/interludes", allowedExtensions)
			)
		end
		table.append(__spectator_music_scavTracks, VFS.DirList(musicDirNew .. "/events/scavengers/loading", allowedExtensions))
		table.append(__spectator_music_scavTracks, VFS.DirList(musicDirNew .. "/events/scavengers/peace", allowedExtensions))
		table.append(__spectator_music_scavTracks, VFS.DirList(musicDirNew .. "/events/scavengers/warlow", allowedExtensions))
		table.append(__spectator_music_scavTracks, VFS.DirList(musicDirNew .. "/events/scavengers/warhigh", allowedExtensions))
		table.append(__spectator_music_scavTracks, VFS.DirList(musicDirNew .. "/events/scavengers/interludes", allowedExtensions))
		table.append(__spectator_music_scavTracks, VFS.DirList(musicDirNew .. "/events/scavengers/bossfight", allowedExtensions))

		-- April Fools --------------------------------------------------------------------------------------------------------------------
		if
			BAR.Utilities.Gametype.GetCurrentHolidays().aprilfools
			and Spring.GetConfigInt("UseSoundtrackAprilFools", 1) == 1
		then
			table.append(eventPeaceTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/peace", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/war", allowedExtensions))
			table.append(eventWarHighTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/war", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/warlow", allowedExtensions))
			table.append(
				eventWarHighTracks,
				VFS.DirList(musicDirNew .. "/events/aprilfools/warhigh", allowedExtensions)
			)
			table.append(
				__spectator_music_interludeTracks,
				VFS.DirList(musicDirNew .. "/events/aprilfools/interludes", allowedExtensions)
			)
		elseif
			not BAR.Utilities.Gametype.GetCurrentHolidays().aprilfools
			and Spring.GetConfigInt("UseSoundtrackAprilFoolsPostEvent", 0) == 1
		then
			table.append(peaceTracksNew, VFS.DirList(musicDirNew .. "/events/aprilfools/peace", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/aprilfools/war", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/aprilfools/war", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/aprilfools/warlow", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/aprilfools/warhigh", allowedExtensions))
			table.append(
				__spectator_music_interludeTracks,
				VFS.DirList(musicDirNew .. "/events/aprilfools/interludes", allowedExtensions)
			)
		end
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/menu", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/loading", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/peace", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/war", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/warlow", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/warhigh", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/aprilfools/interludes", allowedExtensions))

		-- Halloween --------------------------------------------------------------------------------------------------------------------
		if
			BAR.Utilities.Gametype.GetCurrentHolidays().halloween
			and Spring.GetConfigInt("UseSoundtrackHalloween", 1) == 1
		then
			table.append(eventPeaceTracks, VFS.DirList(musicDirNew .. "/events/halloween/peace", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/halloween/war", allowedExtensions))
			table.append(eventWarHighTracks, VFS.DirList(musicDirNew .. "/events/halloween/war", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/halloween/warlow", allowedExtensions))
			table.append(eventWarHighTracks, VFS.DirList(musicDirNew .. "/events/halloween/warhigh", allowedExtensions))
			table.append(__spectator_music_interludeTracks, VFS.DirList(musicDirNew .. "/events/halloween/interludes", allowedExtensions))
		elseif
			not BAR.Utilities.Gametype.GetCurrentHolidays().halloween
			and Spring.GetConfigInt("UseSoundtrackHalloweenPostEvent", 0) == 1
		then
			table.append(peaceTracksNew, VFS.DirList(musicDirNew .. "/events/halloween/peace", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/halloween/war", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/halloween/war", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/halloween/warlow", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/halloween/warhigh", allowedExtensions))
			table.append(__spectator_music_interludeTracks, VFS.DirList(musicDirNew .. "/events/halloween/interludes", allowedExtensions))
		end
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/menu", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/loading", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/peace", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/war", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/warlow", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/warhigh", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/halloween/interludes", allowedExtensions))

		-- Christmas --------------------------------------------------------------------------------------------------------------------
		if BAR.Utilities.Gametype.GetCurrentHolidays().xmas and Spring.GetConfigInt("UseSoundtrackXmas", 1) == 1 then
			table.append(eventPeaceTracks, VFS.DirList(musicDirNew .. "/events/xmas/peace", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/xmas/war", allowedExtensions))
			table.append(eventWarHighTracks, VFS.DirList(musicDirNew .. "/events/xmas/war", allowedExtensions))
			table.append(eventWarLowTracks, VFS.DirList(musicDirNew .. "/events/xmas/warlow", allowedExtensions))
			table.append(eventWarHighTracks, VFS.DirList(musicDirNew .. "/events/xmas/warhigh", allowedExtensions))
			table.append(__spectator_music_interludeTracks, VFS.DirList(musicDirNew .. "/events/xmas/interludes", allowedExtensions))
		elseif
			not BAR.Utilities.Gametype.GetCurrentHolidays().xmas
			and Spring.GetConfigInt("UseSoundtrackXmasPostEvent", 0) == 1
		then
			table.append(peaceTracksNew, VFS.DirList(musicDirNew .. "/events/xmas/peace", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/xmas/war", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/xmas/war", allowedExtensions))
			table.append(warlowTracksNew, VFS.DirList(musicDirNew .. "/events/xmas/warlow", allowedExtensions))
			table.append(warhighTracksNew, VFS.DirList(musicDirNew .. "/events/xmas/warhigh", allowedExtensions))
			table.append(__spectator_music_interludeTracks, VFS.DirList(musicDirNew .. "/events/xmas/interludes", allowedExtensions))
		end
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/menu", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/loading", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/peace", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/war", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/warlow", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/warhigh", allowedExtensions))
		table.append(bonusTracks, VFS.DirList(musicDirNew .. "/events/xmas/interludes", allowedExtensions))

		---------------------------------------------------------------------------------------------------------------------------------

		-- Map Music
		table.append(eventPeaceTracks, VFS.DirList("music/map/peace", allowedExtensions))
		table.append(eventWarLowTracks, VFS.DirList("music/map/warlow", allowedExtensions))
		table.append(eventWarHighTracks, VFS.DirList("music/map/warhigh", allowedExtensions))
		table.append(__spectator_music_interludeTracks, VFS.DirList("music/map/interludes", allowedExtensions))

		table.append(bonusTracks, VFS.DirList("music/map/loading", allowedExtensions))
		table.append(bonusTracks, VFS.DirList("music/map/peace", allowedExtensions))
		table.append(bonusTracks, VFS.DirList("music/map/warlow", allowedExtensions))
		table.append(bonusTracks, VFS.DirList("music/map/warhigh", allowedExtensions))
		table.append(bonusTracks, VFS.DirList("music/map/interludes", allowedExtensions))
	end

	-------------------------------CREATE PLAYLISTS-----------------------------------

	if newSoundtrackEnabled then
		table.append(peaceTracks, peaceTracksNew)
		table.append(warhighTracks, warhighTracksNew)
		table.append(warlowTracks, warlowTracksNew)
		table.append(victoryTracks, victoryTracksNew)
		table.append(defeatTracks, defeatTracksNew)
		table.append(gameoverTracks, gameoverTracksNew)
		table.append(bossFightTracks, bossFightTracksNew)
		table.append(menuTracks, menuTracksNew)
		table.append(loadingTracks, loadingTracksNew)
		table.append(__spectator_music_interludeTracks, interludeTracksNew)
	end

	if customSoundtrackEnabled then
		table.append(peaceTracks, peaceTracksCustom)
		table.append(warhighTracks, warhighTracksCustom)
		table.append(warlowTracks, warlowTracksCustom)
		table.append(warhighTracks, warTracksCustom)
		table.append(warlowTracks, warTracksCustom)
		table.append(victoryTracks, victoryTracksCustom)
		table.append(defeatTracks, defeatTracksCustom)
		table.append(gameoverTracks, gameoverTracksCustom)
		table.append(bossFightTracks, bossFightTracksCustom)
		table.append(__spectator_music_raptorTracks, bossFightTracksCustom)
		table.append(__spectator_music_scavTracks, bossFightTracksCustom)
		table.append(menuTracks, menuTracksCustom)
		table.append(loadingTracks, loadingTracksCustom)
		table.append(__spectator_music_interludeTracks, interludeTracksCustom)
	end

	if #bossFightTracks == 0 then
		bossFightTracks = warhighTracks
	end

	if #loadingTracks == 0 then
		loadingTracks = warhighTracks
	end

	if #gameoverTracks == 0 then
		gameoverTracks = peaceTracks
	end

	if #victoryTracks == 0 then
		victoryTracks = gameoverTracks
	end

	if #defeatTracks == 0 then
		defeatTracks = gameoverTracks
	end

	if #menuTracks == 0 then
		menuTracks = peaceTracks
	end

	----------------------------------SHUFFLE--------------------------------------

	local function shuffleMusic(playlist)
		local originalPlaylist = {}
		table.append(originalPlaylist, playlist)
		local shuffledPlaylist = {}
		if #originalPlaylist > 0 then
			repeat
				local r = mathRandom(#originalPlaylist)
				table.insert(shuffledPlaylist, originalPlaylist[r])
				table.remove(originalPlaylist, r)
			until #originalPlaylist == 0
		else
			shuffledPlaylist = originalPlaylist
		end
		return shuffledPlaylist
	end

	peaceTracks = shuffleMusic(peaceTracks)
	warhighTracks = shuffleMusic(warhighTracks)
	warlowTracks = shuffleMusic(warlowTracks)
	__spectator_music_interludeTracks = shuffleMusic(__spectator_music_interludeTracks)
	victoryTracks = shuffleMusic(victoryTracks)
	defeatTracks = shuffleMusic(defeatTracks)
	gameoverTracks = shuffleMusic(gameoverTracks)
	bossFightTracks = shuffleMusic(bossFightTracks)
	eventPeaceTracks = shuffleMusic(eventPeaceTracks)
	eventWarLowTracks = shuffleMusic(eventWarLowTracks)
	eventWarHighTracks = shuffleMusic(eventWarHighTracks)
	bonusTracks = shuffleMusic(bonusTracks)

	if #peaceTracks > 1 then
		peaceTracksPlayCounter = mathRandom(#peaceTracks)
	else
		peaceTracksPlayCounter = 1
	end

	if #warhighTracks > 1 then
		warhighTracksPlayCounter = mathRandom(#warhighTracks)
	else
		warhighTracksPlayCounter = 1
	end

	if #warlowTracks > 1 then
		warlowTracksPlayCounter = mathRandom(#warlowTracks)
	else
		warlowTracksPlayCounter = 1
	end

	if #__spectator_music_interludeTracks > 1 then
		interludeTracksPlayCounter = mathRandom(#__spectator_music_interludeTracks)
	else
		interludeTracksPlayCounter = 1
	end

	if #bossFightTracks > 1 then
		bossFightTracksPlayCounter = mathRandom(#bossFightTracks)
	else
		bossFightTracksPlayCounter = 1
	end

	if #victoryTracks > 1 then
		victoryTracksPlayCounter = mathRandom(#victoryTracks)
	else
		victoryTracksPlayCounter = 1
	end

	if #defeatTracks > 1 then
		defeatTracksPlayCounter = mathRandom(#defeatTracks)
	else
		defeatTracksPlayCounter = 1
	end

	if #gameoverTracks > 1 then
		gameoverTracksPlayCounter = mathRandom(#gameoverTracks)
	else
		gameoverTracksPlayCounter = 1
	end

	if #eventPeaceTracks > 1 then
		eventPeaceTracksPlayCounter = mathRandom(#eventPeaceTracks)
	else
		eventPeaceTracksPlayCounter = 1
	end

	if #eventWarLowTracks > 1 then
		eventWarLowTracksPlayCounter = mathRandom(#eventWarLowTracks)
	else
		eventWarLowTracksPlayCounter = 1
	end

	if #eventWarHighTracks > 1 then
		eventWarHighTracksPlayCounter = mathRandom(#eventWarHighTracks)
	else
		eventWarHighTracksPlayCounter = 1
	end
end

local currentTrackList = peaceTracks
local currentTrackListString = "intro"

local warMeter = 0
local warMeterResetTimer = 0
local gameOver = false
local playedGameOverTrack = false
local fadeLevel = 100
local faderMin = 45 -- range in dB for volume faders, from -faderMin to 0dB

local playedTime, totalTime = Spring.GetSoundStreamTime()
local prevPlayedTime = playedTime
-- GetSoundStreamTime waits for the sound mutex, which the sound thread holds while decoding stream chunks:
-- polled every frame it caught those waits (up to ms), so poll a few times a second unless the progress bar shows
local STREAM_TIME_POLL_INTERVAL = 0.25
local streamTimePollTimer = STREAM_TIME_POLL_INTERVAL

local maxMusicVolume = Spring.GetConfigInt("snd_volmusic", 50) -- user value, cause actual volume will change during fadein/outc
if maxMusicVolume > 99 then
	Spring.SetConfigInt("snd_volmusic", 99)
	maxMusicVolume = 99
end
local volume = Spring.GetConfigInt("snd_volmaster", 80)
if volume > 80 then
	Spring.SetConfigInt("snd_volmaster", 80)
	volume = 80
end

local RectRound, UiElement, UiButton, UiSlider, UiSliderKnob, bgpadding, elementCorner
local borderPaddingRight, borderPaddingLeft, font, draggingSlider, mouseover
local buttons = {}
local drawlist = {}
local advplayerlistPos = {}
local widgetScale = 1
local widgetHeight = 22
local top, left, bottom, right = 0, 0, 0, 0
local borderPadding = bgpadding
local updateDrawing = false
local guishaderWasActive = false

local vsx, vsy = spGetViewGeometry()
local ui_opacity = Spring.GetConfigFloat("ui_opacity", 0.7)

local playing = (Spring.GetConfigInt("music", 1) == 1)
local shutdown

local playTex = ":l:" .. LUAUI_DIRNAME .. "Images/music/play.png"
local pauseTex = ":l:" .. LUAUI_DIRNAME .. "Images/music/pause.png"
local nextTex = ":l:" .. LUAUI_DIRNAME .. "Images/music/next.png"
local musicTex = ":l:" .. LUAUI_DIRNAME .. "Images/music/music.png"
local volumeTex = ":l:" .. LUAUI_DIRNAME .. "Images/music/volume.png"

local glColor = gl.Color
local glTexRect = gl.TexRect
local glTexture = gl.Texture
local glCreateList = gl.CreateList
local glDeleteList = gl.DeleteList

local glBlending = gl.Blending
local GL_SRC_ALPHA = GL.SRC_ALPHA
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
local GL_ONE = GL.ONE

local math_isInRect = math.isInRect

local function getVolumeCoef(fader)
	if fader <= 0 then
		return 0
	elseif fader >= 1 then
		return 1
	end
	local db = faderMin * (fader - 1) -- interpolate between -faderMin and 0
	return 10 ^ (db * 0.05) -- ranges between 0.005 and 1.0 in log scale
end

local faderMinDelta = getVolumeCoef(0.01) -- volume setting only allows discrete values in 0.02 steps
local function getVolumePos(coef)
	if coef < faderMinDelta then
		return 0
	elseif coef >= 1 then
		return 1
	end
	local db = math.log10(coef) * 20
	return (db / faderMin) + 1
end

local fadeDirection

local function getFastFadeSpeed()
	return 1.5 * 0.33
end
local function getSlowFadeSpeed()
	return mathMax(Spring.GetGameSpeed(), 0.01)
end
local getFadeSpeed = getSlowFadeSpeed

local function fadeChange()
	return (0.33 / getFadeSpeed()) * fadeDirection
end

local function getMusicVolume()
	return maxMusicVolume * 0.01
end

local function setMusicVolume(fadeLevel)
	spSetSoundStreamVolume(getMusicVolume() * math.clamp(fadeLevel, 0, 100) * 0.01)
end

local function updateFade()
	if fadeDirection then
		if useSoundtrackFades then
			fadeLevel = fadeLevel + fadeChange()
		else
			if fadeDirection < 0 then
				fadeLevel = 0
			elseif fadeDirection > 0 then
				fadeLevel = 100
			end
		end
		setMusicVolume(fadeLevel)
		if fadeDirection < 0 and fadeLevel <= 0 then
			fadeDirection = nil
			if fadeOutSkipTrack then
				playInterlude = false
				__spectator_music_PlayNewTrack()
			else
				Spring.StopSoundStream()
			end
		elseif fadeDirection > 0 and fadeLevel >= 100 then
			fadeDirection = nil
		end
	end
end

local function capitalize(text)
	local str = ""
	local upperNext = true
	local char = ""
	for i = 1, string.len(text) do
		char = string.sub(text, i, i)
		if upperNext then
			str = str .. string.upper(char)
			upperNext = false
		else
			str = str .. char
		end
		if char == " " then
			upperNext = true
		end
	end
	return str
end

local function processTrackname(trackname)
	trackname = string.gsub(trackname, ".%w+$", "")
	trackname = trackname:match("[^/|\\]*$")
	return capitalize(trackname)
end

local function updateCurrentTrackCache(track)
	trackScrollStarted = os.clock()
	if track and track ~= "" then
		local displayName = processTrackname(track) or ""
		currentTrackDisplayName = displayName
		currentTrackSwitchKey = "MusicSwitch " .. displayName
	else
		currentTrackDisplayName = ""
		currentTrackSwitchKey = nil
	end
	nextMusicSwitchCheckFrame = 0
end

function S.paintMusicBackground(element, left, bottom, right, top)
	element(left, bottom, right, top, 1, 0, 0, 1, 1, 1, 0, 1)
end

local function drawBackground()
	local flow = WG.FlowUI
	S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, "musicBackground", S.paintMusicBackground,
		UiElement, left, bottom, right, top, flow.vsx, flow.vsy, flow.scale, flow.elementPadding,
		flow.elementCorner, flow.tileSize, flow.tileOpacity, flow.opacity)
	borderPadding = bgpadding
	borderPaddingRight = borderPadding
	if right >= vsx - 0.2 then
		borderPaddingRight = 0
	end
	borderPaddingLeft = borderPadding
	if left <= 0.2 then
		borderPaddingLeft = 0
	end
end

local function drawContent()
	local padding2 = mathFloor(2.5 * widgetScale)
	local button = "playpause"

	if not mouseover and not draggingSlider and playing and volume > 0 and playedTime < totalTime then
		glColor(0.8, 0.8, 0.8, 0.9)
		glTexture(musicTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)
		glTexture(false)

	else
		glColor(0.88, 0.88, 0.88, 0.9)
		if playing then
			glTexture(pauseTex)
		else
			glTexture(playTex)
		end
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)

		button = "next"
		glColor(0.88, 0.88, 0.88, 0.9)
		glTexture(nextTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)

		local sliderWidth = mathFloor((4.5 * widgetScale) + 0.5)
		local lineHeight = mathFloor((1.65 * widgetScale) + 0.5)

		local button = "musicvolumeicon"
		local sliderY = mathFloor(buttons[button][2] + (buttons[button][4] - buttons[button][2]) / 2)
		glColor(0.8, 0.8, 0.8, 0.9)
		glTexture(musicTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)
		glTexture(false)

		button = "musicvolume"
		UiSlider(buttons[button][1], sliderY - lineHeight, buttons[button][3], sliderY + lineHeight)
		UiSliderKnob(buttons[button][5] - (sliderWidth / 2), sliderY, sliderWidth)

		button = "volumeicon"
		glColor(0.8, 0.8, 0.8, 0.9)
		glTexture(volumeTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)
		glTexture(false)

		button = "volume"
		UiSlider(buttons[button][1], sliderY - lineHeight, buttons[button][3], sliderY + lineHeight)
		UiSliderKnob(buttons[button][5] - (sliderWidth / 2), sliderY, sliderWidth)
	end
end

local function drawScrollingTrackName()
	if mouseover or draggingSlider or not playing or volume <= 0 or playedTime >= totalTime then return end
	local textsize = 11 * widgetScale * math.clamp(1 + ((1 - (vsy / 1200)) * 0.4), 1, 1.15)
	local x = buttons.playpause[3] + mathCeil(mathFloor(2.5 * widgetScale) * 1.1)
	local edge = right - 14 * widgetScale
	local overflow = mathMax(0, font:GetTextWidth(currentTrackDisplayName) * textsize - (edge - x))
	local offset = 0
	if overflow > 0 then
		local duration = overflow / (25 * widgetScale)
		local phase = (os.clock() - trackScrollStarted) % (duration * 2 + 3)
		if phase > duration + 3 then offset = overflow - (phase - duration - 3) * 25 * widgetScale
		elseif phase > duration + 1.5 then offset = overflow
		elseif phase > 1.5 then offset = (phase - 1.5) * 25 * widgetScale end
	end
	glColor(1, 1, 1, 1)
	gl.Scissor(mathFloor(x), mathFloor(bottom), mathMax(0, mathFloor(edge - x)), mathFloor(top - bottom))
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0.15, 0.15, 0.15, 0.8)
	font:Print("\255\225\225\225" .. currentTrackDisplayName, x - offset,
		(top + bottom) / 2 - textsize * 0.35, textsize, "no")
	font:End()
	gl.Scissor(false)
	font:SetTextColor(1, 1, 1, 1)
end

local function layoutMusicControls()
	local padding = mathFloor(1.5 * widgetScale) -- button background margin
	local padding2 = mathFloor(2.5 * widgetScale) -- inner icon padding
	local centerY = (top + bottom) / 2
	local buttonBottom, buttonTop = centerY - 11 * widgetScale + padding, centerY + 11 * widgetScale - padding

	buttons.playpause = {
		left + 12 * widgetScale + padding + padding,
		buttonBottom,
		left + (widgetHeight + 12) * widgetScale,
		buttonTop,
	}
	buttons.next = {
		buttons.playpause[3] + padding,
		buttonBottom,
		buttons.playpause[3] + ((widgetHeight * widgetScale) - padding),
		buttonTop,
	}

	buttons.musicvolumeicon = {
		buttons.next[3] + padding + padding,
		buttonBottom,
		buttons.next[3] + (widgetHeight * widgetScale),
		buttonTop,
	}
	--buttons['musicvolumeicon'] = {left+padding+padding, bottom+padding+heightoffset, left+(widgetHeight*widgetScale), top-padding+heightoffset}

	local sliderKnobWidth = mathFloor((4.5 * widgetScale) + 0.5)
	local maxRight = right - 14 * widgetScale - (sliderKnobWidth / 2)
	local fixedWidth = padding * 4 + (widgetHeight * widgetScale)
	local volumeWidth = mathMax(
		mathMin(mathFloor((maxRight - buttons.musicvolumeicon[3] - fixedWidth) / 2), mathFloor(50 * widgetScale)),
		mathFloor(30 * widgetScale)
	)

	buttons.musicvolume = {
		buttons.musicvolumeicon[3] + padding,
		buttonBottom,
		buttons.musicvolumeicon[3] + padding + volumeWidth,
		buttonTop,
	}
	buttons.musicvolume[5] = mathMax(
		buttons.musicvolume[1] + (sliderKnobWidth / 2),
		mathMin(
			buttons.musicvolume[3] - (sliderKnobWidth / 2),
			buttons.musicvolume[1]
				+ (buttons.musicvolume[3] - buttons.musicvolume[1]) * (getVolumePos(maxMusicVolume / 99))
		)
	)

	buttons.volumeicon = {
		buttons.musicvolume[3] + padding * 3,
		buttonBottom,
		buttons.musicvolume[3] + (widgetHeight * widgetScale),
		buttonTop,
	}
	buttons.volume = {
		buttons.volumeicon[3] + padding,
		buttonBottom,
		buttons.volumeicon[3] + padding + volumeWidth,
		buttonTop,
	}
	buttons.volume[5] = mathMax(
		buttons.volume[1] + (sliderKnobWidth / 2),
		mathMin(
			buttons.volume[3] - (sliderKnobWidth / 2),
			buttons.volume[1] + (buttons.volume[3] - buttons.volume[1]) * (getVolumePos(volume / 80))
		)
	)

end

local function updatePosition(force)
	local prevPos = advplayerlistPos
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot and hud.GetHeaderSlot("music")
	if slot then
		advplayerlistPos = { slot[3], slot[2], slot[3], slot[4], slot[5] }
	elseif WG.advplayerlist_api ~= nil then
		advplayerlistPos = WG.advplayerlist_api.GetPosition()
	else
		local scale = (vsy / 880) * (1 + (Spring.GetConfigFloat("ui_scale", 1) - 1) / 1.25)
		advplayerlistPos = { 0, vsx - (220 * scale), 0, vsx, scale }
	end
	left = advplayerlistPos[2]
	bottom = advplayerlistPos[1]
	right = advplayerlistPos[4]
	top = mathCeil(advplayerlistPos[1] + (widgetHeight * advplayerlistPos[5]))
	widgetScale = advplayerlistPos[5]
	if
		(
			prevPos[1] == nil
			or prevPos[1] ~= advplayerlistPos[1]
			or prevPos[2] ~= advplayerlistPos[2]
				or prevPos[4] ~= advplayerlistPos[4]
				or prevPos[5] ~= advplayerlistPos[5]
		) or force
	then
		widget:ViewResize()
	end
end

function widget:Initialize()
	widget._handler:RegisterGlobal("GadgetPlayMusicTrack", __spectator_music_GadgetPlayMusicTrack)
	isChangingTrack = false
	if spGetGameFrame() == 0 and Spring.GetConfigInt("music_loadscreen", 1) == 1 then
		currentTrack = Spring.GetConfigString("music_loadscreen_track", "")
		updateCurrentTrackCache(currentTrack)
	end
	ReloadMusicPlaylists()
	widget:ViewResize()
	--Spring.StopSoundStream() -- only for testing purposes

	WG.music = {}
	---Where the music player panel sits, so a neighbour can stack against it.
	---@return DockedPanelPosition|false position `false` once the widget has shut down.
	WG.music.GetPosition = function()
		if shutdown then
			return false
		end
		updatePosition()
		return { showGUI and top or bottom, left, bottom, right, widgetScale }
	end
	WG.music.GetMusicVolume = function()
		return maxMusicVolume
	end
	WG.music.SetMusicVolume = function(value)
		maxMusicVolume = value
		spSetConfigInt("snd_volmusic", mathMin(99, mathCeil(maxMusicVolume))) -- It took us 2 and half year to realize that the engine is not saving value of a 100 because it's engine default, which is why we're maxing it at 99
		if fadeDirection then
			setMusicVolume(fadeLevel)
		end
		updateDrawing = true
	end
	WG.music.GetShowGui = function()
		return showGUI
	end
	WG.music.SetShowGui = function(value)
		showGUI = value
	end
	WG.music.getTracksConfig = function(value)
		local tracksConfig = {}

		local function sortPlaylist(playlist)
			table.sort(playlist, function(a, b)
				local nameA = processTrackname(a) or ""
				local nameB = processTrackname(b) or ""
				return string.lower(nameA) < string.lower(nameB)
			end)
		end

		local menuTracksSorted = table.copy(menuTracks)
		sortPlaylist(menuTracksSorted)
		for k, v in pairs(menuTracksSorted) do
			if menuTracksSorted[k] and not string.find(menuTracksSorted[k], "/events/") then
				tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.menu"), processTrackname(v), v }
			end
		end

		local loadingTracksSorted = table.copy(loadingTracks)
		sortPlaylist(loadingTracksSorted)
		for k, v in pairs(loadingTracksSorted) do
			if loadingTracksSorted[k] and not string.find(loadingTracksSorted[k], "/events/") then
				tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.loading"), processTrackname(v), v }
			end
		end

		local peaceTracksSorted = table.copy(peaceTracks)
		sortPlaylist(peaceTracksSorted)
		for k, v in pairs(peaceTracksSorted) do
			if peaceTracksSorted[k] and not string.find(peaceTracksSorted[k], "/events/") then
				tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.peace"), processTrackname(v), v }
			end
		end

		local warlowTracksSorted = table.copy(warlowTracks)
		sortPlaylist(warlowTracksSorted)
		for k, v in pairs(warlowTracksSorted) do
			if warlowTracksSorted[k] and not string.find(warlowTracksSorted[k], "/events/") then
				tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.warlow"), processTrackname(v), v }
			end
		end

		local warhighTracksSorted = table.copy(warhighTracks)
		sortPlaylist(warhighTracksSorted)
		for k, v in pairs(warhighTracksSorted) do
			if warhighTracksSorted[k] and not string.find(warhighTracksSorted[k], "/events/") then
				tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.warhigh"), processTrackname(v), v }
			end
		end

		local interludeTracksSorted = table.copy(__spectator_music_interludeTracks)
		sortPlaylist(interludeTracksSorted)
		for k, v in pairs(interludeTracksSorted) do
			if interludeTracksSorted[k] and not string.find(interludeTracksSorted[k], "/events/") then
				tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.interludes"), processTrackname(v), v }
			end
		end

		local raptorTracksSorted = table.copy(__spectator_music_raptorTracks)
		sortPlaylist(raptorTracksSorted)
		for k, v in pairs(raptorTracksSorted) do
			tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.raptors"), processTrackname(v), v }
		end

		local scavTracksSorted = table.copy(__spectator_music_scavTracks)
		sortPlaylist(scavTracksSorted)
		for k, v in pairs(scavTracksSorted) do
			tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.scavengers"), processTrackname(v), v }
		end

		local victoryTracksSorted = table.copy(victoryTracks)
		sortPlaylist(victoryTracksSorted)
		for k, v in pairs(victoryTracksSorted) do
			tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.victory"), processTrackname(v), v }
		end

		local defeatTracksSorted = table.copy(defeatTracks)
		sortPlaylist(defeatTracksSorted)
		for k, v in pairs(defeatTracksSorted) do
			tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.defeat"), processTrackname(v), v }
		end

		local gameoverTracksSorted = table.copy(gameoverTracks)
		sortPlaylist(gameoverTracksSorted)
		for k, v in pairs(gameoverTracksSorted) do
			tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.gameover"), processTrackname(v), v }
		end

		local bonusTracksSorted = table.copy(bonusTracks)
		sortPlaylist(bonusTracksSorted)
		for k, v in pairs(bonusTracksSorted) do
			tracksConfig[#tracksConfig + 1] = { BAR.I18N("ui.music.bonus"), processTrackname(v), v }
		end
		return tracksConfig
	end
	WG.music.playTrack = function(track)
		currentTrack = track
		updateCurrentTrackCache(currentTrack)
		Spring.StopSoundStream()
		Spring.PlaySoundStream(currentTrack, 1)
		playing = true
		spSetConfigInt("music", (playing and 1 or 0))
		local playedTime, totalTime = Spring.GetSoundStreamTime()
		interruptionTime = totalTime + 2
		if fadeDirection then
			setMusicVolume(fadeLevel)
		else
			setMusicVolume(100)
		end
		updateDrawing = true
	end
	WG.music.RefreshSettings = function()
		interruptionEnabled = Spring.GetConfigInt("UseSoundtrackInterruption", 1) == 1
		useSoundtrackFades = Spring.GetConfigInt("UseSoundtrackFades", 1) == 1
	end
	WG.music.RefreshTrackList = function()
		Spring.StopSoundStream()
		ReloadMusicPlaylists()
		playInterlude = false
		__spectator_music_PlayNewTrack()
	end
end

function __spectator_music_GadgetPlayMusicTrack(track)
	if WG.music then
		WG.music.playTrack(track)
	end
end

function widget:Shutdown()
	shutdown = true
	widget._handler:DeregisterGlobal("GadgetPlayMusicTrack")
	Spring.SetConfigInt("music", (playing and 1 or 0))

	if WG.guishader then
		WG.guishader.RemoveDlist("music")
	end
	if WG.tooltip ~= nil then
		WG.tooltip.RemoveTooltip("music")
	end
	for i = 1, #drawlist do
		glDeleteList(drawlist[i])
	end
	if __spectator_music_guishaderList then
		glDeleteList(__spectator_music_guishaderList)
	end
	if __spectator_music_uiBgTex then
		gl.DeleteTexture(__spectator_music_uiBgTex)
		__spectator_music_uiBgTex = nil
	end
	if __spectator_music_uiTex then
		gl.DeleteTexture(__spectator_music_uiTex)
		__spectator_music_uiTex = nil
	end
	WG.music = nil
end

function widget:ViewResize(newX, newY)
	vsx, vsy = spGetViewGeometry()
	ui_opacity = Spring.GetConfigFloat("ui_opacity", 0.7)

	font = WG.fonts.getFont()

	bgpadding = WG.FlowUI.elementPadding
	elementCorner = WG.FlowUI.elementCorner
	RectRound = WG.FlowUI.Draw.RectRound
	UiElement = WG.FlowUI.Draw.Element
	UiButton = WG.FlowUI.Draw.Button
	UiSliderKnob = WG.FlowUI.Draw.SliderKnob
	UiSlider = function(px, py, sx, sy)
		local cs = (sy - py) * 0.25
		local edgeWidth = mathMax(1, mathFloor((sy - py) * 0.1))
		-- faint dark outline edge
		RectRound(
			px - edgeWidth,
			py - edgeWidth,
			sx + edgeWidth,
			sy + edgeWidth,
			cs * 1.5,
			1,
			1,
			1,
			1,
			{ 0, 0, 0, 0.05 }
		)
		-- bottom
		RectRound(px, py, sx, sy, cs, 1, 1, 1, 1, { 1, 1, 1, 0.1 }, { 1, 1, 1, 0 })
		-- top
		RectRound(px, py, sx, sy, cs, 1, 1, 1, 1, { 0.1, 0.1, 0.1, 0.22 }, { 0.9, 0.9, 0.9, 0.22 })
	end

	updateDrawing = true
	if __spectator_music_uiTex then
		gl.DeleteTexture(__spectator_music_uiBgTex)
		__spectator_music_uiBgTex = nil
		gl.DeleteTexture(__spectator_music_uiTex)
		__spectator_music_uiTex = nil
	end
end

local function getSliderValue(button, x)
	local sliderWidth = buttons[button][3] - buttons[button][1]
	local value = (x - buttons[button][1]) / sliderWidth
	if value < 0 then
		value = 0
	end
	if value > 1 then
		value = 1
	end
	return value
end

function widget:MouseMove(x, y)
	if showGUI and draggingSlider ~= nil then
		if draggingSlider == "musicvolume" then
			maxMusicVolume = mathCeil(getVolumeCoef(getSliderValue(draggingSlider, x)) * 99)
			spSetConfigInt("snd_volmusic", mathMin(99, maxMusicVolume)) -- It took us 2 and half year to realize that the engine is not saving value of a 100 because it's engine default, which is why we're maxing it at 99
			if fadeDirection then
				setMusicVolume(fadeLevel)
			end
			updateDrawing = true
		end
		if draggingSlider == "volume" then
			volume = mathCeil(getVolumeCoef(getSliderValue(draggingSlider, x)) * 80)
			spSetConfigInt("snd_volmaster", volume)
			updateDrawing = true
		end
	end
end

local function mouseEvent(x, y, button, release)
	if Spring.IsGUIHidden() then
		return false
	end
	if not showGUI then
		return
	end
	if button == 1 then
		if not release then
			local sliderWidth = (3.3 * widgetScale) -- should be same as in createlist()
			local button = "musicvolume"
			if
				math_isInRect(
					x,
					y,
					buttons[button][1] - sliderWidth,
					buttons[button][2],
					buttons[button][3] + sliderWidth,
					buttons[button][4]
				)
			then
				draggingSlider = button
				maxMusicVolume = mathCeil(getVolumeCoef(getSliderValue(button, x)) * 99)
				spSetConfigInt("snd_volmusic", mathMin(99, maxMusicVolume)) -- It took us 2 and half year to realize that the engine is not saving value of a 100 because it's engine default, which is why we're maxing it at 99
				updateDrawing = true
			end
			button = "volume"
			if
				math_isInRect(
					x,
					y,
					buttons[button][1] - sliderWidth,
					buttons[button][2],
					buttons[button][3] + sliderWidth,
					buttons[button][4]
				)
			then
				draggingSlider = button
				volume = mathCeil(getVolumeCoef(getSliderValue(button, x)) * 80)
				spSetConfigInt("snd_volmaster", volume)
				updateDrawing = true
			end
		end
		if release and draggingSlider ~= nil then
			draggingSlider = nil
		end
		if button == 1 and not release and math_isInRect(x, y, left, bottom, right, top) then
			if
				buttons.playpause ~= nil
				and math_isInRect(
					x,
					y,
					buttons.playpause[1],
					buttons.playpause[2],
					buttons.playpause[3],
					buttons.playpause[4]
				)
			then
				playing = not playing
				spSetConfigInt("music", (playing and 1 or 0))
				Spring.PauseSoundStream()
				updateDrawing = true
			elseif
				buttons.next ~= nil
				and math_isInRect(x, y, buttons.next[1], buttons.next[2], buttons.next[3], buttons.next[4])
			then
				playing = true
				spSetConfigInt("music", (playing and 1 or 0))
				playInterlude = false
				__spectator_music_PlayNewTrack()
			end
			return true
		end
	end

	if mouseover and math_isInRect(x, y, left, bottom, right, top) then
		return true
	end
end

function widget:MousePress(x, y, button)
	return mouseEvent(x, y, button, false)
end

function widget:MouseRelease(x, y, button)
	return mouseEvent(x, y, button, true)
end

local playingInit = false
function widget:Update(dt)
	local frame = spGetGameFrame()
	local _, _, paused = Spring.GetGameSpeed()

	streamTimePollTimer = streamTimePollTimer + dt
	if streamTimePollTimer >= STREAM_TIME_POLL_INTERVAL or mouseover or draggingSlider then
		streamTimePollTimer = 0
		playedTime, totalTime = Spring.GetSoundStreamTime()
	end

	if not playingInit then
		playingInit = true
		if playedTime ~= prevPlayedTime then
			if not playing then
				playing = true
				updateDrawing = true
			end
		else
			if playing then
				playing = false
				updateDrawing = true
			end
		end
	end
	prevPlayedTime = playedTime

	if playing and (paused or frame < 1) then
		if totalTime == 0 then
			playInterlude = false
			__spectator_music_PlayNewTrack(true)
		end
	end
	if paused then
		updateFade()
	end

	if currentTrackSwitchKey and playedTime < 2 and frame >= nextMusicSwitchCheckFrame then
		nextMusicSwitchCheckFrame = frame + 15
		if spGetConfigInt(currentTrackSwitchKey, 1) == 0 then
			__spectator_music_PlayNewTrack()
		end
	end
end

-- the master volume set elsewhere (the options, the volume keys); not what "mute when offscreen" turns it down to
function widget:SettingChanged(key, value)
	if key == "snd_volmaster" and volume ~= value then
		local options = WG.options
		if not (options and options.masterVolumeMuted and options.masterVolumeMuted()) then
			volume = value
			updateDrawing = true
		end
	end
end

local function drawMusicToolbar()
	drawBackground()
	local mx, my = spGetMouseState()
	mouseover = not (WG.topbar and WG.topbar.showingQuit())
		and math_isInRect(mx, my, left, bottom, right, top)
	if updateDrawing then
		layoutMusicControls()
		updateDrawing = false
	end
	if mouseover and totalTime > 0 then
		local progress = math.max(0, math.min(1, playedTime / totalTime))
		glColor(1, 1, 1, 0.12)
		gl.Rect(left + 2 * widgetScale, bottom + 2 * widgetScale,
			left + (right - left - 4 * widgetScale) * progress + 2 * widgetScale, bottom + 4 * widgetScale)
	end
	drawContent()
	drawScrollingTrackName()
	glColor(1, 1, 1, 1)
end

function __spectator_music_PlayNewTrack(paused)
	if isChangingTrack then
		return
	end
	isChangingTrack = true
	lastTrackAttemptTime = spGetTimer()
	streamTimePollTimer = STREAM_TIME_POLL_INTERVAL -- read the new stream's times on the next Update

	if Spring.GetConfigInt("music", 1) ~= 1 then
		isChangingTrack = false
		return
	end
	if (not paused) and spGetGameFrame() > 1 then
		deviceLostSafetyCheck = deviceLostSafetyCheck + 1
	end
	Spring.StopSoundStream()
	fadeOutSkipTrack = false

	if (not gameOver) and spGetGameFrame() > 1 then
		fadeLevel = 0
		fadeDirection = 1
	else
		-- Fade in only when game is in progress
		fadeDirection = nil
	end
	currentTrack = nil
	updateCurrentTrackCache(nil)
	currentTrackList = nil

	if gameOver then
		currentTrackList = gameoverTracks
		currentTrackListString = "gameOver"
		if __spectator_music_gameOverState then
			if __spectator_music_gameOverState == "victory" then
				currentTrackList = victoryTracks
				currentTrackListString = "victory"
			elseif __spectator_music_gameOverState == "defeat" then
				currentTrackList = defeatTracks
				currentTrackListString = "defeat"
			end
		end
		playedGameOverTrack = true
	elseif bossHasSpawned then
		currentTrackList = bossFightTracks
		currentTrackListString = "bossFight"
		playInterlude = false
	elseif warMeter >= warHighLevel then
		if
			#eventWarHighTracks > 0
			and songsSinceEvent
				> mathRandom(math.max(0, 2 - #eventWarHighTracks), math.max(1, 5 - #eventWarHighTracks))
		then
			currentTrackList = eventWarHighTracks
			currentTrackListString = "eventWarHigh"
			songsSinceEvent = 0
			playInterlude = true
		else
			currentTrackList = warhighTracks
			currentTrackListString = "warHigh"
			playInterlude = true
		end
	elseif warMeter >= warLowLevel then
		if #__spectator_music_interludeTracks > 0 and playInterlude then
			currentTrackList = __spectator_music_interludeTracks
			currentTrackListString = "interlude"
			playInterlude = false
		elseif
			#eventWarLowTracks > 0
			and songsSinceEvent
				> mathRandom(math.max(0, 2 - #eventWarLowTracks), math.max(1, 5 - #eventWarLowTracks))
		then
			currentTrackList = eventWarLowTracks
			currentTrackListString = "eventWarLow"
			songsSinceEvent = 0
			if mathRandom() <= 0.25 and playInterlude == false then
				playInterlude = true
			else
				playInterlude = false
			end
		else
			currentTrackList = warlowTracks
			currentTrackListString = "warLow"
			if mathRandom() <= 0.5 and playInterlude == false then
				playInterlude = true
			else
				playInterlude = false
			end
		end
	else
		if #__spectator_music_interludeTracks > 0 and playInterlude then
			currentTrackList = __spectator_music_interludeTracks
			currentTrackListString = "interlude"
			playInterlude = false
		elseif
			#eventPeaceTracks > 0
			and songsSinceEvent > mathRandom(math.max(0, 2 - #eventPeaceTracks), math.max(1, 5 - #eventPeaceTracks))
		then
			currentTrackList = eventPeaceTracks
			currentTrackListString = "eventPeace"
			songsSinceEvent = 0
			if mathRandom() <= 0.375 and playInterlude == false then
				playInterlude = true
			else
				playInterlude = false
			end
		else
			currentTrackList = peaceTracks
			currentTrackListString = "peace"
			if mathRandom() <= 0.75 and playInterlude == false then
				playInterlude = true
			else
				playInterlude = false
			end
		end
	end

	if not currentTrackList then
		isChangingTrack = false
		return
	end

	if #currentTrackList > 0 then
		if currentTrackListString == "peace" then
			currentTrack = currentTrackList[peaceTracksPlayCounter]
			if peaceTracksPlayCounter < #peaceTracks then
				peaceTracksPlayCounter = peaceTracksPlayCounter + 1
			else
				peaceTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "warHigh" then
			currentTrack = currentTrackList[warhighTracksPlayCounter]
			if warhighTracksPlayCounter < #warhighTracks then
				warhighTracksPlayCounter = warhighTracksPlayCounter + 1
			else
				warhighTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "warLow" then
			currentTrack = currentTrackList[warlowTracksPlayCounter]
			if warlowTracksPlayCounter < #warlowTracks then
				warlowTracksPlayCounter = warlowTracksPlayCounter + 1
			else
				warlowTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "interlude" then
			currentTrack = currentTrackList[interludeTracksPlayCounter]
			if interludeTracksPlayCounter < #__spectator_music_interludeTracks then
				interludeTracksPlayCounter = interludeTracksPlayCounter + 1
			else
				interludeTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "bossFight" then
			currentTrack = currentTrackList[bossFightTracksPlayCounter]
			if bossFightTracksPlayCounter < #bossFightTracks then
				bossFightTracksPlayCounter = bossFightTracksPlayCounter + 1
			else
				bossFightTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "eventPeace" then
			currentTrack = currentTrackList[eventPeaceTracksPlayCounter]
			if eventPeaceTracksPlayCounter < #eventPeaceTracks then
				eventPeaceTracksPlayCounter = eventPeaceTracksPlayCounter + 1
			else
				eventPeaceTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "eventWarLow" then
			currentTrack = currentTrackList[eventWarLowTracksPlayCounter]
			if eventWarLowTracksPlayCounter < #eventWarLowTracks then
				eventWarLowTracksPlayCounter = eventWarLowTracksPlayCounter + 1
			else
				eventWarLowTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "eventWarHigh" then
			currentTrack = currentTrackList[eventWarHighTracksPlayCounter]
			if eventWarHighTracksPlayCounter < #eventWarHighTracks then
				eventWarHighTracksPlayCounter = eventWarHighTracksPlayCounter + 1
			else
				eventWarHighTracksPlayCounter = 1
			end
		end
		if currentTrackListString == "gameOver" then
			currentTrack = currentTrackList[gameoverTracksPlayCounter]
		end
		if currentTrackListString == "victory" then
			currentTrack = currentTrackList[victoryTracksPlayCounter]
		end
		if currentTrackListString == "defeat" then
			currentTrack = currentTrackList[defeatTracksPlayCounter]
		end
	elseif #currentTrackList == 0 then
		return
	end

	if currentTrack then
		updateCurrentTrackCache(currentTrack)
		Spring.PlaySoundStream(currentTrack, 1)
		playing = true

		if string.find(currentTrackListString, "event") then
			interruptionTime = 999999
		else
			interruptionTime = mathRandom(interruptionMinimumTime, interruptionMaximumTime)
			songsSinceEvent = songsSinceEvent + 1
		end

		if fadeDirection then
			setMusicVolume(fadeLevel)
		else
			setMusicVolume(100)
		end
	end

	updateDrawing = true
	isChangingTrack = false
end

function widget:UnitDamaged(unitID, unitDefID, _, damage)
	if damage > 1 then
		warMeterResetTimer = 0
		local curHealth, maxHealth = Spring.GetUnitHealth(unitID)
		if maxHealth and damage > maxHealth then
			warMeter = mathCeil(warMeter + maxHealth)
		else
			warMeter = mathCeil(warMeter + damage)
		end
	end
end

function widget:GameProgress(n)
	-- happens every 150 frames
	serverFrame = n
end

function widget:GameFrame(n)
	gameFrame = n
	if n % 1800 == 0 then
		deviceLostSafetyCheck = 0
	end

	updateFade()

	if gameOver and not playedGameOverTrack then
		getFadeSpeed = getFastFadeSpeed
		fadeOutSkipTrack = true
		fadeDirection = -5
	end

	if warMeter > 0 then
		if n % 30 == 15 then
			warMeter = mathFloor(warMeter - (warMeter * 0.04))
			if warMeter > warHighLevel * 3 then
				warMeter = warHighLevel * 3
			end
			warMeterResetTimer = warMeterResetTimer + 1
			if warMeterResetTimer > warMeterResetTime then
				warMeter = 0
			end
		end
	end

	if n % 30 == 15 then
		if isRaptors then
			local raptorQueenAnger = spGetGameRulesParam("raptorQueenAnger") or 0
			if raptorQueenAnger > 60 and warMeter < warHighLevel + 1 then
				warMeter = warHighLevel + 1
			elseif raptorQueenAnger > 20 and warMeter < warLowLevel + 1 then
				warMeter = warLowLevel + 1
			end
		elseif isScavengers then
			local scavBossAnger = spGetGameRulesParam("scavBossAnger") or 0
			if scavBossAnger > 60 and warMeter < warHighLevel + 1 then
				warMeter = warHighLevel + 1
			elseif scavBossAnger > 20 and warMeter < warLowLevel + 1 then
				warMeter = warLowLevel + 1
			end
		end

		local bossFightStarted = spGetGameRulesParam("BossFightStarted") or 0
		if bossFightStarted == 1 then
			bossHasSpawned = true
		else
			bossHasSpawned = false
		end
		if deviceLostSafetyCheck >= 3 then
			return
		end

		if not __spectator_music_appliedSpectatorThresholds and spGetSpectatingState() == true then
			applySpectatorThresholds()
		end

		local musicVolume = getMusicVolume()

		if not gameOver then
			if playedTime > 0 and totalTime > 0 then -- music is playing
				if not fadeDirection then
					spSetSoundStreamVolume(musicVolume)
					if
						(bossHasSpawned and currentTrackListString ~= "bossFight")
						or ((not bossHasSpawned) and currentTrackListString == "bossFight")
					then
						fadeDirection = -2
						fadeOutSkipTrack = true
					elseif
						(interruptionEnabled and (playedTime >= interruptionTime) and gameFrame >= serverFrame - 300)
						and (
							(currentTrackListString == "intro" and n > 90)
							or (currentTrackListString == "peace" and warMeter > (warHighLevel + warLowLevel) * 0.5) -- Peace in battle times, let's play some WarLow music at half of WarHigh threshold
							or (currentTrackListString == "warLow" and warMeter > warHighLevel * 2) -- WarLow music is playing but battle intensity is very high, Let's switch to WarHigh at double of WarHigh threshold
							or (currentTrackListString == "warHigh" and warMeter <= warLowLevel * 0.5) -- WarHigh music is playing, but it has been quite peaceful recently. Let's switch to peace music at 50% of WarLow threshold
							or (currentTrackListString == "warLow" and warMeter <= warLowLevel * 0.25) -- WarLow music is playing, but it has been quite peaceful recently. Let's switch to peace music at 25% of WarLow threshold
							or (currentTrackListString == "interlude" and warMeter > warHighLevel * 1.05)
						)
					then -- Interlude is playing but we're hitting WarHigh levels. Let's switch to WarHigh
						fadeDirection = -2
						fadeOutSkipTrack = true
					elseif playedTime >= totalTime - 12 and useSoundtrackFades then
						fadeDirection = -1
					end
				end
			elseif
				totalTime == 0
				and (spDiffTimers(spGetTimer(), lastTrackAttemptTime) > 2.0)
				and (not fadeDirection or not useSoundtrackFades)
			then -- there's no music and not mid-transition (or fades are disabled)
				__spectator_music_PlayNewTrack()
			end
		end
	end
end

function widget:GameOver(winningAllyTeams)
	gameOver = true
	if __spectator_music_victoryConditionAllyID ~= 999 then
		__spectator_music_gameOverState = "defeat"
		for i = 1, #winningAllyTeams do
			if winningAllyTeams[i] == __spectator_music_victoryConditionAllyID then
				__spectator_music_gameOverState = "victory"
			end
		end
	else
		__spectator_music_gameOverState = "neutral"
	end

	if (not winningAllyTeams) or (winningAllyTeams and #winningAllyTeams == 0) then
		__spectator_music_gameOverState = "neutral"
	end
end

function widget:GetConfigData(data)
	return {
		curTrack = currentTrack,
		showGUI = showGUI,
	}
end

function widget:SetConfigData(data)
	if spGetGameFrame() > 0 then
		if data.curTrack ~= nil then
			currentTrack = data.curTrack
			updateCurrentTrackCache(currentTrack)
		end
	end
	if data.showGUI ~= nil then
		showGUI = data.showGUI
	end
end

--function widget:UnitCreated(_, _, _, builderID)
--end

--function widget:UnitFinished()
--end

--function widget:UnitDestroyed(unitID, unitDefID, unitTeam, attackerID, attackerDefID, attackerTeam, weaponDefID)
--end

local musicWindow = {}
local nativeMusic = { initialize = widget.Initialize, press = widget.MousePress,
	move = widget.MouseMove, release = widget.MouseRelease, get = widget.GetConfigData, set = widget.SetConfigData,
	shutdown = widget.Shutdown }

updatePosition = function()
	local width, height = Spring.GetViewGeometry()
	local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
	if not musicWindow.x then
		local area = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		musicWindow.width = area and (area[3] - area[1]) / scale or 240
		musicWindow.x = (area and area[1] or width - musicWindow.width * scale) / width
		musicWindow.y = ((area and area[2] or height) - 4 * scale) / height
	end
	local w = math.min(width, math.max(210, musicWindow.width) * scale)
	local h = math.min(height, (musicWindow.height or 26) * scale)
	local size = S.scaledFontSize(w / scale, h / scale, 280, 26, 11)
	scale = math.min(scale * size / 11, w / 210, h / 22)
	local x = math.max(0, math.min(musicWindow.x * width, width - w))
	local y = math.max(h, math.min(musicWindow.y * height, height))
	local dx, dy = S.minimapOffset(x, y - h, x + w, y, width, height)
	if not dx then return false end
	x, y = x + dx, y + dy
	local changed = left ~= x or right ~= x + w or top ~= y or bottom ~= y - h or widgetScale ~= scale
	left, right, top, bottom, widgetScale = x, x + w, y, y - h, scale
	if changed then updateDrawing = true end
	return true
end

local function musicPosition()
	if not updatePosition() then return end
	return { top, left, bottom, right, widgetScale }
end

function widget:Initialize()
	WG.scouterMusicWindow = { GetPosition = musicPosition }
	nativeMusic.initialize(self)
end

function widget:IsAbove(x, y)
	if not updatePosition() then return false end
	return showGUI and x >= left and x <= right and y >= bottom and y <= top
end

function widget:GetTooltip(x, y)
	if S.cornerDirection(x, y, left, bottom, right, widgetScale) then return "Drag to resize music" end
	return x <= left + 12 * widgetScale and "Drag to move music" or "Hover for audio controls. Right-drag to move music."
end

function widget:DrawScreen()
	if not updatePosition() then return end
	if not showGUI then return end
	drawMusicToolbar()
	S.recordWindow(self, left, bottom, right, top)
	S.drawCornerGrips(left, bottom, right, widgetScale)
	gl.Texture(false); gl.Color(0.65, 0.67, 0.7, 0.8)
	for i = 1, 3 do
		gl.Rect(left + 3 * widgetScale, (bottom + top) / 2 + (i * 3 - 6) * widgetScale,
			left + 9 * widgetScale, (bottom + top) / 2 + (i * 3 - 5) * widgetScale)
		
	end
	gl.Color(1, 1, 1, 1)
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then return false end
	if button == 1 and S.cornerDirection(x, y, left, bottom, right, widgetScale) then
		local width, height = Spring.GetViewGeometry()
		local baseScale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
		musicWindow.resize = S.beginCornerResize(x, y, left, bottom, right, baseScale, width, (top - bottom) / baseScale)
		musicWindow.x, musicWindow.y = left / width, top / height
		return true
	end
	if updateDrawing then layoutMusicControls(); updateDrawing = false end
	if button == 3 or (button == 1 and (x <= left + 12 * widgetScale or x >= buttons.volume[3] + 4 * widgetScale)) then
		musicWindow.dragX, musicWindow.dragY = x - left, y - top
		return true
	end
	return nativeMusic.press(self, x, y, button)
end

function widget:MouseMove(x, y)
	if musicWindow.resize then
		local start = musicWindow.resize
		local width = Spring.GetViewGeometry()
		musicWindow.width, musicWindow.height = S.cornerResize(start, x, y, 210, 22, 280, 26, 11)
		musicWindow.x = S.cornerAnchor(start, musicWindow.width, width)
		updatePosition()
		return true
	end
	if musicWindow.dragX then
		local width, height = Spring.GetViewGeometry()
		musicWindow.x, musicWindow.y = S.snapWindow(self, x - musicWindow.dragX, y - musicWindow.dragY, width, height)
		updatePosition()
	else return nativeMusic.move(self, x, y) end
end

function widget:MouseRelease(x, y, button)
	if musicWindow.resize then musicWindow.resize = nil; return true end
	if musicWindow.dragX then musicWindow.dragX, musicWindow.dragY = nil, nil; return true end
	return nativeMusic.release(self, x, y, button)
end

function widget:GetConfigData()
	local config = nativeMusic.get(self)
	config.scouterWindow = { x = musicWindow.x, y = musicWindow.y, width = musicWindow.width, height = musicWindow.height }
	return config
end

function widget:SetConfigData(config)
	nativeMusic.set(self, config)
	local saved = config.scouterWindow
	if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
		musicWindow.x, musicWindow.y, musicWindow.width = saved.x, saved.y, math.max(210, tonumber(saved.width) or 240)
		musicWindow.height = math.max(22, tonumber(saved.height) or 26)
	end
end

function widget:Shutdown()
	WG.scouterMusicWindow = nil
	return nativeMusic.shutdown(self)
end

return widget
end

S.privateGlobals.camera = { "__spectator_camera__", "__spectator_camera_buttonHovered", "__spectator_camera_uiTex", "__spectator_camera_uiTexLeftExtra", "__spectator_camera_uiTexTopExtra", "__spectator_camera_updateDrawing" }
S.clearGlobals.camera = function()
	__spectator_camera__ = nil
	__spectator_camera_buttonHovered = nil
	__spectator_camera_uiTex = nil
	__spectator_camera_uiTexLeftExtra = nil
	__spectator_camera_uiTexTopExtra = nil
	__spectator_camera_updateDrawing = nil
end

-- Bundled BAR component: camera_player_tv.lua
S.factories.camera = function(widget)

function widget:GetInfo()
	return {
		name = "Player-TV",
		desc = "Automatically tracks players camera, (shows player-switch countdown on top of the playerlist)",
		author = "Floris",
		date = "January 2018",
		license = "GNU GPL, v2 or later",
		layer = -2,
		enabled = true,
	}
end

-- Localized functions for performance
local mathFloor = math.floor
local mathRandom = math.random
local tableSort = table.sort

-- Localized Spring API for performance
local spGetGameFrame = Spring.GetGameFrame
local spGetMyTeamID = Spring.GetLocalTeamID
local spGetMouseState = Spring.GetMouseState
local spGetViewGeometry = Spring.GetViewGeometry
local spGetSpectatingState = Spring.GetSpectatingState
local spGetPlayerList = Spring.GetPlayerList
local spGetTeamInfo = Spring.GetTeamInfo

--[[ Commands
	/playerview #playerID		(playerID is optional)
	/playertv #playerID			(playerID is optional)
	/playercamera
]]
--

local displayPlayername = true
local alwaysDisplayName = true
local playerChangeDelay = 40
local widgetHeight = 22

local parentPos = {}
local drawlistsCountdown = {}
local drawlistsPlayername = {}
local fontSize = 12 -- countdown font
local top, left, bottom, right = 0, 0, 0, 0
local rejoining = false
local initGameframe = spGetGameFrame()
local prevOrderID = 1

local currentTrackedPlayer
local playersTS = {}
local nextTrackingPlayerChange = os.clock() - 200

local tsOrderedPlayers = {}

local teamList = Spring.GetTeamList()
local isSpec, fullview = spGetSpectatingState()
local myTeamID = spGetMyTeamID()
local myTeamPlayerID = select(2, Spring.GetTeamInfo(myTeamID))
local vsx, vsy = spGetViewGeometry()
local widgetScale = (0.7 + (vsx * vsy / 5000000))

local toggled = false
local toggled2 = not fullview
local drawlist = {}
local desiredLosmodeChanged = 0
local showTrackingButtons = true
local playerStateDirty = false
local playerNameDrawlistsDirty = false

local math_isInRect = math.isInRect

local playersList = spGetPlayerList()
local spGetTeamColor = Spring.GetTeamColor
local spGetPlayerInfo = Spring.GetPlayerInfo

local ColorIsDark = BAR.Utilities.Color.ColorIsDark

local aiTeams = {}
local teamColorKeys = {}
for i = 1, #teamList do
	local r, g, b, __spectator_camera__ = spGetTeamColor(teamList[i])
	teamColorKeys[teamList[i]] = r .. "_" .. g .. "_" .. b
	local __spectator_camera__, __spectator_camera__, __spectator_camera__, isAiTeam = Spring.GetTeamInfo(teamList[i], false)
	if isAiTeam then
		aiTeams[teamList[i]] = true
	end
end

local font, font2, lockPlayerID, prevLockPlayerID, toggleButton, toggleButton2, toggleButton3, backgroundGuishader, showBackgroundGuishader, scheduledSpecFullView, desiredLosmode
local RectRound, elementCorner, bgpadding
local guishaderWasActive = false

local anonymousMode = Spring.GetModOptions().teamcolors_anonymous_mode
local anonymousTeamColor = {
	Spring.GetConfigInt("anonymousColorR", 255) / 255,
	Spring.GetConfigInt("anonymousColorG", 0) / 255,
	Spring.GetConfigInt("anonymousColorB", 0) / 255,
}

local function comparePlayerTs(a, b)
	return a[1] > b[1]
end

local function tsOrderPlayers()
	local prevCount = #tsOrderedPlayers
	local count = 0
	for i = 1, #playersList do
		local playerID = playersList[i]
		local playerTs = playersTS[playerID]
		if playerTs then
			local __spectator_camera__, __spectator_camera__, spec, __spectator_camera__ = spGetPlayerInfo(playerID, false)
			if not spec then
				count = count + 1
				local orderedPlayer = tsOrderedPlayers[count]
				if orderedPlayer then
					orderedPlayer[1] = playerTs
					orderedPlayer[2] = playerID
				else
					tsOrderedPlayers[count] = { playerTs, playerID }
				end
			end
		end
	end
	for i = count + 1, prevCount do
		tsOrderedPlayers[i] = nil
	end
	tableSort(tsOrderedPlayers, comparePlayerTs)
end

local function updateTrackingButtonAvailability()
	local humanPlayers = 0
	playersList = spGetPlayerList()
	for i = 1, #playersList do
		local playerID = playersList[i]
		local __spectator_camera__, __spectator_camera__, spec, team = spGetPlayerInfo(playerID, false)
		if not spec then
			local isDestroyable, isDead = select(3, spGetTeamInfo(team, false))
			if not isDestroyable and not isDead then
				humanPlayers = humanPlayers + 1
			end
		end
	end
	showTrackingButtons = humanPlayers > 0
	return humanPlayers
end

local function refreshPlayerState()
	local prevTeamID = myTeamID
	local prevTeamPlayerID = myTeamPlayerID
	local prevIsSpec = isSpec
	local prevFullview = fullview
	myTeamID = spGetMyTeamID()
	myTeamPlayerID = select(2, spGetTeamInfo(myTeamID))
	isSpec, fullview = spGetSpectatingState()
	if
		prevTeamID ~= myTeamID
		or prevTeamPlayerID ~= myTeamPlayerID
		or prevIsSpec ~= isSpec
		or prevFullview ~= fullview
	then
		__spectator_camera_updateDrawing = true
		playerNameDrawlistsDirty = true
	end
	local prevShowTrackingButtons = showTrackingButtons
	updateTrackingButtonAvailability()
	if prevShowTrackingButtons ~= showTrackingButtons then
		if not showTrackingButtons then
			toggled = false
			lockPlayerID = nil
			prevLockPlayerID = nil
		end
		__spectator_camera_updateDrawing = true
	end
	tsOrderPlayers()
end

local function clearPlayernameDrawlists()
	local cleared = false
	for name, playernameDrawlist in pairs(drawlistsPlayername) do
		gl.DeleteList(playernameDrawlist)
		drawlistsPlayername[name] = nil
		cleared = true
	end
	return cleared
end

local function GetSkill(playerID)
	local customtable = select(11, spGetPlayerInfo(playerID)) -- player custom table
	local tsMu = customtable.skill
	return tsMu and tonumber(tsMu:match("-?%d+%.?%d*")) or 0
end

local function SelectTrackingPlayer(playerID)
	local newTrackedPlayer
	local active = false
	local spec = false
	if playerID then
		__spectator_camera__, active, spec = spGetPlayerInfo(playerID, false)
	end

	if playerID and not spec and active then
		newTrackedPlayer = playerID
	else
		local highestTs = 0
		for __spectator_camera__, playerID in ipairs(playersList) do
			local __spectator_camera__, active, spec = spGetPlayerInfo(playerID, false)
			if not spec and active then
				if playersTS[playerID] ~= nil and playersTS[playerID] > highestTs + mathRandom(-10, 10) then
					highestTs = playersTS[playerID]
					newTrackedPlayer = playerID
				end
			end
		end
	end

	if newTrackedPlayer ~= nil and newTrackedPlayer ~= currentTrackedPlayer then
		currentTrackedPlayer = newTrackedPlayer

		if WG.lockcamera ~= nil and WG.lockcamera.SetPlayerID ~= nil then
			WG.lockcamera.SetPlayerID(currentTrackedPlayer)
		end
	end
end

local function createCountdownLists()
	for i = 1, #drawlistsCountdown do
		gl.DeleteList(drawlistsCountdown[i])
	end
	drawlistsCountdown = {}
	local i = 0
	local rightPadding = 10 * widgetScale
	while i < playerChangeDelay do
		drawlistsCountdown[i] = gl.CreateList(function()
			font:Begin()
			font:SetOutlineColor(0.15, 0.15, 0.15, 1)
			font:SetTextColor(0, 0, 0, 0.6)
			font:Print(
				i,
				right - rightPadding - (0.7 * widgetScale),
				bottom + (widgetHeight * 1.2 * widgetScale),
				fontSize * widgetScale,
				"rn"
			)
			font:Print(
				i,
				right - rightPadding + (0.7 * widgetScale),
				bottom + (widgetHeight * 1.2 * widgetScale),
				fontSize * widgetScale,
				"rn"
			)
			font:SetTextColor(0.88, 0.88, 0.88, 1)
			font:Print(
				i,
				right - rightPadding,
				bottom + (widgetHeight * 1.22 * widgetScale),
				fontSize * widgetScale,
				"rn"
			)
			font:End()
		end)
		i = i + 1
	end
end

local function updatePosition()
	local prevPos = parentPos
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot and hud.GetHeaderSlot("camera")
	if slot then
		parentPos = slot
	elseif WG.displayinfo ~= nil then
		parentPos = WG.displayinfo.GetPosition() -- returns {top,left,bottom,right,widgetScale}
	elseif WG.unittotals ~= nil then
		parentPos = WG.unittotals.GetPosition() -- returns {top,left,bottom,right,widgetScale}
	elseif WG.music ~= nil then
		parentPos = WG.music.GetPosition() -- returns {top,left,bottom,right,widgetScale}
	elseif WG.advplayerlist_api ~= nil then
		parentPos = WG.advplayerlist_api.GetPosition() -- returns {top,left,bottom,right,widgetScale}
	else
		local scale = (vsy / 880) * (1 + (Spring.GetConfigFloat("ui_scale", 1) - 1) / 1.25)
		parentPos = { 0, vsx - (220 * scale), 0, vsx, scale }
	end
	if parentPos[5] ~= nil then
		left = parentPos[2]
		bottom = slot and slot[3] or parentPos[1]
		right = parentPos[4]
		top = slot and slot[1] or parentPos[1] + mathFloor(widgetHeight * parentPos[5])
		widgetScale = parentPos[5]
		if
			prevPos[1] == nil
			or prevPos[1] ~= parentPos[1]
			or prevPos[2] ~= parentPos[2]
			or prevPos[4] ~= parentPos[4]
			or prevPos[5] ~= parentPos[5]
		then
			widget:ViewResize()
		end
	end
end

function widget:GameStart()
	isSpec, fullview = spGetSpectatingState()
	nextTrackingPlayerChange = os.clock() - 0.3
	tsOrderPlayers()
	if isSpec and not rejoining and toggled then
		SelectTrackingPlayer()
	end
	if isSpec or lockPlayerID then
		__spectator_camera_updateDrawing = true
	end
end

function widget:PlayerChanged(playerID)
	playerStateDirty = true
	if playerID == myTeamPlayerID then
		playerNameDrawlistsDirty = true
	end
	if not rejoining then
		if playerID == currentTrackedPlayer then
			SelectTrackingPlayer()
			__spectator_camera_updateDrawing = true
		end
	end
end

local function switchPlayerCam()
	nextTrackingPlayerChange = os.clock() + playerChangeDelay
	local tsOrderedPlayerCount = #tsOrderedPlayers
	local scope = 1 + mathFloor(1 + tsOrderedPlayerCount / 1.33)
	if tsOrderedPlayerCount <= 2 then
		scope = 2
	elseif tsOrderedPlayerCount <= 6 then
		scope = 1 + mathFloor(1 + tsOrderedPlayerCount / 1.15)
	elseif tsOrderedPlayerCount <= 10 then
		scope = 1 + mathFloor(1 + tsOrderedPlayerCount / 1.22)
	end
	local orderID = mathRandom(1, scope)

	local r = mathRandom()
	orderID = 1 + mathFloor((r * (r * r)) * scope)
	if orderID == prevOrderID then
		-- prevent same player POV again
		orderID = orderID - 1
		if orderID < 1 then
			orderID = 2
		end
	end
	prevOrderID = orderID
	if tsOrderedPlayers[orderID] then
		SelectTrackingPlayer(tsOrderedPlayers[orderID][2])
	end
end

local sec = 0.5
local posCheckTimer = 0
function widget:Update(dt)
	if playerStateDirty then
		playerStateDirty = false
		refreshPlayerState()
	end
	if playerNameDrawlistsDirty then
		playerNameDrawlistsDirty = false
		if clearPlayernameDrawlists() then
			__spectator_camera_updateDrawing = true
		end
	end

	sec = sec + dt
	if sec > 1 then
		sec = 0

		-- check if team colors have changed
		local detectedChanges = false
		for i = 1, #teamList do
			local r, g, b, __spectator_camera__ = spGetTeamColor(teamList[i])
			if teamColorKeys[teamList[i]] ~= r .. "_" .. g .. "_" .. b then
				teamColorKeys[teamList[i]] = r .. "_" .. g .. "_" .. b
				detectedChanges = true
			end
		end
		if detectedChanges then
			widget:ViewResize()
		end
	end

	-- throttle position updates and guishader check
	posCheckTimer = posCheckTimer + dt
	if posCheckTimer > 0.05 then
		posCheckTimer = 0
		local currentTeamID = spGetMyTeamID()
		if currentTeamID ~= myTeamID then
			myTeamID = currentTeamID
			myTeamPlayerID = select(2, spGetTeamInfo(myTeamID))
			__spectator_camera_updateDrawing = true
		end
		updatePosition()

		-- detect guishader toggle: force refresh when it comes back on
		local guishaderActive = WG.guishader ~= nil
		if guishaderActive and not guishaderWasActive then
			showBackgroundGuishader = nil
			__spectator_camera_updateDrawing = true
		end
		guishaderWasActive = guishaderActive
	end

	-- non-spectator early exit: no buttons or tracking logic needed
	if not isSpec and not lockPlayerID then
		return
	end

	if scheduledSpecFullView ~= nil then
		-- this is needed else the minimap/world doesn't update properly
		Spring.SendCommands("specfullview")
		scheduledSpecFullView = scheduledSpecFullView - 1
		if scheduledSpecFullView == 0 then
			scheduledSpecFullView = nil
		end
	end
	if desiredLosmodeChanged + 0.3 > os.clock() then
		if desiredLosmode ~= Spring.GetMapDrawMode() then
			-- this is needed else the minimap/world doesn't update properly
			Spring.SendCommands("togglelos")
		end
	end

	local prevRejoining = rejoining
	if WG.rejoin then
		rejoining = WG.rejoin.showingRejoining()
	end
	if isSpec and toggled and spGetGameFrame() % 30 == 5 then
		if rejoining and prevRejoining ~= rejoining then
			SelectTrackingPlayer()
		elseif rejoining and WG.lockcamera and WG.lockcamera.GetPlayerID() ~= nil then
			WG.lockcamera.SetPlayerID()
			nextTrackingPlayerChange = 0
		end

		if currentTrackedPlayer ~= nil and not rejoining then
			local __spectator_camera__, active, spec = spGetPlayerInfo(currentTrackedPlayer, false)
			if not active or spec then
				SelectTrackingPlayer()
			end
		end
	end
	if not toggled2 and not fullview then
		toggled2 = true
		__spectator_camera_updateDrawing = true
	elseif toggled2 and fullview then
		toggled2 = false
		__spectator_camera_updateDrawing = true
	end

	local mx, my = spGetMouseState()
	local prevButtonHovered = __spectator_camera_buttonHovered
	__spectator_camera_buttonHovered = nil
	if math_isInRect(mx, my, left, bottom, right, top) then
		if
			showTrackingButtons
			and not aiTeams[myTeamID]
			and (isSpec or lockPlayerID)
			and toggleButton ~= nil
			and drawlist[2]
			and math_isInRect(mx, my, toggleButton[1], toggleButton[2], toggleButton[3], toggleButton[4])
		then
			__spectator_camera_buttonHovered = 1
		end
		if
			isSpec
			and toggleButton2 ~= nil
			and drawlist[3]
			and math_isInRect(mx, my, toggleButton2[1], toggleButton2[2], toggleButton2[3], toggleButton2[4])
		then
			__spectator_camera_buttonHovered = 2
		end
		if
			(isSpec and not lockPlayerID)
			and not toggled
			and toggleButton3 ~= nil
			and drawlist[4]
			and math_isInRect(mx, my, toggleButton3[1], toggleButton3[2], toggleButton3[3], toggleButton3[4])
		then
			__spectator_camera_buttonHovered = 3
		end
	end
	if
		(__spectator_camera_buttonHovered and __spectator_camera_buttonHovered ~= prevButtonHovered)
		or (prevButtonHovered and prevButtonHovered ~= __spectator_camera_buttonHovered)
	then
		__spectator_camera_updateDrawing = true
	end

	if (isSpec or lockPlayerID) and not rejoining then
		if WG.tooltip and not toggled and not lockPlayerID then
			if __spectator_camera_buttonHovered and __spectator_camera_buttonHovered == 1 and not aiTeams[myTeamID] then
				Spring.SetMouseCursor("cursornormal")
				WG.tooltip.ShowTooltip("playertv", BAR.I18N("ui.playerTV.tooltip"))
			end
			if __spectator_camera_buttonHovered and __spectator_camera_buttonHovered == 2 then
				Spring.SetMouseCursor("cursornormal")
				WG.tooltip.ShowTooltip("playertv", BAR.I18N("ui.playerTV.playerViewTooltip"))
			end
			if __spectator_camera_buttonHovered and __spectator_camera_buttonHovered == 3 then
				Spring.SetMouseCursor("cursornormal")
				WG.tooltip.ShowTooltip("playertv", BAR.I18N("ui.playerTV.playerCameraTooltip"))
			end
		end

		-- Player TV: switch player
		if toggled and os.clock() > nextTrackingPlayerChange and spGetGameFrame() > initGameframe + 70 then
			switchPlayerCam()
		end
	end
end

function S.paintCameraButton(button, buttonFont, l, b, r, t, label, active, ready, scale, maxSize)
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	button(l, b, r, t)
	if active or ready then
		gl.Color(active and 0.62 or 0.06, active and 0.09 or 0.48, 0.10, 0.75)
		gl.Rect(l + scale, b + scale, r - scale, t - scale)
	end
	local size = math.min(maxSize, (r - l - 4 * scale) / math.max(1, buttonFont:GetTextWidth(label)))
	gl.Color(1, 1, 1, 1)
	buttonFont:Begin()
	buttonFont:SetTextColor(1, 1, 1, 1)
	buttonFont:SetOutlineColor(0, 0, 0, 1)
	buttonFont:Print(label, (l + r) / 2, (t + b) / 2 - size * 0.33, size, "oc")
	buttonFont:End()
end

local function toolbarCameraButton(key, bounds, label, active, ready, scale)
	local l, b, r, t = unpack(bounds)
	local flow = WG.FlowUI
	S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, key, S.paintCameraButton,
		flow.Draw.Button, font, l, b, r, t, label, active, ready, scale, S.headerTextSize(scale, 10) * scale,
		flow.vsx, flow.vsy, flow.scale, flow.buttonPadding, flow.elementCorner, flow.opacity)
end

local function toolbarCameraBounds()
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot("camera")
	toggleButton, toggleButton2, toggleButton3 = nil, nil, nil
	if not slot or not isSpec then return end
	if WG.lockcamera and (not lockPlayerID or nextTrackingPlayerChange < os.clock()) then
		lockPlayerID = WG.lockcamera.GetPlayerID()
	end
	local t, l, b, r, scale = unpack(slot)
	local showTV = showTrackingButtons and not aiTeams[myTeamID]
	local showCamera = showTV and not toggled and not lockPlayerID
	if showTV then toggleButton = { r - 56 * scale, b, r, t }; r = r - 60 * scale end
	if showCamera then toggleButton3 = { r - 94 * scale, b, r, t }; r = r - 98 * scale end
	toggleButton2 = { math.max(l, r - 86 * scale), b, r, t }
	return scale
end

function widget:DrawScreen()
	local scale = toolbarCameraBounds()
	if not scale then return end
	toolbarCameraButton("playerView", toggleButton2, BAR.I18N(toggled2 and "ui.playerTV.globalView" or "ui.playerTV.playerView"), toggled2, false, scale)
	if toggleButton3 then
		toolbarCameraButton("playerCamera", toggleButton3, BAR.I18N("ui.playerTV.playerCamera"), false, false, scale)
	end
	if toggleButton then
		local active = toggled or lockPlayerID
		local label = not active and "ui.playerTV.playerTV"
			or (nextTrackingPlayerChange - os.clock() > -1 and "ui.playerTV.cancelPlayerTV" or "ui.playerTV.cancelCamera")
		toolbarCameraButton("playerTV", toggleButton, BAR.I18N(label), not not active, not active, scale)
	end
end

local function togglePlayerTV(state)
	if not showTrackingButtons or aiTeams[myTeamID] then
		toggled = false
		__spectator_camera_updateDrawing = true
		return
	end
	prevOrderID = nil
	currentTrackedPlayer = nil
	if (state ~= nil and not state) or toggled or lockPlayerID then
		toggled = false
		toggled2 = false
		if WG.lockcamera then
			WG.lockcamera.SetPlayerID()
		end
		nextTrackingPlayerChange = 0
		lockPlayerID = nil
		prevLockPlayerID = nil
		__spectator_camera_updateDrawing = true
	elseif not rejoining then
		toggled = true
		toggled2 = true
		if WG.lockcamera and WG.lockcamera.SetLosMode then
			WG.lockcamera.SetLosMode("los")
		end
		switchPlayerCam()
		__spectator_camera_updateDrawing = true
	end
end

local function togglePlayerCamera()
	prevOrderID = nil
	currentTrackedPlayer = nil
	toggled2 = true
	if WG.lockcamera then
		WG.lockcamera.SetPlayerID(myTeamPlayerID)
	end
	prevLockPlayerID = nil
	lockPlayerID = nil
	__spectator_camera_updateDrawing = true
end

local function togglePlayerView(state)
	prevOrderID = nil
	currentTrackedPlayer = nil
	toggled2 = (state ~= nil and state or not toggled2)
	if not toggled2 then
		-- global viewpoint
		if not fullview then
			Spring.SendCommands("specfullview")
		end
		if WG.lockcamera and WG.lockcamera.SetLosMode then
			WG.lockcamera.SetLosMode("normal")
		elseif Spring.GetMapDrawMode() == "los" then
			Spring.SendCommands("togglelos")
		end
	else
		-- player viewpoint
		if fullview then
			scheduledSpecFullView = 2 -- this is needed else the minimap/world doesn't update properly
			Spring.SendCommands("specfullview")
		end
		if WG.lockcamera and WG.lockcamera.SetLosMode then
			WG.lockcamera.SetLosMode("los")
		elseif Spring.GetMapDrawMode() ~= "los" then
			desiredLosmode = "los"
			desiredLosmodeChanged = os.clock()
		end
	end
	__spectator_camera_updateDrawing = true
end

local function playerviewCmd(__spectator_camera__, __spectator_camera__, params)
	if params[1] then
		local playerID = tonumber(params[1])
		local teamID = select(4, spGetPlayerInfo(playerID))
		if teamID then
			Spring.SendCommands("specteam " .. teamID)
		end
	end
	togglePlayerView()
end

local function playercameraCmd(__spectator_camera__, __spectator_camera__, params)
	togglePlayerCamera()
end

local function playertvCmd(__spectator_camera__, __spectator_camera__, params)
	if params[1] then
		local playerID = tonumber(params[1])
		local teamID = select(4, spGetPlayerInfo(playerID))
		if teamID and WG.lockcamera and WG.lockcamera.SetPlayerID then
			Spring.SendCommands("specteam " .. teamID)
			WG.lockcamera.SetPlayerID(playerID)
		else
			togglePlayerTV()
		end
	else
		togglePlayerTV()
	end
end

function widget:Initialize()
	widget:ViewResize()
	isSpec, fullview = spGetSpectatingState()

	if isSpec and not fullview then
		toggled2 = true
	end
	if WG.advplayerlist_api == nil then
		widget._handler:RemoveWidget()
		return
	end

	for __spectator_camera__, playerID in ipairs(playersList) do
		local __spectator_camera__, __spectator_camera__, spec, __spectator_camera__ = spGetPlayerInfo(playerID, false)
		if not spec then
			playersTS[playerID] = GetSkill(playerID)
		end
	end
	updateTrackingButtonAvailability()
	if not showTrackingButtons then
		toggled = false
		lockPlayerID = nil
		prevLockPlayerID = nil
	end
	-- if humanPlayers == 0 then
	-- 	widget._handler:RemoveWidget()
	-- 	return
	-- end

	tsOrderPlayers()

	updatePosition()
	WG.playertv = {}
	---Where the PlayerTV panel sits, so a neighbour can stack against it.
	---@return DockedPanelPosition position
	WG.playertv.GetPosition = function()
		return WG.spectatorHUD.GetHeaderSlot("camera") or { top, left, bottom, right, widgetScale }
	end
	WG.playertv.isActive = function()
		return (toggled and isSpec)
	end
	WG.playertv.GetPlayerChangeDelay = function()
		return playerChangeDelay
	end
	WG.playertv.SetPlayerChangeDelay = function(value)
		playerChangeDelay = value
		createCountdownLists()
	end
	WG.playertv.GetAlwaysDisplayName = function()
		return alwaysDisplayName
	end
	WG.playertv.SetAlwaysDisplayName = function(value)
		alwaysDisplayName = value
	end

	widget._handler:AddAction("playerview", playerviewCmd, nil, "t")
	widget._handler:AddAction("playercamera", playercameraCmd, nil, "t")
	widget._handler:AddAction("playertv", playertvCmd, nil, "t")
end

function widget:MousePress(mx, my, mb)
	toolbarCameraBounds()
	if isSpec or lockPlayerID then
		-- player tv
		if
			showTrackingButtons
			and not aiTeams[myTeamID]
			and isSpec
			and toggleButton ~= nil
			and math_isInRect(mx, my, toggleButton[1], toggleButton[2], toggleButton[3], toggleButton[4])
		then
			if mb == 1 then
				togglePlayerTV()
			end
			return true
		end
		-- player viewpoint
		if
			isSpec
			and toggleButton2 ~= nil
			and math_isInRect(mx, my, toggleButton2[1], toggleButton2[2], toggleButton2[3], toggleButton2[4])
		then
			isSpec, fullview = spGetSpectatingState()
			if mb == 1 then
				togglePlayerView()
			end
			return true
		end
		-- player camera
		if
			showTrackingButtons
			and (isSpec or lockPlayerID)
			and toggleButton3 ~= nil
			and math_isInRect(mx, my, toggleButton3[1], toggleButton3[2], toggleButton3[3], toggleButton3[4])
		then
			isSpec, fullview = spGetSpectatingState()
			if mb == 1 then
				togglePlayerCamera()
			end
			return true
		end
	end
end

function widget:ViewResize()
	vsx, vsy = spGetViewGeometry()

	bgpadding = WG.FlowUI.elementPadding
	elementCorner = WG.FlowUI.elementCorner
	RectRound = WG.FlowUI.Draw.RectRound

	font = WG.fonts.getFont()
	font2 = WG.fonts.getFont(2, 2, 0.2, 3)

	for i = 1, #drawlistsCountdown do
		gl.DeleteList(drawlistsCountdown[i])
	end
	for i, v in pairs(drawlistsPlayername) do
		gl.DeleteList(drawlistsPlayername[i])
	end
	drawlistsCountdown = {}
	drawlistsPlayername = {}
	if WG.guishader and backgroundGuishader then
		if backgroundGuishader then
			backgroundGuishader = gl.DeleteList(backgroundGuishader)
		end
		showBackgroundGuishader = nil
	end
	for i = 1, #drawlist do
		drawlist[i] = gl.DeleteList(drawlist[i])
	end

	if __spectator_camera_uiTex then
		gl.DeleteTexture(__spectator_camera_uiTex)
		__spectator_camera_uiTex = nil
	end

	__spectator_camera_updateDrawing = true

	createCountdownLists()
end

function widget:Shutdown()
	for i = 1, #drawlistsCountdown do
		gl.DeleteList(drawlistsCountdown[i])
	end
	for i, v in pairs(drawlistsPlayername) do
		gl.DeleteList(drawlistsPlayername[i])
	end
	drawlistsCountdown = {}
	drawlistsPlayername = {}
	if WG.guishader then
		WG.guishader.DeleteDlist("playertv")
	end
	for i = 1, #drawlist do
		gl.DeleteList(drawlist[i])
	end
	drawlist = {}
	if __spectator_camera_uiTex then
		gl.DeleteTexture(__spectator_camera_uiTex)
		__spectator_camera_uiTex = nil
	end
	if toggled and WG.lockcamera then
		WG.lockcamera.SetPlayerID()
	end

	widget._handler:RemoveAction("playerview")
	widget._handler:RemoveAction("playercamera")
	widget._handler:RemoveAction("playertv")
end

function widget:GetConfigData(data)
	return {
		toggled = toggled,
		alwaysDisplayName = alwaysDisplayName,
		playerChangeDelay = playerChangeDelay,
	}
end

function widget:SetConfigData(data)
	if spGetGameFrame() > 0 and data.toggled ~= nil then
		toggled = data.toggled
	end
	if data.alwaysDisplayName ~= nil then
		alwaysDisplayName = data.alwaysDisplayName
	end
	if data.playerChangeDelay then
		playerChangeDelay = data.playerChangeDelay
	end
end

function widget:LanguageChanged()
	widget:ViewResize()
end

return widget
end

S.privateGlobals.clear = {  }
S.clearGlobals.clear = function()

end

-- Bundled BAR component: gui_clearmapmarks.lua
S.factories.clear = function(widget)

function widget:GetInfo()
	return {
		name = "Clearmapmarks button",
		desc = "clears mapmarks, located next to advplayerlist",
		author = "Floris",
		date = "24 july 2016",
		license = "GNU GPL, v2 or later",
		layer = -12,
		enabled = true,
	}
end

-- Localized Spring API for performance
local spEcho = Spring.Echo

local iconTexture = ":n:LuaUI/Images/mapmarksfx/eraser.dds"
local iconSize = 18

local glTranslate = gl.Translate
local glPushMatrix = gl.PushMatrix
local glPopMatrix = gl.PopMatrix
local glCreateList = gl.CreateList
local glDeleteList = gl.DeleteList
local glCallList = gl.CallList

local advplayerlistPos = {}
local drawlist = {}
local xPos = 0
local yPos = 0

local usedImgSize = iconSize
local continuouslyClean = false
local math_isInRect = math.isInRect

local function RectQuad(px, py, sx, sy)
	local o = 0.008 -- texture offset, because else grey line might show at the edges
	gl.TexCoord(o, 1 - o)
	gl.Vertex(px, py, 0)
	gl.TexCoord(1 - o, 1 - o)
	gl.Vertex(sx, py, 0)
	gl.TexCoord(1 - o, o)
	gl.Vertex(sx, sy, 0)
	gl.TexCoord(o, o)
	gl.Vertex(px, sy, 0)
end

local function DrawRect(px, py, sx, sy)
	gl.BeginEnd(GL.QUADS, RectQuad, px, py, sx, sy)
end

local function createList(size)
	if drawlist[1] ~= nil then
		glDeleteList(drawlist[1])
	end
	drawlist[1] = glCreateList(function()
		gl.Texture(iconTexture)
		DrawRect(-usedImgSize, 0, 0, usedImgSize)
		gl.Texture(false)
	end)
	if WG.tooltip ~= nil then
		WG.tooltip.AddTooltip(
			"clearmapmarks",
			{ xPos - usedImgSize, yPos, xPos, yPos + usedImgSize },
			BAR.I18N("ui.clearMapmarks.tooltipctrl"),
			nil,
			BAR.I18N("ui.clearMapmarks.tooltip")
		)
	end
end

local function updatePosition(force)
	local prevPos = advplayerlistPos
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot and hud.GetHeaderSlot("clearmapmarks")
	if slot then
		advplayerlistPos = slot
		usedImgSize = math.floor(iconSize * slot[5])
		xPos = slot[4] - 2 * slot[5]
		yPos = slot[3] + (slot[1] - slot[3] - usedImgSize) / 2
	elseif WG.advplayerlist_api ~= nil then
		local vsx, _ = Spring.GetViewGeometry()
		local margin = WG.FlowUI.elementPadding
		xPos = vsx - margin
		advplayerlistPos = WG.advplayerlist_api.GetPosition() -- returns {top,left,bottom,right,widgetScale}
		usedImgSize = math.floor(iconSize * advplayerlistPos[5])
		--xPos = advplayerlistPos[2] + margin + usedImgSize
		yPos = advplayerlistPos[3]
		if advplayerlistPos[3] < 0 then
			yPos = 0
		end
		yPos = yPos + margin
	else return end
	if force or prevPos[1] == nil or prevPos[1] ~= advplayerlistPos[1]
		or prevPos[2] ~= advplayerlistPos[2] or prevPos[3] ~= advplayerlistPos[3]
		or prevPos[4] ~= advplayerlistPos[4] or prevPos[5] ~= advplayerlistPos[5] then
		createList(usedImgSize)
	end
end

function widget:Initialize()
	WG.clearmapmarks = {}
	WG.clearmapmarks.continuous = continuouslyClean
	updatePosition(true)
end

function widget:Shutdown()
	if drawlist[1] ~= nil then
		glDeleteList(drawlist[1])
	end
	WG.clearmapmarks = nil
end

local sec = 0
function widget:Update(dt)
	sec = sec + dt
	if sec > 0.5 then
		sec = 0
		updatePosition()
	end
end

function widget:MapDrawCmd(playerID, cmdType, startx, starty, startz, a, b, c)
	if continuouslyClean then
		return true
	end
end

function widget:DrawScreen()
	updatePosition()
	if drawlist[1] ~= nil then
		local mx, my = Spring.GetMouseState()
		glPushMatrix()
		glTranslate(xPos, yPos, 0)
		if math_isInRect(mx, my, xPos - usedImgSize, yPos, xPos, yPos + usedImgSize) then
			--Spring.SetMouseCursor('cursornormal')
			gl.Color(1, 1, 1, 1)
		else
			gl.Color(0.88, 0.88, 0.88, 0.9)
		end
		glCallList(drawlist[1])
		glPopMatrix()
	end
end

function widget:MousePress(mx, my, mb)
	if mb == 1 and math_isInRect(mx, my, xPos - usedImgSize, yPos, xPos, yPos + usedImgSize) then
		return true
	end
end

function widget:MouseRelease(mx, my, mb)
	if mb == 1 and math_isInRect(mx, my, xPos - usedImgSize, yPos, xPos, yPos + usedImgSize) then
		Spring.SendCommands({ "clearmapmarks" })
		updatePosition(true)
		if Script.LuaUI("ClearMapMarks") then
			Script.LuaUI.ClearMapMarks()
		end
		local _, ctrl, _, _ = Spring.GetModKeyState()
		if ctrl then
			continuouslyClean = not continuouslyClean
			WG.clearmapmarks.continuous = continuouslyClean
			if continuouslyClean then
				spEcho("clearmapmarks: continuously cleaning all mapmarks enabled (for current game)")
			else
				spEcho("clearmapmarks: continuously cleaning all mapmarks disabled")
			end
		end
	end
end

function widget:LanguageChanged()
	updatePosition(true)
end

return widget
end

S.privateGlobals.info = { "__spectator_info_GetColor", "__spectator_info_checkChanges", "__spectator_info_doUpdate", "__spectator_info_doUpdateClock2", "__spectator_info_infoTex", "__spectator_info_updateTex" }
S.clearGlobals.info = function()
	__spectator_info_GetColor = nil
	__spectator_info_checkChanges = nil
	__spectator_info_doUpdate = nil
	__spectator_info_doUpdateClock2 = nil
	__spectator_info_infoTex = nil
	__spectator_info_updateTex = nil
end

-- Bundled BAR component: gui_info.lua
S.factories.info = function(widget)
local unitWindowAPI = {}

function widget:GetInfo()
	return {
		name = "Info",
		desc = "",
		author = "Floris",
		date = "April 2020",
		license = "GNU GPL, v2 or later",
		layer = 1,
		enabled = true,
	}
end

local alwaysShow = false

local width = 0
local height = 0

local zoomMult = 1.5
local defaultCellZoom = 0 * zoomMult
local rightclickCellZoom = 0.065 * zoomMult
local clickCellZoom = 0.065 * zoomMult
local hoverCellZoom = 0.03 * zoomMult
local showBuilderBuildlist = true
local displayMapPosition = false
local activeCmdID

local emptyInfo = false
local showEngineTooltip = false -- straight up display old engine delivered text

local iconTypes = require("gamedata/icontypes")
local weaponInfo = require("common/weapons")

local vsx, vsy = Spring.GetViewGeometry()

local hoverType, hoverData = "", ""
local customHoverType, customHoverData = nil, nil -- For external widgets (like PIP) to supply hover info
local sound_button = "LuaUI/Sounds/buildbar_add.wav"
local sound_button2 = "LuaUI/Sounds/buildbar_rem.wav"

local ui_scale = tonumber(Spring.GetConfigFloat("ui_scale", 1) or 1)

---@type ScreenRect
local backgroundRect = { 0, 0, 0, 0 }
local currentTooltip = ""
local lastUpdateClock = 0
local infoShows = false
local isPregame

local tooltipTitleColor = "\255\205\255\205"
local tooltipTextColor = "\255\255\255\255"
local tooltipLabelTextColor = "\255\200\200\200"
local tooltipDarkTextColor = "\255\133\133\133"
local tooltipValueColor = "\255\255\255\255"
local tooltipValueWhiteColor = "\255\255\255\255"
local tooltipValueYellowColor = "\255\253\192\76"

-- Cache frequently used color strings
local cachedColorStrings = {
	white = "\255\233\233\233",
	grey = "\255\215\215\215",
}

local selectionHowto = tooltipTextColor
	.. "Left click"
	.. tooltipLabelTextColor
	.. ": Select\n "
	.. tooltipTextColor
	.. "   + CTRL"
	.. tooltipLabelTextColor
	.. ": Select units of this type on map\n "
	.. tooltipTextColor
	.. "   + ALT"
	.. tooltipLabelTextColor
	.. ": Select 1 single unit of this unit type\n "
	.. tooltipTextColor
	.. "Right click"
	.. tooltipLabelTextColor
	.. ": Remove\n "
	.. tooltipTextColor
	.. "    + CTRL"
	.. tooltipLabelTextColor
	.. ": Remove only 1 unit from that unit type\n "
	.. tooltipTextColor
	.. "Middle click"
	.. tooltipLabelTextColor
	.. ": Move to center location\n "
	.. tooltipTextColor
	.. "    + CTRL"
	.. tooltipLabelTextColor
	.. ": Move to center off whole selection"

local anonymousName = "?????"

local bgpadding, ViewResizeUpdate, texOffset, displayMode
local loadedFontSize, font, font2, font2, cfgDisplayUnitID, cfgDisplayUnitDefID, rankTextures
local cellRect, cellPadding, cornerSize, cellsize, cellHovered
local gridHeight, selUnitsSorted, selUnitsCounts, selectionCells, customInfoArea, contentPadding
local displayUnitID, displayUnitDefID, doUpdateClock
local contentWidth, bfcolormap, selUnitTypes

local RectRound, UiUnit, elementCorner

local spGetCurrentTooltip = Spring.GetCurrentTooltip
local spGetSelectedUnits = Spring.GetSelectedUnits
local spGetSelectedUnitsCounts = Spring.GetSelectedUnitsCounts
local spGetSelectedUnitsSorted = Spring.GetSelectedUnitsSorted
local spGetSelectedUnitsCount = Spring.GetSelectedUnitsCount
local SelectedUnitsCount = Spring.GetSelectedUnitsCount()
local selectedUnits = Spring.GetSelectedUnits()
local spGetUnitDefID = Spring.GetUnitDefID
local spGetFeatureDefID = Spring.GetFeatureDefID
local spTraceScreenRay = Spring.TraceScreenRay
local spGetMouseState = Spring.GetMouseState
local spGetModKeyState = Spring.GetModKeyState
local spSelectUnitArray = Spring.SelectUnitArray
local spGetTeamUnitsSorted = Spring.GetTeamUnitsSorted
local spSelectUnitMap = Spring.SelectUnitMap
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitResources = Spring.GetUnitResources
local spGetUnitExperience = Spring.GetUnitExperience
local spGetUnitWeaponState = Spring.GetUnitWeaponState
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spColorString = BAR.Utilities.Color.ToString

local math_floor = math.floor
local math_ceil = math.ceil
local math_min = math.min
local math_max = math.max
local math_isInRect = math.isInRect
local string_lines = string.lines

local os_clock = os.clock

local myTeamID = Spring.GetLocalTeamID()
local mySpec = Spring.GetSpectatingState()

local GL_QUADS = GL.QUADS
local glTexture = gl.Texture
local glTexRect = gl.TexRect
local glColor = gl.Color
local glBlending = gl.Blending
local GL_SRC_ALPHA = GL.SRC_ALPHA
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
local GL_ONE = GL.ONE

local hideBuildlist

-- Reverse armor type table
local armorIndex = {}
for ii = 1, #Game.armorTypes do
	armorIndex[Game.armorTypes[ii]] = ii
end

local function round(value, numDecimalPlaces)
	if type(numDecimalPlaces) ~= "number" then
		numDecimalPlaces = 0
	end
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		local rounded = math.round(value, numDecimalPlaces)
		if rounded == rounded and rounded > -math.huge and rounded < math.huge then
			return string.format("%0." .. numDecimalPlaces .. "f", rounded)
		end
	end
	return 0
end

local unitDefInfo = {}
local unitRestricted = {}
local isWaterUnit = {}
local isGeothermalUnit = {}

-- Cache frequently used translated strings
local cachedTranslations = {}
local function getCachedTranslation(key)
	if not cachedTranslations[key] then
		cachedTranslations[key] = BAR.I18N(key)
	end
	return cachedTranslations[key]
end

-- String buffer for concatenation to reduce allocations
local stringBuffer = {}
local function clearStringBuffer()
	for i = #stringBuffer, 1, -1 do
		stringBuffer[i] = nil
	end
end

-- Reusable tables to reduce allocations in hot paths
local rightMouseButtonMap = {}
local emptyTable = {}
local shiftTable = { "shift" }
local unloadParams = { 0, 0, 0, 0 } -- x, y, z, unitID
local viewSelectionCmd = { "viewselection" }
local selectionUnitpicWarm = { warmed = {}, queued = {}, queuedSet = {}, candidateSet = {}, count = 0 }
local selectionUnitpicWarmPerFrame = 1

local showWeaponGroups = { ["0"] = true, ["1"] = true } -- <0:=fake weapons, 0:=always active, 1:=primary set, >1:=alternate sets

local function refreshUnitInfo()
	local builderTraits = {
		canBuild = function(def)
			return def.isFactory or next(def.buildOptions) ~= nil
		end,
		canAssist = function(def)
			return not def.isFactory and def.canAssist
		end,
		canCapture = function(def)
			return not def.isFactory and def.canCapture and def.buildDistance > 0
		end,
		canReclaim = function(def)
			return not def.isFactory and def.canReclaim and def.buildDistance > 0
		end,
		canRepair = function(def)
			return not def.isFactory and def.canRepair and def.buildDistance > 0
		end,
		canRestore = function(def)
			return not def.isFactory and def.canRestore and def.buildDistance > 0
		end,
	}
	local function hasBuilderTrait(def)
		for trait, check in pairs(builderTraits) do
			if check(def) then
				return true
			end
		end
		return false
	end

	for unitDefID, unitDef in pairs(UnitDefs) do
		unitDefInfo[unitDefID] = {}

		if unitDef.iconType and iconTypes[unitDef.iconType] and iconTypes[unitDef.iconType].bitmap then
			unitDefInfo[unitDefID].icontype = iconTypes[unitDef.iconType].bitmap
		end

		if
			unitDef.name == "armdl"
			or unitDef.name == "cordl"
			or unitDef.name == "legctl"
			or unitDef.name == "armlance"
			or unitDef.name == "cortitan"
			or unitDef.name == "legatorpbomber"
			or (unitDef.minWaterDepth > 0 or unitDef.modCategories.ship)
		then
			if
				not (unitDef.modCategories.hover or (unitDef.modCategories.mobile and unitDef.modCategories.canbeuw))
			then
				isWaterUnit[unitDefID] = true
			end
		end

		if unitDef.needGeo then
			isGeothermalUnit[unitDefID] = true
		end

		if unitDef.maxThisUnit == 0 then
			unitRestricted[unitDefID] = true
		end

		if unitDef.isAirUnit then
			unitDefInfo[unitDefID].airUnit = true
		end

		unitDefInfo[unitDefID].translatedHumanName = unitDef.translatedHumanName
		if unitDef.maxWeaponRange > 16 then
			unitDefInfo[unitDefID].maxWeaponRange = unitDef.maxWeaponRange
		end
		if unitDef.speed > 0 then
			if (tonumber(unitDef.customParams.speedfactorinwater or 1) or 1) == 1 then
				unitDefInfo[unitDefID].speed = round(unitDef.speed, 0)
			else
				local speed = unitDef.speed
				local speedInWater =
					math.round(speed * math.clamp(tonumber(unitDef.customParams.speedfactorinwater), 0, 1e4))
				unitDefInfo[unitDefID].speedMin = math.min(speed, speedInWater)
				unitDefInfo[unitDefID].speedMax = math.max(speed, speedInWater)
			end
		end
		if unitDef.rSpeed > 0 then
			unitDefInfo[unitDefID].reverseSpeed = round(unitDef.rSpeed, 0)
		end
		if unitDef.stealth then
			unitDefInfo[unitDefID].stealth = true
		end
		if unitDef.cloakCost and unitDef.canCloak then
			unitDefInfo[unitDefID].cloakCost = unitDef.cloakCost
			if unitDef.cloakCostMoving > unitDef.cloakCost then
				unitDefInfo[unitDefID].cloakCostMoving = unitDef.cloakCostMoving
			end
		end
		if unitDef.isTransport then
			unitDefInfo[unitDefID].transport =
				{ unitDef.transportMass, unitDef.transportSize, unitDef.transportCapacity }
		end
		if unitDef.customParams.paralyzemultiplier then
			unitDefInfo[unitDefID].paralyzeMult = tonumber(unitDef.customParams.paralyzemultiplier)
		end
		unitDefInfo[unitDefID].armorType = Game.armorTypes[unitDef.armorType or 0] or "???"

		if unitDef.sightDistance > 0 then
			unitDefInfo[unitDefID].sightDistance = unitDef.sightDistance
		end
		if unitDef.airSightDistance > 0 then
			unitDefInfo[unitDefID].airSightDistance = unitDef.airSightDistance
		end
		if unitDef.radarDistance > 0 then
			unitDefInfo[unitDefID].radarDistance = unitDef.radarDistance
		end
		if unitDef.sonarDistance > 0 then
			unitDefInfo[unitDefID].sonarDistance = unitDef.sonarDistance
		end
		if unitDef.radarDistanceJam > 0 then
			unitDefInfo[unitDefID].radarDistanceJam = unitDef.radarDistanceJam
		end
		if unitDef.sonarDistanceJam > 0 then
			unitDefInfo[unitDefID].sonarDistanceJam = unitDef.sonarDistanceJam
		end
		if unitDef.seismicDistance > 0 then
			unitDefInfo[unitDefID].seismicDistance = unitDef.seismicDistance
		end

		if unitDef.customParams.energyconv_capacity and unitDef.customParams.energyconv_efficiency then
			unitDefInfo[unitDefID].metalmaker = {
				tonumber(unitDef.customParams.energyconv_capacity),
				tonumber(unitDef.customParams.energyconv_efficiency),
			}
		end

		unitDefInfo[unitDefID].description = unitDef.translatedTooltip
		unitDefInfo[unitDefID].energyCost = unitDef.energyCost
		unitDefInfo[unitDefID].metalCost = unitDef.metalCost
		unitDefInfo[unitDefID].energyStorage = unitDef.energyStorage
		unitDefInfo[unitDefID].metalStorage = unitDef.metalStorage

		unitDefInfo[unitDefID].health = unitDef.health
		unitDefInfo[unitDefID].buildTime = unitDef.buildTime
		unitDefInfo[unitDefID].buildPic = unitDef.buildPic and true or false
		if unitDef.canStockpile then
			unitDefInfo[unitDefID].canStockpile = true
		end
		if unitDef.buildSpeed > 0 and hasBuilderTrait(unitDef) then
			unitDefInfo[unitDefID].buildSpeed = unitDef.buildSpeed
		end
		if unitDef.buildOptions[1] then
			unitDefInfo[unitDefID].buildOptions = unitDef.buildOptions
		end
		if unitDef.extractsMetal > 0 then
			unitDefInfo[unitDefID].mex = true
		end
		local weapons = unitDef.weapons

		-----------------------------------------------------
		-- Utility functions for calculating weapon values --
		-----------------------------------------------------

		local function addPrimaryDPS(minDPS, maxDPS)
			unitDefInfo[unitDefID].mindps = (unitDefInfo[unitDefID].mindps or 0) + minDPS
			unitDefInfo[unitDefID].maxdps = (unitDefInfo[unitDefID].maxdps or 0) + maxDPS
		end

		local function addSecondaryDPS(minDPS, maxDPS)
			unitDefInfo[unitDefID].maxdps = (unitDefInfo[unitDefID].maxdps or 0) + maxDPS
		end

		local function calculateLaserDPS(def, damage)
			return weaponInfo.GetDamagePerSecond(def, damage)
		end

		local function calculateWeaponDPS(def, damage)
			local reloadDPS = damage * (def.salvoSize * def.projectiles) / def.reload
			local stockpileDPS = damage
				* (def.salvoSize * def.projectiles)
				/ (def.stockpile and def.stockpileTime / 30 or def.reload)
			return math_min(reloadDPS, stockpileDPS), math_max(reloadDPS, stockpileDPS)
		end

		local function calculateClusterDPS(def, damage)
			local munition = unitDef.name .. "_" .. def.customParams.cluster_def
			local cmNumber = def.customParams.cluster_number
			local cmDamage = WeaponDefNames[munition].damages[0]

			local mainDps = (def.salvoSize * def.projectiles) / def.reload * damage
			local cmunDps = (def.salvoSize * def.projectiles) / def.reload * (cmNumber * cmDamage)
			return mainDps, mainDps + cmunDps
		end

		local function calculateAreaDPS(def, damage)
			local burst = def.salvoSize * def.projectiles
			local impactDps = damage * burst / def.reload
			local areaDps = def.customParams.area_onhit_damage -- by definition
			local damageMax =
				math_max(impactDps + areaDps, areaDps * burst * def.customParams.area_onhit_time / def.reload)
			return impactDps, damageMax
		end

		local function setEnergyAndMetalCosts(def)
			if
				def.energyCost > 0
				and (not unitDefInfo[unitDefID].energyPerShot or def.energyCost > unitDefInfo[unitDefID].energyPerShot)
			then
				unitDefInfo[unitDefID].energyPerShot = def.energyCost
			end
			if
				def.metalCost > 0
				and (not unitDefInfo[unitDefID].metalPerShot or def.metalCost > unitDefInfo[unitDefID].metalPerShot)
			then
				unitDefInfo[unitDefID].metalPerShot = def.metalCost
			end
		end

		-----------------------------------------------------

		local unitExempt = false

		local function refreshUnitWeaponInfo(i, weaponDef, isPrimaryWeapon)
			unitDefInfo[unitDefID].weapons[i] = weaponDef

			if isPrimaryWeapon and weapons[i].onlyTargets.vtol then
				unitDefInfo[unitDefID].isAaUnit = true -- displays airLOS range
			end

			local addDPS = isPrimaryWeapon and addPrimaryDPS or addSecondaryDPS

			if weaponDef.interceptor ~= 0 and weaponDef.coverageRange then
				unitDefInfo[unitDefID].maxCoverage =
					math.max(unitDefInfo[unitDefID].maxCoverage or 1, weaponDef.coverageRange)
			elseif weaponDef.shieldRadius and weaponDef.shieldRadius > 0 then
				if #weapons == 1 then
					unitDefInfo[unitDefID].weapons = {}
					unitDefInfo[unitDefID].shieldOnly = true
				end
				unitDefInfo[unitDefID].shieldRange = weaponDef.shieldRadius
				unitDefInfo[unitDefID].shieldCapacity = weaponDef.shieldPower
				unitDefInfo[unitDefID].shieldRechargeRate = weaponDef.shieldPowerRegen
				unitDefInfo[unitDefID].shieldRechargeCost = weaponDef.shieldPowerRegenEnergy
			else
				if
					unitDef.customParams.weapons_smart_select
					and (
						weaponDef.customParams.smart_priority
						or weaponDef.customParams.smart_backup
						or weaponDef.customParams.smart_trajectory_checker
					)
				then
					unitExempt = true -- NB: I hate this thing
					if weaponDef.customParams.smart_priority then
						addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0]))
					end
				elseif
					unitDef.customParams.evocomlvl -- use primary weapon for evolving commanders
					or unitDef.name == "armcom" -- ignore underwater secondary
					or unitDef.name == "corcom"
					or unitDef.name == "legcom"
					or unitDef.name == "corkarg" -- ignore secondary weapons, kick
					or unitDef.name == "armguard" -- ignore high-trajectory modes
					or unitDef.name == "corpun"
					or unitDef.name == "legcluster"
					or unitDef.name == "leglob"
					or unitDef.name == "legnavyfrigate"
					or unitDef.name == "armamb"
					or unitDef.name == "cortoast"
					or unitDef.name == "armvang"
				then
					unitExempt = true
					if i == 1 then --Calculating using first weapon only
						setEnergyAndMetalCosts(weaponDef)

						if weaponDef.type == "BeamLaser" then
							addDPS(calculateLaserDPS(weaponDef, weaponDef.damages[0]))
						elseif weaponDef.customParams.cluster then -- Bullets that shoot other, smaller bullets
							addDPS(calculateClusterDPS(weaponDef, weaponDef.damages[0]))
						elseif weapons[i].onlyTargets.vtol ~= nil then
							addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[armorIndex.vtol])) --Damage to air category
						else
							addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0])) --Damage to default armor category
						end
					end
				elseif unitDef.name == "corkorg" then --excluding korstomp from dps calculation for juggernaut
					unitExempt = true
					if i == 1 then
						local defDmg
						defDmg = weaponDef.damages[0] --Damage to default armor category
						addDPS(calculateWeaponDPS(weaponDef, defDmg))
					end

					if i == 2 then
						setEnergyAndMetalCosts(weaponDef)
						addDPS(calculateLaserDPS(weaponDef, weaponDef.damages[0]))
					end

					if i == 3 then
						addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0])) --Damage to default armor category
					end
				elseif weaponDef.customParams.area_onhit_damage and weaponDef.customParams.area_onhit_time then
					unitExempt = true
					addDPS(calculateAreaDPS(weaponDef, weaponDef.damages[0]))
				elseif weaponDef.customParams.cluster then -- Bullets that explode into other, smaller bullets
					unitExempt = true
					addDPS(calculateClusterDPS(weaponDef, weaponDef.damages[0]))
				elseif weaponDef.customParams.speceffect == "split" then -- Bullets that split into other, smaller bullets
					unitExempt = true
					local splitd = WeaponDefNames[weaponDef.customParams.speceffect_def].damages[0]
					local splitn = weaponDef.customParams.number or 1
					addDPS(calculateWeaponDPS(weaponDef, splitd * splitn))
				elseif weaponDef.customParams.spark_forkdamage then -- Lightning
					unitExempt = true
					addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0]))
					-- Sparks cannot retarget the original unit they hit, so add them as secondary damages.
					local forkDamageRate = weaponDef.customParams.spark_forkdamage
					addSecondaryDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0] * forkDamageRate))
					if unitExempt and weaponDef.paralyzer then -- DPS => EMP
						unitDefInfo[unitDefID].minemp = unitDefInfo[unitDefID].mindps
						unitDefInfo[unitDefID].maxemp = unitDefInfo[unitDefID].maxdps
						unitDefInfo[unitDefID].mindps = nil
						unitDefInfo[unitDefID].maxdps = nil
					end
				end

				if unitDefInfo[unitDefID].mainWeapon == 0 then
					unitDefInfo[unitDefID].mainWeapon = i
					unitDefInfo[unitDefID].range = weaponDef.range
					unitDefInfo[unitDefID].reloadTime = weaponDef.customParams.dronesuesestockpile
							and weaponDef.stockpileTime
						or weaponDef.reload
				end
				if weaponDef.type == "BeamLaser" and not unitExempt then -- BeamLaser dps calc
					local defDmg

					if weapons[1].onlyTargets.vtol ~= nil then --if main weapon isn't dedicated aa, then all weapons calculate using default armor category
						defDmg = weaponDef.damages[armorIndex.vtol]
					else
						defDmg = weaponDef.damages[0]
					end

					setEnergyAndMetalCosts(weaponDef)

					if weaponDef.paralyzer ~= true then
						addDPS(calculateLaserDPS(weaponDef, defDmg))
					else
						local minemp, maxemp = calculateLaserDPS(weaponDef, weaponDef.damages[0])
						unitDefInfo[unitDefID].minemp = (unitDefInfo[unitDefID].minemp or 0) + minemp
						unitDefInfo[unitDefID].maxemp = (unitDefInfo[unitDefID].maxemp or 0) + maxemp
					end
				elseif weaponDef.paralyzer == true and unitDef.name ~= "armthor" then -- exclude thor emp missile
					local defDmg = weaponDef.damages[0] --Damage to default armor category
					local emp = math_floor(defDmg * weaponDef.salvoSize / weaponDef.reload)
					unitDefInfo[unitDefID].minemp = emp
					unitDefInfo[unitDefID].maxemp = emp
					unitDefInfo[unitDefID].range = weaponDef.range
					unitDefInfo[unitDefID].reloadTime = weaponDef.reload
				end
				if weaponDef.type ~= "BeamLaser" and weaponDef.paralyzer ~= true and not unitExempt then
					local defDmg

					if weapons[1].onlyTargets.vtol ~= nil then --if main weapon isn't dedicated aa, then all weapons calculate using default armor category
						defDmg = weaponDef.damages[armorIndex.vtol]
					else
						defDmg = weaponDef.damages[0]
					end

					if defDmg > 0 then
						addDPS(calculateWeaponDPS(weaponDef, defDmg))
						setEnergyAndMetalCosts(weaponDef)
					end
				end
			end
		end
		for i = 1, #weapons do
			if not unitDefInfo[unitDefID].weapons then
				unitDefInfo[unitDefID].weapons = {}
				unitDefInfo[unitDefID].mindps = 0
				unitDefInfo[unitDefID].maxdps = 0
				unitDefInfo[unitDefID].range = 0
				unitDefInfo[unitDefID].reloadTime = 0
				unitDefInfo[unitDefID].mainWeapon = 0
			end
			local weaponDef = WeaponDefs[weapons[i].weaponDef]
			-- Only groups 0 [always active] and 1 [primary weapon set] are aggregated.
			-- Others might be checked for abilities still, e.g. antinuke interceptors.
			if showWeaponGroups[weaponDef.customParams.weapons_group] and weaponDef.customParams.bogus ~= "1" then
				refreshUnitWeaponInfo(i, weaponDef, weaponDef.customParams.weapons_role ~= "secondary")
			end
		end
		if unitDefInfo[unitDefID].mainWeapon == 0 then
			unitDefInfo[unitDefID].mainWeapon = 1 -- All the unit's weapons were fakes.
		end

		if
			unitDef.customParams.unitgroup
			and unitDef.customParams.unitgroup == "explo"
			and unitDef.deathExplosion
			and WeaponDefNames[unitDef.deathExplosion]
		then
			local weapon = WeaponDefs[WeaponDefNames[unitDef.deathExplosion].id]
			if weapon then
				local dmg = weapon.damages[Game.armorTypes.default]
				unitDefInfo[unitDefID].mindps = dmg
				unitDefInfo[unitDefID].maxdps = dmg
				unitDefInfo[unitDefID].reloadTime = nil
			end
		end
	end

	-- Account for sub-unit damages, namely carriers and drones.
	local mins = { "mindps", "minemp" }
	local maxs = { "maxdps", "maxemp" }
	for unitDefID, unitDef in pairs(UnitDefs) do
		local unitInfo = unitDefInfo[unitDefID]
		for index, weapon in ipairs(unitDef.weapons) do
			local weaponDef = WeaponDefs[weapon.weaponDef]
			if weaponDef.customParams.carried_unit and UnitDefNames[weaponDef.customParams.carried_unit] then
				local droneCount = weaponDef.customParams.maxunits or 1
				local droneDef = UnitDefNames[weaponDef.customParams.carried_unit]
				local droneInfo = unitDefInfo[droneDef.id]

				for _, key in ipairs(mins) do
					if droneInfo[key] then
						unitInfo[key] = (unitInfo[key] or 0) -- times zero drones == zero
					end
				end

				for _, key in ipairs(maxs) do
					if droneInfo[key] then
						unitInfo[key] = (unitInfo[key] or 0) + (droneInfo[key] * droneCount)
					end
				end
			end
		end
	end

	-- Convert aggregated values to display formats last to avoid rounding errors.
	local summedKeys = { "mindps", "maxdps", "minemp", "maxemp" }
	for unitDefID, unitInfo in pairs(unitDefInfo) do
		for _, key in pairs(summedKeys) do
			if type(unitInfo[key]) == "number" then
				unitInfo[key] = math_floor(unitInfo[key])
			end
		end
	end
end

local groups, unitGroup = {}, {} -- retrieves from buildmenu in initialize
local unitOrder = {} -- retrieves from buildmenu in initialize

local function clearSelectionUnitpicWarmQueue()
	local warm = selectionUnitpicWarm
	for defID in pairs(warm.queuedSet) do
		warm.queuedSet[defID] = nil
	end
	for i = 1, warm.count do
		warm.queued[i] = nil
	end
	warm.count = 0
end

local function queueSelectionUnitpicWarm(unitDefID)
	local warm = selectionUnitpicWarm
	if unitDefID and not warm.warmed[unitDefID] and not warm.queuedSet[unitDefID] then
		warm.count = warm.count + 1
		warm.queued[warm.count] = unitDefID
		warm.queuedSet[unitDefID] = true
	end
end

local function queueSelectionUnitpicWarmFromSelection(sel)
	clearSelectionUnitpicWarmQueue()
	local warm = selectionUnitpicWarm
	local candidateSet = warm.candidateSet
	for defID in pairs(candidateSet) do
		candidateSet[defID] = nil
	end
	for i = 1, #sel do
		local unitDefID = spGetUnitDefID(sel[i])
		if unitDefID then
			candidateSet[unitDefID] = true
		end
	end
	for _, unitDefID in pairs(unitOrder) do
		if candidateSet[unitDefID] then
			queueSelectionUnitpicWarm(unitDefID)
			candidateSet[unitDefID] = nil
		end
	end
	for unitDefID in pairs(candidateSet) do
		queueSelectionUnitpicWarm(unitDefID)
		candidateSet[unitDefID] = nil
	end
end

local function flushSelectionUnitpicWarmQueue()
	local warm = selectionUnitpicWarm
	local count = warm.count
	if count <= 0 then
		return true
	end

	tracy.ZoneBeginN("W:Info:SelectionUnitpicWarmup")
	local limit = math_min(count, selectionUnitpicWarmPerFrame)
	for i = 1, limit do
		local unitDefID = warm.queued[i]
		if unitDefID then
			if glTexture("#" .. unitDefID) then
				warm.warmed[unitDefID] = true
			end
			warm.queuedSet[unitDefID] = nil
		end
	end
	glTexture(false)
	if limit < count then
		for i = limit + 1, count do
			local unitDefID = warm.queued[i]
			local newIndex = i - limit
			warm.queued[newIndex] = unitDefID
			warm.queued[i] = nil
		end
		warm.count = count - limit
	else
		for i = 1, count do
			warm.queued[i] = nil
		end
		warm.count = 0
	end
	tracy.ZoneEnd()

	return warm.count == 0
end

local unitDisabled = {}
local minWaterUnitDepth = -11
local showWaterUnits = false
local _, _, mapMinWater, _ = Spring.GetGroundExtremes()
if mapMinWater <= minWaterUnitDepth then
	showWaterUnits = true
end
-- make them a disabled unit (instead of removing it entirely)
if not showWaterUnits then
	for unitDefID, _ in pairs(isWaterUnit) do
		unitDisabled[unitDefID] = true
	end
end

local showGeothermalUnits = false
local function checkGeothermalFeatures()
	showGeothermalUnits = false
	local geoThermalFeatures = {}
	for defID, def in pairs(FeatureDefs) do
		if def.geoThermal then
			geoThermalFeatures[defID] = true
		end
	end
	local features = Spring.GetAllFeatures()
	for i = 1, #features do
		if geoThermalFeatures[Spring.GetFeatureDefID(features[i])] then
			showGeothermalUnits = true
			break
		end
	end
	-- make them a disabled unit (instead of removing it entirely)
	for unitDefID, _ in pairs(isGeothermalUnit) do
		if not showGeothermalUnits then
			unitDisabled[unitDefID] = true
		else
			if not isWaterUnit[unitDefID] or showWaterUnits then
				unitDisabled[unitDefID] = nil
			end
		end
	end
end

function widget:PlayerChanged(playerID)
	myTeamID = Spring.GetLocalTeamID()
	mySpec = Spring.GetSpectatingState()
end

function widget:ViewResize()
	tracy.ZoneBeginN("W:Info:ViewResize")
	ViewResizeUpdate = true
	ui_scale = Spring.GetConfigFloat("ui_scale", 1)

	vsx, vsy = Spring.GetViewGeometry()

	width = 0.2125
	height = 0.14 * ui_scale
	width = width / (vsx / vsy) * 1.78 -- make smaller for ultrawide screens
	width = width * ui_scale
	-- make pixel aligned
	height = math_floor(height * vsy) / vsy
	width = math_floor(width * vsx) / vsx

	bgpadding = WG.FlowUI.elementPadding
	elementCorner = WG.FlowUI.elementCorner

	RectRound = WG.FlowUI.Draw.RectRound
	UiUnit = WG.FlowUI.Draw.Unit

	unitWindowAPI.applySize()
	backgroundRect = { 0, 0, width * vsx, height * vsy }
	self:UpdateSpectatorDock()

	__spectator_info_doUpdate = true
	if __spectator_info_infoTex then
		gl.DeleteTexture(__spectator_info_infoTex)
		__spectator_info_infoTex = nil
	end


	font, loadedFontSize = WG.fonts.getFont()
	font2 = WG.fonts.getFont(2)
	unitWindowAPI.applyFonts()
	tracy.ZoneEnd()
end

function __spectator_info_GetColor(colormap, slider)
	local coln = #colormap
	if slider >= 1 then
		local col = colormap[coln]
		return col[1], col[2], col[3], col[4]
	end
	if slider < 0 then
		slider = 0
	elseif slider > 1 then
		slider = 1
	end
	local posn = 1 + (coln - 1) * slider
	local iposn = math_floor(posn)
	local aa = posn - iposn
	local ia = 1 - aa

	local col1, col2 = colormap[iposn], colormap[iposn + 1]

	return col1[1] * ia + col2[1] * aa,
		col1[2] * ia + col2[2] * aa,
		col1[3] * ia + col2[3] * aa,
		col1[4] * ia + col2[4] * aa
end

function widget:GameFrame()
	isPregame = false
	if checkGeothermalFeatures then
		checkGeothermalFeatures()
		checkGeothermalFeatures = nil
		widget._handler:RemoveCallIn("GameFrame")
	end
end

function widget:Initialize()
	tracy.ZoneBeginN("W:Info:Initialize")
	isPregame = Spring.GetGameFrame() < 1

	tracy.ZoneBeginN("W:Info:Initialize:RefreshUnitInfo")
	refreshUnitInfo()
	tracy.ZoneEnd()

	tracy.ZoneBeginN("W:Info:Initialize:CheckGeothermal")
	checkGeothermalFeatures()
	tracy.ZoneEnd()

	widget:ViewResize()

	-- load the kill count skull now, its first lazy load stalled a battle frame by up to 24 ms
	gl.DeleteList(gl.CreateList(function()
		glTexture(":l:LuaUI/Images/skull.dds")
		glTexture(false)
	end))

	WG.info = {}
	WG.info.getShowBuilderBuildlist = function()
		return showBuilderBuildlist
	end
	WG.info.setShowBuilderBuildlist = function(value)
		showBuilderBuildlist = value
	end
	WG.info.getDisplayMapPosition = function()
		return displayMapPosition
	end
	WG.info.setDisplayMapPosition = function(value)
		displayMapPosition = value
	end
	WG.info.getAlwaysShow = function()
		return alwaysShow
	end
	WG.info.setAlwaysShow = function(value)
		alwaysShow = value
	end
	WG.info.displayUnitID = function(unitID)
		cfgDisplayUnitID = unitID
	end
	WG.info.clearDisplayUnitID = function()
		cfgDisplayUnitID = nil
	end
	WG.info.displayUnitDefID = function(unitDefID)
		cfgDisplayUnitDefID = unitDefID
	end
	WG.info.clearDisplayUnitDefID = function()
		cfgDisplayUnitDefID = nil
	end
	WG.info.getPosition = function()
		return width, height
	end
	WG.info.getIsShowing = function()
		return infoShows
	end
	WG.info.setCustomHover = function(hType, hData)
		-- Allow external widgets to supply custom hover info (e.g., PIP window)
		customHoverType = hType
		customHoverData = hData
	end
	WG.info.clearCustomHover = function()
		customHoverType = nil
		customHoverData = nil
	end
	if WG.buildmenu then
		if WG.buildmenu.getGroups then
			groups, unitGroup = WG.buildmenu.getGroups()
		end
		if WG.buildmenu.getOrder then
			unitOrder = WG.buildmenu.getOrder()

			-- order buildoptions
			for uDefID, def in pairs(unitDefInfo) do
				if def.buildOptions then
					local temp = {}
					for i, udid in pairs(def.buildOptions) do
						temp[udid] = i
					end
					local newBuildOptions = {}
					local newBuildOptionsCount = 0
					for k, orderUDefID in pairs(unitOrder) do
						if temp[orderUDefID] then
							newBuildOptionsCount = newBuildOptionsCount + 1
							newBuildOptions[newBuildOptionsCount] = orderUDefID
						end
					end
					unitDefInfo[uDefID].buildOptions = newBuildOptions
				end
			end
		end
	end

	Spring.SetDrawSelectionInfo(false) -- disables springs default display of selected units count
	Spring.SendCommands("tooltip 0")

	if WG.rankicons then
		rankTextures = WG.rankicons.getRankTextures()
	end

	bfcolormap = {}
	local hpcolormap = { { 1, 0.0, 0.0, 1 }, { 0.8, 0.60, 0.0, 1 }, { 0.0, 0.75, 0.0, 1 } }
	for hp = 0, 100 do
		bfcolormap[hp] = { __spectator_info_GetColor(hpcolormap, hp * 0.01) }
	end
	tracy.ZoneEnd()
end

function widget:Shutdown()
	Spring.SetDrawSelectionInfo(true) --disables springs default display of selected units count
	Spring.SendCommands("tooltip 1")
	if __spectator_info_infoTex then
		gl.DeleteTexture(__spectator_info_infoTex)
	end
end

local sec2 = 0
local sec = 0
local lastCameraPanMode = false
local lastMouseOffScreen = false
function widget:Update(dt)
	self:UpdateSpectatorDock()
	tracy.ZoneBeginN("W:Info:Update")
	infoShows = false
	local x, y, b, b2, b3, mouseOffScreen, cameraPanMode = spGetMouseState()

	-- Early exit for common case
	if not alwaysShow and ((cameraPanMode and not __spectator_info_doUpdate) or mouseOffScreen) and not isPregame then
		tracy.ZoneEnd()
		return
	end

	-- Only check changes when camera or mouse state changes
	if lastCameraPanMode ~= cameraPanMode or lastMouseOffScreen ~= mouseOffScreen then
		tracy.ZoneBeginN("W:Info:Update:CheckChangesState")
		lastCameraPanMode = cameraPanMode
		lastMouseOffScreen = mouseOffScreen
		__spectator_info_checkChanges()
		__spectator_info_doUpdate = true
		tracy.ZoneEnd()
	end

	sec2 = sec2 + dt
	if sec2 > 0.5 then
		tracy.ZoneBeginN("W:Info:Update:HalfSecond")
		sec2 = 0

		if not rankTextures and WG.rankicons then
			rankTextures = WG.rankicons.getRankTextures()
		end

		local _, _, mapMinWater, _ = Spring.GetGroundExtremes()
		if mapMinWater <= minWaterUnitDepth then
			if not showWaterUnits then
				showWaterUnits = true

				for unitDefID, _ in pairs(isWaterUnit) do
					if not isGeothermalUnit[unitDefID] or showGeothermalUnits then -- make sure geothermal units keep being disabled if that should be the case
						unitDisabled[unitDefID] = nil
					end
				end
			end
		end
		tracy.ZoneEnd()
	end

	sec = sec + dt
	if sec > 0.035 then
		tracy.ZoneBeginN("W:Info:Update:CheckChangesTick")
		sec = 0
		__spectator_info_checkChanges()
		tracy.ZoneEnd()
	end

	if ViewResizeUpdate then
		ViewResizeUpdate = nil
	end

	if __spectator_info_doUpdate or (doUpdateClock and os_clock() >= doUpdateClock) or (os_clock() >= __spectator_info_doUpdateClock2) then
		tracy.ZoneBeginN("W:Info:Update:ScheduleTexture")
		doUpdateClock = nil
		__spectator_info_doUpdateClock2 = os_clock() + 0.9
		__spectator_info_updateTex = true
		__spectator_info_doUpdate = nil
		lastUpdateClock = os_clock()
		tracy.ZoneEnd()
	end

	if displayUnitID and not Spring.ValidUnitID(displayUnitID) then
		displayMode = "text"
		displayUnitID = nil
		displayUnitDefID = nil
	end

	if not alwaysShow and (cameraPanMode or mouseOffScreen) and SelectedUnitsCount == 0 and not isPregame then
		tracy.ZoneEnd()
		return
	end

	if alwaysShow or not emptyInfo or (isPregame and not mySpec) then
		infoShows = true
	end
	tracy.ZoneEnd()
end

local function DrawRectRoundCircle(x, y, z, radius, cs, centerOffset, color1, color2)
	if not color2 then
		color2 = color1
	end
	--centerOffset = 0
	local coords = {
		{ x - radius + cs, z + radius, y }, -- top left
		{ x + radius - cs, z + radius, y }, -- top right
		{ x + radius, z + radius - cs, y }, -- right top
		{ x + radius, z - radius + cs, y }, -- right bottom
		{ x + radius - cs, z - radius, y }, -- bottom right
		{ x - radius + cs, z - radius, y }, -- bottom left
		{ x - radius, z - radius + cs, y }, -- left bottom
		{ x - radius, z + radius - cs, y }, -- left top
	}
	local cs2 = cs * (centerOffset / radius)
	local coords2 = {
		{ x - centerOffset + cs2, z + centerOffset, y }, -- top left
		{ x + centerOffset - cs2, z + centerOffset, y }, -- top right
		{ x + centerOffset, z + centerOffset - cs2, y }, -- right top
		{ x + centerOffset, z - centerOffset + cs2, y }, -- right bottom
		{ x + centerOffset - cs2, z - centerOffset, y }, -- bottom right
		{ x - centerOffset + cs2, z - centerOffset, y }, -- bottom left
		{ x - centerOffset, z - centerOffset + cs2, y }, -- left bottom
		{ x - centerOffset, z + centerOffset - cs2, y }, -- left top
	}
	for i = 1, 8 do
		local i2 = (i >= 8 and 1 or i + 1)
		gl.Color(color2)
		gl.Vertex(coords[i][1], coords[i][2], coords[i][3])
		gl.Vertex(coords[i2][1], coords[i2][2], coords[i2][3])
		gl.Color(color1)
		gl.Vertex(coords2[i2][1], coords2[i2][2], coords2[i2][3])
		gl.Vertex(coords2[i][1], coords2[i][2], coords2[i][3])
	end
end
local function RectRoundCircle(x, y, z, radius, cs, centerOffset, color1, color2)
	gl.BeginEnd(GL_QUADS, DrawRectRoundCircle, x, y, z, radius, cs, centerOffset, color1, color2)
end

-- Cache for kill counts to avoid expensive spGetUnitRulesParam calls every frame
local killCountCache = {}
local killCountCacheTime = 0

local function drawSelectionCell(cellID, uDefID, usedZoom, highlightColor)
	tracy.ZoneBeginN("W:Info:DrawSelection:Cell")
	if not usedZoom then
		usedZoom = defaultCellZoom
	end
	local unitTexture = "#" .. uDefID
	if not selectionUnitpicWarm.warmed[uDefID] then
		tracy.ZoneBeginN("W:Info:DrawSelection:Cell:TextureWarmFallback")
		if glTexture(unitTexture) then
			selectionUnitpicWarm.warmed[uDefID] = true
		end
		glTexture(false)
		tracy.ZoneEnd()
	end

	tracy.ZoneBeginN("W:Info:DrawSelection:Cell:UiUnit")
	glColor(1, 1, 1, 1)
	UiUnit(
		cellRect[cellID][1] + cellPadding,
		cellRect[cellID][2] + cellPadding,
		cellRect[cellID][3],
		cellRect[cellID][4],
		cornerSize,
		1,
		1,
		1,
		1,
		usedZoom,
		nil,
		nil,
		unitTexture,
		nil,
		groups[unitGroup[uDefID]]
	)
	tracy.ZoneEnd()

	tracy.ZoneBeginN("W:Info:DrawSelection:Cell:CountText")
	local selCount = selUnitsCounts[uDefID]
	-- unit count - calculate fontSize once
	local fontSize = math_min(gridHeight * 0.17, cellsize * 0.6) * (1 - ((1 + string.len(selCount)) * 0.066))
	if selCount > 1 then
		--font2:Begin(true)
		font2:Print(
			cachedColorStrings.white .. selCount,
			cellRect[cellID][3] - cellPadding - (fontSize * 0.09),
			cellRect[cellID][2] + (fontSize * 0.3),
			fontSize,
			"ro"
		)
		--font2:End()
	end
	tracy.ZoneEnd()

	tracy.ZoneBeginN("W:Info:DrawSelection:Cell:KillCount")
	-- kill count - cached to reduce expensive calls
	local currentTime = os_clock()
	local kills = 0

	-- Only update kill cache every 0.5 seconds
	if currentTime - killCountCacheTime > 0.5 then
		killCountCacheTime = currentTime
		-- Clear old cache
		for k in pairs(killCountCache) do
			killCountCache[k] = nil
		end
	end

	-- Check if we have cached value for this unitdef
	if killCountCache[uDefID] then
		kills = killCountCache[uDefID]
	else
		-- Calculate kills (expensive)
		local unitsSortedForDef = selUnitsSorted[uDefID]
		for i = 1, #unitsSortedForDef do
			local unitKills = spGetUnitRulesParam(unitsSortedForDef[i], "kills")
			if unitKills then
				kills = kills + unitKills
			end
		end
		killCountCache[uDefID] = kills
	end
	tracy.ZoneEnd()
	if kills > 0 then
		tracy.ZoneBeginN("W:Info:DrawSelection:Cell:KillDraw")
		local size = math_floor((cellRect[cellID][3] - (cellRect[cellID][1] + (cellPadding * 0.5))) * 0.33)
		glColor(0.88, 0.88, 0.88, 0.66)
		glTexture(":l:LuaUI/Images/skull.dds")
		glTexRect(
			cellRect[cellID][3] - size + (cellPadding * 0.5),
			cellRect[cellID][4] - size - (cellPadding * 0.5),
			cellRect[cellID][3] + (cellPadding * 0.5),
			cellRect[cellID][4] - (cellPadding * 0.5)
		)
		glTexture(false)
		--font2:Begin(true)
		font2:Print(
			cachedColorStrings.white .. kills,
			cellRect[cellID][3] - (size * 0.5) + (cellPadding * 0.5),
			cellRect[cellID][4] - (cellPadding * 0.5) - (size * 0.5) - (fontSize * 0.19),
			fontSize * 0.66,
			"oc"
		)
		--font2:End()
		tracy.ZoneEnd()
	end
	tracy.ZoneEnd()
end

local function drawSelection()
	tracy.ZoneBeginN("W:Info:DrawSelection")
	tracy.ZoneBeginN("W:Info:DrawSelection:Query")
	selUnitsCounts = spGetSelectedUnitsCounts()
	selUnitsSorted = spGetSelectedUnitsSorted()
	selUnitTypes = 0

	-- Reuse existing table instead of creating new one
	if not selectionCells then
		selectionCells = {}
	else
		-- Clear existing entries
		for i = #selectionCells, 1, -1 do
			selectionCells[i] = nil
		end
	end

	for k, uDefID in pairs(unitOrder) do
		if selUnitsSorted[uDefID] then
			if type(selUnitsSorted[uDefID]) == "table" then
				selUnitTypes = selUnitTypes + 1
				selectionCells[selUnitTypes] = uDefID
			end
		end
	end
	tracy.ZoneEnd()

	-- draw selection totals
	--local stats = getSelectionTotals(selectionCells)
	local fontSize = unitWindowAPI.fontSize((height * vsy * 0.115) * (0.95 - ((1 - ui_scale) * 0.5)))
	local heightVar = 0
	local heightStep = (fontSize * 1.36)
	font2:Begin(true)
	font2:SetOutlineColor(0, 0, 0, 1)
	font2:Print(
		tooltipTextColor
			.. #selectedUnits
			.. tooltipLabelTextColor
			.. "  "
			.. getCachedTranslation("ui.info.unitsselected"),
		backgroundRect[1] + contentPadding,
		backgroundRect[4] - contentPadding - (fontSize * 1.2) - heightVar,
		(fontSize * 1.23),
		"o"
	)
	font2:End()
	font:Begin(true)
	font:SetOutlineColor(0, 0, 0, 1)
	heightVar = heightVar + (fontSize * 0.85)

	-- loop all unitdefs/cells (but not individual unitID's)
	local totalMetalValue = 0
	local totalEnergyValue = 0
	local totalBuildPower = 0

	for i = 1, #selectionCells do
		local unitDefID = selectionCells[i]
		local unitDefData = unitDefInfo[unitDefID]
		local count = selUnitsCounts[unitDefID]
		-- metal cost
		if unitDefData.metalCost then
			totalMetalValue = totalMetalValue + (unitDefData.metalCost * count)
		end
		-- energy cost
		if unitDefData.energyCost then
			totalEnergyValue = totalEnergyValue + (unitDefData.energyCost * count)
		end
		-- build power
		if unitDefData.buildSpeed and unitDefData.buildSpeed > 0 then
			totalBuildPower = totalBuildPower + (unitDefData.buildSpeed * count)
		end
	end

	-- Only calculate resources for limited set of units (expensive operation)
	-- Limit to first 50 units to avoid frame drops during large selections
	local totalMetalMake, totalMetalUse, totalEnergyMake, totalEnergyUse = 0, 0, 0, 0
	local totalKills = 0
	local unitsToCheck = cellHovered and selUnitsSorted[selectionCells[cellHovered]] or selectedUnits
	local maxUnitsToCheck = math.min(50, #unitsToCheck)
	tracy.ZoneBeginN("W:Info:DrawSelection:ResourceTotals")
	for i = 1, maxUnitsToCheck do
		local unitID = unitsToCheck[i]
		local metalMake, metalUse, energyMake, energyUse = spGetUnitResources(unitID)
		if metalMake then
			local pairedID = spGetUnitRulesParam(unitID, "pairedUnitID")
			if pairedID then
				local mm, mu, em, eu = spGetUnitResources(pairedID)
				if mm then
					metalMake, metalUse, energyMake, energyUse =
						metalMake + mm, metalUse + mu, energyMake + em, energyUse + eu
				end
			end
			totalMetalMake = totalMetalMake + metalMake
			totalMetalUse = totalMetalUse + metalUse
			totalEnergyMake = totalEnergyMake + energyMake
			totalEnergyUse = totalEnergyUse + energyUse
		end
		local kills = spGetUnitRulesParam(unitID, "kills")
		if kills then
			totalKills = totalKills + kills
		end
	end

	-- Scale up if we only checked a subset
	if maxUnitsToCheck < #unitsToCheck then
		local scale = #unitsToCheck / maxUnitsToCheck
		totalMetalMake = totalMetalMake * scale
		totalMetalUse = totalMetalUse * scale
		totalEnergyMake = totalEnergyMake * scale
		totalEnergyUse = totalEnergyUse * scale
		totalKills = math.floor(totalKills * scale)
	end
	tracy.ZoneEnd()

	local valuePlusColor = "\255\180\255\180"
	local valueMinColor = "\255\255\180\180"
	if totalMetalUse > 0 or totalMetalMake > 0 then
		heightVar = heightVar + heightStep
		font:Print(
			tooltipLabelTextColor
				.. getCachedTranslation("ui.info.m")
				.. "   "
				.. (totalMetalMake > 0 and valuePlusColor .. "+" .. (totalMetalMake < 10 and round(totalMetalMake, 1) or round(
					totalMetalMake,
					0
				)) .. "  " or "")
				.. (
					totalMetalUse > 0
						and valueMinColor .. "-" .. (totalMetalUse < 10 and round(totalMetalUse, 1) or round(
							totalMetalUse,
							0
						))
					or ""
				),
			backgroundRect[1] + contentPadding,
			backgroundRect[4] - (bgpadding * 2.4) - (fontSize * 0.8) - heightVar,
			fontSize,
			"o"
		)
	end
	if totalEnergyUse > 0 or totalEnergyMake > 0 then
		heightVar = heightVar + heightStep
		font:Print(
			tooltipLabelTextColor
				.. getCachedTranslation("ui.info.e")
				.. "   "
				.. (totalEnergyMake > 0 and valuePlusColor .. "+" .. (totalEnergyMake < 10 and round(totalEnergyMake, 1) or round(
					totalEnergyMake,
					0
				)) .. "  " or "")
				.. (
					totalEnergyUse > 0
						and valueMinColor .. "-" .. (totalEnergyUse < 10 and round(totalEnergyUse, 1) or round(
							totalEnergyUse,
							0
						))
					or ""
				),
			backgroundRect[1] + contentPadding,
			backgroundRect[4] - (bgpadding * 2.4) - (fontSize * 0.8) - heightVar,
			fontSize,
			"o"
		)
	end

	-- metal cost
	heightVar = heightVar + heightStep
	font:Print(
		tooltipLabelTextColor
			.. getCachedTranslation("ui.info.costm")
			.. "   "
			.. tooltipValueWhiteColor
			.. string.formatSI(totalMetalValue),
		backgroundRect[1] + contentPadding,
		backgroundRect[4] - (bgpadding * 2.4) - (fontSize * 0.8) - heightVar,
		fontSize,
		"o"
	)

	-- energy cost
	heightVar = heightVar + heightStep
	font:Print(
		tooltipLabelTextColor
			.. getCachedTranslation("ui.info.coste")
			.. "\255\255\255\128   "
			.. string.formatSI(totalEnergyValue),
		backgroundRect[1] + contentPadding,
		backgroundRect[4] - (bgpadding * 2.4) - (fontSize * 0.8) - heightVar,
		fontSize,
		"o"
	)

	-- Buildpower
	if totalBuildPower > 0 then
		heightVar = heightVar + heightStep
		font:Print(
			tooltipLabelTextColor
				.. getCachedTranslation("ui.info.buildpower")
				.. "   "
				.. tooltipValueYellowColor
				.. string.formatSI(totalBuildPower),
			backgroundRect[1] + contentPadding,
			backgroundRect[4] - (bgpadding * 2.4) - (fontSize * 0.8) - heightVar,
			fontSize,
			"o"
		)
	end

	-- kills
	if totalKills > 0 then
		heightVar = heightVar + heightStep
		font:Print(
			tooltipLabelTextColor .. getCachedTranslation("ui.info.kills") .. "   " .. tooltipValueColor .. totalKills,
			backgroundRect[1] + contentPadding,
			backgroundRect[4] - (bgpadding * 2.4) - (fontSize * 0.8) - heightVar,
			fontSize,
			"o"
		)
	end
	font:End()

	-- selected units grid area
	local gridWidth = math_floor((backgroundRect[3] - backgroundRect[1] - bgpadding) * 0.6) -- leaving some room for the totals
	gridHeight = math_floor((backgroundRect[4] - backgroundRect[2]) - bgpadding)

	-- Reuse customInfoArea table
	if not customInfoArea then
		customInfoArea = {}
	end
	customInfoArea[1] = backgroundRect[3] - gridWidth
	customInfoArea[2] = backgroundRect[2]
	customInfoArea[3] = backgroundRect[3] - bgpadding
	customInfoArea[4] = backgroundRect[2] + gridHeight

	-- draw selected unit icons
	tracy.ZoneBeginN("W:Info:DrawSelection:Grid")
	tracy.ZoneBeginN("W:Info:DrawSelection:Grid:Layout")
	local rows = 2
	local maxRows = 15 -- just to be sure
	local colls = math_ceil(selUnitTypes / rows)
	cellsize = math_floor(math_min(gridWidth / colls, gridHeight / rows))
	while cellsize < gridHeight / (rows + 1) do
		rows = rows + 1
		colls = math_ceil(selUnitTypes / rows)
		cellsize = math_min(gridWidth / colls, gridHeight / rows)
		if rows > maxRows then
			break
		end
	end

	-- adjust grid size to add some padding at the top and right side
	cellsize = math_floor((cellsize * (1 - (0.04 / rows))) + 0.5) -- leave some space at the top
	cellPadding = math_max(1, math_floor(cellsize * 0.03))
	customInfoArea[3] = customInfoArea[3] - cellPadding -- leave space at the right side
	tracy.ZoneEnd()

	-- draw grid (bottom right to top left)
	-- Reuse cellRect table
	tracy.ZoneBeginN("W:Info:DrawSelection:Grid:CellRects")
	if not cellRect then
		cellRect = {}
	else
		-- Clear old entries
		for i = #cellRect, 1, -1 do
			cellRect[i] = nil
		end
	end
	texOffset = (0.03 * rows) * zoomMult
	cornerSize = math_max(1, cellPadding * 0.9)
	if texOffset > 0.25 then
		texOffset = 0.25
	end
	tracy.ZoneEnd()

	tracy.ZoneBeginN("W:Info:DrawSelection:Grid:Cells")
	local cellID = selUnitTypes
	for row = 1, rows do
		for coll = 1, colls do
			if selectionCells[cellID] then
				--local uDefID = selectionCells[cellID]
				local cellRectEntry = cellRect[cellID]
				if not cellRectEntry then
					cellRectEntry = {}
					cellRect[cellID] = cellRectEntry
				end
				cellRectEntry[1] = math_ceil(customInfoArea[3] - cellPadding - (coll * cellsize))
				cellRectEntry[2] = math_ceil(customInfoArea[2] + cellPadding + ((row - 1) * cellsize))
				cellRectEntry[3] = math_ceil(customInfoArea[3] - cellPadding - ((coll - 1) * cellsize))
				cellRectEntry[4] = math_ceil(customInfoArea[2] + cellPadding + (row * cellsize))
				drawSelectionCell(cellID, selectionCells[cellID], texOffset)
			end
			cellID = cellID - 1
			if cellID <= 0 then
				break
			end
		end
		if cellID <= 0 then
			break
		end
	end
	tracy.ZoneEnd()
	glTexture(false)
	glColor(1, 1, 1, 1)
	tracy.ZoneEnd()
	tracy.ZoneEnd()
end

local function GetAIName(teamID)
	local _, _, _, name, _, options = Spring.GetAIInfo(teamID)
	local niceName = Spring.GetGameRulesParam("ainame_" .. teamID)
	if niceName then
		name = niceName
		--if Spring.Utilities.ShowDevUI() and options.profile then
		--	name = name .. " [" .. options.profile .. "]"
		--end
	end
	return BAR.I18N("ui.playersList.aiName", { name = name })
end

local function drawUnitInfo()
	tracy.ZoneBeginN("W:Info:DrawUnitInfo")
	local fontSize = unitWindowAPI.fontSize((height * vsy * 0.123) * (0.94 - ((1 - math.max(1.05, ui_scale)) * 0.4)))

	local iconSize = math.floor(fontSize * 4.4)
	local iconPadding = math.floor(fontSize * 0.22)

	if unitDefInfo[displayUnitDefID].buildPic then
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:BuildPic")
		local iconX = backgroundRect[1] + iconPadding
		local iconY = backgroundRect[4] - iconPadding - bgpadding
		-- unit icon
		glColor(1, 1, 1, 1)
		UiUnit(
			iconX,
			iconY - iconSize,
			iconX + iconSize,
			iconY,
			nil,
			1,
			1,
			1,
			1,
			0.03,
			nil,
			nil,
			"#" .. displayUnitDefID,
			(unitDefInfo[displayUnitDefID].icontype and ":l:" .. unitDefInfo[displayUnitDefID].icontype or nil),
			groups[unitGroup[displayUnitDefID]],
			{ unitDefInfo[displayUnitDefID].metalCost, unitDefInfo[displayUnitDefID].energyCost }
		)
		tracy.ZoneEnd()
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:BuildText")
		-- price
		local function AddSpaces(price)
			if price >= 1000 then
				return string.format("%s %03d", AddSpaces(math_floor(price / 1000)), price % 1000)
			end
			return price
		end
		local halfSize = iconSize * 0.5
		local padding = (halfSize + halfSize) * 0.045
		local size = (halfSize + halfSize) * 0.195
		local metalPriceText = "\255\245\245\245" .. AddSpaces(unitDefInfo[displayUnitDefID].metalCost)
		local energyPriceText = "\n\255\255\255\000" .. AddSpaces(unitDefInfo[displayUnitDefID].energyCost)
		local energyPriceTextHeight = font2:GetTextHeight(energyPriceText) * size

		font2:Begin(true)
		font2:SetOutlineColor(0, 0, 0, 1)
		font2:Print(
			metalPriceText,
			iconX + iconSize - padding,
			iconY - halfSize - halfSize + padding + (size * 1.07) + energyPriceTextHeight,
			size,
			"ro"
		)
		font2:Print(
			energyPriceText,
			iconX + iconSize - padding,
			iconY - halfSize - halfSize + padding + (size * 1.07),
			size,
			"ro"
		)
		font2:End()
		tracy.ZoneEnd()
	end
	iconSize = iconSize + iconPadding

	local mindps, maxdps, minemp, maxemp, range, metalExtraction, stockpile, maxRange, exp, metalMake, metalUse, energyMake, energyUse
	tracy.ZoneBeginN("W:Info:DrawUnitInfo:DescriptionWrap")
	local text, unitDescriptionLines = font:WrapText(
		unitDefInfo[displayUnitDefID].description,
		(contentWidth - iconSize) * (loadedFontSize / fontSize)
	)
	tracy.ZoneEnd()

	if displayUnitID then
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:RankKills")
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:RankKills:Rank")
		exp = spGetUnitExperience(displayUnitID)
		if exp and exp > 0.009 and WG.rankicons and rankTextures then
			if displayUnitID then
				local rank = WG.rankicons.getRank(displayUnitDefID, exp)
				if rankTextures[rank] then
					local rankIconSize = math_floor((height * vsy * 0.24) + 0.5)
					local rankIconMarginX = math_floor((height * vsy * 0.015) + 0.5)
					local rankIconMarginY = math_floor((height * vsy * 0.18) + 0.5)
					glColor(1, 1, 1, 0.88)
					glTexture(":l:" .. rankTextures[rank])
					glTexRect(
						backgroundRect[3] - rankIconMarginX - rankIconSize,
						backgroundRect[4] - rankIconMarginY - rankIconSize,
						backgroundRect[3] - rankIconMarginX,
						backgroundRect[4] - rankIconMarginY
					)
					glTexture(false)
					glColor(1, 1, 1, 1)
				end
			end
		end
		tracy.ZoneEnd()
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:RankKills:Kills")
		local kills = spGetUnitRulesParam(displayUnitID, "kills")
		if kills and kills > 0 then
			local rankIconSize = math_floor((height * vsy * 0.16))
			local rankIconMarginY = math_floor((height * vsy * 0.07) + 0.5)
			local rankIconMarginX = math_floor((height * vsy * 0.053) + 0.5)
			glColor(0.7, 0.7, 0.7, 0.55)
			glTexture(":l:LuaUI/Images/skull.dds")
			glTexRect(
				backgroundRect[3] - rankIconMarginX - rankIconSize,
				backgroundRect[4] - rankIconMarginY - rankIconSize,
				backgroundRect[3] - rankIconMarginX,
				backgroundRect[4] - rankIconMarginY
			)
			glTexture(false)
			font2:Begin(true)
			font2:SetOutlineColor(0, 0, 0, 1)
			font2:Print(
				"\255\215\215\215" .. kills,
				backgroundRect[3] - rankIconMarginX - (rankIconSize * 0.5),
				backgroundRect[4] - (rankIconMarginY * 2.05) - (fontSize * 0.31),
				fontSize * 0.87,
				"oc"
			)
			font2:End()
		end
		tracy.ZoneEnd()
		tracy.ZoneEnd()
	end

	tracy.ZoneBeginN("W:Info:DrawUnitInfo:Header")

	local unitNameColor = tooltipTitleColor
	if SelectedUnitsCount > 0 then
		if
			displayMode ~= "unitdef"
			or (
				WG.buildmenu
				and (
					activeCmdID
					and activeCmdID < 0
					and (not WG.buildmenu.hoverID or (-activeCmdID == WG.buildmenu.hoverID))
				)
			)
		then
			unitNameColor = "\255\125\255\125"
		end
	end
	local descriptionColor = "\255\240\240\240"
	local healthColor = "\255\100\255\100"

	local labelColor = "\255\205\205\205"
	local valueColor = "\255\255\255\255"
	local valuePlusColor = "\255\180\255\180"
	local valueMinColor = "\255\255\180\180"

	-- custom unit info background
	local width = contentWidth * 0.82
	local height = (backgroundRect[4] - backgroundRect[2]) * (unitDescriptionLines > 1 and 0.495 or 0.6)

	-- unit tooltip
	font:Begin(true)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(
		descriptionColor .. text,
		backgroundRect[3] - width + bgpadding,
		backgroundRect[4] - contentPadding - (fontSize * 2.17),
		fontSize * 0.94,
		"o"
	)
	font:End()

	-- unit name
	local nameFontSize = fontSize * 1.12
	local humanName = unitDefInfo[displayUnitDefID].translatedHumanName
	humanName = string.gsub(humanName, "Scavenger", "Scav")
	if font:GetTextWidth(humanName) * nameFontSize > width * 1.05 then
		while font:GetTextWidth(humanName) * nameFontSize > width do
			humanName = string.sub(humanName, 1, string.len(humanName) - 1)
		end
		humanName = humanName .. "..."
	end
	font2:Begin(true)
	font2:SetOutlineColor(0, 0, 0, 1)
	font2:Print(
		unitNameColor .. humanName,
		backgroundRect[3] - width + bgpadding,
		backgroundRect[4] - contentPadding - (nameFontSize * 0.76),
		nameFontSize,
		"o"
	)
	--font2:End()

	-- custom unit info area
	customInfoArea = {
		math_floor(backgroundRect[3] - width - bgpadding),
		math_floor(backgroundRect[2]),
		math_floor(backgroundRect[3] - bgpadding),
		math_floor(backgroundRect[2] + height),
	}

	if
		displayMode ~= "unitdef"
		or not showBuilderBuildlist
		or not unitDefInfo[displayUnitDefID].buildOptions
		or not (WG.buildmenu and WG.buildmenu.hoverID)
	then
		RectRound(
			customInfoArea[1],
			customInfoArea[2],
			customInfoArea[3],
			customInfoArea[4],
			elementCorner * 0.66,
			1,
			0,
			0,
			0,
			{ 0.25, 0.31, 0.38, 0.18 },
			{ 0.25, 0.31, 0.38, 0.18 }
		)
	end
	tracy.ZoneEnd()

	local contentPaddingLeft = contentPadding * 0.6
	local texSize = fontSize * 0.6

	local leftSideHeight = (backgroundRect[4] - backgroundRect[2]) * 0.47
	local posY1 = math_floor(backgroundRect[2] + leftSideHeight)
		- contentPadding
		- ((math_floor(backgroundRect[2] + leftSideHeight) - math_floor(backgroundRect[2])) * 0.1)
	local posY2 = math_floor(backgroundRect[2] + leftSideHeight)
		- contentPadding
		- ((math_floor(backgroundRect[2] + leftSideHeight) - math_floor(backgroundRect[2])) * 0.38)
	local posY3 = math_floor(backgroundRect[2] + leftSideHeight)
		- contentPadding
		- ((math_floor(backgroundRect[2] + leftSideHeight) - math_floor(backgroundRect[2])) * 0.67)

	local valueY1, valueY2, valueY3 = "", "", ""
	local health, maxHealth, _, _, buildProgress
	tracy.ZoneBeginN("W:Info:DrawUnitInfo:LiveStats")
	if displayUnitID then
		local metalMake, metalUse, energyMake, energyUse = spGetUnitResources(displayUnitID)
		if metalMake then
			local pairedID = spGetUnitRulesParam(displayUnitID, "pairedUnitID")
			if pairedID then
				local mm, mu, em, eu = spGetUnitResources(pairedID)
				if mm then
					metalMake, metalUse, energyMake, energyUse =
						metalMake + mm, metalUse + mu, energyMake + em, energyUse + eu
				end
			end
			valueY1 = (
				metalMake > 0
					and valuePlusColor .. "+" .. (metalMake < 10 and round(metalMake, 1) or round(metalMake, 0)) .. " "
				or ""
			)
				.. (
					metalUse > 0
						and valueMinColor .. "-" .. (metalUse < 10 and round(metalUse, 1) or round(metalUse, 0))
					or ""
				)
			valueY2 = (
				energyMake > 0
					and valuePlusColor .. "+" .. (energyMake < 10 and round(energyMake, 1) or round(energyMake, 0)) .. " "
				or ""
			)
				.. (
					energyUse > 0
						and valueMinColor .. "-" .. (energyUse < 10 and round(energyUse, 1) or round(energyUse, 0))
					or ""
				)
			valueY3 = ""
		end

		-- display health value/bar
		health, maxHealth = spGetUnitHealth(displayUnitID)
		if health then
			local color = bfcolormap[math.clamp(math_floor((health / maxHealth) * 100), 0, 100)]
			valueY3 = BAR.Utilities.ConvertColor(color[1], color[2], color[3]) .. math_floor(health)
		end

		-- display unit owner name
		local teamID = Spring.GetUnitTeam(displayUnitID)
		if mySpec or (myTeamID ~= teamID) then
			local _, playerID, _, isAiTeam = Spring.GetTeamInfo(teamID, false)
			local name = Spring.GetPlayerInfo(playerID, false)
			name = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID))
				or name
			if isAiTeam then
				name = GetAIName(teamID)
			end
			if not mySpec and Spring.GetModOptions().teamcolors_anonymous_mode ~= "disabled" then
				name = anonymousName
			end
			if name then
				local fontSizeOwner = fontSize * 0.87
				--if not mySpec and Spring.GetModOptions().teamcolors_anonymous_mode ~= 'disabled' then
				--	name = ColourString(Spring.GetConfigInt("anonymousColorR", 255)/255, Spring.GetConfigInt("anonymousColorG", 0)/255, Spring.GetConfigInt("anonymousColorB", 0)/255) .. name
				--else
				name = spColorString(Spring.GetTeamColor(teamID)) .. name
				--end
				font2:Print(
					name,
					backgroundRect[3] - bgpadding - bgpadding,
					backgroundRect[2] + (fontSizeOwner * 0.44),
					fontSizeOwner,
					"or"
				)
			end
		end
	else
		valueY3 = healthColor .. unitDefInfo[displayUnitDefID].health
	end
	tracy.ZoneEnd()

	tracy.ZoneBeginN("W:Info:DrawUnitInfo:ResourceIcons")
	glColor(1, 1, 1, 1)
	local texDetailSize = math_floor(texSize * 4)
	if valueY1 ~= "" then
		glTexture(":lr" .. texDetailSize .. "," .. texDetailSize .. ":LuaUI/Images/metal.png")
		glTexRect(
			backgroundRect[1] + contentPaddingLeft - (texSize * 0.6),
			posY1 - texSize,
			backgroundRect[1] + contentPaddingLeft + (texSize * 1.4),
			posY1 + texSize
		)
	end
	if valueY2 ~= "" then
		glTexture(":lr" .. texDetailSize .. "," .. texDetailSize .. ":LuaUI/Images/energy.png")
		glTexRect(
			backgroundRect[1] + contentPaddingLeft - (texSize * 0.6),
			posY2 - texSize,
			backgroundRect[1] + contentPaddingLeft + (texSize * 1.4),
			posY2 + texSize
		)
	end
	if valueY3 ~= "" then
		glTexture(":lr" .. texDetailSize .. "," .. texDetailSize .. ":LuaUI/Images/info_health.png")
		glTexRect(
			backgroundRect[1] + contentPaddingLeft - (texSize * 0.6),
			posY3 - texSize,
			backgroundRect[1] + contentPaddingLeft + (texSize * 1.4),
			posY3 + texSize
		)
	end
	glTexture(false)

	-- metal
	local fontSize2 = fontSize * 0.87
	local contentPaddingLeft = contentPaddingLeft + texSize + (contentPadding * 0.5)
	font2:Print(valueY1, backgroundRect[1] + contentPaddingLeft, posY1 - (fontSize2 * 0.31), fontSize2, "o")
	-- energy
	font2:Print(valueY2, backgroundRect[1] + contentPaddingLeft, posY2 - (fontSize2 * 0.31), fontSize2, "o")
	-- health
	font2:Print(valueY3, backgroundRect[1] + contentPaddingLeft, posY3 - (fontSize2 * 0.31), fontSize2, "o")
	font2:End()
	tracy.ZoneEnd()

	cellRect = nil

	-- draw unit buildoption icons
	if
		displayMode == "unitdef"
		and showBuilderBuildlist
		and unitDefInfo[displayUnitDefID].buildOptions
		and not hideBuildlist
	then
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:BuildOptions")
		gridHeight = math_ceil(height * 0.975)
		local rows = 2
		local colls = math_ceil(#unitDefInfo[displayUnitDefID].buildOptions / rows)
		cellsize = math_floor((math_min(width / colls, gridHeight / rows)) + 0.5)
		if cellsize < gridHeight / 3 then
			rows = 3
			colls = math_ceil(#unitDefInfo[displayUnitDefID].buildOptions / rows)
			cellsize = math_floor((math_min(width / colls, gridHeight / rows)) + 0.5)
		end

		-- draw grid (bottom right to top left)
		local cellID = #unitDefInfo[displayUnitDefID].buildOptions
		cellPadding = math_floor((cellsize * 0.022) + 0.5)
		-- Clear and reuse cellRect table
		if not cellRect then
			cellRect = {}
		else
			for i = #cellRect, 1, -1 do
				cellRect[i] = nil
			end
		end
		for row = 1, rows do
			for coll = 1, colls do
				if unitDefInfo[displayUnitDefID].buildOptions[cellID] then
					local uDefID = unitDefInfo[displayUnitDefID].buildOptions[cellID]
					cellRect[cellID] = {
						math_floor(customInfoArea[3] - cellPadding - (coll * cellsize)),
						math_floor(customInfoArea[2] + cellPadding + ((row - 1) * cellsize)),
						math_floor(customInfoArea[3] - cellPadding - ((coll - 1) * cellsize)),
						math_floor(customInfoArea[2] + cellPadding + (row * cellsize)),
					}
					local disabled = (unitRestricted[uDefID] or unitDisabled[uDefID])
					if disabled then
						glColor(0.4, 0.4, 0.4, 1)
					else
						glColor(1, 1, 1, 1)
					end
					UiUnit(
						cellRect[cellID][1] + cellPadding,
						cellRect[cellID][2] + cellPadding,
						cellRect[cellID][3],
						cellRect[cellID][4],
						cellPadding * 1.3,
						1,
						1,
						1,
						1,
						0.1,
						nil,
						disabled and 0 or nil,
						"#" .. uDefID,
						(unitDefInfo[uDefID].icontype and ":l:" .. unitDefInfo[uDefID].icontype or nil),
						groups[unitGroup[uDefID]],
						{ unitDefInfo[uDefID].metalCost, unitDefInfo[uDefID].energyCost }
					)
				end
				cellID = cellID - 1
				if cellID <= 0 then
					break
				end
			end
			if cellID <= 0 then
				break
			end
		end
		glTexture(false)
		glColor(1, 1, 1, 1)
		tracy.ZoneEnd()

		-- draw transported unit list
	elseif
		displayMode == "unit"
		and unitDefInfo[displayUnitDefID].transport
		and (Spring.GetUnitIsTransporting(displayUnitID) and #Spring.GetUnitIsTransporting(displayUnitID) or 0) > 0
	then
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:Transported")
		local units = Spring.GetUnitIsTransporting(displayUnitID)
		if #units > 0 then
			gridHeight = math_ceil(height * 0.975)
			local rows = 2
			local colls = math_ceil(#units / rows)
			cellsize = math_floor((math_min(width / colls, gridHeight / rows)) + 0.5)
			if cellsize < gridHeight / 3 then
				rows = 3
				colls = math_ceil(#units / rows)
				cellsize = math_floor((math_min(width / colls, gridHeight / rows)) + 0.5)
			end

			-- draw grid (bottom right to top left)
			local cellID = #units
			cellPadding = math_floor((cellsize * 0.022) + 0.5)
			cornerSize = math_max(1, cellPadding * 0.9)
			-- Clear and reuse cellRect table
			if not cellRect then
				cellRect = {}
			else
				for i = #cellRect, 1, -1 do
					cellRect[i] = nil
				end
			end
			for row = 1, rows do
				for coll = 1, colls do
					if units[cellID] then
						local uDefID = spGetUnitDefID(units[cellID])
						cellRect[cellID] = {
							math_floor(customInfoArea[3] - cellPadding - (coll * cellsize)),
							math_floor(customInfoArea[2] + cellPadding + ((row - 1) * cellsize)),
							math_floor(customInfoArea[3] - cellPadding - ((coll - 1) * cellsize)),
							math_floor(customInfoArea[2] + cellPadding + (row * cellsize)),
						}
						UiUnit(
							cellRect[cellID][1] + cellPadding,
							cellRect[cellID][2] + cellPadding,
							cellRect[cellID][3],
							cellRect[cellID][4],
							cellPadding * 1.3,
							1,
							1,
							1,
							1,
							0.1,
							nil,
							nil,
							"#" .. uDefID,
							(unitDefInfo[uDefID].icontype and ":l:" .. unitDefInfo[uDefID].icontype or nil),
							groups[unitGroup[uDefID]],
							{ unitDefInfo[uDefID].metalCost, unitDefInfo[uDefID].energyCost }
						)
					end
					cellID = cellID - 1
					if cellID <= 0 then
						break
					end
				end
				if cellID <= 0 then
					break
				end
			end
			glTexture(false)
			glColor(1, 1, 1, 1)
		end
		tracy.ZoneEnd()
	else
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:StatsText")
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:StatsText:Collect")
		-- unit/unitdef info (without buildoptions)

		contentPadding = contentPadding * 0.95
		local contentPaddingLeft = customInfoArea[1] + contentPadding

		-- Use string buffer for concatenation to reduce allocations
		clearStringBuffer()
		local bufferIndex = 0
		local separator = ""
		local infoFontsize = fontSize * 0.89
		-- to determine what to show in what order
		local function addTextInfo(label, value)
			bufferIndex = bufferIndex + 1
			stringBuffer[bufferIndex] = labelColor
			bufferIndex = bufferIndex + 1
			stringBuffer[bufferIndex] = separator
			bufferIndex = bufferIndex + 1
			stringBuffer[bufferIndex] = string.upper(label:sub(1, 1))
			bufferIndex = bufferIndex + 1
			stringBuffer[bufferIndex] = label:sub(2)
			bufferIndex = bufferIndex + 1
			stringBuffer[bufferIndex] = valueColor
			if value and label ~= "" then
				bufferIndex = bufferIndex + 1
				stringBuffer[bufferIndex] = " "
				bufferIndex = bufferIndex + 1
				stringBuffer[bufferIndex] = value
			end
			separator = ",   "
		end

		-- unit specific info
		if unitDefInfo[displayUnitDefID].mindps then
			mindps = unitDefInfo[displayUnitDefID].mindps
		end
		if unitDefInfo[displayUnitDefID].maxdps then
			maxdps = unitDefInfo[displayUnitDefID].maxdps
		end
		if unitDefInfo[displayUnitDefID].minemp then
			minemp = unitDefInfo[displayUnitDefID].minemp
		end
		if unitDefInfo[displayUnitDefID].maxemp then
			maxemp = unitDefInfo[displayUnitDefID].maxemp
		end
		if unitDefInfo[displayUnitDefID].range then
			range = unitDefInfo[displayUnitDefID].range
		end

		-- get unit specific data
		if displayMode == "unit" then
			-- get lots of unit info from functions: https://springrts.com/wiki/Lua_SyncedRead
			if unitDefInfo[displayUnitDefID].mainWeapon ~= nil then
				maxRange = Spring.GetUnitWeaponState(displayUnitID, unitDefInfo[displayUnitDefID].mainWeapon, "range")
			else
				maxRange = range
			end
			if not exp then
				exp = spGetUnitExperience(displayUnitID)
			end
		else
			-- get unitdef specific data
			if unitDefInfo[displayUnitDefID].maxWeaponRange then
				maxRange = range
			end
		end

		if unitDefInfo[displayUnitDefID].weapons then
			local reloadTimeSpeedup = 1.0
			local currentReloadTime = unitDefInfo[displayUnitDefID].reloadTime
			if exp and exp > 0.009 then
				addTextInfo(BAR.I18N("ui.info.xp"), round(exp, 2))
				addTextInfo(
					BAR.I18N("ui.info.maxhealth"),
					"+" .. round((maxHealth / unitDefInfo[displayUnitDefID].health - 1) * 100, 0) .. "%"
				)
				currentReloadTime =
					spGetUnitWeaponState(displayUnitID, unitDefInfo[displayUnitDefID].mainWeapon, "reloadTimeXP")
				if unitDefInfo[displayUnitDefID].reloadTime then
					reloadTimeSpeedup = currentReloadTime / unitDefInfo[displayUnitDefID].reloadTime
					local reloadTimeSpeedupPercentage = tonumber(round((1 - reloadTimeSpeedup) * 100, 0))
					if reloadTimeSpeedupPercentage > 0 then
						addTextInfo(BAR.I18N("ui.info.reload"), "-" .. reloadTimeSpeedupPercentage .. "%")
					end
				end
			end

			-- basic dps display
			if mindps and mindps > 0 and mindps == maxdps then
				local dps = round(mindps / reloadTimeSpeedup, 0)
				addTextInfo(BAR.I18N("ui.info.dps"), dps)

			-- dps range
			elseif mindps ~= maxdps then
				local min = round(mindps / reloadTimeSpeedup, 0)
				local max = round(maxdps / reloadTimeSpeedup, 0)
				addTextInfo("DPS", min .. "-" .. max)
			end

			-- emp dps display
			if minemp and minemp > 0 and minemp == maxemp then
				local emp = round(minemp / reloadTimeSpeedup, 0)
				addTextInfo("DPS(EMP)", emp)

			-- more emp dps
			elseif minemp ~= maxemp then
				local min = round(minemp / reloadTimeSpeedup, 0)
				local max = round(maxemp / reloadTimeSpeedup, 0)
				addTextInfo("DPS(EMP)", min .. "-" .. max)
			end

			if unitDefInfo[displayUnitDefID].maxCoverage then
				addTextInfo(BAR.I18N("ui.info.coverrange"), unitDefInfo[displayUnitDefID].maxCoverage)
			elseif maxRange and not unitDefInfo[displayUnitDefID].shieldOnly then
				addTextInfo(BAR.I18N("ui.info.weaponrange"), math_floor(maxRange))
			end
			if currentReloadTime and currentReloadTime > 0 then
				addTextInfo(BAR.I18N("ui.info.reloadtime"), round(currentReloadTime, 2))
			end

			if unitDefInfo[displayUnitDefID].energyPerShot then
				addTextInfo(BAR.I18N("ui.info.energyshot"), unitDefInfo[displayUnitDefID].energyPerShot)
			end
			if unitDefInfo[displayUnitDefID].metalPerShot then
				addTextInfo(BAR.I18N("ui.info.metalshot"), unitDefInfo[displayUnitDefID].metalPerShot)
			end
		end
		-- shield display
		if unitDefInfo[displayUnitDefID].shieldCapacity then
			addTextInfo(BAR.I18N("ui.info.shieldcapacity"), unitDefInfo[displayUnitDefID].shieldCapacity)
			addTextInfo(BAR.I18N("ui.info.shieldrange"), unitDefInfo[displayUnitDefID].shieldRange)
			addTextInfo(BAR.I18N("ui.info.shieldrechargerate"), unitDefInfo[displayUnitDefID].shieldRechargeRate)
			addTextInfo(BAR.I18N("ui.info.shieldrechargecost"), unitDefInfo[displayUnitDefID].shieldRechargeCost)
		end

		if unitDefInfo[displayUnitDefID].stealth then
			addTextInfo(BAR.I18N("ui.info.stealthy"), nil)
		end

		if unitDefInfo[displayUnitDefID].cloakCost then
			if unitDefInfo[displayUnitDefID].cloakCostMoving then
				addTextInfo(
					BAR.I18N("ui.info.cloakcost"),
					unitDefInfo[displayUnitDefID].cloakCost .. "/" .. unitDefInfo[displayUnitDefID].cloakCostMoving
				)
			else
				addTextInfo(BAR.I18N("ui.info.cloakcost"), unitDefInfo[displayUnitDefID].cloakCost)
			end
		end

		if unitDefInfo[displayUnitDefID].speed then
			addTextInfo(BAR.I18N("ui.info.speed"), unitDefInfo[displayUnitDefID].speed)
		elseif unitDefInfo[displayUnitDefID].speedMin then
			local min = unitDefInfo[displayUnitDefID].speedMin
			local max = unitDefInfo[displayUnitDefID].speedMax
			addTextInfo(BAR.I18N("ui.info.speed"), min .. "-" .. max)
		end
		if unitDefInfo[displayUnitDefID].reverseSpeed then
			addTextInfo(BAR.I18N("ui.info.reversespeed"), unitDefInfo[displayUnitDefID].reverseSpeed)
		end

		if unitDefInfo[displayUnitDefID].buildSpeed then
			addTextInfo(BAR.I18N("ui.info.buildpower"), unitDefInfo[displayUnitDefID].buildSpeed)
		end

		--if unitDefInfo[displayUnitDefID].armorType and unitDefInfo[displayUnitDefID].armorType ~= 'standard' then
		--	addTextInfo('armor', unitDefInfo[displayUnitDefID].armorType)
		--end

		if unitDefInfo[displayUnitDefID].sightDistance then
			addTextInfo(BAR.I18N("ui.info.los"), round(unitDefInfo[displayUnitDefID].sightDistance, 0))
		end
		if
			unitDefInfo[displayUnitDefID].airSightDistance
			and (unitDefInfo[displayUnitDefID].airUnit or unitDefInfo[displayUnitDefID].isAaUnit)
		then
			addTextInfo(BAR.I18N("ui.info.airlos"), round(unitDefInfo[displayUnitDefID].airSightDistance, 0))
		end
		if unitDefInfo[displayUnitDefID].radarDistance then
			addTextInfo(BAR.I18N("ui.info.radar"), round(unitDefInfo[displayUnitDefID].radarDistance, 0))
		end
		if unitDefInfo[displayUnitDefID].sonarDistance then
			addTextInfo(BAR.I18N("ui.info.sonar"), round(unitDefInfo[displayUnitDefID].sonarDistance, 0))
		end
		if unitDefInfo[displayUnitDefID].radarDistanceJam then
			addTextInfo(BAR.I18N("ui.info.jamrange"), round(unitDefInfo[displayUnitDefID].radarDistanceJam, 0))
		end
		if unitDefInfo[displayUnitDefID].sonarDistanceJam then
			addTextInfo(BAR.I18N("ui.info.sonarjamrange"), round(unitDefInfo[displayUnitDefID].sonarDistanceJam, 0))
		end
		if unitDefInfo[displayUnitDefID].seismicDistance then
			addTextInfo(BAR.I18N("ui.info.seismic"), unitDefInfo[displayUnitDefID].seismicDistance)
		end
		--addTextInfo('mass', round(Spring.GetUnitMass(displayUnitID),0))
		--addTextInfo('radius', round(Spring.GetUnitRadius(displayUnitID),0))
		--addTextInfo('height', round(Spring.GetUnitHeight(displayUnitID),0))

		if unitDefInfo[displayUnitDefID].metalmaker then
			addTextInfo(BAR.I18N("ui.info.eneededforconversion"), unitDefInfo[displayUnitDefID].metalmaker[1])
			addTextInfo(
				BAR.I18N("ui.info.convertedm"),
				round(
					unitDefInfo[displayUnitDefID].metalmaker[1] / (1 / unitDefInfo[displayUnitDefID].metalmaker[2]),
					1
				)
			)
		end
		if unitDefInfo[displayUnitDefID].energyStorage > 0 then
			addTextInfo(BAR.I18N("ui.info.estorage"), unitDefInfo[displayUnitDefID].energyStorage)
		end
		if unitDefInfo[displayUnitDefID].metalStorage > 0 then
			addTextInfo(BAR.I18N("ui.info.mstorage"), unitDefInfo[displayUnitDefID].metalStorage)
		end

		if unitDefInfo[displayUnitDefID].transport then
			if unitDefInfo[displayUnitDefID].transport[1] < 5001 then
				addTextInfo(BAR.I18N("ui.info.transport_light", { highlightColor = valueColor }), nil)
			end
			if unitDefInfo[displayUnitDefID].transport[1] > 5000 then
				addTextInfo(BAR.I18N("ui.info.transport_heavy", { highlightColor = valueColor }), nil)
			end
			addTextInfo(BAR.I18N("ui.info.transportcapacity"), unitDefInfo[displayUnitDefID].transport[3])
		end
		tracy.ZoneEnd()

		-- Build final text from buffer
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:StatsText:Wrap")
		local text = table.concat(stringBuffer)
		text, _ = font:WrapText(
			text,
			((backgroundRect[3] - bgpadding - bgpadding - bgpadding) - (backgroundRect[1] + contentPaddingLeft))
				* (loadedFontSize / infoFontsize)
		)

		-- prune number of lines
		local lines = string_lines(text)
		clearStringBuffer()
		bufferIndex = 0
		for i, line in pairs(lines) do
			bufferIndex = bufferIndex + 1
			stringBuffer[bufferIndex] = line
			-- only 4 fully fit, but showing 5, so the top part of text shows and indicates there is more to see somehow
			if i == 5 then
				break
			end
			if i < 5 then
				bufferIndex = bufferIndex + 1
				stringBuffer[bufferIndex] = "\n"
			end
		end
		text = table.concat(stringBuffer)
		lines = nil
		tracy.ZoneEnd()

		-- display unit(def) info text
		tracy.ZoneBeginN("W:Info:DrawUnitInfo:StatsText:Print")
		font:Begin(true)
		font:SetTextColor(1, 1, 1, 1)
		font:SetOutlineColor(0.1, 0.1, 0.1, 1)
		font:Print(
			text,
			customInfoArea[3] - width + (width * 0.025),
			customInfoArea[4] - contentPadding - (infoFontsize * 0.55),
			infoFontsize,
			"o"
		)
		font:End()
		tracy.ZoneEnd()

		tracy.ZoneEnd()
	end
	tracy.ZoneEnd()
end

local function drawEngineTooltip()
	tracy.ZoneBeginN("W:Info:DrawEngineTooltip")
	local mouseX, mouseY, lmb, mmb, rmb, mouseOffScreen, cameraPanMode = spGetMouseState()
	if not cameraPanMode and not mouseOffScreen then
		local fontSize = unitWindowAPI.fontSize((height * vsy * 0.11) * (0.95 - ((1 - ui_scale) * 0.5)))
		if showEngineTooltip then
			-- display default plaintext engine tooltip
			local text, _ = font:WrapText(currentTooltip, contentWidth * (loadedFontSize / fontSize))
			font:Begin(true)
			font:SetTextColor(1, 1, 1, 1)
			font:SetOutlineColor(0.1, 0.1, 0.1, 1)
			font:Print(
				text,
				backgroundRect[1] + contentPadding,
				backgroundRect[4] - contentPadding - (fontSize * 0.8),
				fontSize,
				"o"
			)
			font:End()
		else
			local heightStep = (fontSize * 1.4)
			-- Only trace screen ray if we don't have a custom hover (e.g., from PIP window)
			if not customHoverType then
				hoverType, hoverData = spTraceScreenRay(mouseX, mouseY)
			end
			if hoverType == "ground" then
				local desc, coords = spTraceScreenRay(mouseX, mouseY, true)
				local groundType1, groundType2, metal, hardness, tankSpeed, botSpeed, hoverSpeed, shipSpeed, receiveTracks =
					Spring.GetGroundInfo(coords[1], coords[3])
				local text = ""
				local height = 0
				font:Begin(true)
				font:SetTextColor(1, 1, 1, 1)
				font:SetOutlineColor(0.1, 0.1, 0.1, 1)
				if displayMapPosition then
					font:Print(
						tooltipValueColor .. math.floor(hoverData[1]) .. ",",
						backgroundRect[1] + contentPadding,
						backgroundRect[4] - contentPadding - (fontSize * 0.8) - height,
						fontSize,
						"o"
					)
					font:Print(
						math.floor(hoverData[3]),
						backgroundRect[1] + contentPadding + (fontSize * 3.2),
						backgroundRect[4] - contentPadding - (fontSize * 0.8) - height,
						fontSize,
						"o"
					)
					font:Print(
						tooltipLabelTextColor
							.. BAR.I18N("ui.info.elevation")
							.. "  "
							.. tooltipValueColor
							.. math.floor(Spring.GetGroundHeight(coords[1], coords[3])),
						backgroundRect[1] + contentPadding + (fontSize * 6.6),
						backgroundRect[4] - contentPadding - (fontSize * 0.8) - height,
						fontSize,
						"o"
					)
					height = height + heightStep
				end
				if tankSpeed ~= 1 or botSpeed ~= 1 or hoverSpeed ~= 1 or (shipSpeed ~= 1 and coords[2] <= 0) then
					text = ""
					if tankSpeed ~= 1 then
						text = text
							.. (text ~= "" and "   " or "")
							.. tooltipLabelTextColor
							.. BAR.I18N("ui.info.tank")
							.. " "
							.. tooltipValueColor
							.. math.floor(tankSpeed * 100)
							.. "%"
					end
					if botSpeed ~= 1 then
						text = text
							.. (text ~= "" and "   " or "")
							.. tooltipLabelTextColor
							.. BAR.I18N("ui.info.bot")
							.. " "
							.. tooltipValueColor
							.. math.floor(botSpeed * 100)
							.. "%"
					end
					if hoverSpeed ~= 1 then
						text = text
							.. (text ~= "" and "   " or "")
							.. tooltipLabelTextColor
							.. BAR.I18N("ui.info.hover")
							.. " "
							.. tooltipValueColor
							.. math.floor(hoverSpeed * 100)
							.. "%"
					end
					if shipSpeed ~= 1 and coords[2] <= 0 then
						text = text
							.. (text ~= "" and "   " or "")
							.. tooltipLabelTextColor
							.. BAR.I18N("ui.info.ship")
							.. " "
							.. tooltipValueColor
							.. math.floor(shipSpeed * 100)
							.. "%"
					end
					if groundType2 and groundType2 ~= "" then
						font2:Begin(true)
						font2:SetOutlineColor(0, 0, 0, 1)
						font2:Print(
							tooltipLabelTextColor .. groundType2,
							backgroundRect[1] + contentPadding,
							backgroundRect[4] - contentPadding - (fontSize * 1) - height,
							(fontSize * 1.2),
							"o"
						)
						font2:End()
						height = height + (fontSize * 0.25)
						height = height + heightStep
					end
					font:Print(
						tooltipDarkTextColor .. BAR.I18N("ui.info.speedmultipliers") .. "   " .. text,
						backgroundRect[1] + contentPadding,
						backgroundRect[4] - contentPadding - (fontSize * 0.8) - height,
						fontSize,
						"o"
					)
				elseif not displayMapPosition then
					emptyInfo = true
				end
				--if metal > 0 then
				--	height = height + heightStep
				--	font:Print(tooltipLabelTextColor..Spring.I18N('ui.info.metal')..' '..tooltipValueColor..math.floor(metal), backgroundRect[1] + contentPadding, backgroundRect[4] - contentPadding - (fontSize * 0.8) - height, fontSize, "o")
				--end
				--if hardness ~= 1 then
				--	height = height + heightStep
				--	font:Print(tooltipLabelTextColor..Spring.I18N('ui.info.hardness')..' '..tooltipValueColor..math.floor(hardness), backgroundRect[1] + contentPadding, backgroundRect[4] - contentPadding - (fontSize * 0.8) - height, fontSize, "o")
				--end
				font:End()
			elseif hoverType == "feature" then
				local featureDefID = Spring.GetFeatureDefID(hoverData)
				local text = FeatureDefs[featureDefID].tooltip
				local height = 0
				if text == "" then
					text = FeatureDefs[featureDefID].translatedDescription
				end
				if text and text ~= "" then
					font2:Begin(true)
					font2:SetOutlineColor(0, 0, 0, 1)
					font2:Print(
						tooltipTitleColor .. text,
						backgroundRect[1] + contentPadding,
						backgroundRect[4] - contentPadding - (fontSize * 1.2) - height,
						(fontSize * 1.4),
						"o"
					)
					font2:End()
					height = height + (fontSize * 0.5)
				end
				font:Begin(true)
				font:SetTextColor(1, 1, 1, 1)
				font:SetOutlineColor(0.1, 0.1, 0.1, 1)
				text = ""
				local metal, _, energy, _ = Spring.GetFeatureResources(hoverData)
				if energy > 0 then
					height = height + heightStep
					text = tooltipLabelTextColor
						.. BAR.I18N("ui.info.energy")
						.. "  \255\255\255\000"
						.. string.formatSI(energy)
					font:Print(
						text,
						backgroundRect[1] + contentPadding,
						backgroundRect[4] - contentPadding - (fontSize * 0.8) - height,
						fontSize,
						"o"
					)
				end
				if metal > 0 then
					height = height + heightStep
					text = tooltipLabelTextColor
						.. BAR.I18N("ui.info.metal")
						.. "  "
						.. tooltipValueColor
						.. string.formatSI(metal)
					font:Print(
						text,
						backgroundRect[1] + contentPadding,
						backgroundRect[4] - contentPadding - (fontSize * 0.8) - height,
						fontSize,
						"o"
					)
				end
				font:End()
			else
				emptyInfo = true
			end
		end
	else
		if cameraPanMode and #selectedUnits > 0 then
			__spectator_info_checkChanges()
		else
			emptyInfo = true
		end
	end
	tracy.ZoneEnd()
end

local function drawInfo()
	tracy.ZoneBeginN("W:Info:DrawInfo")
	emptyInfo = false

	contentPadding = (height * vsy * 0.075) * (0.95 - ((1 - ui_scale) * 0.5))
	contentWidth = backgroundRect[3] - backgroundRect[1] - contentPadding - contentPadding

	if displayMode == "selection" then
		drawSelection()
	elseif displayMode ~= "text" and displayUnitDefID then
		drawUnitInfo()
	else
		drawEngineTooltip()
	end
	tracy.ZoneEnd()
end

function widget:RenderDockedInfo(draw, content)
	local screenRect = backgroundRect
	backgroundRect = { 0, 0, width * vsx, height * vsy }
	if content then customInfoArea, cellRect = {}, nil end
	draw()
	backgroundRect = screenRect
	if content then
		local function moveRect(rect)
			if rect and rect[4] then
				rect[1], rect[2] = rect[1] + screenRect[1], rect[2] + screenRect[2]
				rect[3], rect[4] = rect[3] + screenRect[1], rect[4] + screenRect[2]
			end
		end
		moveRect(customInfoArea)
		for _, rect in pairs(cellRect or {}) do moveRect(rect) end
	end
end

local function LeftMouseButton(unitDefID, unitTable)
	local alt, ctrl, meta, shift = spGetModKeyState()
	local acted = false
	if not ctrl then
		-- select units of icon type
		if alt or meta then
			acted = true
			spSelectUnitArray({ unitTable[1] }) -- only 1
		else
			acted = true
			spSelectUnitArray(unitTable)
		end
	else
		-- select all units of the icon type
		local sorted = spGetTeamUnitsSorted(myTeamID)
		local units = sorted[unitDefID]
		if units then
			acted = true
			spSelectUnitArray(units, shift)
		end
	end
	selectedUnits = spGetSelectedUnits()
	SelectedUnitsCount = spGetSelectedUnitsCount()
	if acted then
		Spring.PlaySoundFile(sound_button, 0.5, "ui")
	end
end

local function MiddleMouseButton(unitDefID, unitTable)
	local _, ctrl, _, _ = spGetModKeyState()
	if ctrl then
		-- center the view on the entire selection
		Spring.SendCommands(viewSelectionCmd)
	else
		-- center the view on this type on unit
		spSelectUnitArray(unitTable)
		Spring.SendCommands(viewSelectionCmd)
		spSelectUnitArray(selectedUnits)
	end
	selectedUnits = spGetSelectedUnits()
	SelectedUnitsCount = spGetSelectedUnitsCount()
	Spring.PlaySoundFile(sound_button, 0.5, "ui")
end

local function RightMouseButton(unitDefID, unitTable)
	local _, ctrl, _, _ = spGetModKeyState()

	-- remove selected units of icon type
	-- Clear and reuse map table instead of creating new one
	for k in pairs(rightMouseButtonMap) do
		rightMouseButtonMap[k] = nil
	end
	for i = 1, #selectedUnits do
		rightMouseButtonMap[selectedUnits[i]] = true
	end
	for _, uid in ipairs(unitTable) do
		rightMouseButtonMap[uid] = nil
		if ctrl then
			break -- only remove 1 unit
		end
	end
	spSelectUnitMap(rightMouseButtonMap)
	selectedUnits = spGetSelectedUnits()
	SelectedUnitsCount = spGetSelectedUnitsCount()
	Spring.PlaySoundFile(sound_button2, 0.5, "ui")
end

function widget:MousePress(x, y, button)
	if Spring.IsGUIHidden() then
		return
	end
	if
		infoShows and math_isInRect(x, y, backgroundRect[1], backgroundRect[2], backgroundRect[3], backgroundRect[4])
	then
		return true
	end
end

-- makes sure it gets unloaded at a free spot
local mapSizeX, mapSizeZ = Game.mapSizeX, Game.mapSizeZ
local function unloadTransport(transportID, unitID, x, z, shift, depth)
	if not depth then
		depth = 1
	end
	local radius = 20 * depth
	local orgX, orgZ = x, z
	local y = Spring.GetGroundHeight(x, z)
	local unitSphereRadius = 60 -- too low value will result in unload conflicts
	local areaUnits = Spring.GetUnitsInSphere(x, y, z, unitSphereRadius)
	if #areaUnits == 0 then -- unblocked spot!
		unloadParams[1], unloadParams[2], unloadParams[3], unloadParams[4] = x, y, z, unitID
		Spring.GiveOrderToUnit(transportID, CMD.UNLOAD_UNIT, unloadParams, shift and shiftTable or emptyTable)
	else
		-- unload is blocked by unit at ground just lets find free alternative spot in a radius around it
		local samples = 8
		local sideAngle = (math.pi * 2) / samples
		local foundUnloadSpot = false
		for i = 1, samples + 1 do
			x = x + (radius * math.cos(i * sideAngle))
			z = z + (radius * math.sin(i * sideAngle))
			if x > 0 and z > 0 and x < mapSizeX and z < mapSizeZ then
				y = Spring.GetGroundHeight(x, z)
				areaUnits = Spring.GetUnitsInSphere(x, y, z, unitSphereRadius)
				if #areaUnits == 0 then -- unblocked spot!
					local areaFeatures = Spring.GetFeaturesInSphere(x, y, z, unitSphereRadius)
					if #areaFeatures == 0 then
						unloadParams[1], unloadParams[2], unloadParams[3], unloadParams[4] = x, y, z, unitID
						Spring.GiveOrderToUnit(
							transportID,
							CMD.UNLOAD_UNIT,
							unloadParams,
							shift and shiftTable or emptyTable
						)
						foundUnloadSpot = true
						break
					end
				end
			end
		end
		-- try again with increased radius
		if not foundUnloadSpot and depth < 15 then -- limit depth for safety
			unloadTransport(transportID, unitID, orgX, orgZ, shift, depth + 1)
		end
	end
end

function widget:MouseRelease(x, y, button)
	if Spring.IsGUIHidden() then
		return
	end

	if
		displayMode
		and customInfoArea
		and math_isInRect(x, y, customInfoArea[1], customInfoArea[2], customInfoArea[3], customInfoArea[4])
	then
		-- selection
		if displayMode == "selection" and selectionCells and selectionCells[1] and cellRect then
			for cellID, unitDefID in pairs(selectionCells) do
				if
					cellRect[cellID]
					and math_isInRect(
						x,
						y,
						cellRect[cellID][1],
						cellRect[cellID][2],
						cellRect[cellID][3],
						cellRect[cellID][4]
					)
				then
					local unitTable = nil
					local index = 0
					for udid, uTable in pairs(selUnitsSorted) do
						if udid == unitDefID then
							unitTable = uTable
							break
						end
						index = index + 1
					end
					if unitTable == nil then
						return -1
					end

					if button == 1 then
						LeftMouseButton(unitDefID, unitTable)
					elseif button == 2 then
						MiddleMouseButton(unitDefID, unitTable)
					elseif button == 3 then
						RightMouseButton(unitDefID, unitTable)
					end
					return -1
				end
			end
		end

		-- transported unit list
		if displayMode == "unit" and button == 1 then
			local units = Spring.GetUnitIsTransporting(displayUnitID)
			if units and #units > 0 then
				for cellID, unitID in pairs(units) do
					if
						cellRect[cellID]
						and math_isInRect(
							x,
							y,
							cellRect[cellID][1],
							cellRect[cellID][2],
							cellRect[cellID][3],
							cellRect[cellID][4]
						)
					then
						local x, y, z = Spring.GetUnitPosition(displayUnitID)
						local alt, ctrl, meta, shift = spGetModKeyState()
						if shift then
							local commandCount = Spring.GetUnitCommandCount(displayUnitID)
							if commandCount > 0 then
								local cmdID, _, cmdTag, moveX, _, moveZ =
									Spring.GetUnitCurrentCommand(displayUnitID, commandCount)
								if cmdID == CMD.MOVE and moveZ then
									x, z = moveX, moveZ
									-- remove the last move command (to replace it with the unload cmd after)
									Spring.GiveOrderToUnit(displayUnitID, CMD.REMOVE, cmdTag)
								end
							end
						end
						unloadTransport(displayUnitID, unitID, math_floor(x), math_floor(z), shift)
						return -1
					end
				end
			end
		end
	end
	return -1
end

function widget:DrawUnitContent()
	tracy.ZoneBeginN("W:Info:DrawScreen")
	self:UpdateSpectatorDock()
	glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)
	local x, y, b, b2, b3, mouseOffScreen, cameraPanMode = spGetMouseState()

	if not alwaysShow and (cameraPanMode or mouseOffScreen) and SelectedUnitsCount == 0 and not isPregame then
		tracy.ZoneEnd()
		return false
	end

	if not __spectator_info_infoTex then
		tracy.ZoneBeginN("W:Info:DrawScreen:CreateInfoTexture")
		local ss = WG.FlowUI.supersample or 2
		__spectator_info_infoTex = gl.CreateTexture(math_floor(width * vsx) * ss, math_floor(height * vsy) * ss, {
			target = GL.TEXTURE_2D,
			format = GL.RGBA8,
			fbo = true,
		})
		tracy.ZoneEnd()
	end
	local warmedDisplayUnitpicThisFrame = false
	if
		displayMode ~= "selection"
		and displayUnitDefID
		and unitDefInfo[displayUnitDefID].buildPic
		and not selectionUnitpicWarm.warmed[displayUnitDefID]
	then
		tracy.ZoneBeginN("W:Info:DisplayUnitpicWarmup")
		warmedDisplayUnitpicThisFrame = true
		if glTexture("#" .. displayUnitDefID) then
			selectionUnitpicWarm.warmed[displayUnitDefID] = true
		end
		glTexture(false)
		tracy.ZoneEnd()
	end
	local selectionUnitpicsWarmDone = true
	local warmedSelectionUnitpicThisFrame = false
	if not warmedDisplayUnitpicThisFrame and selectionUnitpicWarm.count > 0 then
		warmedSelectionUnitpicThisFrame = true
		selectionUnitpicsWarmDone = flushSelectionUnitpicWarmQueue()
	end
	if
		__spectator_info_infoTex
		and __spectator_info_updateTex
		and selectionUnitpicsWarmDone
		and not warmedSelectionUnitpicThisFrame
		and not warmedDisplayUnitpicThisFrame
	then
		tracy.ZoneBeginN("W:Info:DrawScreen:RenderInfoTexture")
		__spectator_info_updateTex = nil
		gl.R2tHelper.RenderToTexture(__spectator_info_infoTex, function()
			gl.Translate(-1, -1, 0)
			gl.Scale(2 / (width * vsx), 2 / (height * vsy), 0)
			self:RenderDockedInfo(drawInfo, true)
		end, true)
		tracy.ZoneEnd()
	end

	local showContent = alwaysShow or not emptyInfo or (isPregame and (not mySpec or displayMapPosition))
	if showContent then
		unitWindowAPI.drawFrame(false)
		if __spectator_info_infoTex then
			tracy.ZoneBeginN("W:Info:DrawScreen:BlendTextures")
			gl.R2tHelper.BlendTexRect(
				__spectator_info_infoTex,
				backgroundRect[1],
				backgroundRect[2],
				backgroundRect[3],
				backgroundRect[4],
				true
			)
			tracy.ZoneEnd()
		end
	end

	-- widget hovered
	if
		infoShows and math_isInRect(x, y, backgroundRect[1], backgroundRect[2], backgroundRect[3], backgroundRect[4])
	then
		tracy.ZoneBeginN("W:Info:DrawScreen:Hover")

		Spring.SetMouseCursor("cursornormal")

		-- selection grid
		if displayMode == "selection" and selectionCells and selectionCells[1] and cellRect then
			for cellID, unitDefID in pairs(selectionCells) do
				if
					cellRect[cellID]
					and math_isInRect(
						x,
						y,
						cellRect[cellID][1],
						cellRect[cellID][2],
						cellRect[cellID][3],
						cellRect[cellID][4]
					)
				then
					local cellZoom = hoverCellZoom
					local color = { 1, 1, 1 }
					if b then
						cellZoom = clickCellZoom
						color = { 0.36, 0.8, 0.3 }
					elseif b2 then
						cellZoom = clickCellZoom
						color = { 1, 0.66, 0.1 }
					elseif b3 then
						cellZoom = rightclickCellZoom
						color = { 1, 0.1, 0.1 }
					end
					cellZoom = cellZoom + math_min(0.33 * cellZoom * ((gridHeight / cellsize) - 2), 0.15) -- add extra zoom when small icons
					drawSelectionCell(
						cellID,
						selectionCells[cellID],
						texOffset + cellZoom,
						{ color[1], color[2], color[3], 0.1 }
					)
					-- highlight
					glBlending(GL_SRC_ALPHA, GL_ONE)
					if b or b2 or b3 then
						RectRound(
							cellRect[cellID][1] + cellPadding,
							cellRect[cellID][2] + cellPadding,
							cellRect[cellID][3],
							cellRect[cellID][4],
							cellPadding * 0.9,
							1,
							1,
							1,
							1,
							{ color[1], color[2], color[3], (b or b2 or b3) and 0.4 or 0.2 },
							{ color[1], color[2], color[3], (b or b2 or b3) and 0.07 or 0.04 }
						)
					else
						RectRound(
							cellRect[cellID][1] + cellPadding,
							cellRect[cellID][2] + cellPadding,
							cellRect[cellID][3],
							cellRect[cellID][4],
							cellPadding * 0.9,
							1,
							1,
							1,
							1,
							{ 1, 1, 1, 0.08 },
							{ 1, 1, 1, 0.08 }
						)
					end
					-- light border
					local halfSize = ((cellRect[cellID][3] - cellPadding) - cellRect[cellID][1]) * 0.5
					glBlending(GL_SRC_ALPHA, GL_ONE)
					RectRoundCircle(
						cellRect[cellID][1] + cellPadding + halfSize,
						0,
						cellRect[cellID][2] + cellPadding + halfSize,
						halfSize,
						cornerSize,
						halfSize - math_max(1, cellPadding),
						{ 1, 1, 1, 0.07 },
						{ 1, 1, 1, 0.07 }
					)
					glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)

					--cellHovered = cellID
					break
				end
			end

			if WG.tooltip then
				local statsIndent = "  "
				local stats = ""
				--local cells = cellHovered and { [cellHovered] = selectionCells[cellHovered] } or selectionCells
				-- description
				if cellHovered then
					local text, _ = font:WrapText(
						unitDefInfo[selectionCells[cellHovered]].description,
						(backgroundRect[3] - backgroundRect[1]) * (loadedFontSize / 16)
					)
					stats = stats .. statsIndent .. tooltipTextColor .. text .. "\n\n"
				end
				local text
				local textTitle
				stats = "" --getSelectionTotals(cells)
				if cellHovered then
					textTitle = unitDefInfo[selectionCells[cellHovered]].translatedHumanName
						.. tooltipLabelTextColor
						.. (
							selUnitsCounts[selectionCells[cellHovered]] > 1
								and " x " .. tooltipTextColor .. selUnitsCounts[selectionCells[cellHovered]]
							or ""
						)
				else
					--textTitle = Spring.I18N('ui.info.selectedunits')..": " .. tooltipTextColor .. #selectedUnits
					text = selectionHowto
				end

				WG.tooltip.ShowTooltip("info", text, nil, nil, textTitle)
			end
		end

		-- transport load list
		if displayMode == "unit" and unitDefInfo[displayUnitDefID].transport and cellRect then
			local units = Spring.GetUnitIsTransporting(displayUnitID)
			if #units > 0 then
				for cellID, unitID in pairs(units) do
					if
						cellRect[cellID]
						and math_isInRect(
							x,
							y,
							cellRect[cellID][1],
							cellRect[cellID][2],
							cellRect[cellID][3],
							cellRect[cellID][4]
						)
					then
						local cellZoom = hoverCellZoom
						local color = { 1, 1, 1 }
						if b then
							cellZoom = clickCellZoom
							color = { 1, 0.85, 0.1 }
						end
						cellZoom = cellZoom + math_min(0.33 * cellZoom * ((gridHeight / cellsize) - 2), 0.15) -- add extra zoom when small icons

						-- highlight
						glBlending(GL_SRC_ALPHA, GL_ONE)
						if b then
							RectRound(
								cellRect[cellID][1] + cellPadding,
								cellRect[cellID][2] + cellPadding,
								cellRect[cellID][3],
								cellRect[cellID][4],
								cellPadding * 0.9,
								1,
								1,
								1,
								1,
								{ color[1], color[2], color[3], 0.3 },
								{ color[1], color[2], color[3], 0.3 }
							)
						else
							RectRound(
								cellRect[cellID][1] + cellPadding,
								cellRect[cellID][2] + cellPadding,
								cellRect[cellID][3],
								cellRect[cellID][4],
								cellPadding * 0.9,
								1,
								1,
								1,
								1,
								{ 1, 1, 1, 0.08 },
								{ 1, 1, 1, 0.08 }
							)
						end
						-- light border
						local halfSize = ((cellRect[cellID][3] - cellPadding) - cellRect[cellID][1]) * 0.5
						glBlending(GL_SRC_ALPHA, GL_ONE)
						RectRoundCircle(
							cellRect[cellID][1] + cellPadding + halfSize,
							0,
							cellRect[cellID][2] + cellPadding + halfSize,
							halfSize,
							cornerSize,
							halfSize - math_max(1, cellPadding),
							{ 1, 1, 1, 0.07 },
							{ 1, 1, 1, 0.07 }
						)
						glBlending(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA)

						--cellHovered = cellID
						break
					end
				end
			end
		elseif displayMode == "unit" then
			if WG.unitstats and WG.unitstats.showUnit then
				WG.unitstats.showUnit(displayUnitID)
			end
		end
		tracy.ZoneEnd()
	end
	tracy.ZoneEnd()
	return showContent
end

function __spectator_info_checkChanges()
	tracy.ZoneBeginN("W:Info:CheckChanges")
	hideBuildlist = nil -- only set for pregame startunit
	local x, y, b, _, _, _, cameraPanMode = spGetMouseState()

	-- Use custom hover if provided by external widget (e.g., PIP window)
	-- or skip hover detection if PIP window is above (to prevent showing units below PIP)
	tracy.ZoneBeginN("W:Info:CheckChanges:Hover")
	if customHoverType and customHoverData then
		hoverType = customHoverType
		hoverData = customHoverData
	elseif WG.guiPip and WG.guiPip.IsAbove and WG.guiPip.IsAbove(x, y) then
		-- PIP window is above the cursor, don't detect anything below it
		hoverType = nil
		hoverData = nil
	else
		hoverType, hoverData = spTraceScreenRay(x, y)
	end
	tracy.ZoneEnd()

	local prevDisplayMode = displayMode
	local prevDisplayUnitDefID = displayUnitDefID
	local prevDisplayUnitID = displayUnitID

	-- determine what mode to display
	tracy.ZoneBeginN("W:Info:CheckChanges:ResolveMode")
	displayMode = "text"
	displayUnitID = nil
	displayUnitDefID = nil

	if isPregame and not mySpec then
		activeCmdID = WG["pregame-build"] and WG["pregame-build"].getPreGameDefID()
		activeCmdID = activeCmdID and -activeCmdID
	else
		activeCmdID = select(2, Spring.GetActiveCommand())
	end

	-- buildmenu unitdef
	if WG.buildmenu and WG.buildmenu.hoverID then
		displayMode = "unitdef"
		displayUnitDefID = WG.buildmenu.hoverID
	elseif cfgDisplayUnitDefID then
		displayMode = "unitdef"
		displayUnitDefID = cfgDisplayUnitDefID
	elseif activeCmdID and activeCmdID < 0 then
		displayMode = "unitdef"
		displayUnitDefID = -activeCmdID
	elseif cfgDisplayUnitID and Spring.ValidUnitID(cfgDisplayUnitID) then
		displayMode = "unit"
		displayUnitID = cfgDisplayUnitID
		displayUnitDefID = spGetUnitDefID(displayUnitID)
		if lastUpdateClock + 0.4 < os_clock() then
			-- unit stats could have changed meanwhile
			__spectator_info_doUpdate = true
		end

		-- hovered unit
	elseif
		not cameraPanMode
		and not b
		and (customHoverType or not math_isInRect(
			x,
			y,
			backgroundRect[1],
			backgroundRect[2],
			backgroundRect[3],
			backgroundRect[4]
		))
		and hoverType
		and hoverType == "unit"
	then
		displayMode = "unit"
		displayUnitID = hoverData
		displayUnitDefID = spGetUnitDefID(displayUnitID)
		if not displayUnitDefID and SelectedUnitsCount >= 1 then
			if SelectedUnitsCount == 1 then
				displayUnitID = selectedUnits[1]
				displayUnitDefID = spGetUnitDefID(selectedUnits[1])
			else
				displayMode = "selection"
			end
		end
		if lastUpdateClock + 0.4 < os_clock() then
			-- unit stats could have changed meanwhile
			__spectator_info_doUpdate = true
		end

		-- hovered feature
	elseif
		not cameraPanMode
		and (customHoverType or not math_isInRect(
			x,
			y,
			backgroundRect[1],
			backgroundRect[2],
			backgroundRect[3],
			backgroundRect[4]
		))
		and hoverType
		and hoverType == "feature"
	then
		displayMode = "feature"
		local featureID = hoverData
		local featureDefID = spGetFeatureDefID(featureID)
		local featureDef = FeatureDefs[featureDefID]
		if featureDef == nil then
			tracy.ZoneEnd()
			tracy.ZoneEnd()
			return
		end
		local newTooltip = featureDef.translatedDescription or ""

		if featureDef.reclaimable then
			local metal, _, energy, _ = Spring.GetFeatureResources(featureID)
			local reclaimText = BAR.I18N("ui.reclaimInfo.metal", { metal = string.formatSI(metal) })
				.. "\255\255\255\128"
				.. " "
				.. BAR.I18N("ui.reclaimInfo.energy", { energy = string.formatSI(energy) })
			newTooltip = newTooltip .. "\n\n" .. reclaimText
		end

		if newTooltip ~= currentTooltip then
			currentTooltip = newTooltip
			__spectator_info_doUpdate = true
		end

		-- selected unit
	elseif SelectedUnitsCount == 1 then
		displayMode = "unit"
		displayUnitID = selectedUnits[1]
		if displayUnitID then
			displayUnitDefID = spGetUnitDefID(displayUnitID)
			if lastUpdateClock + 0.4 < os_clock() then
				-- unit stats could have changed meanwhile
				__spectator_info_doUpdate = true
			end
		end
		-- selection
	elseif SelectedUnitsCount > 1 then
		displayMode = "selection"

		-- tooltip text
	else
		local newTooltip = spGetCurrentTooltip()
		if newTooltip ~= currentTooltip then
			currentTooltip = newTooltip
			__spectator_info_doUpdate = true
		end
	end

	-- display changed
	if
		prevDisplayMode ~= displayMode
		or prevDisplayUnitDefID ~= displayUnitDefID
		or prevDisplayUnitID ~= displayUnitID
	then
		__spectator_info_doUpdate = true
	end

	if displayMode == "text" and isPregame then
		if not mySpec then
			displayMode = "unitdef"
			displayUnitDefID = Spring.GetTeamRulesParam(myTeamID, "startUnit")
			hideBuildlist = true
		else
			emptyInfo = true
		end
	end
	tracy.ZoneEnd()
	tracy.ZoneEnd()
end

function widget:SelectionChanged(sel)
	tracy.ZoneBeginN("W:Info:SelectionChanged")
	local newSelectedUnitsCount = spGetSelectedUnitsCount()
	if (SelectedUnitsCount == 0) ~= (newSelectedUnitsCount == 0) then
		-- units picked from none, or all let go: this frame, not at the next check
		sec = 1
		__spectator_info_doUpdate = true
	end
	if SelectedUnitsCount ~= 0 and newSelectedUnitsCount == 0 then
		SelectedUnitsCount = 0
		-- Clear existing table instead of creating new one
		for i = #selectedUnits, 1, -1 do
			selectedUnits[i] = nil
		end
		clearSelectionUnitpicWarmQueue()
	end
	if newSelectedUnitsCount > 0 then
		SelectedUnitsCount = newSelectedUnitsCount
		selectedUnits = sel
		queueSelectionUnitpicWarmFromSelection(sel)
		-- Adaptive throttling: increase delay based on selection size
		local throttleDelay = 0.01
		if newSelectedUnitsCount >= 300 then
			throttleDelay = 0.03
		elseif newSelectedUnitsCount >= 160 then
			throttleDelay = 0.02
		elseif newSelectedUnitsCount >= 80 then
			throttleDelay = 0.015
		end

		local currentTime = os_clock()
		if not doUpdateClock or (currentTime - lastUpdateClock) > throttleDelay then
			doUpdateClock = currentTime + throttleDelay
		end
	end
	if not alwaysShow and select(7, spGetMouseState()) then -- cameraPanMode
		tracy.ZoneBeginN("W:Info:SelectionChanged:CheckChanges")
		__spectator_info_checkChanges()
		tracy.ZoneEnd()
	end
	tracy.ZoneEnd()
end

function widget:LanguageChanged()
	refreshUnitInfo()
	widget:ViewResize()
end

function widget:GetConfigData(data)
	return {
		showBuilderBuildlist = showBuilderBuildlist,
		displayMapPosition = displayMapPosition,
		alwaysShow = alwaysShow,
	}
end

function widget:SetConfigData(data)
	if data.showBuilderBuildlist ~= nil then
		showBuilderBuildlist = data.showBuilderBuildlist
	end
	if data.displayMapPosition ~= nil then
		displayMapPosition = data.displayMapPosition
	end
	if data.alwaysShow ~= nil then
		alwaysShow = data.alwaysShow
	end
end

function widget:IsAbove(x, y)
	return infoShows and math_isInRect(x, y, backgroundRect[1], backgroundRect[2], backgroundRect[3], backgroundRect[4])
end

local unitWindow = { hidden = false, fontSize = 11, bold = true, opacity = Spring.GetConfigFloat("ui_opacity", 0.7) }
local windowAPI = unitWindowAPI or {}
local nativeInfo = { initialize = widget.Initialize, press = widget.MousePress,
	release = widget.MouseRelease, get = widget.GetConfigData, set = widget.SetConfigData, shutdown = widget.Shutdown, resize = widget.ViewResize }

windowAPI.applySize = function()
	local screenWidth, screenHeight = Spring.GetViewGeometry()
	unitWindow.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), screenWidth / 300, screenHeight / 140)
	unitWindow.fontSize = S.manualFontSizes.info or S.scaledFontSize(unitWindow.width, unitWindow.height, 320, 160, 11)
	unitWindow.minimumWidth = 260
	unitWindow.minimumHeight = math.max(80, math.ceil(unitWindow.fontSize * 4.62 + 16))
	local w = (unitWindow.width or width * vsx / unitWindow.scale) * unitWindow.scale
	local h = (unitWindow.height or height * vsy / unitWindow.scale) * unitWindow.scale
	w = math.min(screenWidth, math.max(unitWindow.minimumWidth * unitWindow.scale, w))
	unitWindow.toolbarScale = S.toolbarScale(unitWindow.scale, unitWindow.fontSize, 11, w, 260)
	width = w / vsx
	height = math.min(screenHeight - 24 * unitWindow.toolbarScale, math.max(unitWindow.minimumHeight * unitWindow.scale, h)) / vsy
end

windowAPI.fontSize = function() return unitWindow.fontSize * unitWindow.scale end
windowAPI.applyFonts = function()
	local face = unitWindow.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	font, loadedFontSize = WG.fonts.getFont(face)
	font2 = font
end

local function refreshUnitCard(self)
	nativeInfo.resize(self)
end

local function layoutUnitWindow()
	local screenWidth, screenHeight = Spring.GetViewGeometry()
	windowAPI.applySize()
	local w, h = width * vsx, height * vsy
	local x, y = unitWindow.x, unitWindow.y
	if not x then
		local player = WG.scouterPlayer and WG.scouterPlayer.GetPosition()
		local menu = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		x = math.max(0, (player and player[4] or menu and menu[3] or screenWidth) - w) / screenWidth
		y = ((player and player[3] or menu and menu[2] or screenHeight) - 4 * unitWindow.scale) / screenHeight
		if unitWindow.ready then unitWindow.x, unitWindow.y = x, y end
	end
	unitWindow.left = math.max(0, math.min(x * screenWidth, screenWidth - w))
	unitWindow.top = math.max(h + 24 * unitWindow.toolbarScale, math.min(y * screenHeight, screenHeight))
	unitWindow.right = unitWindow.left + w
	unitWindow.bottom = unitWindow.top - (unitWindow.hidden and 24 * unitWindow.toolbarScale or 24 * unitWindow.toolbarScale + h)
	unitWindow.adjustScale = math.min(unitWindow.toolbarScale, w / 248)
	unitWindow.controlsTop = unitWindow.top - 24 * unitWindow.toolbarScale
	unitWindow.controlsBottom = unitWindow.controlsTop - 52 * unitWindow.adjustScale
	local dx, dy = S.minimapOffset(unitWindow.left,
		unitWindow.adjusting and math.min(unitWindow.controlsBottom, unitWindow.bottom) or unitWindow.bottom,
		unitWindow.right, unitWindow.top, screenWidth, screenHeight)
	if not dx then return end
	unitWindow.left, unitWindow.right = unitWindow.left + dx, unitWindow.right + dx
	unitWindow.top, unitWindow.bottom = unitWindow.top + dy, unitWindow.bottom + dy
	unitWindow.controlsTop, unitWindow.controlsBottom = unitWindow.controlsTop + dy, unitWindow.controlsBottom + dy
	unitWindow.fadeLeft, unitWindow.fadeRight = unitWindow.left + 66 * unitWindow.adjustScale, unitWindow.left + 146 * unitWindow.adjustScale

	return { unitWindow.top, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale }
end

function widget:Initialize()
	nativeInfo.initialize(self)
	unitWindow.ready = true
	WG.scouterUnitWindow = { GetPosition = layoutUnitWindow }
end

function widget:UpdateSpectatorDock()
	if not layoutUnitWindow() then return end
	local x, y = unitWindow.left, unitWindow.controlsTop - height * vsy
	local changed = backgroundRect[1] ~= x or backgroundRect[2] ~= y
		or backgroundRect[3] ~= x + width * vsx or backgroundRect[4] ~= y + height * vsy
	if changed then
		backgroundRect = { x, y, x + width * vsx, y + height * vsy }
		__spectator_info_doUpdate, __spectator_info_updateTex = true, true
	end
end

local function overUnitAdjust(x, y)
	return unitWindow.adjusting and x >= unitWindow.left and x <= unitWindow.right
		and y >= unitWindow.controlsBottom and y <= unitWindow.controlsTop
end

local function drawUnitAdjust(label)
	local scale, draw = unitWindow.adjustScale, WG.FlowUI.Draw
	if unitWindow.adjusting then
		gl.Texture(false); gl.Color(1, 1, 1, 1)
		draw.Element(unitWindow.left, unitWindow.controlsBottom, unitWindow.right, unitWindow.controlsTop, 1, 1, 1, 1)
		if draw.Button then
			draw.Button(unitWindow.left + 162 * scale, unitWindow.controlsTop - 25 * scale, unitWindow.left + 242 * scale, unitWindow.controlsTop - 3 * scale)
		end
		S.drawFontSlider("info", unitWindow.left, unitWindow.controlsBottom + 12 * scale, scale, unitWindow.fontSize)
		label("Opacity", unitWindow.left + 8 * scale, unitWindow.controlsTop - 18 * scale, 10 * scale / unitWindow.toolbarScale)
		label(unitWindow.bold and "Bold On" or "Bold Off", unitWindow.left + 202 * scale, unitWindow.controlsTop - 18 * scale, 10 * scale / unitWindow.toolbarScale, "oc")
		local y = unitWindow.controlsTop - 14 * scale
		gl.Color(0.4, 0.42, 0.44, 1); gl.Rect(unitWindow.fadeLeft, y - scale, unitWindow.fadeRight, y + scale)
		local knob = unitWindow.fadeLeft + (unitWindow.fadeRight - unitWindow.fadeLeft) * unitWindow.opacity
		gl.Color(0.8, 0.82, 0.84, 1); gl.Rect(knob - 2 * scale, y - 4 * scale, knob + 2 * scale, y + 4 * scale)
	end
	gl.Color(1, 1, 1, 1)
end

function windowAPI.drawFrame(headerOnly)
	local scale = unitWindow.toolbarScale
	local left, right, top = unitWindow.left, unitWindow.right, unitWindow.top
	local divider = unitWindow.controlsTop
	if not headerOnly then S.drawPanelBackground(left, unitWindow.bottom, right, divider, unitWindow.opacity) end
	S.drawPanelBackground(left, divider, right, top, unitWindow.opacity, true)
	if not headerOnly and unitWindow.opacity > 0 then
		gl.Color(0.65, 0.7, 0.76, 0.28 * unitWindow.opacity)
		gl.Rect(left + 8 * scale, divider, right - 8 * scale, divider + scale)
	end
	gl.Color(1, 1, 1, 1)
end

function widget:DrawScreen()
	if not layoutUnitWindow() then return end
	S.recordWindow(self, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.top)
	if unitWindow.hidden or not self:DrawUnitContent() then windowAPI.drawFrame(true) end
	local scale, draw = unitWindow.toolbarScale, WG.FlowUI.Draw
	if draw.Button then draw.Button(unitWindow.right - 134 * scale, unitWindow.top - 22 * scale, unitWindow.right - 86 * scale, unitWindow.top - 2 * scale) end
	if not unitWindow.hidden then
		gl.Color(0.75, 0.77, 0.8, 1)
		S.drawCornerGrips(unitWindow.left, unitWindow.bottom, unitWindow.right, scale)
	end
	local labelFont = font
	local function label(value, x, y, size, options)
		gl.Color(1, 1, 1, 1); labelFont:Begin(); labelFont:SetTextColor(1, 1, 1, 1); labelFont:SetOutlineColor(0, 0, 0, 1)
		labelFont:Print(value, x, y, size * scale, options or "o"); labelFont:End(); labelFont:SetTextColor(1, 1, 1, 1)
	end
	if draw.Button then draw.Button(unitWindow.right - 76 * scale, unitWindow.top - 22 * scale, unitWindow.right - 2 * scale, unitWindow.top - 2 * scale) end
	local title = BAR.I18N("ui.scouter.unit_details", { default = "Unit details" })
	if displayMode == "selection" and SelectedUnitsCount > 0 then
		title = BAR.I18N("ui.info.selectedunits", { default = "Selected units" }) .. " (" .. SelectedUnitsCount .. ")"
	end
	local titleWidth = (unitWindow.right - unitWindow.left) / scale - 140
	local titleSize = math.min(S.headerTextSize(scale, 12), titleWidth / math.max(1, labelFont:GetTextWidth(title)))
	label(title, unitWindow.left + 8 * scale, unitWindow.top - 17 * scale, titleSize)
	label("Adjust UI", unitWindow.right - 39 * scale, unitWindow.top - 16 * scale, S.headerTextSize(scale, 10), "oc")
	label(unitWindow.hidden and "Show" or "Hide", unitWindow.right - 110 * scale, unitWindow.top - 16 * scale, S.headerTextSize(scale, 10), "oc")
	drawUnitAdjust(label)
end

function widget:IsAbove(x, y)
	if not layoutUnitWindow() then return false end
	return overUnitAdjust(x, y) or (x >= unitWindow.left and x <= unitWindow.right and y <= unitWindow.top
		and y >= unitWindow.bottom)
end

function widget:GetTooltip(x, y)
	if overUnitAdjust(x, y) then return "Adjust selected-unit opacity and bold" end
	if not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then return "Drag to resize selected-unit details" end
	if y >= unitWindow.top - 24 * unitWindow.toolbarScale then
		if x >= unitWindow.right - 76 * unitWindow.toolbarScale and x <= unitWindow.right - 2 * unitWindow.toolbarScale then return "Open/close selected-unit UI adjustments" end
		if x >= unitWindow.right - 134 * unitWindow.toolbarScale and x <= unitWindow.right - 86 * unitWindow.toolbarScale then return unitWindow.hidden and "Show selected-unit details" or "Hide selected-unit details" end
		return "Drag to move selected-unit details"
	end
	return "Selected-unit details"
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then
		return false
	end
	if overUnitAdjust(x, y) then
		if button == 1 then
			if x >= unitWindow.left + 162 * unitWindow.adjustScale and x <= unitWindow.left + 242 * unitWindow.adjustScale then
				unitWindow.bold = not unitWindow.bold; refreshUnitCard(self)
			elseif x >= unitWindow.fadeLeft - 4 * unitWindow.adjustScale and x <= unitWindow.fadeRight + 4 * unitWindow.adjustScale then
				unitWindow.fadeDragging = true
				unitWindow.opacity = math.max(0, math.min(1, (x - unitWindow.fadeLeft) / (unitWindow.fadeRight - unitWindow.fadeLeft)))
				refreshUnitCard(self)
			end
		end
		unitWindow.headerPressed = true
		return true
	end
	if y >= unitWindow.top - 24 * unitWindow.toolbarScale then
		unitWindow.headerPressed = true
		if button == 1 then
			if x >= unitWindow.right - 134 * unitWindow.toolbarScale and x <= unitWindow.right - 86 * unitWindow.toolbarScale then
				unitWindow.hidden = not unitWindow.hidden
				unitWindow.adjusting = false
			elseif x >= unitWindow.right - 76 * unitWindow.toolbarScale and x <= unitWindow.right - 2 * unitWindow.toolbarScale then
				unitWindow.adjusting = not unitWindow.adjusting
			else unitWindow.dragX, unitWindow.dragY = x - unitWindow.left, y - unitWindow.top end
		end
		return true
	end
	if button == 1 and not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then
		unitWindow.headerPressed = true
		local w, h = Spring.GetViewGeometry()
		unitWindow.resize = S.beginCornerResize(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale, w, height * vsy / unitWindow.scale)
		unitWindow.x, unitWindow.y = unitWindow.left / w, unitWindow.top / h
		return true
	end
	return nativeInfo.press(self, x, y, button)
end

function widget:MouseMove(x, y)
	if unitWindow.fadeDragging then
		unitWindow.opacity = math.max(0, math.min(1, (x - unitWindow.fadeLeft) / (unitWindow.fadeRight - unitWindow.fadeLeft)))
		refreshUnitCard(self)
	elseif unitWindow.resize then
		local w = Spring.GetViewGeometry()
		unitWindow.width, unitWindow.height = S.cornerResize(unitWindow.resize, x, y,
			unitWindow.minimumWidth, unitWindow.minimumHeight, 320, 160, 11)
		unitWindow.x = S.cornerAnchor(unitWindow.resize, unitWindow.width, w)
		refreshUnitCard(self)
	elseif unitWindow.dragX then
		local w, h = Spring.GetViewGeometry()
		unitWindow.x, unitWindow.y = S.snapWindow(self, x - unitWindow.dragX, y - unitWindow.dragY, w, h)
		layoutUnitWindow()
	end
end

function widget:MouseRelease(x, y, button)
	unitWindow.fadeDragging, unitWindow.resize = nil, nil
	if unitWindow.headerPressed then
		unitWindow.headerPressed, unitWindow.dragX, unitWindow.dragY = nil, nil, nil
		return true
	end
	return nativeInfo.release(self, x, y, button)
end

function widget:GetConfigData()
	local config = nativeInfo.get(self)
	config.scouterWindow = { x = unitWindow.x, y = unitWindow.y, hidden = unitWindow.hidden,
		width = unitWindow.width, height = unitWindow.height, bold = unitWindow.bold, opacity = unitWindow.opacity }
	return config
end

function widget:SetConfigData(config)
	nativeInfo.set(self, config)
	local saved = config.scouterWindow
	if type(saved) == "table" then
		if type(saved.x) == "number" and type(saved.y) == "number" then unitWindow.x, unitWindow.y = saved.x, saved.y end
		unitWindow.hidden = saved.hidden == true
		unitWindow.width = tonumber(saved.width)
		unitWindow.height = tonumber(saved.height)
		unitWindow.bold = saved.bold ~= false
		unitWindow.opacity = math.max(0, math.min(1, tonumber(saved.opacity) or Spring.GetConfigFloat("ui_opacity", 0.7)))
		unitWindow.adjusting = false
	end
end

function widget:Shutdown()
	WG.scouterUnitWindow = nil
	return nativeInfo.shutdown(self)
end

return widget
end

S.privateGlobals.chat = { "__spectator_chat_RectRound", "__spectator_chat_UiElement", "__spectator_chat_UiScroller", "__spectator_chat_UiSelectHighlight", "__spectator_chat_addedOptionsList", "__spectator_chat_autocomplete", "__spectator_chat_charSize", "__spectator_chat_chobbyInterface", "__spectator_chat_consoleActivationArea", "__spectator_chat_consoleLineMaxWidth", "__spectator_chat_consolePosY", "__spectator_chat_elementCorner", "__spectator_chat_elementMargin", "__spectator_chat_elementPadding", "__spectator_chat_font2", "__spectator_chat_font3", "__spectator_chat_hovering", "__spectator_chat_inputHistoryCurrent", "__spectator_chat_inputTextInsertActive", "__spectator_chat_inputTextPosition", "__spectator_chat_lastLineUnitShare", "__spectator_chat_lastMapmarkCoords", "__spectator_chat_lastUnitShare", "__spectator_chat_lineMaxWidth", "__spectator_chat_maxTimeWidth", "__spectator_chat_myAllyTeamID", "__spectator_chat_myTeamID", "__spectator_chat_textCursorRect", "__spectator_chat_textInputDlist", "__spectator_chat_topbarArea", "__spectator_chat_updateTextInputDlist", "__spectator_chat_widgetScale" }
S.clearGlobals.chat = function()
	__spectator_chat_RectRound = nil
	__spectator_chat_UiElement = nil
	__spectator_chat_UiScroller = nil
	__spectator_chat_UiSelectHighlight = nil
	__spectator_chat_addedOptionsList = nil
	__spectator_chat_autocomplete = nil
	__spectator_chat_charSize = nil
	__spectator_chat_chobbyInterface = nil
	__spectator_chat_consoleActivationArea = nil
	__spectator_chat_consoleLineMaxWidth = nil
	__spectator_chat_consolePosY = nil
	__spectator_chat_elementCorner = nil
	__spectator_chat_elementMargin = nil
	__spectator_chat_elementPadding = nil
	__spectator_chat_font2 = nil
	__spectator_chat_font3 = nil
	__spectator_chat_hovering = nil
	__spectator_chat_inputHistoryCurrent = nil
	__spectator_chat_inputTextInsertActive = nil
	__spectator_chat_inputTextPosition = nil
	__spectator_chat_lastLineUnitShare = nil
	__spectator_chat_lastMapmarkCoords = nil
	__spectator_chat_lastUnitShare = nil
	__spectator_chat_lineMaxWidth = nil
	__spectator_chat_maxTimeWidth = nil
	__spectator_chat_myAllyTeamID = nil
	__spectator_chat_myTeamID = nil
	__spectator_chat_textCursorRect = nil
	__spectator_chat_textInputDlist = nil
	__spectator_chat_topbarArea = nil
	__spectator_chat_updateTextInputDlist = nil
	__spectator_chat_widgetScale = nil
end

-- Bundled BAR component: gui_chat.lua
S.factories.chat = function(widget)

function widget:GetInfo()
	return {
		name = "Chat",
		desc = "chat/console (do /clearconsole to wipe history)",
		author = "Floris",
		date = "May 2021",
		license = "GNU GPL, v2 or later",
		layer = -95000,
		enabled = true,
		handler = true,
		modalExempt = true, -- chat stays readable and usable while a window is open
	}
end

-- Forward declarations to avoid upvalue limit (200 max per function)
local drawGameTime, drawConsoleLine, drawChatLine, drawChatInputCursor, drawChatInput, drawUi, drawTextInput

-- Localized functions for performance
local mathFloor = math.floor
local mathMin = math.min

-- Localized Spring API for performance
local spGetMyTeamID = Spring.GetLocalTeamID
local spGetMouseState = Spring.GetMouseState
local spEcho = Spring.Echo
local spGetSpectatingState = Spring.GetSpectatingState
local spGetActiveCommand = Spring.GetActiveCommand

local LineTypes = {
	Console = -1,
	Player = 1,
	Spectator = 2,
	Mapmark = 3,
	Battleroom = 4,
	System = 5,
}

local ChatEmoji = (function()
local ChatEmoji = {}

local IMAGE_DIR = ":n:LuaUI/Images/emojis/twemoji/"
local CUSTOM_IMAGE_DIR = ":n:LuaUI/Images/emojis/custom/"

local aliases = {
	["100"] = "100.png",
	angry = "angry.png",
	broken_heart = "broken_heart.png",
	checkmark = "checkmark.png",
	clap = "clap.png",
	confused = "confused.png",
	cookie = { image = "cookie.png", custom = true },
	cool = "cool.png",
	cry = "cry.png",
	facepalm = "facepalm.png",
	fire = "fire.png",
	gg = "gg.png",
	goat = "goat.png",
	grin = "grin.png",
	heart = "heart.png",
	joy = "joy.png",
	joy_cat = "joy_cat.png",
	laughing = "laughing.png",
	mouse = "mouse.png",
	ok_hand = "ok_hand.png",
	party = "party.png",
	pensive = "pensive.png",
	pleading = "pleading.png",
	pray = "praying.png",
	raised_eyebrow = "raised_eyebrow.png",
	rofl = "rofl.png",
	salute = "salute.png",
	shrug = "shrug.png",
	slight_smile = "slight_smile.png",
	smile = "smile.png",
	smiley = "smiley.png",
	sob = "sob.png",
	skull = "skull.png",
	tada = "tada.png",
	thinking = "thinking.png",
	thumbsdown = "thumbsdown.png",
	thumbsup = "thumbsup.png",
	wave = "wave.png",
	wink = "wink.png",
	x = "x.png",
}

local unicode = {
	["100"] = "\240\159\146\175",
	angry = "\240\159\152\160",
	broken_heart = "\240\159\146\148",
	checkmark = "\226\156\133",
	clap = "\240\159\145\143",
	confused = "\240\159\152\149",
	cookie = "\240\159\141\170",
	cool = "\240\159\152\142",
	cry = "\240\159\152\162",
	facepalm = "\240\159\164\166",
	fire = "\240\159\148\165",
	gg = "\240\159\164\157",
	goat = "\240\159\144\144",
	grin = "\240\159\152\129",
	heart = "\226\157\164\239\184\143",
	joy = "\240\159\152\130",
	joy_cat = "\240\159\152\185",
	laughing = "\240\159\152\134",
	mouse = "\240\159\144\173",
	ok_hand = "\240\159\145\140",
	party = "\240\159\165\179",
	pensive = "\240\159\152\148",
	pleading = "\240\159\165\186",
	pray = "\240\159\153\143",
	raised_eyebrow = "\240\159\164\168",
	rofl = "\240\159\164\163",
	salute = "\240\159\171\161",
	shrug = "\240\159\164\183",
	slight_smile = "\240\159\153\130",
	smile = "\240\159\152\138",
	smiley = "\240\159\152\131",
	sob = "\240\159\152\173",
	skull = "\240\159\146\128",
	tada = "\240\159\142\137",
	thinking = "\240\159\164\148",
	thumbsdown = "\240\159\145\142",
	thumbsup = "\240\159\145\141",
	wave = "\240\159\145\139",
	wink = "\240\159\152\137",
	x = "\226\157\140",
}

local autocompleteAliases = {}
for alias in pairs(aliases) do
	autocompleteAliases[#autocompleteAliases + 1] = ":" .. alias .. ":"
end
table.sort(autocompleteAliases)

local ceil = math.ceil
local floor = math.floor
local max = math.max
local sfind = string.find
local ssub = string.sub
local sbyte = string.byte
local sort = table.sort
local tconcat = table.concat

local glColor = gl.Color
local glTexture = gl.Texture
local glTexRect = gl.TexRect

local SEGMENT_TEXT = 1
local SEGMENT_COLOR = 2
local SEGMENT_EMOJI = 3

local MAX_PARSE_CACHE_SIZE = 2048
local parseCache = {}
local parseCacheCount = 0
local MAX_ELIGIBILITY_CACHE_SIZE = 4096
local eligibilityCache = {}
local eligibilityCacheCount = 0
local EMPTY_TABLE = {}

local aliasTokens = {}
local maxAliasTokenLength = 0
local unicodeStartByteLookup = {}
local unicodeStartChars = {}
local aliasImagePaths = {}

local function getImagePath(alias)
	local data = aliases[alias]
	if not data then
		return
	end
	if type(data) == "table" then
		return (data.custom and CUSTOM_IMAGE_DIR or IMAGE_DIR) .. data.image
	end
	return IMAGE_DIR .. data
end

for alias in pairs(aliases) do
	local aliasToken = ":" .. alias .. ":"
	aliasTokens[aliasToken] = alias
	if #aliasToken > maxAliasTokenLength then
		maxAliasTokenLength = #aliasToken
	end
	aliasImagePaths[alias] = getImagePath(alias)
end

for alias, token in pairs(unicode) do
	local startByte = sbyte(token, 1)
	if not unicodeStartByteLookup[startByte] then
		unicodeStartByteLookup[startByte] = {}
		unicodeStartChars[#unicodeStartChars + 1] = string.char(startByte)
	end
	unicodeStartByteLookup[startByte][#unicodeStartByteLookup[startByte] + 1] = {
		token = token,
		alias = alias,
		len = #token,
	}
end

for _, candidates in pairs(unicodeStartByteLookup) do
	sort(candidates, function(a, b)
		return a.len > b.len
	end)
end

local function emojiSize(fontSize)
	return max(12, floor(fontSize * 1.05))
end

local function emojiInlinePadding(fontSize)
	return max(2, floor(fontSize * 0.16))
end

local function emojiVerticalOffset(fontSize, size)
	return -max(3, floor(fontSize * 0.18))
end

local function emojiTexcoordInset()
	return 0.01
end

function ChatEmoji.HasEmojiCandidate(text)
	if not text then
		return false
	end
	local firstColon = sfind(text, ":", 1, true)
	if firstColon and sfind(text, ":", firstColon + 1, true) then
		return true
	end
	for i = 1, #unicodeStartChars do
		if sfind(text, unicodeStartChars[i], nil, true) then
			return true
		end
	end
	return false
end

local function likelyContainsEmoji(text)
	local cached = eligibilityCache[text]
	if cached ~= nil then
		return cached
	end

	local hasEmoji = ChatEmoji.HasEmojiCandidate(text)

	if eligibilityCache[text] == nil then
		eligibilityCacheCount = eligibilityCacheCount + 1
		if eligibilityCacheCount > MAX_ELIGIBILITY_CACHE_SIZE then
			eligibilityCache = {}
			eligibilityCacheCount = 1
		end
	end
	eligibilityCache[text] = hasEmoji

	return hasEmoji
end

function ChatEmoji.HasEmojiAliasCandidate(text)
	if not text then
		return false
	end
	local firstColon = sfind(text, ":", 1, true)
	if not firstColon then
		return false
	end
	return sfind(text, ":", firstColon + 1, true) ~= nil
end

---@param line string
---@return string[]
local function colorSafeWords(line)
	local words = {}
	local count = 0
	local len = #line
	local wordStart = 0
	local pos = 1
	while pos <= len do
		local c = sbyte(line, pos)
		if c == 255 then
			-- Inline color code: 255 followed by three color bytes, kept whole so a wrap cannot split it.
			-- The font eats all four bytes even when fewer than three follow, so do the same here
			if wordStart == 0 then
				wordStart = pos
			end
			pos = pos + 4
		elseif c == 32 or (c >= 9 and c <= 13) then
			-- Whitespace, the same set as %s: space, tab, newline, vertical tab, form feed, carriage return
			if wordStart > 0 then
				count = count + 1
				words[count] = ssub(line, wordStart, pos - 1)
				wordStart = 0
			end
			pos = pos + 1
		else
			if wordStart == 0 then
				wordStart = pos
			end
			pos = pos + 1
		end
	end
	if wordStart > 0 then
		count = count + 1
		words[count] = ssub(line, wordStart, len)
	end

	return words
end

-- Where the character at pos ends: an emoji stays whole, anything else is one UTF-8 character.
local function characterEnd(line, pos)
	local c = sbyte(line, pos)
	if c == 58 then
		local aliasEnd = sfind(line, ":", pos + 1, true)
		if aliasEnd and aliasEnd <= pos + maxAliasTokenLength - 1 and aliasTokens[ssub(line, pos, aliasEnd)] then
			return aliasEnd
		end
	end
	for _, candidate in ipairs(unicodeStartByteLookup[c] or EMPTY_TABLE) do
		if ssub(line, pos, pos + candidate.len - 1) == candidate.token then
			return pos + candidate.len - 1
		end
	end
	return pos + (c < 192 and 0 or (c < 224 and 1 or (c < 240 and 2 or 3)))
end

-- A line's characters; a color code goes with the character after it.
local function splitCharacters(line)
	local chars, count = {}, 0
	local codes = ""
	local pos, len = 1, #line
	while pos <= len do
		if sbyte(line, pos) == 255 then
			codes = codes .. ssub(line, pos, pos + 3)
			pos = pos + 4
		else
			local last = characterEnd(line, pos)
			count = count + 1
			chars[count] = codes .. ssub(line, pos, last)
			codes = ""
			pos = last + 1
		end
	end
	if count > 0 then
		chars[count] = chars[count] .. codes
	end
	return chars, count
end

-- The color code in force after text, given the one before it.
local function colorAfter(text, color)
	local pos = sfind(text, "[\255\8]")
	while pos do
		if sbyte(text, pos) == 255 then
			color = ssub(text, pos, pos + 3)
			pos = pos + 4
		else
			color = ""
			pos = pos + 1
		end
		pos = sfind(text, "[\255\8]", pos)
	end
	return color
end

local function plainTextWidth(text, fontSize, usedFont)
	return usedFont:GetTextWidth(text) * fontSize
end

-- Word wrapping only breaks at whitespace: a line still too wide (a checksum, a long path) is cut after its
-- last character that fits, the next part going on in the color it had reached.
local function breakLongLines(lines, maxWidth, firstLineIndent, textWidth, fontSize, usedFont)
	local result, count = {}, 0
	local firstLineWidth = maxWidth - (firstLineIndent or 0)
	for _, line in ipairs(lines) do
		if textWidth(line, fontSize, usedFont) <= (count == 0 and firstLineWidth or maxWidth) then
			count = count + 1
			result[count] = line
		else
			local chars, charCount = splitCharacters(line)
			local first, color = 1, ""
			while first <= charCount do
				local lineWidth = count == 0 and firstLineWidth or maxWidth
				-- the most characters that fit, at least one
				local low, high = first, charCount
				while low < high do
					local middle = ceil((low + high) / 2)
					if textWidth(tconcat(chars, "", first, middle), fontSize, usedFont) <= lineWidth then
						low = middle
					else
						high = middle - 1
					end
				end
				local part = tconcat(chars, "", first, low)
				count = count + 1
				result[count] = color .. part
				color = colorAfter(part, color)
				first = low + 1
			end
		end
	end
	return result
end

function ChatEmoji.WordWrapPlain(textLines, maxWidth, usedFont, fontSize, firstLineIndent)
	local lines = {}
	local lineCount = 0
	local firstLineWidth = maxWidth - (firstLineIndent or 0)
	for _, line in ipairs(textLines) do
		local linebuffer = ""
		for _, word in ipairs(colorSafeWords(line)) do
			local lineWidth = lineCount == 0 and firstLineWidth or maxWidth
			if linebuffer ~= "" and (usedFont:GetTextWidth(linebuffer .. " " .. word) * fontSize) > lineWidth then
				lineCount = lineCount + 1
				lines[lineCount] = linebuffer
				linebuffer = ""
			end
			linebuffer = (linebuffer ~= "" and (linebuffer .. " " .. word) or word)
		end
		if linebuffer ~= "" then
			lineCount = lineCount + 1
			lines[lineCount] = linebuffer
		end
	end
	return breakLongLines(lines, maxWidth, firstLineIndent, plainTextWidth, fontSize, usedFont)
end

local function parseRichText(text)
	local cached = parseCache[text]
	if cached ~= nil then
		return cached
	end

	local textLen = #text
	local segments = {}
	local segmentCount = 0
	local hasEmoji = false
	local pos = 1
	local chunkStart = 1

	while pos <= textLen do
		local c = sbyte(text, pos)
		local matchedLen = 0
		local matchedAlias
		local consumedColor = false

		if c == 255 and pos + 3 <= textLen then
			if chunkStart < pos then
				segmentCount = segmentCount + 2
				segments[segmentCount - 1] = SEGMENT_TEXT
				segments[segmentCount] = ssub(text, chunkStart, pos - 1)
			end
			segmentCount = segmentCount + 2
			segments[segmentCount - 1] = SEGMENT_COLOR
			segments[segmentCount] = ssub(text, pos, pos + 3)
			pos = pos + 4
			chunkStart = pos
			consumedColor = true
		elseif c == 58 then
			local aliasEnd = sfind(text, ":", pos + 1, true)
			if aliasEnd and aliasEnd <= pos + maxAliasTokenLength - 1 then
				local aliasToken = ssub(text, pos, aliasEnd)
				local aliasMatch = aliasTokens[aliasToken]
				if aliasMatch ~= nil then
					matchedAlias = aliasMatch
					matchedLen = aliasEnd - pos + 1
				end
			end
		end

		if not consumedColor and matchedAlias == nil then
			local unicodeCandidates = unicodeStartByteLookup[c] or EMPTY_TABLE
			for i = 1, #unicodeCandidates do
				local candidate = unicodeCandidates[i]
				if
					pos + candidate.len - 1 <= textLen
					and ssub(text, pos, pos + candidate.len - 1) == candidate.token
				then
					matchedAlias = candidate.alias
					matchedLen = candidate.len
					break
				end
			end
		end

		if consumedColor then
			-- color code already consumed and cursor advanced
		elseif matchedAlias ~= nil and matchedLen > 0 then
			if chunkStart < pos then
				segmentCount = segmentCount + 2
				segments[segmentCount - 1] = SEGMENT_TEXT
				segments[segmentCount] = ssub(text, chunkStart, pos - 1)
			end
			segmentCount = segmentCount + 2
			segments[segmentCount - 1] = SEGMENT_EMOJI
			segments[segmentCount] = matchedAlias
			hasEmoji = true
			pos = pos + matchedLen
			chunkStart = pos
		else
			pos = pos + 1
		end
	end

	if chunkStart <= textLen then
		segmentCount = segmentCount + 2
		segments[segmentCount - 1] = SEGMENT_TEXT
		segments[segmentCount] = ssub(text, chunkStart, textLen)
	end

	local parsed = {
		segments = segments,
		hasEmoji = hasEmoji,
		widthCache = {},
	}

	if not parseCache[text] then
		parseCacheCount = parseCacheCount + 1
		if parseCacheCount > MAX_PARSE_CACHE_SIZE then
			parseCache = {}
			parseCacheCount = 1
		end
	end
	parseCache[text] = parsed

	return parsed
end

local function emojiTextWidth(text, fontSize, usedFont)
	if not text or text == "" then
		return 0
	end
	if not likelyContainsEmoji(text) then
		return usedFont:GetTextWidth(text) * fontSize
	end

	local parsed = parseRichText(text)
	local fontWidths = parsed.widthCache[usedFont]
	if not fontWidths then
		fontWidths = {}
		parsed.widthCache[usedFont] = fontWidths
	end
	local cachedWidth = fontWidths[fontSize]
	if cachedWidth then
		return cachedWidth
	end

	local width = 0.0
	local size = emojiSize(fontSize)
	local padding = emojiInlinePadding(fontSize)
	local segments = parsed.segments
	for i = 1, #segments, 2 do
		local kind = segments[i]
		local value = segments[i + 1]
		if kind == SEGMENT_TEXT then
			width = width + (usedFont:GetTextWidth(value) * fontSize)
		elseif kind == SEGMENT_EMOJI then
			width = width + size + (padding * 2)
		end
	end

	fontWidths[fontSize] = width
	return width
end

function ChatEmoji.GetAutocompleteAliases()
	return autocompleteAliases
end

function ChatEmoji.GetAliases()
	return autocompleteAliases
end

function ChatEmoji.GetImagePath(aliasTokenOrAlias)
	if not aliasTokenOrAlias then
		return nil
	end
	local alias = aliasTokenOrAlias
	if ssub(aliasTokenOrAlias, 1, 1) == ":" and ssub(aliasTokenOrAlias, -1) == ":" then
		alias = ssub(aliasTokenOrAlias, 2, -2)
	end
	return aliasImagePaths[alias]
end

function ChatEmoji.GetRichTextWidth(text, fontSize, usedFont)
	return emojiTextWidth(text, fontSize, usedFont)
end

function ChatEmoji.GetTexcoordInset()
	return emojiTexcoordInset()
end

function ChatEmoji.GetLeadingColorPrefix(text)
	return text and string.byte(text, 1) == 255 and #text >= 4 and ssub(text, 1, 4) or ""
end

function ChatEmoji.WordWrapRichText(text, maxWidth, fontSize, usedFont, firstLineIndent)
	local lines = {}
	local lineCount = 0
	local firstLineWidth = maxWidth - (firstLineIndent or 0)
	local spaceWidth = usedFont:GetTextWidth(" ") * fontSize
	for _, line in ipairs(text) do
		local linebuffer = ""
		local linebufferWidth = 0.0
		local lineHasEmoji = likelyContainsEmoji(line)

		if not lineHasEmoji then
			for _, word in ipairs(colorSafeWords(line)) do
				local lineWidth = lineCount == 0 and firstLineWidth or maxWidth
				if linebuffer ~= "" and (usedFont:GetTextWidth(linebuffer .. " " .. word) * fontSize) > lineWidth then
					lineCount = lineCount + 1
					lines[lineCount] = linebuffer
					linebuffer = ""
				end
				linebuffer = (linebuffer ~= "" and (linebuffer .. " " .. word) or word)
			end
			if linebuffer ~= "" then
				lineCount = lineCount + 1
				lines[lineCount] = linebuffer
			end
		else
			for _, word in ipairs(colorSafeWords(line)) do
				local wordWidth = emojiTextWidth(word, fontSize, usedFont)
				local lineWidth = lineCount == 0 and firstLineWidth or maxWidth
				if linebuffer ~= "" and (linebufferWidth + spaceWidth + wordWidth) > lineWidth then
					lineCount = lineCount + 1
					lines[lineCount] = linebuffer
					linebuffer = word
					linebufferWidth = wordWidth
				else
					if linebuffer == "" then
						linebuffer = word
						linebufferWidth = wordWidth
					else
						linebuffer = linebuffer .. " " .. word
						linebufferWidth = linebufferWidth + spaceWidth + wordWidth
					end
				end
			end
			if linebuffer ~= "" then
				lineCount = lineCount + 1
				lines[lineCount] = linebuffer
			end
		end
	end
	return breakLongLines(lines, maxWidth, firstLineIndent, emojiTextWidth, fontSize, usedFont)
end

function ChatEmoji.DrawRichText(usedFont, text, x, y, fontSize, options, outlineColor)
	if not text or text == "" then
		return
	end
	if not likelyContainsEmoji(text) then
		usedFont:Begin(true)
		usedFont:SetOutlineColor(outlineColor[1], outlineColor[2], outlineColor[3], outlineColor[4])
		usedFont:Print(text, x, y, fontSize, options)
		usedFont:End()
		return
	end
	local parsed = parseRichText(text)
	if not parsed.hasEmoji then
		usedFont:Begin(true)
		usedFont:SetOutlineColor(outlineColor[1], outlineColor[2], outlineColor[3], outlineColor[4])
		usedFont:Print(text, x, y, fontSize, options)
		usedFont:End()
		return
	end

	local drawX = x
	local activeColor = ""
	local textActive = false
	local textureBound = false
	local lastTexturePath = nil
	local size = emojiSize(fontSize)
	local emojiPadding = emojiInlinePadding(fontSize)
	local emojiYOffset = emojiVerticalOffset(fontSize, size)

	local function beginText()
		if not textActive then
			usedFont:Begin(true)
			usedFont:SetOutlineColor(outlineColor[1], outlineColor[2], outlineColor[3], outlineColor[4])
			textActive = true
		end
	end

	local function endText()
		if textActive then
			usedFont:End()
			textActive = false
		end
	end

	local function drawTextChunk(chunk)
		if chunk and chunk ~= "" then
			beginText()
			usedFont:Print(activeColor .. chunk, drawX, y, fontSize, options)
			drawX = drawX + (usedFont:GetTextWidth(chunk) * fontSize)
			-- Font rendering may bind its own atlas texture, so force emoji texture rebind next time.
			lastTexturePath = nil
		end
	end

	local segments = parsed.segments
	for i = 1, #segments, 2 do
		local kind = segments[i]
		local value = segments[i + 1]
		if kind == SEGMENT_TEXT then
			drawTextChunk(value)
		elseif kind == SEGMENT_COLOR then
			activeColor = value
		elseif kind == SEGMENT_EMOJI then
			endText()
			glColor(1, 1, 1, 1)
			local texturePath = aliasImagePaths[value]
			local uvInset = emojiTexcoordInset()
			if lastTexturePath ~= texturePath then
				glTexture(texturePath)
				lastTexturePath = texturePath
				textureBound = true
			end
			glTexRect(
				drawX + emojiPadding,
				y + emojiYOffset,
				drawX + emojiPadding + size,
				y + emojiYOffset + size,
				uvInset,
				1 - uvInset,
				1 - uvInset,
				uvInset
			)
			drawX = drawX + size + (emojiPadding * 2)
		end
	end
	if textureBound then
		glTexture(false)
	end
	endText()
end

return ChatEmoji

end)()
local badWords = (function()
--[[
	This file contains a ROT13-encoded list of words and patterns used by the
	client-side chat filter. The list is intentionally stored ROT13'd to avoid
	placing offensive words in plaintext in the repository. Each entry is a
	Lua pattern (regular expression) -- keep regex metacharacters (e.g. ^, $, [], etc.)
	intact when adding new entries.

	Guidelines:
	- Add new words in ROT13 form (to encode, use any ROT13 tool) OR add the
		plain form and let the decode loop below convert them for you (prefer ROT13 when
		possible so reviewers don't see plaintext in the diff).
	- Use case-insensitive patterns where appropriate and avoid overly-broad
		patterns which could cause false positives.
	- Keep comments minimal and do not include raw offensive words in plaintext.
]]

local wordList = {
	--EN
	"^er?r?gneqf?$",
	"^er?r?gneqrq$",
	"^nffshpxre$",
	"^ornare[f]?$",
	"^ohgpuqvxr$",
	"^puvatpubat$",
	"^pbbaf?$",
	"^pheelavttref?$",
	"^pheelzhapuref?$",
	"^qntbf?$",
	"^qnexr?lf?$",
	"^qnexvrf?$",
	"^qvncreurnqf?$",
	"^qbtshpxre$",
	"^qbgurnq$",
	"^qbgurnqf$",
	"^qharpbba$",
	"^qharpbbaf$",
	"^qvxrf?$",
	"^qlxrf?$",
	"^sntt?[v1rb]?g?[mf]?$",
	"^sntont$",
	"^sntshpxre$",
	"^snttrq$",
	"^snttvat$",
	"^snttvgg$",
	"^snttbgpbpx$",
	"^sntgneq$",
	"^snaalshpxre$",
	"^sngshpx$",
	"^sngshpxre$",
	"^shpxgneqf?$",
	"^t[b0][b0]xf?$",
	"^tnlobl$",
	"^tnltvey$",
	"^tnlgneq$",
	"^tnljnq$",
	"^tbbxrlrf?$",
	"^tebvqf?$",
	"^thvqb$",
	"^tjnvyb$",
	"^tjnvybf$",
	"^tjrvyb$",
	"^tjrvybf$",
	"^u[b0]z[b0]f?$",
	"^ubaxr?lf?$",
	"^ubaxvrf?$",
	"^x[lv]xrf?$",
	"^zpsntt[rvb]g$",
	"^zbeba$",
	"^zhssqvire$",
	"^a[v1]tt?nf?$",
	"^a[1v]tt?ref?$",
	"^a[1v]tt?[n3hb]ef?$",
	"^a1te$",
	"^artebvq$",
	"^avtabt$",
	"^avtn?e?f?$",
	"^a[1v]trggrf?$",
	"^a[1v]tt$",
	"^avttneqyl$",
	"^avttneqf?$",
	"^avttreurnq$",
	"^avttreubyr$",
	"^arterff?$",
	"^avtt?erff$",
	"^avtterffrf$",
	"^avtthuf?$",
	"^avtyrg$",
	"^avten?f?$",
	"^avtf$",
	"^enturnqf?$",
	"^fnaqavttref?$",
	"^fabjavttref?$",
	"^fcnturggvavttref?$",
	"^fcvpf?$",
	"^gneqf?$",
	"^gvzoreavttref?$",
	"^gbjryurnqf?$",
	"^genaavrf?$",
	"^genaalf?$",
	"^juvttref?$",
	"^mvccreurnqf?$",
	"^puvaxf?$",
	"^wrrgf?$",
	"^xlf$",
	"^x[1v]yyl?[b0]?hefr?ys$",
	"^zbatf?$",
	"^zbatbybvqf?$",
	"^cnxvf?$",

	--DE
	"^nefputrfvpugr?e?$",
	"^nssranefpusvpxre$",
	"^nssranefpuybpu$",
	"^nssranefpuybrpure$",
	"^nssrasvpxre$",
	"^nssrasbgmra?$",
	"^nssrawhatr$",
	"^nssrafpujnamyhgfpure$",
	"^nanysvpxre$",
	"^nanysbgmra?$",
	"^nanytrfvpugr?e?$",
	"^nanyfpuynzcra?$",
	"^nanygenafra?$",
	"^nefpusvpxre$",
	"^nefpuybpusvpxre$",
	"^nefpusbgmra?$",
	"^nefpuserffra?$",
	"^nefpuyhgfpure$",
	"^nefpuahggra?$",
	"^onfgneqr?$",
	"^ovgpuserffra?$",
	"^penpxahggra?$",
	"^qerpxfsbgmra?$",
	"^qerpxfsbgmrayrpxre$",
	"^qhzzsbgmra?$",
	"^rfrynefpusvpxre$",
	"^svpxre$",
	"^sbgmra?$",
	"^svpxsruyre$",
	"^svpxsbgmra?$",
	"^svpxuhera?$",
	"^svpxfpuynzcra?$",
	"^sbgmratrfvpugr?e?$",
	"^tnffrauhera?$",
	"^unpxserffra?$",
	"^uhe?raf[^s]*ar?a?$",
	"^uhaqrf[^s]*ar?a?$",
	"^uheraxvaqr?e?$",
	"^uheraonfgneqr?$",
	"^uherasvpxre$",
	"^uherasbgmra?$",
	"^uherafpuynzcra?$",
	"^vamrfgfpuynzcra?$",
	"^xnzrysvpxre$",
	"^ahggrasvpxre$",
	"^ahggrafpuynzcra?$",
	"^cravfyhgfpure$",
	"^cvzzrysvpxre$",
	"^cvzzryyhgfpure$",
	"^dhresvpxre$",
	"^fpujnamyhgfpure$",
	"^fpuynzcrasvpxre$",
	"^fpuynzcrasbgmra?$",
	"^fpujhpugrya?$",
	"^fpujhyrggra?$",
	"^fcnfgvp?$",
	"^fcreznsbgmra?$",
	"^fcreznuhera?$",
	"^fcreznafpuyhpxsbgmra?$",
	"^fgevpuahggra?$",
	"^fjvatresbgmra?$",
	"^gvggrasbgmra?$",
	"^gvggrauhera?$",
	"^gvggrafpuynzcra?$",
	"^ghagra?$",
	"^ibyyfcnpxb$",
	"^jvpufre$",
	"^jvpuftrohegr?a?$",
	"^jvpufynccra$",
}

local from = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local to = "NOPQRSTUVWXYZABCDEFGHIJKLMnopqrstuvwxyzabcdefghijklm"

for index, w in ipairs(wordList) do
	local dword = string.gsub(w, "%a", function(c)
		local decodeIndex = from:find(c, 1, true)
		return decodeIndex and string.sub(to, decodeIndex, decodeIndex)
	end)
	wordList[index] = dword
end

return wordList

end)()
local utf8 = (function()
-- VENDORED FROM: https://github.com/blitmap/lua-utf8-simple/blob/master/utf8_simple.lua
--
-- ABNF from RFC 3629
--
-- UTF8-octets = *( UTF8-char )
-- UTF8-char = UTF8-1 / UTF8-2 / UTF8-3 / UTF8-4
-- UTF8-1 = %x00-7F
-- UTF8-2 = %xC2-DF UTF8-tail
-- UTF8-3 = %xE0 %xA0-BF UTF8-tail / %xE1-EC 2( UTF8-tail ) /
-- %xED %x80-9F UTF8-tail / %xEE-EF 2( UTF8-tail )
-- UTF8-4 = %xF0 %x90-BF 2( UTF8-tail ) / %xF1-F3 3( UTF8-tail ) /
-- %xF4 %x80-8F 2( UTF8-tail )
-- UTF8-tail = %x80-BF

-- 0xxxxxxx                            | 007F   (127)
-- 110xxxxx	10xxxxxx                   | 07FF   (2047)
-- 1110xxxx	10xxxxxx 10xxxxxx          | FFFF   (65535)
-- 11110xxx	10xxxxxx 10xxxxxx 10xxxxxx | 10FFFF (1114111)

local pattern = '[%z\1-\127\194-\244][\128-\191]*'
local positionPattern = '()' .. pattern .. '()'

-- helper function
local posrelat =
	function (pos, len)
		if pos < 0 then
			pos = len + pos + 1
		end

		return pos
	end

local utf8 = {}

-- THE MEAT

-- maps f over s's utf8 characters f can accept args: (visual_index, utf8_character, byte_index)
utf8.map =
	function (s, f, no_subs)
		local i = 0

		if no_subs then
			for b, e in s:gmatch('()' .. pattern .. '()') do
				i = i + 1
				local c = e - b
				f(i, c, b)
			end
		else
			for b, c in s:gmatch('()(' .. pattern .. ')') do
				i = i + 1
				f(i, c, b)
			end
		end
	end

-- THE REST

-- generator for the above -- to iterate over all utf8 chars
utf8.chars =
	function (s, no_subs)
		return coroutine.wrap(function () return utf8.map(s, coroutine.yield, no_subs) end)
	end

-- returns the number of characters in a UTF-8 string
utf8.len =
	function (s)
		-- count the number of non-continuing bytes
		return select(2, s:gsub('[^\128-\193]', ''))
	end

-- replace all utf8 chars with mapping
utf8.replace =
	function (s, map)
		return s:gsub(pattern, map)
	end

-- reverse a utf8 string
utf8.reverse =
	function (s)
		-- reverse the individual greater-than-single-byte characters
		s = s:gsub(pattern, function (c) return #c > 1 and c:reverse() end)

		return s:reverse()
	end

-- strip non-ascii characters from a utf8 string
utf8.strip =
	function (s)
		return s:gsub(pattern, function (c) return #c > 1 and '' end)
	end

-- like string.sub() but i, j are utf8 strings
-- a utf8-safe string.sub()
utf8.sub =
	function (s, i, j)
		local l = utf8.len(s)

		i =       posrelat(i, l)
		j = j and posrelat(j, l) or l

		if i < 1 then i = 1 end
		if j > l then j = l end

		if i > j then return '' end

		-- walks the characters directly; utf8.chars would make a coroutine per call
		local count, first = 0, 1
		for b, e in s:gmatch(positionPattern) do
			count = count + 1
			if count == i then
				first = b
			end
			if count == j then
				return string.sub(s, first, e - 1)
			end
		end

		-- utf8.len counts lead bytes the pattern does not match (\245-\255)
		error("utf8.sub: malformed UTF-8 string")
	end

return utf8

end)()

local L_DEPRECATED = LOG.DEPRECATED
local isDevSingle = (BAR.Utilities.IsDevMode() and BAR.Utilities.Gametype.IsSinglePlayer())

-- Configuration consolidated into table to reduce local variable count
local vsx, vsy = gl.GetViewSizes()
local config = {
	showHistoryWhenChatInput = true,
	showHistoryWhenCtrlShift = true,
	enableShortcutClick = true,
	posY = 0.81,
	posX = 0.3,
	posX2 = 0.74,
	charSize = 21 - (3.5 * ((vsx / vsy) - 1.78)),
	consoleFontSizeMult = 0.85,
	maxLines = 5,
	maxConsoleLines = 2,
	maxLinesScrollFull = 16,
	maxLinesScrollChatInput = 9,
	lineHeightMult = 1.36,
	lineTTL = 40,
	consoleLineCleanupTarget = BAR.Utilities.IsDevMode() and 1200 or 400,
	orgLineCleanupTarget = BAR.Utilities.IsDevMode() and 1400 or 600,
	backgroundOpacity = 0.25,
	handleTextInput = true,
	maxTextInputChars = 127,
	inputButton = true,
	allowMultiAutocomplete = true,
	allowMultiAutocompleteMax = BAR.Utilities.IsDevMode() and 18 or 12,
	soundErrorsLimit = BAR.Utilities.IsDevMode() and 999 or 10,
	ui_scale = Spring.GetConfigFloat("ui_scale", 1),
	ui_opacity = Spring.GetConfigFloat("ui_opacity", 0.7),
	widgetScale = 1,
	maxLinesScroll = 16, -- maxLinesScrollFull
	hide = false,
	fontsizeMult = 1,
	scrollingPosY = 0.66,
	consolePosY = 0.9,
	hideSpecChat = (Spring.GetConfigInt("HideSpecChat", 0) == 1),
	hideSpecChatPlayer = (Spring.GetConfigInt("HideSpecChatPlayer", 1) == 1),
	playSound = true,
	sndChatFile = "beep4",
	sndChatFileVolume = 0.55,
}

-- Mutable config values (can be changed at runtime and saved)
local maxConsoleLines = config.maxConsoleLines
local fontsizeMult = config.fontsizeMult
local backgroundOpacity = config.backgroundOpacity
local handleTextInput = config.handleTextInput
local inputButton = config.inputButton
local hide = config.hide
local showHistoryWhenChatInput = config.showHistoryWhenChatInput
local showHistoryWhenCtrlShift = config.showHistoryWhenCtrlShift
local enableShortcutClick = config.enableShortcutClick

-- Access config/state/colors/layout via tables to stay under 200 locals
local usedFontSize = config.charSize * config.widgetScale * config.fontsizeMult
local usedConsoleFontSize = usedFontSize * config.consoleFontSizeMult

-- Essential config aliases (most frequently accessed)
local posY, posX, maxLines = config.posY, config.posX, config.maxLines
local lineHeightMult, hideSpecChat, hideSpecChatPlayer =
	config.lineHeightMult, config.hideSpecChat, config.hideSpecChatPlayer
local consoleFontSizeMult, posX2 = config.consoleFontSizeMult, config.posX2
local ui_scale, ui_opacity, lineHeight =
	config.ui_scale, config.ui_opacity, mathFloor(usedFontSize * config.lineHeightMult)
local consoleLineHeight = mathFloor(usedConsoleFontSize * config.lineHeightMult)
local orgLineCleanupTarget, maxTextInputChars = config.orgLineCleanupTarget, config.maxTextInputChars
local allowMultiAutocomplete, allowMultiAutocompleteMax, maxLinesScrollFull =
	config.allowMultiAutocomplete, config.allowMultiAutocompleteMax, config.maxLinesScrollFull
local lineTTL, consoleLineCleanupTarget, soundErrorsLimit =
	config.lineTTL, config.consoleLineCleanupTarget, config.soundErrorsLimit
local maxLinesScrollChatInput = config.maxLinesScrollChatInput
local maxLinesScroll = config.maxLinesScroll
local scrollingPosY = config.scrollingPosY

-- Color configuration (keep local for performance)
local colorOther, colorAlly, colorSpec, colorSpecName = { 1, 1, 1 }, { 0, 1, 0 }, { 1, 1, 0 }, { 1, 1, 1 }
local colorOtherAlly, colorGame, colorConsole = { 1, 0.7, 0.45 }, { 0.4, 1, 1 }, { 0.85, 0.85, 0.85 }
local msgColor, msgHighlightColor = "\255\180\180\180", "\255\215\215\215"
local metalColor, metalValueColor = "\255\233\233\233", "\255\255\255\255"
local energyColor, energyValueColor = "\255\255\255\180", "\255\255\255\140"
local chatSeparator, pointSeparator = "\255\210\210\210:", "\255\255\255\255*"
local colorSpecStr, colorAllyStr, colorOtherAllyStr, colorGameStr, colorConsoleStr = "", "", "", "", ""

-- Layout (keep local for performance)
local maxPlayernameWidth, lineSpaceWidth, backgroundPadding = 50, 24 * config.widgetScale, usedFontSize
local channelTagSize = 0.72

-- State tables to reduce local variable count
local state = {
	i18nStrings = {},
	orgLines = {},
	orgLineOffset = 0,
	chatLines = {},
	consoleLines = {},
	ignoredAccounts = {},
	activationArea = { 0, 0, 0, 0 },
	consoleActivationArea = { 0, 0, 0, 0 },
	currentChatLine = 0,
	currentConsoleLine = 0,
	gadgetPaused = false,
	historyMode = false,
	prevCurrentConsoleLine = -1,
	prevCurrentChatLine = -1,
	prevHistoryMode = false,
	displayedChatLines = 0,
	lastMapmarkCoords = nil,
	lastUnitShare = nil,
	lastLineUnitShare = nil,
	-- chat/console lines are drawn into a texture (uiTex) and only redrawn when what they show changes
	uiDirty = true, ---@type boolean
	uiShown = false, ---@type boolean
	uiExpiry = math.huge,
	uiBuildTime = 0.0,
	uiTextLeft = math.huge,
	uiTextRight = 0.0,
	gameFrameHappened = false,
	deferredDrawWork = false,
	skipOptionalDrawWork = false,
	myName = Spring.GetPlayerInfo(Spring.GetLocalPlayerID(), false),
	mySpec = spGetSpectatingState(),
	myTeamID = spGetMyTeamID(),
	myAllyTeamID = Spring.GetLocalAllyTeamID(),
	font = nil,
	font2 = nil,
	font3 = nil,
	chobbyInterface = nil,
	hovering = nil,
	RectRound = nil,
	UiElement = nil,
	UiSelectHighlight = nil,
	UiScroller = nil,
	elementCorner = nil,
	elementPadding = nil,
	elementMargin = nil,
	prevGameID = nil,
	prevOrgLines = nil,
	gameOver = false,
	serverGone = false --[[@as boolean]], -- after game over: chat reaches nobody anymore
	serverTraffic = -1,
	serverSilence = 0,
	textInputDlist = nil,
	updateTextInputDlist = true,
	textCursorRect = nil,
	showTextInput = false,
	inputText = "",
	inputTextPosition = 0,
	inputSelectionStart = nil,
	cursorBlinkTimer = 0,
	cursorBlinkDuration = 1,
	inputMode = nil,
	inputModeBeforeLabel = nil,
	mapmarkWorldX = nil,
	mapmarkWorldY = nil,
	mapmarkWorldZ = nil,
	mapmarkTriggerKey = nil,
	mapmarkTriggerScanCode = nil,
	mapmarkTriggerDown = false,
	mapmarkTextInputPending = false,
	mapmarkAwaitingFreshKeyPress = false,
	mapmarkTriggerIdentityCaptured = false,
	mapmarkPressedKeys = nil,
	mapmarkPressedScans = nil,
	mapmarkHistoryDraftIndex = nil,
	mapmarkHistoryDraft = nil,
	mapDrawActive = false,
	mapDrawKey = nil,
	mapDrawScanCode = nil,
	mapDrawLastX = nil,
	mapDrawLastZ = nil,
	mapDrawLastTime = 0,
	mapDrawLastLeftClickTime = 0,
	inputTextInsertActive = false,
	minimapViewportY = select(4, Spring.GetViewGeometry()),
	minimapToWorld = (function()
local mapWidth = Game.mapSizeX
local mapHeight = Game.mapSizeZ

local spGetMiniMapGeometry = Spring.GetMiniMapGeometry
local spGetGroundHeight = Spring.GetGroundHeight
local spGetMiniMapRotation = Spring.GetMiniMapRotation

local math_floor = math.floor
local PI_HALF = math.pi / 2
local PI_THREE_HALF = 3 * math.pi / 2

local function getMiniMapFlipped()
	if not spGetMiniMapRotation then
		return false
	end

	local rot = spGetMiniMapRotation()

	return rot > PI_HALF and rot <= PI_THREE_HALF
end

local ROTATION = {
	DEG_0 = 0, -- 0 degrees
	DEG_90 = 1, -- 90 degrees clockwise
	DEG_180 = 2, -- 180 degrees
	DEG_270 = 3, -- 270 degrees clockwise (or 90 degrees counter-clockwise)
}

local function getCurrentMiniMapRotationOption() -- Spring.GetMiniMapRotation() returns rads, instead here we return iterations of 90 degrees (0, 1, 2, 3)
	if not spGetMiniMapRotation then
		return ROTATION.NONE
	end

	return math_floor((spGetMiniMapRotation() / math.pi * 2 + 0.5) % 4)
end

local function minimapToWorld(x, y, vpy, dualScreen)
	local px, py, sx, sy = spGetMiniMapGeometry()
	if dualScreen == "left" then
		x = x + sx + px
	end
	x = ((x - px) / sx)
	local z = (1 - (y - py + vpy) / sy)

	local currRot = getCurrentMiniMapRotationOption()

	if currRot == ROTATION.DEG_90 then -- rotate 90 degrees
		x, z = z, x
		x = 1 - x
	elseif currRot == ROTATION.DEG_180 then -- rotate 180 degrees
		x = 1 - x
		z = 1 - z
	elseif currRot == ROTATION.DEG_270 then -- rotate 270 degrees
		x, z = z, x
		z = 1 - z
	end

	x = x * mapWidth
	z = z * mapHeight

	y = spGetGroundHeight(x, z)

	return x, y, z
end

return {
	getMiniMapFlipped = getMiniMapFlipped,
	minimapToWorld = minimapToWorld,
	getCurrentMiniMapRotationOption = getCurrentMiniMapRotationOption,
	ROTATION = ROTATION,
}

end)().minimapToWorld,
	inputHistory = {},
	inputHistoryCurrent = 0,
	inputButtonRect = nil,
	emojiButtonRect = nil,
	emojiPickerRect = nil,
	emojiPickerOpen = false,
	emojiPickerItemSize = 0,
	emojiPickerColumns = 0,
	emojiPickerPadding = 0,
	emojiPickerPressFromButton = false,
	emojiPickerOpenBeforePress = false,
	autocompleteWords = {},
	autocompleteInfoText = nil,
	autocompleteDisplayPrefix = nil,
	prevAutocompleteLetters = nil,
	scrolling = false,
}

-- Essential state aliases (heavily accessed - keep as locals)
local i18nStrings, orgLines, chatLines, consoleLines =
	state.i18nStrings, state.orgLines, state.chatLines, state.consoleLines
local activationArea, font = state.activationArea, state.font
local showTextInput, inputText, cursorBlinkTimer, cursorBlinkDuration = false, "", 0, 1
local inputSelectionStart = nil
local inputMode, inputHistory, autocompleteWords, prevAutocompleteLetters = nil, {}, {}, nil
local scrolling, playSound, sndChatFile, sndChatFileVolume =
	false, config.playSound, config.sndChatFile, config.sndChatFileVolume
local myName, mySpec = state.myName, state.mySpec
local displayedChatLines = state.displayedChatLines
local currentChatLine, currentConsoleLine = state.currentChatLine, state.currentConsoleLine
local historyMode = state.historyMode
local prevCurrentChatLine, prevCurrentConsoleLine, prevHistoryMode =
	state.prevCurrentChatLine, state.prevCurrentConsoleLine, state.prevHistoryMode
local gameOver = state.gameOver
local prevGameID, prevOrgLines = state.prevGameID, state.prevOrgLines
local ignoredAccounts = state.ignoredAccounts
local emojiAutocompleteAliases = ChatEmoji.GetAutocompleteAliases()
state.emojiButtonTexture = ChatEmoji.GetImagePath("slight_smile")

local anonymousMode = Spring.GetModOptions().teamcolors_anonymous_mode
local anonymousTeamColor = {
	Spring.GetConfigInt("anonymousColorR", 255) / 255,
	Spring.GetConfigInt("anonymousColorG", 0) / 255,
	Spring.GetConfigInt("anonymousColorB", 0) / 255,
}

-- Keep only essential locals for GL/Spring/strings (heavily used in loops)
local glPopMatrix, glPushMatrix, glDeleteList, glCreateList, glCallList, glTranslate, glColor =
	gl.PopMatrix, gl.PushMatrix, gl.DeleteList, gl.CreateList, gl.CallList, gl.Translate, gl.Color
local string_lines, schar, slen, ssub, sfind = string.lines, string.char, string.len, string.sub, string.find
local math_isInRect, floor, clock = math.isInRect, mathFloor, os.clock
local spGetTeamColor, spGetPlayerInfo, spPlaySoundFile = Spring.GetTeamColor, Spring.GetPlayerInfo, Spring.PlaySoundFile
local spGetGameFrame, spGetTeamInfo = Spring.GetGameFrame, Spring.GetTeamInfo
local ColorString, ColorIsDark =
	BAR.Utilities and BAR.Utilities.Color and BAR.Utilities.Color.ToString,
	BAR.Utilities and BAR.Utilities.Color and BAR.Utilities.Color.ColorIsDark

local soundErrors = {}
local teamColorKeys = {}
local teamNames = {}

-- Filter color codes and control characters from player input to prevent injection
-- Based on engine TextWrap.h constants
local function stripColorCodes(text)
	local result = text
	-- Remove color codes and control characters according to Spring's TextWrap.h:
	-- ColorCodeIndicator (0xFF / \255) - followed by 3 bytes RGB
	result = result:gsub("\255...", "")
	result = result:gsub("\255", "") -- ÿ
	result = result:gsub("ÿ", "") -- ÿ
	-- ColorCodeIndicatorEx (0xFE / \254) - followed by 8 bytes RGBA + outline RGBA
	result = result:gsub("\254........", "")
	result = result:gsub("\254", "") -- þ
	result = result:gsub("þ", "") -- þ
	-- ColorResetIndicator (0x08 / \008) - reset to default color
	result = result:gsub("\008", "")
	-- SetColorIndicator (0x01 / \001) - followed by 3 bytes RGB (legacy)
	result = result:gsub("\001...", "")
	-- Also strip any remaining standalone control characters that might affect rendering
	result = result:gsub("\001", "") -- SOH
	return result
end

local function trimHistory(lines, target, preserveMessages)
	local count = #lines
	if count <= target * 1.15 then return 0 end
	local removed = count - target
	if preserveMessages then
		local boundary = removed
		while boundary < count and lines[boundary].orgLineID == lines[boundary + 1].orgLineID do
			boundary = boundary + 1
		end
		if boundary < count then removed = boundary end
	end
	for index = 1, count - removed do lines[index] = lines[index + removed] end
	for index = count - removed + 1, count do lines[index] = nil end
	return removed
end

function state.pruneScouterHistory()
	state.orgLineOffset = state.orgLineOffset + trimHistory(orgLines, orgLineCleanupTarget)
	local chatRemoved = trimHistory(chatLines, orgLineCleanupTarget, true)
	local consoleRemoved = trimHistory(consoleLines, consoleLineCleanupTarget, true)
	if chatRemoved > 0 then
		currentChatLine = math.max(0, currentChatLine - chatRemoved)
	end
	if consoleRemoved > 0 then
		currentConsoleLine = math.max(0, currentConsoleLine - consoleRemoved)
	end
	if chatRemoved > 0 or consoleRemoved > 0 then state.uiDirty = true end
end

local autocompleteCommands = {}

local autocompleteCommandRefs = {}
local autocompleteCommandSources = {
	engine = {},
	widget = {},
	synced = {},
	unsynced = {},
}
local autocompleteGivecatFilters = {
	descriptions = {},
	configParams = {},
	unitCodenameCommands = {
		give = true,
		givecat = true,
		removeunitdef = true,
		spawnunitexplosion = true,
		benchmark = true,
		fightertest = true,
		buildicon = true,
		buildicons = true,
		buildblock = true,
		buildunblock = true,
	},
}

local function formatAutocompleteCommand(source, cmd)
	if source == "synced" or source == "unsynced" then
		return "luarules " .. cmd
	end
	return cmd
end

local function addAutocompleteCommand(source, cmd)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands or sourceCommands[cmd] or type(cmd) ~= "string" or cmd == "" then
		return
	end
	sourceCommands[cmd] = true
	local displayCmd = formatAutocompleteCommand(source, cmd)
	local refCount = autocompleteCommandRefs[displayCmd] or 0
	if refCount == 0 then
		autocompleteCommands[#autocompleteCommands + 1] = displayCmd
	end
	autocompleteCommandRefs[displayCmd] = refCount + 1
end

local function removeAutocompleteCommand(source, cmd)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands or not sourceCommands[cmd] then
		return
	end
	sourceCommands[cmd] = nil
	local displayCmd = formatAutocompleteCommand(source, cmd)
	local refCount = (autocompleteCommandRefs[displayCmd] or 0) - 1
	if refCount > 0 then
		autocompleteCommandRefs[displayCmd] = refCount
		return
	end
	autocompleteCommandRefs[displayCmd] = nil
	for i = 1, #autocompleteCommands do
		if autocompleteCommands[i] == displayCmd then
			table.remove(autocompleteCommands, i)
			break
		end
	end
end

local function clearAutocompleteSource(source)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands then
		return
	end
	for cmd in pairs(sourceCommands) do
		removeAutocompleteCommand(source, cmd)
	end
end

function state.applyAutocompleteCommandSnapshot(source, payload)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands then
		return
	end
	local commands = {}
	local pos = 1
	local payloadLen = slen(payload)
	while pos <= payloadLen do
		local sepStart, sepEnd = sfind(payload, ":", pos, true)
		if not sepStart then
			return
		end
		local cmdLen = tonumber(ssub(payload, pos, sepStart - 1))
		if not cmdLen or cmdLen < 0 then
			return
		end
		local cmdStart = sepEnd + 1
		local cmdEnd = cmdStart + cmdLen - 1
		if cmdEnd > payloadLen then
			return
		end
		commands[#commands + 1] = ssub(payload, cmdStart, cmdEnd)
		pos = cmdEnd + 1
	end
	clearAutocompleteSource(source)
	for i = 1, #commands do
		addAutocompleteCommand(source, commands[i])
	end
end

local function refreshWidgetAutocompleteCommands()
	clearAutocompleteSource("widget")
	for textAction in pairs({}) do
		if type(textAction) == "string" then
			addAutocompleteCommand("widget", textAction)
		end
	end
end

local function requestGadgetAutocompleteCommands()
	if Spring.SendLuaRulesMsg then
		Spring.SendLuaRulesMsg("gui_chat:requestChatActions")
	end
end

local function getGivecatAutocompletePrefix(text)
	local body = text
	if ssub(body, 1, 1) == "/" then
		body = ssub(body, 2)
	end

	local words = {}
	for word in body:gmatch("%S+") do
		words[#words + 1] = word
	end

	if words[1] ~= "luarules" or words[2] ~= "givecat" then
		return nil
	end

	if ssub(text, -1) == " " then
		return ""
	end

	return words[#words] or ""
end

local function refreshGivecatAutocompleteFilters()
	autocompleteGivecatFilters = {
		descriptions = {},
		cmdTree = nil,
		configParams = {},
		unitCodenameCommands = autocompleteGivecatFilters.unitCodenameCommands,
	}
	if Spring.GetConfigParams then
		for _, configParam in ipairs(Spring.GetConfigParams()) do
			if type(configParam.name) == "string" and configParam.name ~= "" then
				autocompleteGivecatFilters.configParams[#autocompleteGivecatFilters.configParams + 1] = configParam.name
			end
		end
		table.sort(autocompleteGivecatFilters.configParams)
	end

	local language = Spring.GetConfigString("language", "en")
	local interfaceFile = VFS.LoadFile("language/" .. language .. "/interface.json")
		or VFS.LoadFile("language/en/interface.json")
	clearAutocompleteSource("engine")
	addAutocompleteCommand("engine", "set")
	if not interfaceFile then
		for _, keybinding in pairs(Spring.GetKeyBindings() or {}) do
			local cmd = keybinding and keybinding.command
			if type(cmd) == "string" and cmd ~= "" then
				addAutocompleteCommand("engine", cmd)
			end
		end
		return
	end

	local ok, interfaceData = pcall(Json.decode, interfaceFile)
	if not ok or type(interfaceData) ~= "table" then
		for _, keybinding in pairs(Spring.GetKeyBindings() or {}) do
			local cmd = keybinding and keybinding.command
			if type(cmd) == "string" and cmd ~= "" then
				addAutocompleteCommand("engine", cmd)
			end
		end
		return
	end
	autocompleteGivecatFilters.cmdTree = interfaceData.cmd

	-- Do not add top-level interface.json cmd keys as static suggestions.
	-- They include many LuaUI widget chat-actions that must appear/disappear live
	-- with widget enable state. We still keep cmdTree for descriptions/help text.
	for _, keybinding in pairs(Spring.GetKeyBindings() or {}) do
		local cmd = keybinding and keybinding.command
		if type(cmd) == "string" and cmd ~= "" then
			addAutocompleteCommand("engine", cmd)
		end
	end

	if type(autocompleteGivecatFilters.cmdTree) == "table" then
		local luauiNode = autocompleteGivecatFilters.cmdTree.luaui
		if type(luauiNode) == "table" then
			for subcmd, subvalue in pairs(luauiNode) do
				if subcmd ~= "_description" and (type(subvalue) == "string" or type(subvalue) == "table") then
					addAutocompleteCommand("engine", "luaui " .. subcmd)
				end
			end
		end
	end
	addAutocompleteCommand("engine", "lr")

	local givecatFilters
	if type(autocompleteGivecatFilters.cmdTree) == "table" then
		local luarulesNode = autocompleteGivecatFilters.cmdTree.luarules
		if type(luarulesNode) == "table" then
			if type(luarulesNode.givecat) == "table" then
				givecatFilters = luarulesNode.givecat
			else
				givecatFilters = luarulesNode.givecat_filters
			end
		end
	end
	if type(givecatFilters) ~= "table" then
		if
			type(autocompleteGivecatFilters.cmdTree) == "table"
			and type(autocompleteGivecatFilters.cmdTree.givecat) == "table"
		then
			givecatFilters = autocompleteGivecatFilters.cmdTree.givecat
		else
			givecatFilters = interfaceData.cmd and interfaceData.cmd.givecat_filters
		end
	end
	if type(givecatFilters) ~= "table" then
		return
	end

	local filterNames = {}
	for filterName, filterDescription in pairs(givecatFilters) do
		if filterName ~= "_description" and type(filterDescription) == "string" then
			filterNames[#filterNames + 1] = filterName
			autocompleteGivecatFilters.descriptions[filterName] = filterDescription
		end
	end
	table.sort(filterNames)

	for i = 1, #filterNames do
		autocompleteGivecatFilters[#autocompleteGivecatFilters + 1] = filterNames[i]
	end
end

local playernames = {}
local playersList = Spring.GetPlayerList()
local chatProcessors = {}
local unitTranslatedHumanName = {}
local autocompleteText
local autocompletePlayernames = {}
local autocompleteUnitNames = {}
local autocompleteUnitCodename = {}

local function refreshUnitDefs()
	autocompleteUnitNames = {}
	autocompleteUnitCodename = {}
	local uniqueHumanNames = {}
	unitTranslatedHumanName = {}
	for unitDefID, unitDef in pairs(UnitDefs) do
		if not uniqueHumanNames[unitDef.translatedHumanName] then
			uniqueHumanNames[unitDef.translatedHumanName] = true
			autocompleteUnitNames[#autocompleteUnitNames + 1] = unitDef.translatedHumanName
		end
		if not string.find(unitDef.name, "_scav", nil, true) then
			autocompleteUnitCodename[#autocompleteUnitCodename + 1] = unitDef.name:lower()
		end
		unitTranslatedHumanName[unitDefID] = unitDef.translatedHumanName
	end
	uniqueHumanNames = nil
	for featureDefID, featureDef in pairs(FeatureDefs) do
		autocompleteUnitCodename[#autocompleteUnitCodename + 1] = featureDef.name:lower()
	end
end

function widget:LanguageChanged()
	i18nStrings = {
		channelScopeAll = BAR.I18N("ui.chat.channelScopeAll"),
		channelScopeTeam = BAR.I18N("ui.chat.channelScopeTeam"),
		channelScopeSpec = BAR.I18N("ui.chat.channelScopeSpec"),
		channelScopePrivate = BAR.I18N("ui.chat.channelScopePrivate"),
		energy = BAR.I18N("ui.topbar.resources.energy"):lower(),
		metal = BAR.I18N("ui.topbar.resources.metal"):lower(),
		everyone = BAR.I18N("ui.chat.everyone"),
		allies = BAR.I18N("ui.chat.allies"),
		label = BAR.I18N("ui.chat.label"),
		spectators = BAR.I18N("ui.chat.spectators"),
		cmd = BAR.I18N("ui.chat.cmd"),
		noConnection = BAR.I18N("ui.chat.noConnection.mode"),
		shortcut = BAR.I18N("ui.chat.shortcut"),
		nohistory = BAR.I18N("ui.chat.nohistory"),
		scroll = BAR.I18N("ui.chat.scroll", { textColor = "\255\255\255\255", highlightColor = "\255\255\255\001" }),
	}
	refreshGivecatAutocompleteFilters()
	refreshUnitDefs()
	-- Cache color strings after language change (optimization)
	if ColorString then
		colorSpecStr = ColorString(colorSpec[1], colorSpec[2], colorSpec[3]) or ""
		colorAllyStr = ColorString(colorAlly[1], colorAlly[2], colorAlly[3]) or ""
		colorOtherAllyStr = ColorString(colorOtherAlly[1], colorOtherAlly[2], colorOtherAlly[3]) or ""
		colorGameStr = ColorString(colorGame[1], colorGame[2], colorGame[3]) or ""
		colorConsoleStr = ColorString(colorConsole[1], colorConsole[2], colorConsole[3]) or ""
	else
		colorSpecStr = ""
		colorAllyStr = ""
		colorOtherAllyStr = ""
		colorGameStr = ""
		colorConsoleStr = ""
	end
	state.uiDirty = true
end
widget:LanguageChanged()

local function getAIName(teamID)
	local _, _, _, name, _, options = Spring.GetAIInfo(teamID)
	local niceName = Spring.GetGameRulesParam("ainame_" .. teamID)
	if niceName then
		name = niceName
		if BAR.Utilities.ShowDevUI() and options.profile then
			name = name .. " [" .. options.profile .. "]"
		end
	end
	return BAR.I18N("ui.playersList.aiName", { name = name })
end

local lastMessage

local function addConsoleLine(gameFrame, lineType, text, orgLineID, consoleLineID)
	if not text or text == "" then
		return
	end

	consoleLineID = consoleLineID and consoleLineID or #consoleLines + 1

	-- convert /n into lines
	local textLines = string_lines(text)

	-- Console lines are always plain text for performance.
	local wordwrappedText = ChatEmoji.WordWrapPlain(textLines, __spectator_chat_consoleLineMaxWidth, font, usedConsoleFontSize)

	local lineColor = #wordwrappedText > 1 and ChatEmoji.GetLeadingColorPrefix(wordwrappedText[1]) or ""
	local startTime = clock()
	for i, line in ipairs(wordwrappedText) do
		consoleLines[consoleLineID] = {
			startTime = startTime,
			gameFrame = i == 1 and gameFrame,
			lineType = lineType,
			text = (i > 1 and lineColor or "") .. line,
			richText = false,
			orgLineID = orgLineID,
		}
		consoleLineID = consoleLineID + 1
	end

	if historyMode ~= "console" then
		currentConsoleLine = consoleLineID
	end
	state.uiDirty = true
end

local function getPlayerColorString(playername, gameFrame)
	if not ColorString then
		return ""
	end
	local color
	if playernames[playername] then
		if
			playernames[playername][5]
			and (not gameFrame or not playernames[playername][8] or gameFrame < playernames[playername][8])
		then
			if not mySpec and anonymousMode ~= "disabled" then
				color = ColorString(anonymousTeamColor[1], anonymousTeamColor[2], anonymousTeamColor[3])
			else
				color = ColorString(
					playernames[playername][5][1],
					playernames[playername][5][2],
					playernames[playername][5][3]
				)
			end
		else
			color = ColorString(colorSpecName[1], colorSpecName[2], colorSpecName[3])
		end
	else
		color = ColorString(0.7, 0.7, 0.7)
	end
	return color or ""
end

local function setCurrentChatLine(line)
	local i = line
	while i > 0 do
		if not chatLines[i].ignore then
			currentChatLine = i
			break
		end
		i = i - 1
	end
end

local function teamChatColor(allyTeamID)
	return allyTeamID == __spectator_chat_myAllyTeamID and colorAllyStr or colorOtherAllyStr
end

local function addChatLine(
	gameFrame,
	lineType,
	name,
	nameText,
	text,
	orgLineID,
	ignore,
	chatLineID,
	noProcessors,
	channelScope,
	nameTag,
	formerTeamSquare
)
	chatLineID = chatLineID and chatLineID or #chatLines + 1

	if not noProcessors then
		for _, processor in pairs(chatProcessors) do
			if text == nil then
				break
			end
			text = processor(gameFrame, lineType, name, nameText, text, orgLineID, ignore, chatLineID)
		end
	end

	if not text or text == "" then
		return
	end

	-- determine text typing start time
	local startTime = clock()

	local text_orig = text
	local shareToMe = false

	-- metal/energy given
	if lineType == LineTypes.Player and ssub(text, 5, 6) == "> " then
		text = ssub(text, 7)
		lineType = LineTypes.System
		-- a share sent to me is a transfer, not chat, so it shows when the sender is muted
		-- (digits-only amounts: a muted player can't pass text through a fake share)
		local resource, recipient = string.match(text, "^ui%.playersList%.chat%.give(%a+):amount=%d+:name=([^:]+)$")
		if not resource then
			resource, recipient =
				string.match(text, "^ui%.playersList%.chat%.give(%a+)_taxed:amount=%d+:name=([^:]+):amount2=%d+$")
		end
		shareToMe = (resource == "Metal" or resource == "Energy") and recipient == myName
		if shareToMe then
			ignore = nil
		end
		local params = string.split(text, ":")
		local t = {}
		if params[1] then
			for k, v in pairs(params) do
				if k > 1 then
					local pair = string.split(v, "=")
					if pair[2] then
						if playernames[pair[2]] then
							t[pair[1]] = getPlayerColorString(pair[2], gameFrame) .. playernames[pair[2]][7] .. msgColor
						elseif params[1]:lower():find("energy", nil, true) then
							t[pair[1]] = energyValueColor .. pair[2] .. msgColor
						elseif params[1]:lower():find("metal", nil, true) then
							t[pair[1]] = metalValueColor .. pair[2] .. msgColor
						else
							t[pair[1]] = pair[2]
						end
					end
				end
			end
			text = BAR.I18N(params[1], t)
			-- Fix a widget crash that could occur with message "> ."
			if type(text) ~= "string" then
				text = text_orig
			end
			if text:lower():find(i18nStrings.energy, nil, true) then
				local pos = text:lower():find(i18nStrings.energy, nil, true)
				local len = slen(i18nStrings.energy)
				text = ssub(text, 1, pos - 1)
					.. energyColor
					.. ssub(text, pos, pos + len - 1)
					.. msgColor
					.. ssub(text, pos + len)
			end
			if text:lower():find(i18nStrings.metal, nil, true) then
				local pos = text:lower():find(i18nStrings.metal, nil, true)
				local len = slen(i18nStrings.metal)
				text = ssub(text, 1, pos - 1)
					.. metalColor
					.. ssub(text, pos, pos + len - 1)
					.. msgColor
					.. ssub(text, pos + len)
			end
		end
		text = msgColor .. text
	end

	local channelTag, channelTagWidth
	if
		(channelScope == "ALL" or channelScope == "PRIVATE")
		and (lineType == LineTypes.Player or lineType == LineTypes.Spectator)
	then
		channelTag = "["
			.. (channelScope == "ALL" and i18nStrings.channelScopeAll or i18nStrings.channelScopePrivate)
			.. "]"
		channelTagWidth = floor(__spectator_chat_font3:GetTextWidth(channelTag .. " ") * usedFontSize * channelTagSize)
	end

	-- convert /n into lines
	local textLines = string_lines(text)
	local hasEmoji = (lineType == LineTypes.Player or lineType == LineTypes.Spectator)
		and ChatEmoji.HasEmojiCandidate(text)

	-- word wrap text into lines
	local wordwrappedText
	if hasEmoji then
		wordwrappedText = ChatEmoji.WordWrapRichText(textLines, __spectator_chat_lineMaxWidth, usedFontSize, font, channelTagWidth)
	else
		wordwrappedText = ChatEmoji.WordWrapPlain(textLines, __spectator_chat_lineMaxWidth, font, usedFontSize, channelTagWidth)
	end

	local lineColor = ChatEmoji.GetLeadingColorPrefix(wordwrappedText[1])
	local teamChatAllyTeamID
	if lineType == LineTypes.Player and channelScope == "TEAM" and playernames[name] then
		local allyTeamID = playernames[name][1]
		-- Processors may supply their own color. Only defer the normal team-chat color.
		if lineColor == teamChatColor(allyTeamID) then
			teamChatAllyTeamID = allyTeamID
		end
	end
	for i, line in ipairs(wordwrappedText) do
		local lineText = line
		if teamChatAllyTeamID then
			-- Wrapping can repeat the leading color when it splits a long word.
			if ssub(line, 1, #lineColor) == lineColor then
				lineText = ssub(line, #lineColor + 1)
			end
		elseif i > 1 then
			lineText = lineColor .. line
		end
		chatLines[chatLineID] = {
			startTime = startTime,
			gameFrame = i == 1 and gameFrame,
			lineType = lineType,
			playerName = name,
			playerNameText = nameText,
			playerNameTag = nameTag,
			playerFormerTeamSquare = formerTeamSquare,
			channelTag = i == 1 and channelTag or nil,
			textOutline = (
				lineType ~= LineTypes.Spectator
				and playernames[name]
				and not playernames[name][2]
				and playernames[name][5]
				and ColorIsDark(playernames[name][5][1], playernames[name][5][2], playernames[name][5][3])
			) or false,
			text = lineText,
			teamChatAllyTeamID = teamChatAllyTeamID,
			richText = hasEmoji and ChatEmoji.HasEmojiCandidate(line),
			orgLineID = orgLineID,
			ignore = ignore,
			shareToMe = shareToMe,
		}
		if lineType == LineTypes.Mapmark and __spectator_chat_lastMapmarkCoords then
			chatLines[chatLineID].coords = __spectator_chat_lastMapmarkCoords
			__spectator_chat_lastMapmarkCoords = nil
		end
		if lineType == LineTypes.System then
			chatLines[chatLineID].text = line
			if __spectator_chat_lastLineUnitShare and __spectator_chat_lastLineUnitShare.newTeamID == __spectator_chat_myTeamID then
				chatLines[chatLineID].selectUnits = __spectator_chat_lastLineUnitShare.unitIDs
				__spectator_chat_lastLineUnitShare = nil
			end
		end
		chatLineID = chatLineID + 1
	end

	if historyMode ~= "chat" and not ignore then
		setCurrentChatLine(#chatLines)
	end
	state.uiDirty = true

	-- play sound for new player/spectator chat
	if
		not ignore
		and state.orgLineOffset + #orgLines == orgLineID
		and (lineType == LineTypes.Player or lineType == LineTypes.Spectator)
		and playSound
		and not Spring.IsGUIHidden()
	then
		spPlaySoundFile(sndChatFile, sndChatFileVolume, nil, "ui")
	end
end

local function cancelChatInput()
	showTextInput = false
	state.emojiPickerOpen = false
	state.emojiButtonRect = nil
	state.emojiPickerRect = nil
	if showHistoryWhenChatInput then
		historyMode = false
		setCurrentChatLine(#chatLines)
	end
	inputText = ""
	__spectator_chat_inputTextPosition = 0
	inputSelectionStart = nil
	__spectator_chat_inputTextInsertActive = false
	if inputMode == "label" then
		if state.mapmarkHistoryDraftIndex ~= nil then
			inputHistory[state.mapmarkHistoryDraftIndex] = state.mapmarkHistoryDraft
		end
		inputMode = state.inputModeBeforeLabel
	end
	state.inputModeBeforeLabel = nil
	state.mapmarkWorldX = nil
	state.mapmarkWorldY = nil
	state.mapmarkWorldZ = nil
	state.mapmarkTriggerKey = nil
	state.mapmarkTriggerScanCode = nil
	state.mapmarkTriggerDown = false
	state.mapmarkTextInputPending = false
	state.mapmarkAwaitingFreshKeyPress = false
	state.mapmarkTriggerIdentityCaptured = false
	state.mapmarkPressedKeys = nil
	state.mapmarkPressedScans = nil
	state.mapmarkHistoryDraftIndex = nil
	state.mapmarkHistoryDraft = nil
	__spectator_chat_inputHistoryCurrent = #inputHistory
	autocompleteText = nil
	state.autocompleteInfoText = nil
	state.autocompleteDisplayPrefix = nil
	autocompleteWords = {}
	state.clearChatInputGuishader()
	if WG.guishader then
		WG.guishader.RemoveRect("chatinputautocomplete")
		WG.guishader.RemoveRect("chatinputinfo")
		WG.guishader.RemoveRect("chatinputemojipicker")
	end
	Spring.SDLStopTextInput()
	widget._handler:DisownText(); state.scouterOwnsText = nil -- non handler = true: widget._handler:DisownText()
	state.uiDirty = true
end

local function findBadWords(str)
	str = string.lower(str)
	for w in str:gmatch("%w+") do
		for _, bw in ipairs(badWords) do
			if sfind(w, bw) then
				return w
			end
		end
	end
end

local function alertBadWords(badWord)
	addChatLine(
		Spring.GetGameFrame(),
		LineTypes.System,
		"Moderation",
		"\255\255\000\000" .. BAR.I18N("ui.chat.moderation.prefix"),
		BAR.I18N("ui.chat.moderation.blocked", { badWord = badWord })
	)
end

state.startMapmarkInput = function(x, y, z, triggerKey, triggerScanCode, waitForTriggerRelease)
	if not handleTextInput or __spectator_chat_chobbyInterface or Spring.IsGUIHidden() or showTextInput or state.scouterOwnsText then
		return false
	end

	cancelChatInput()
	state.inputModeBeforeLabel = inputMode
	state.mapmarkHistoryDraftIndex = #inputHistory
	state.mapmarkHistoryDraft = inputHistory[#inputHistory]
	inputMode = "label"
	state.mapmarkWorldX = x
	state.mapmarkWorldY = y
	state.mapmarkWorldZ = z
	state.mapmarkTriggerKey = triggerKey
	state.mapmarkTriggerScanCode = triggerScanCode
	state.mapmarkPressedKeys = waitForTriggerRelease and Spring.GetPressedKeys() or nil
	state.mapmarkPressedScans = waitForTriggerRelease and Spring.GetPressedScans() or nil
	state.mapmarkTriggerIdentityCaptured = triggerKey ~= nil
		or triggerScanCode ~= nil
		or (state.mapmarkPressedKeys and next(state.mapmarkPressedKeys) ~= nil)
		or (state.mapmarkPressedScans and next(state.mapmarkPressedScans) ~= nil)
	state.mapmarkTriggerDown = waitForTriggerRelease or state.mapmarkTriggerIdentityCaptured
	state.mapmarkAwaitingFreshKeyPress = state.mapmarkTriggerDown
	showTextInput = true
	if not widget._handler:OwnText() then showTextInput = false; return false end; state.scouterOwnsText = true
	if not state.mapmarkTriggerDown then
		Spring.SDLStartTextInput()
	end
	__spectator_chat_updateTextInputDlist = true
	state.uiDirty = true
	return true
end

state.areMapmarkTriggerKeysPressed = function()
	if not state.mapmarkTriggerIdentityCaptured then
		return true
	end

	local pressedKeys = Spring.GetPressedKeys()
	if state.mapmarkTriggerKey and Spring.GetKeyState(state.mapmarkTriggerKey) then
		return true
	end
	if state.mapmarkPressedKeys then
		for key in pairs(state.mapmarkPressedKeys) do
			if pressedKeys[key] then
				return true
			end
		end
	end

	local pressedScans = Spring.GetPressedScans()
	if state.mapmarkTriggerScanCode and pressedScans[state.mapmarkTriggerScanCode] then
		return true
	end
	if state.mapmarkPressedScans then
		for scanCode in pairs(state.mapmarkPressedScans) do
			if pressedScans[scanCode] then
				return true
			end
		end
	end
	return false
end

state.finishMapmarkTriggerWait = function()
	state.mapmarkTriggerKey = nil
	state.mapmarkTriggerScanCode = nil
	state.mapmarkTriggerDown = false
	state.mapmarkTriggerIdentityCaptured = false
	state.mapmarkPressedKeys = nil
	state.mapmarkPressedScans = nil
	inputText = ""
	__spectator_chat_inputTextPosition = 0
	inputSelectionStart = nil
	if state.mapmarkHistoryDraftIndex ~= nil then
		inputHistory[state.mapmarkHistoryDraftIndex] = ""
	end
	state.mapmarkTextInputPending = true
	state.mapmarkAwaitingFreshKeyPress = true
	__spectator_chat_updateTextInputDlist = true
end

state.getMapmarkWorldPosition = function(mx, my)
	if not mx or not my then
		mx, my = spGetMouseState()
	end
	for pipNumber = 0, 4 do
		local pipApi = WG["pip" .. pipNumber]
		if pipApi and pipApi.ScreenToWorld then
			local x, z = pipApi.ScreenToWorld(mx, my)
			if x and z then
				return x, Spring.GetGroundHeight(x, z) + 5, z
			end
		end
	end
	if Spring.IsAboveMiniMap(mx, my) then
		local x, y, z = state.minimapToWorld(mx, my, state.minimapViewportY)
		if x and y and z then
			return x, y + 5, z
		end
	end

	local _, pos = Spring.TraceScreenRay(mx, my, true)
	if type(pos) == "table" then
		return pos[1], Spring.GetGroundHeight(pos[1], pos[3]) + 5, pos[3]
	end
end

state.mapActionMatchesCurrentModifiers = function(command, actions)
	local alt, ctrl, meta, shift = Spring.GetModKeyState()
	for i = 1, #actions do
		local action = actions[i]
		if action.command == command and type(action.boundWith) == "string" then
			local keySet = action.boundWith:match("([^,]+)$"):lower():gsub("%s+", "")
			local expectedAlt, expectedCtrl, expectedMeta, expectedShift = false, false, false, false
			local anyModifiers = false
			while true do
				if keySet:find("^any%+") then
					anyModifiers = true
					keySet = keySet:sub(5)
				elseif keySet:find("^%*%+") then
					anyModifiers = true
					keySet = keySet:sub(3)
				elseif keySet:find("^alt%+") then
					expectedAlt = true
					keySet = keySet:sub(5)
				elseif keySet:find("^a%+") then
					expectedAlt = true
					keySet = keySet:sub(3)
				elseif keySet:find("^ctrl%+") then
					expectedCtrl = true
					keySet = keySet:sub(6)
				elseif keySet:find("^c%+") then
					expectedCtrl = true
					keySet = keySet:sub(3)
				elseif keySet:find("^meta%+") then
					expectedMeta = true
					keySet = keySet:sub(6)
				elseif keySet:find("^m%+") then
					expectedMeta = true
					keySet = keySet:sub(3)
				elseif keySet:find("^shift%+") then
					expectedShift = true
					keySet = keySet:sub(7)
				elseif keySet:find("^s%+") then
					expectedShift = true
					keySet = keySet:sub(3)
				elseif keySet:find("^up%+") then
					keySet = keySet:sub(4)
				elseif keySet:find("^u%+") then
					keySet = keySet:sub(3)
				else
					break
				end
			end
			if
				anyModifiers
				or (alt == expectedAlt and ctrl == expectedCtrl and meta == expectedMeta and shift == expectedShift)
			then
				return true
			end
		end
	end
	return false
end

state.handleMapmarkAction = function(_, _, _, _, _, _, actions, key, scanCode)
	if not state.mapActionMatchesCurrentModifiers("drawlabel", actions) then
		return false
	end
	local x, y, z = state.getMapmarkWorldPosition()
	if x and y and z then
		state.stopMapDraw()
		state.startMapmarkInput(x, y, z, key, scanCode, true)
	end
	return true
end

state.handleMapDrawAction = function(_, _, _, _, _, release, actions, key, scanCode)
	if release then
		if state.mapDrawActive and (key == state.mapDrawKey or (scanCode and scanCode == state.mapDrawScanCode)) then
			state.stopMapDraw()
			return true
		end
		return false
	end
	if not state.mapActionMatchesCurrentModifiers("drawinmap", actions) then
		return false
	end
	if state.mapActionMatchesCurrentModifiers("drawlabel", actions) then
		return false
	end
	if not state.mapDrawActive and not Spring.IsGUIHidden() then
		state.mapDrawActive = true
		state.mapDrawKey = key
		state.mapDrawScanCode = scanCode
		state.mapDrawLastX = nil
		state.mapDrawLastZ = nil
		state.mapDrawLastLeftClickTime = 0
	end
	return true
end

state.stopMapDraw = function()
	state.mapDrawActive = false
	state.mapDrawKey = nil
	state.mapDrawScanCode = nil
	state.mapDrawLastX = nil
	state.mapDrawLastZ = nil
end

state.isMapDrawKeyPressed = function()
	if state.mapDrawKey and Spring.GetKeyState(state.mapDrawKey) then
		return true
	end
	return state.mapDrawScanCode ~= nil and Spring.GetPressedScans()[state.mapDrawScanCode] and true or false
end

local function ensureInputHistoryDraft()
	if #inputHistory == 0 or inputHistory[#inputHistory] ~= "" then
		inputHistory[#inputHistory + 1] = ""
	end
	__spectator_chat_inputHistoryCurrent = #inputHistory
end

local function commitInputHistory(text)
	if not text or text == "" then
		ensureInputHistoryDraft()
		return
	end

	if #inputHistory > 0 and inputHistory[#inputHistory] == "" then
		table.remove(inputHistory, #inputHistory)
	end

	for i = #inputHistory, 1, -1 do
		if inputHistory[i] == text then
			table.remove(inputHistory, i)
			break
		end
	end

	inputHistory[#inputHistory + 1] = text
	inputHistory[#inputHistory + 1] = ""
	__spectator_chat_inputHistoryCurrent = #inputHistory
end

function state.getInputTextWidth(text, fontSize, usedFont, isCmd)
	if isCmd then
		return usedFont:GetTextWidth(text) * fontSize
	end
	return ChatEmoji.GetRichTextWidth(text, fontSize, usedFont)
end

function state.closeEmojiPicker()
	state.emojiPickerOpen = false
	state.emojiPickerRect = nil
	state.emojiPickerPressFromButton = false
	state.emojiPickerOpenBeforePress = false
	if WG.guishader then
		WG.guishader.RemoveRect("chatinputemojipicker")
	end
end

function state.clearChatInputGuishader()
	if WG.guishader then
		WG.guishader.RemoveDlist("chatinput")
	end
	if state.chatInputGuishaderDlist then
		state.chatInputGuishaderDlist = glDeleteList(state.chatInputGuishaderDlist)
	end
end

function state.updateChatInputGuishader(left, bottom, right, top)
	if not WG.guishader then
		if state.chatInputGuishaderDlist then
			state.chatInputGuishaderDlist = glDeleteList(state.chatInputGuishaderDlist)
		end
		return
	end
	state.chatInputGuishaderDlist = glDeleteList(state.chatInputGuishaderDlist)
	state.chatInputGuishaderDlist = glCreateList(function()
		__spectator_chat_RectRound(left, bottom, right, top, __spectator_chat_elementCorner)
	end)
	WG.guishader.RemoveDlist("chatinput")
	WG.guishader.InsertDlist(state.chatInputGuishaderDlist, "chatinput", nil, widget)
end

function state.drawEmojiPickerButton(rect, iconSize)
	if not rect then
		return
	end
	local uvInset = ChatEmoji.GetTexcoordInset()
	glColor(0, 0, 0, state.emojiPickerOpen and 0.42 or 0.26)
	__spectator_chat_RectRound(rect[1], rect[2], rect[3], rect[4], __spectator_chat_elementCorner * 0.6, 0, 1, 1, 0)
	glColor(1, 1, 1, 0.05)
	gl.Rect(rect[3] - 1, rect[2], rect[3], rect[4])
	if state.emojiButtonTexture then
		local inset = floor(iconSize * 0.18)
		glColor(1, 1, 1, 1)
		gl.Texture(state.emojiButtonTexture)
		gl.TexRect(
			rect[1] + inset,
			rect[2] + inset,
			rect[3] - inset,
			rect[4] - inset,
			uvInset,
			1 - uvInset,
			1 - uvInset,
			uvInset
		)
		gl.Texture(false)
	end
end

function state.drawEmojiPickerGrid(inputAlpha, inputFontSize)
	if not state.emojiPickerOpen or not state.emojiButtonRect then
		state.emojiPickerRect = nil
		if WG.guishader then
			WG.guishader.RemoveRect("chatinputemojipicker")
		end
		return
	end

	local pickerColumns = mathMin(8, #emojiAutocompleteAliases)
	local pickerPadding = floor(__spectator_chat_elementPadding * 1.1)
	local pickerItemSize = floor(inputFontSize * 1.7)
	local pickerRows = math.ceil(#emojiAutocompleteAliases / pickerColumns)
	local pickerWidth = (pickerColumns * pickerItemSize) + ((pickerColumns + 1) * pickerPadding)
	local pickerHeight = (pickerRows * pickerItemSize) + ((pickerRows + 1) * pickerPadding)
	local pickerRight = state.emojiButtonRect[3]
	local pickerLeft = pickerRight - pickerWidth
	local pickerTop = state.emojiButtonRect[2] - pickerPadding
	local pickerBottom = pickerTop - pickerHeight
	local iconInset = floor(pickerItemSize * 0.14)
	local uvInset = ChatEmoji.GetTexcoordInset()

	local dx, dy = S.minimapPopupOffset(pickerLeft, pickerBottom, pickerRight, pickerTop, vsx, vsy)
	if not dx then
		state.emojiPickerRect = nil
		if WG.guishader then WG.guishader.RemoveRect("chatinputemojipicker") end
		return
	end
	pickerLeft, pickerRight = pickerLeft + dx, pickerRight + dx
	pickerBottom, pickerTop = pickerBottom + dy, pickerTop + dy
	state.emojiPickerRect = { pickerLeft, pickerBottom, pickerRight, pickerTop }
	state.emojiPickerItemSize = pickerItemSize
	state.emojiPickerColumns = pickerColumns
	state.emojiPickerPadding = pickerPadding
	glColor(0, 0, 0, inputAlpha * 1.12)
	__spectator_chat_RectRound(pickerLeft, pickerBottom, pickerRight, pickerTop, __spectator_chat_elementCorner * 0.7, 0, 0, 1, 1)
	if WG.guishader then
		WG.guishader.InsertRect(pickerLeft, pickerBottom, pickerRight, pickerTop, "chatinputemojipicker", widget)
	end
	for i = 1, #emojiAutocompleteAliases do
		local col = (i - 1) % pickerColumns
		local row = math.floor((i - 1) / pickerColumns)
		local iconLeft = pickerLeft + pickerPadding + (col * (pickerItemSize + pickerPadding))
		local iconBottom = pickerTop - pickerPadding - pickerItemSize - (row * (pickerItemSize + pickerPadding))
		local iconRight = iconLeft + pickerItemSize
		local iconTop = iconBottom + pickerItemSize
		local texturePath = ChatEmoji.GetImagePath(emojiAutocompleteAliases[i])
		if texturePath then
			gl.Texture(false)
			glColor(1, 1, 1, 0.08)
			__spectator_chat_RectRound(iconLeft, iconBottom, iconRight, iconTop, __spectator_chat_elementCorner * 0.35, 1, 1, 1, 1)
			glColor(1, 1, 1, 1)
			gl.Texture(texturePath)
			gl.TexRect(
				iconLeft + iconInset,
				iconBottom + iconInset,
				iconRight - iconInset,
				iconTop - iconInset,
				uvInset,
				1 - uvInset,
				1 - uvInset,
				uvInset
			)
			gl.Texture(false)
		end
	end
	gl.Texture(false)
end

function state.getEmojiPickerHoverRect(x, y)
	if not state.emojiPickerOpen or not state.emojiPickerRect then
		return nil
	end
	if
		not math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)
	then
		return nil
	end
	local localX = x - state.emojiPickerRect[1] - state.emojiPickerPadding
	local localY = state.emojiPickerRect[4] - y - state.emojiPickerPadding
	local stride = state.emojiPickerItemSize + state.emojiPickerPadding
	local col = math.floor(localX / stride)
	local row = math.floor(localY / stride)
	if col < 0 or col >= state.emojiPickerColumns or row < 0 then
		return nil
	end
	if (localX % stride) >= state.emojiPickerItemSize or (localY % stride) >= state.emojiPickerItemSize then
		return nil
	end
	local index = (row * state.emojiPickerColumns) + col + 1
	if not emojiAutocompleteAliases[index] then
		return nil
	end
	local iconLeft = state.emojiPickerRect[1] + state.emojiPickerPadding + (col * stride)
	local iconBottom = state.emojiPickerRect[4] - state.emojiPickerPadding - state.emojiPickerItemSize - (row * stride)
	return index, iconLeft, iconBottom, iconLeft + state.emojiPickerItemSize, iconBottom + state.emojiPickerItemSize
end

function state.getEmojiAliasDeleteLength(cursorPos, backwards)
	if backwards then
		if cursorPos <= 0 then
			return 0
		end
		local leftText = utf8.sub(inputText, 1, cursorPos)
		local aliasToken = leftText:match("(:[^:%s]+:)$")
		if aliasToken and ChatEmoji.GetImagePath(aliasToken) then
			return #aliasToken
		end
		return 0
	end
	if cursorPos >= utf8.len(inputText) then
		return 0
	end
	local rightText = utf8.sub(inputText, cursorPos + 1)
	local aliasToken = rightText:match("^(:[^:%s]+:)")
	if aliasToken and ChatEmoji.GetImagePath(aliasToken) then
		return #aliasToken
	end
	return 0
end

local function commonUnitName(unitIDs)
	local commonUnitDefID = nil
	for _, unitID in pairs(unitIDs) do
		local unitDefID = Spring.GetUnitDefID(unitID)

		-- unitDefID will be nil if shared units are visible only as unidentified radar dots
		-- (when spectating with PlayerView ON from enemy team's point of view)
		if not unitDefID or (commonUnitDefID and unitDefID ~= commonUnitDefID) then
			return #unitIDs > 1 and "units" or "unit"
		end

		commonUnitDefID = unitDefID
	end
	return unitTranslatedHumanName[commonUnitDefID]
end

-- Helper function to clean user text input
local function cleanUserText(text)
	-- Filter occasional starting space
	if ssub(text, 1, 1) == " " then
		text = ssub(text, 2)
	end
	-- Filter color codes from user input
	return stripColorCodes(text)
end

-- Helper function to check if spectator messages should be hidden
local function shouldHideSpecMessage()
	-- Check config values directly to ensure we have the latest settings
	local currentHideSpecChat = (Spring.GetConfigInt("HideSpecChat", 0) == 1)
	local currentHideSpecChatPlayer = (Spring.GetConfigInt("HideSpecChatPlayer", 1) == 1)
	return currentHideSpecChat and (not currentHideSpecChatPlayer or not mySpec)
end

-- Helper function to extract channel prefix and apply color
local function extractChannelPrefix(text)
	if sfind(text, "Allies: ", nil, true) == 1 then
		return ssub(text, 9), "allies"
	elseif sfind(text, "Spectators: ", nil, true) == 1 then
		return ssub(text, 13), "spectators"
	elseif sfind(text, "Private: ", nil, true) == 1 then
		return ssub(text, 10), "private"
	end
	return text, "all"
end

local function getChannelScopeLabel(channelScope)
	if channelScope == "ALL" then
		return "[" .. i18nStrings.channelScopeAll .. "]"
	elseif channelScope == "TEAM" then
		return "[" .. i18nStrings.channelScopeTeam .. "]"
	elseif channelScope == "SPEC" then
		return "[" .. i18nStrings.channelScopeSpec .. "]"
	end
	return "[" .. channelScope .. "]"
end

-- Helper function to get colored player name
local function getColoredPlayerName(name, gameFrame, isSpectator)
	local displayName = (playernames[name] and playernames[name][7]) or name
	if isSpectator then
		local formerTeamColor = playernames[name] and playernames[name][5]
		local becameSpectatorFrame = playernames[name] and playernames[name][8]
		local likelyFormerPlayer = false
		if formerTeamColor and becameSpectatorFrame then
			likelyFormerPlayer = true
		elseif formerTeamColor and playernames[name] then
			local teamID = playernames[name][3]
			if teamID and teamID ~= Spring.GetGaiaTeamID() then
				local _, leader = spGetTeamInfo(teamID, false)
				if leader == playernames[name][4] then
					likelyFormerPlayer = true
				end
			end
		end
		if likelyFormerPlayer then
			local teamColor = colorSpecStr
			if ColorString then
				if not mySpec and anonymousMode ~= "disabled" then
					teamColor = ColorString(anonymousTeamColor[1], anonymousTeamColor[2], anonymousTeamColor[3])
						or colorSpecStr
				else
					teamColor = ColorString(formerTeamColor[1], formerTeamColor[2], formerTeamColor[3]) or colorSpecStr
				end
			end
			return colorSpecStr .. displayName, getChannelScopeLabel("SPEC"), teamColor .. "■"
		end
		return colorSpecStr .. displayName, getChannelScopeLabel("SPEC")
	end
	return getPlayerColorString(name, gameFrame) .. displayName
end

-- Helper function to format system message with player name
local function formatSystemMessage(i18nKey, playername, gameFrame, lineColor, extraParams)
	local params = extraParams or {}
	local displayName = (playernames[playername] and playernames[playername][7]) or playername
	params.name = getPlayerColorString(playername, gameFrame) .. displayName
	params.textColor = lineColor
	return BAR.I18N(i18nKey, params)
end

local function processAddConsoleLine(gameFrame, line, orgLineID, reprocessID)
	local orgLine = line
	local name = ""
	local nameText = ""
	local nameTag, formerTeamSquare
	local text = ""
	local lineType = 0
	local bypassThisMessage = false
	local skipThisMessage = false
	local textcolor, c
	local channelScope = nil

	-- player message
	if playernames[ssub(line, 2, (sfind(line, "> ", nil, true) or 1) - 1)] ~= nil then
		lineType = LineTypes.Player
		name = ssub(line, 2, sfind(line, "> ", nil, true) - 1)
		text = ssub(line, slen(name) + 4)

		local channel
		text, channel = extractChannelPrefix(text)
		text = cleanUserText(text)
		if channel == "all" then
			channelScope = "ALL"
		elseif channel == "allies" then
			channelScope = "TEAM"
		elseif channel == "spectators" then
			channelScope = "SPEC"
		elseif channel == "private" then
			channelScope = "PRIVATE"
		end

		if channel == "allies" then
			c = teamChatColor(playernames[name][1])
		elseif channel == "spectators" then
			c = colorSpecStr
		else
			c = ColorString(colorOther[1], colorOther[2], colorOther[3])
		end

		nameText = getColoredPlayerName(name, gameFrame, false)
		line = c .. text

	-- spectator message
	elseif
		playernames[ssub(line, 2, (sfind(line, "] ", nil, true) or 1) - 1)] ~= nil
		or playernames[ssub(line, 2, (sfind(line, " (replay)] ", nil, true) or 1) - 1)] ~= nil
	then
		lineType = LineTypes.Spectator
		if playernames[ssub(line, 2, (sfind(line, "] ", nil, true) or 1) - 1)] ~= nil then
			name = ssub(line, 2, sfind(line, "] ", nil, true) - 1)
			text = ssub(line, slen(name) + 4)
		else
			name = ssub(line, 2, sfind(line, " (replay)] ", nil, true) - 1)
			text = ssub(line, slen(name) + 13)
		end

		skipThisMessage = shouldHideSpecMessage()

		local channel
		text, channel = extractChannelPrefix(text)
		text = cleanUserText(text)
		if channel == "all" then
			channelScope = "ALL"
		elseif channel == "spectators" then
			channelScope = "SPEC"
		elseif channel == "private" then
			channelScope = "PRIVATE"
		end
		c = (channel == "all" or channel == "private") and ColorString(colorOther[1], colorOther[2], colorOther[3])
			or colorSpecStr

		nameText, nameTag, formerTeamSquare = getColoredPlayerName(name, gameFrame, true)
		line = c .. text

	-- point
	elseif playernames[ssub(line, 1, (sfind(line, " added point: ", nil, true) or 1) - 1)] ~= nil then
		lineType = LineTypes.Mapmark
		name = ssub(line, 1, sfind(line, " added point: ", nil, true) - 1)
		text = ssub(line, slen(name .. " added point: ") + 1)
		text = cleanUserText(text)

		if text == "" then
			text = "Look here!"
		end

		local spectator = playernames[name] and playernames[name][2] or false
		if spectator then
			skipThisMessage = shouldHideSpecMessage()
			textcolor = colorSpecStr
		else
			textcolor = playernames[name][1] == __spectator_chat_myAllyTeamID and colorAllyStr or colorOtherAllyStr
		end

		nameText, nameTag, formerTeamSquare = getColoredPlayerName(name, gameFrame, spectator)
		line = textcolor .. text

	-- battleroom message
	elseif ssub(line, 1, 1) == ">" then
		lineType = LineTypes.Spectator
		text = ssub(line, 3)
		if ssub(line, 1, 3) == "> <" then -- player speaking in battleroom
			local i = sfind(ssub(line, 4, slen(line)), ">", nil, true)
			if i then
				name = ssub(line, 4, i + 2)
				text = ssub(line, i + 5)
			else
				name = "unknown "
			end
		else
			bypassThisMessage = true
		end

		local spectator = playernames[name] and playernames[name][2] or false
		skipThisMessage = hideSpecChat
			and (not playernames[name] or spectator)
			and (not hideSpecChatPlayer or not mySpec)
		text = cleanUserText(text)

		nameText = colorGameStr .. "<" .. (playernames[name] and playernames[name][7] or name) .. ">"
		line = colorGameStr .. text

		-- units given
	elseif playernames[ssub(line, 1, (sfind(line, " shared units to ", nil, true) or 1) - 1)] ~= nil then
		lineType = LineTypes.System

		-- Player1 shared units to Player2: 5 Wind Turbine
		local format = "(.+) shared units to (.+): (.+)"
		local oldTeamName, newTeamName, shareDesc = string.match(line, format)

		-- shared 5 Wind Turbine to Player2
		if newTeamName and newTeamName ~= "" and shareDesc and shareDesc ~= "" then
			local displayName = (playernames[newTeamName] and playernames[newTeamName][7]) or newTeamName
			text = msgColor
				.. BAR.I18N("ui.unitShare.shared", {
					units = msgHighlightColor .. shareDesc:gsub("%f[%a]Advanced%f[%A]", "Adv"):gsub("%f[%a]Construction%f[%A]", "Con") .. msgColor,
					name = getPlayerColorString(newTeamName, gameFrame) .. displayName,
				})
		end

		nameText = getColoredPlayerName(oldTeamName, gameFrame, false)
		line = text

	-- console chat
	else
		lineType = LineTypes.Console
		local lineColor = ""

		-- Define bypass patterns to avoid repetitive checks
		local bypassPatterns = {
			"Input grabbing is ",
			" to access the quit menu",
			"VSync::SetInterval",
			" now spectating team ",
			"TotalHideLobbyInterface, ",
			"HandleLobbyOverlay",
			"Chobby]",
			"liblobby]",
			"[LuaMenu",
			"ClientMessage]",
			"ServerMessage]",
			"->",
			"-> Version",
			"ClientReadNet",
			"Address",
			"self%-destruct in ",
			"Set UnitIconScaleUI to ", -- options re-apply the resolution-adjusted icon scale on load and resize
		}

		-- Check bypass patterns
		for _, pattern in ipairs(bypassPatterns) do
			if sfind(line, pattern, nil, true) then
				bypassThisMessage = true
				break
			end
		end

		if not bypassThisMessage then
			if
				sfind(line, "server=[0-9a-z][0-9a-z][0-9a-z][0-9a-z]")
				or sfind(line, "client=[0-9a-z][0-9a-z][0-9a-z][0-9a-z]")
			then
				bypassThisMessage = true
			elseif sfind(line, "could not load sound", nil, true) then
				if soundErrors[line] or #soundErrors > soundErrorsLimit then
					bypassThisMessage = true
				else
					soundErrors[line] = true
				end
			elseif gameOver and sfind(line, "left the game", nil, true) then
				bypassThisMessage = true
			elseif ssub(line, 1, 6) == "[i18n]" or ssub(line, 1, 6) == "[Font]" then
				lineColor = msgColor
			elseif sfind(line, "Wrong network version", nil, true) then
				local n = sfind(line, "Message", nil, true)
				if n then
					line = ssub(line, 1, n - 3)
				end
			elseif sfind(line, " paused the game", nil, true) then
				if not orgLineID then -- a reprocessed line was shown
					state.gadgetPaused = (Spring.GetGameRulesParam("gamePaused") or 0) == 1
					bypassThisMessage = state.gadgetPaused
				end
				if not bypassThisMessage then
					lineColor = "\255\225\225\255"
					local playername = ssub(line, 1, sfind(line, " paused the game", nil, true) - 1)
					line = formatSystemMessage("ui.chat.pausedthegame", playername, gameFrame, lineColor)
				end
			elseif sfind(line, " unpaused the game", nil, true) then
				if state.gadgetPaused and not orgLineID then
					state.gadgetPaused = false
					bypassThisMessage = true
				else
					lineColor = "\255\225\255\225"
					local playername = ssub(line, 1, sfind(line, " unpaused the game", nil, true) - 1)
					line = formatSystemMessage("ui.chat.unpausedthegame", playername, gameFrame, lineColor)
				end
			elseif sfind(line, "Sync error for", nil, true) then
				local playername = ssub(line, 16, sfind(line, " in frame", nil, true) - 1)
				lineColor = (playernames[playername] and not playernames[playername][2]) and "\255\255\133\133"
					or "\255\255\200\200"
				line = formatSystemMessage("ui.chat.syncerrorfor", playername, gameFrame, lineColor)
			elseif sfind(line, " is lagging behind", nil, true) then
				local playername = ssub(line, 1, sfind(line, " is lagging behind", nil, true) - 1)
				lineColor = (playernames[playername] and not playernames[playername][2]) and "\255\255\133\133"
					or "\255\255\200\200"
				line = formatSystemMessage("ui.chat.laggingbehind", playername, gameFrame, lineColor)
			elseif sfind(line, "Connection attempt from ", nil, true) then
				lineColor = msgHighlightColor
				local startPos, endPos = sfind(line, "Connection attempt from ", nil, true)
				local playername = ssub(line, endPos + 1)
				local spectator = (playernames[playername] and playernames[playername][2])
						and msgColor .. " (" .. BAR.I18N("ui.chat.spectator") .. ")"
					or ""
				-- Format message and append spectator suffix if needed
				local params = { textColor = lineColor, textColor2 = msgColor }
				params.name = getPlayerColorString(playername, gameFrame) .. playername .. spectator
				line = BAR.I18N("ui.chat.connectionattemptfrom", params)
			elseif sfind(line, "left the game:  normal quit", nil, true) then
				local isSpec = sfind(line, "Spectator", nil, true)
				local playername = ssub(line, isSpec and 11 or 8, sfind(line, " left the game", nil, true) - 1)
				lineColor = isSpec and msgHighlightColor or "\255\255\133\133"
				local spectator = isSpec and msgColor .. " (" .. BAR.I18N("ui.chat.spectator") .. ")" or ""
				line = formatSystemMessage(
					"ui.chat.leftthegamenormal",
					playername,
					gameFrame,
					lineColor,
					{ textColor2 = isSpec and msgColor or lineColor }
				)
				if spectator ~= "" then
					-- Append spectator suffix
					line = line .. spectator:gsub(getPlayerColorString(playername, gameFrame) .. playername, "")
				end
			elseif sfind(line, "left the game:  timeout", nil, true) then
				local isSpec = sfind(line, "Spectator", nil, true)
				local playername = ssub(line, isSpec and 11 or 8, sfind(line, " left the game", nil, true) - 1)
				lineColor = isSpec and msgHighlightColor or "\255\255\133\133"
				local spectator = isSpec and msgColor .. " (" .. BAR.I18N("ui.chat.spectator") .. ")" or ""
				line = formatSystemMessage(
					"ui.chat.leftthegametimeout",
					playername,
					gameFrame,
					lineColor,
					{ textColor2 = isSpec and msgColor or lineColor }
				)
				if spectator ~= "" then
					-- Append spectator suffix
					line = line .. spectator:gsub(getPlayerColorString(playername, gameFrame) .. playername, "")
				end
			elseif sfind(line, "Error", nil, true) then
				lineColor = "\255\255\133\133"
			elseif sfind(line, "Warning", nil, true) then
				lineColor = "\255\255\190\170"
			elseif sfind(line, "Failed to load", nil, true) then
				lineColor = "\255\200\200\255"
			elseif
				sfind(line, "Loaded ", nil, true)
				or sfind(ssub(line, 1, 25), "Loading ", nil, true)
				or sfind(ssub(line, 1, 25), "Loading: ", nil, true)
			then
				lineColor = "\255\200\255\200"
			elseif sfind(line, "Removed: ", nil, true) or sfind(line, "Removed widget: ", nil, true) then
				lineColor = "\255\255\230\200"
			end
		end

		if string.byte(line, 1) ~= 255 then
			line = (lineColor ~= "" and lineColor or colorConsoleStr) .. line
		end
	end

	if not bypassThisMessage then
		-- bot command or player ID message
		if (ssub(text, 1, 1) == "!" and ssub(text, 1, 2) ~= "!!") or sfind(line, "My player ID is", nil, true) then
			bypassThisMessage = true
		end

		if not bypassThisMessage and line ~= "" then
			if name ~= "" and ignoredAccounts[name] then
				skipThisMessage = true
			end
			if not orgLineID then
				local index = #orgLines + 1
				orgLineID = state.orgLineOffset + index
				orgLines[index] = { gameFrame, orgLine }
				-- if your name has been mentioned, pass it on
				if lineType > 0 and WG.logo and sfind(text, myName, nil, true) then
					WG.logo.mention()
				end
			end
			if lineType < 1 then
				addConsoleLine(gameFrame, lineType, line, orgLineID, reprocessID)
			else
				addChatLine(
					gameFrame,
					lineType,
					name,
					nameText,
					line,
					orgLineID,
					skipThisMessage,
					reprocessID,
					nil,
					channelScope,
					nameTag,
					formerTeamSquare
				)
			end
		end
	end
end

local function addLastUnitShareMessage(gameFrame)
	if not __spectator_chat_lastUnitShare then
		return
	end
	for _, unitShare in pairs(__spectator_chat_lastUnitShare) do
		-- half a second: shares from one action can be spread over several sim frames by the network
		if gameFrame - unitShare.frame < 15 then
			return
		end
	end
	for _, unitShare in pairs(__spectator_chat_lastUnitShare) do
		local oldTeamName = teamNames[unitShare.oldTeamID]
		local newTeamName = teamNames[unitShare.newTeamID]
		if oldTeamName and newTeamName then
			local shareDescription = commonUnitName(unitShare.unitIDs)
			if #unitShare.unitIDs > 1 then
				shareDescription = #unitShare.unitIDs .. " " .. shareDescription
			end
			-- Player1 shared units to Player2: 5 Wind Turbine
			__spectator_chat_lastLineUnitShare = unitShare
			local line = oldTeamName .. " shared units to " .. newTeamName .. ": " .. shareDescription
			spEcho(line)
		end
	end
	__spectator_chat_lastUnitShare = nil
end

function widget:UnitTaken(unitID, _, oldTeamID, newTeamID)
	local oldAllyTeamID = select(6, spGetTeamInfo(oldTeamID))
	local newAllyTeamID = select(6, spGetTeamInfo(newTeamID))

	local allyTeamShare = (oldAllyTeamID == __spectator_chat_myAllyTeamID and newAllyTeamID == __spectator_chat_myAllyTeamID)
	local selfShare = (oldTeamID == newTeamID) -- may happen if took other player

	local _, _, _, captureProgress, _ = Spring.GetUnitHealth(unitID)
	local captured = (captureProgress == 1)
	if (not mySpec and not allyTeamShare) or selfShare or captured then
		return
	end

	-- units shared by the Share Unit command (luarules/gadgets/cmd_share_unit.lua) aren't announced
	-- when used as part of a factory rally. Otherwise, it would spam the chat.
	if Spring.GetUnitRulesParam(unitID, "isRallyShare") then
		return
	end

	if not __spectator_chat_lastUnitShare then
		__spectator_chat_lastUnitShare = {}
	end

	-- I think it's possible for multiple teams to share in the same frame?
	local key = oldTeamID .. "to" .. newTeamID

	if not __spectator_chat_lastUnitShare[key] then
		__spectator_chat_lastUnitShare[key] = {
			oldTeamID = oldTeamID,
			newTeamID = newTeamID,
			unitIDs = {},
			frame = spGetGameFrame(),
		}
	end
	__spectator_chat_lastUnitShare[key].unitIDs[#__spectator_chat_lastUnitShare[key].unitIDs + 1] = unitID
	__spectator_chat_lastUnitShare[key].frame = spGetGameFrame()
end

drawGameTime = function(gameFrame)
	local minutes = floor((gameFrame / 30 / 60))
	local seconds = floor((gameFrame - ((minutes * 60) * 30)) / 30)
	if seconds == 0 then
		seconds = "00"
	elseif seconds < 10 then
		seconds = "0" .. seconds
	end
	local offset = 0
	if minutes >= 100 then
		offset = (usedFontSize * 0.2 * __spectator_chat_widgetScale)
	end
	__spectator_chat_font3:Begin(true)
	__spectator_chat_font3:SetOutlineColor(0, 0, 0, 1)
	__spectator_chat_font3:Print(
		"\255\200\200\200" .. minutes .. ":" .. seconds,
		__spectator_chat_maxTimeWidth + offset,
		usedFontSize * 0.3,
		usedFontSize * 0.82,
		"ro"
	)
	__spectator_chat_font3:End()
end

-- right edge of text printed at x, to spot lines wider than the chat texture
function state.textRight(usedFont, text, x, fontSize, richText)
	if richText then
		return x + ChatEmoji.GetRichTextWidth(text, fontSize, usedFont)
	end
	return x + usedFont:GetTextWidth(text) * fontSize
end

drawConsoleLine = function(i)
	if consoleLines[i].richText then
		ChatEmoji.DrawRichText(
			font,
			consoleLines[i].text,
			0,
			usedFontSize * 0.3,
			usedConsoleFontSize,
			"o",
			{ 0, 0, 0, 1 }
		)
	else
		font:Begin(true)
		font:SetOutlineColor(0, 0, 0, 1)
		font:Print(consoleLines[i].text, 0, usedFontSize * 0.3, usedConsoleFontSize, "o")
		font:End()
	end
	return state.textRight(font, consoleLines[i].text, 0, usedConsoleFontSize, consoleLines[i].richText)
end

-- returns the right and left edge of what it drew
drawChatLine = function(i)
	local fontHeightOffset = usedFontSize * 0.3
	local textPosX = maxPlayernameWidth + lineSpaceWidth
	local left = 0.0
	if chatLines[i].gameFrame then
		if chatLines[i].lineType == LineTypes.Mapmark then
			__spectator_chat_font2:Begin(true)
			if chatLines[i].textOutline then
				__spectator_chat_font2:SetOutlineColor(1, 1, 1, 1)
			else
				__spectator_chat_font2:SetOutlineColor(0, 0, 0, 1)
			end
			__spectator_chat_font2:Print(
				chatLines[i].playerNameText,
				maxPlayernameWidth,
				fontHeightOffset * 1.06,
				usedFontSize * 1.03,
				"or"
			)
			__spectator_chat_font2:End()
			font:Begin(true)
			font:SetOutlineColor(0, 0, 0, 1)
			font:Print(
				pointSeparator,
				maxPlayernameWidth + (lineSpaceWidth / 2),
				fontHeightOffset * 0.07,
				usedFontSize,
				"oc"
			)
			font:End()
		elseif chatLines[i].lineType == LineTypes.System then -- sharing resources, taken player
			__spectator_chat_font3:Begin(true)
			if chatLines[i].textOutline then
				__spectator_chat_font3:SetOutlineColor(1, 1, 1, 1)
			else
				__spectator_chat_font3:SetOutlineColor(0, 0, 0, 1)
			end
			__spectator_chat_font3:Print(
				chatLines[i].playerNameText,
				maxPlayernameWidth,
				fontHeightOffset * 1.2,
				usedFontSize * 0.9,
				"or"
			)
			__spectator_chat_font3:End()
		else
			__spectator_chat_font2:Begin(true)
			if chatLines[i].textOutline then
				__spectator_chat_font2:SetOutlineColor(1, 1, 1, 1)
			else
				__spectator_chat_font2:SetOutlineColor(0, 0, 0, 1)
			end
			__spectator_chat_font2:Print(
				chatLines[i].playerNameText,
				maxPlayernameWidth,
				fontHeightOffset * 1.06,
				usedFontSize * 1.03,
				"or"
			)
			__spectator_chat_font2:End()
			font:Begin(true)
			font:SetOutlineColor(0, 0, 0, 1)
			font:Print(
				chatSeparator,
				maxPlayernameWidth + (lineSpaceWidth / 3.75),
				fontHeightOffset,
				usedFontSize,
				"oc"
			)
			font:End()
		end
		-- names right-align on maxPlayernameWidth, which only covers the players present at load
		if chatLines[i].lineType == LineTypes.System then
			left = maxPlayernameWidth - __spectator_chat_font3:GetTextWidth(chatLines[i].playerNameText) * usedFontSize * 0.9
		else
			left = maxPlayernameWidth - __spectator_chat_font2:GetTextWidth(chatLines[i].playerNameText) * usedFontSize * 1.03
		end
		if chatLines[i].playerNameTag then
			local nameFontSize = usedFontSize * 1.03
			local tagFontSize = usedFontSize * channelTagSize
			local spaceWidth = __spectator_chat_font2:GetTextWidth(" ") * nameFontSize
			local posX = maxPlayernameWidth
				- __spectator_chat_font2:GetTextWidth(chatLines[i].playerNameText) * nameFontSize
				- spaceWidth
			__spectator_chat_font3:Begin(true)
			__spectator_chat_font3:SetOutlineColor(0, 0, 0, 1)
			__spectator_chat_font3:SetTextColor(colorSpec[1], colorSpec[2], colorSpec[3], 0.92)
			__spectator_chat_font3:Print(chatLines[i].playerNameTag, posX, fontHeightOffset * 1.63, tagFontSize, "or")
			__spectator_chat_font3:End()
			left = posX - __spectator_chat_font3:GetTextWidth(chatLines[i].playerNameTag) * tagFontSize
			if chatLines[i].playerFormerTeamSquare then
				posX = posX - __spectator_chat_font3:GetTextWidth(chatLines[i].playerNameTag) * tagFontSize - spaceWidth
				__spectator_chat_font2:Begin(true)
				__spectator_chat_font2:SetOutlineColor(0, 0, 0, 1)
				__spectator_chat_font2:Print(chatLines[i].playerFormerTeamSquare, posX, fontHeightOffset * 1.06, nameFontSize, "or")
				__spectator_chat_font2:End()
				left = posX - __spectator_chat_font2:GetTextWidth(chatLines[i].playerFormerTeamSquare) * nameFontSize
			end
		end
	end
	if chatLines[i].channelTag then
		local channelTagFontSize = usedFontSize * channelTagSize
		__spectator_chat_font3:Begin(true)
		__spectator_chat_font3:SetOutlineColor(0, 0, 0, 1)
		__spectator_chat_font3:SetTextColor(0.78, 0.78, 0.78, 0.92)
		__spectator_chat_font3:Print(chatLines[i].channelTag, textPosX, fontHeightOffset * 1.63, channelTagFontSize, "o")
		__spectator_chat_font3:End()
		textPosX = textPosX + floor(__spectator_chat_font3:GetTextWidth(chatLines[i].channelTag .. " ") * channelTagFontSize)
	end
	if chatLines[i].lineType == LineTypes.System then -- sharing resources, taken player
		if chatLines[i].richText then
			ChatEmoji.DrawRichText(
				__spectator_chat_font3,
				chatLines[i].text,
				maxPlayernameWidth + lineSpaceWidth - (usedFontSize * 0.5),
				fontHeightOffset * 1.2,
				usedFontSize * 0.88,
				"o",
				{ 0, 0, 0, 1 }
			)
		else
			__spectator_chat_font3:Begin(true)
			__spectator_chat_font3:SetOutlineColor(0, 0, 0, 1)
			__spectator_chat_font3:Print(
				chatLines[i].text,
				maxPlayernameWidth + lineSpaceWidth - (usedFontSize * 0.5),
				fontHeightOffset * 1.2,
				usedFontSize * 0.88,
				"o"
			)
			__spectator_chat_font3:End()
		end
		local right = state.textRight(
			__spectator_chat_font3,
			chatLines[i].text,
			maxPlayernameWidth + lineSpaceWidth - (usedFontSize * 0.5),
			usedFontSize * 0.88,
			chatLines[i].richText
		)
		return right, left
	else
		local allyTeamID = chatLines[i].teamChatAllyTeamID
		local text = allyTeamID and teamChatColor(allyTeamID) .. chatLines[i].text or chatLines[i].text
		if chatLines[i].richText then
			ChatEmoji.DrawRichText(font, text, textPosX, fontHeightOffset, usedFontSize, "o", { 0, 0, 0, 1 })
		else
			font:Begin(true)
			font:SetOutlineColor(0, 0, 0, 1)
			font:Print(text, textPosX, fontHeightOffset, usedFontSize, "o")
			font:End()
		end
		return state.textRight(font, text, textPosX, usedFontSize, chatLines[i].richText), left
	end
end

local uiSec = 0
function widget:GameFrame(gameFrame)
	state.gameFrameHappened = true
	addLastUnitShareMessage(gameFrame)
end

-- After game over the engine stops watching the connection, and chat sent over a closed one just vanishes.
-- The server sends each player's info every 2 seconds, also while paused: silence means it is gone.
function state.watchServerLink(dt)
	local traffic = Spring.GetPlayerTraffic(Spring.GetMyPlayerID())
	if traffic ~= state.serverTraffic then
		state.serverTraffic, state.serverSilence = traffic, 0
	else
		state.serverSilence = state.serverSilence + dt
	end
	local gone = traffic > 0 and state.serverSilence > 6
	if gone ~= state.serverGone then
		state.serverGone = gone
		__spectator_chat_updateTextInputDlist = true
	end
end

function widget:Update(dt)
	state.pruneScouterHistory()
	if gameOver and not Spring.IsReplay() then
		state.watchServerLink(dt)
	end

	-- The key's release can go to a text owner or RmlUi instead of reaching this widget.
	if state.mapDrawActive and not state.isMapDrawKeyPressed() then
		state.stopMapDraw()
	end

	if inputMode == "label" and state.mapmarkTriggerDown then
		if state.areMapmarkTriggerKeysPressed() == false then
			state.finishMapmarkTriggerWait()
		end
	elseif inputMode == "label" and state.mapmarkTextInputPending then
		state.mapmarkTextInputPending = false
		inputText = ""
		__spectator_chat_inputTextPosition = 0
		inputSelectionStart = nil
		if state.mapmarkHistoryDraftIndex ~= nil then
			inputHistory[state.mapmarkHistoryDraftIndex] = ""
		end
		Spring.SDLStartTextInput()
		__spectator_chat_updateTextInputDlist = true
	end

	cursorBlinkTimer = cursorBlinkTimer + dt
	if cursorBlinkTimer > cursorBlinkDuration then
		cursorBlinkTimer = 0
	end

	uiSec = uiSec + dt
	if uiSec > 1 then
		uiSec = 0

		-- the top bar can change its bottom after the chat placed itself under it (a top bar laid
		-- out later, or one taking over from another): follow it
		local area = WG.topbar and WG.topbar.GetPosition and WG.topbar.GetPosition()
		local moved = area and (not __spectator_chat_topbarArea or area[1] ~= __spectator_chat_topbarArea[1] or area[2] ~= __spectator_chat_topbarArea[2])
		if moved and widget.ViewResize then
			widget:ViewResize(vsx, vsy)
		end

		-- restore pregame reconnection messages
		--if prevOrgLines and Spring.GetGameRulesParam("GameID") then
		--	if prevGameID == Spring.GetGameRulesParam("GameID") then
		--		orgLines = prevOrgLines
		--	end
		--	prevOrgLines = nil
		--	prevGameID = nil
		--
		--	chatLines = {}
		--	consoleLines = {}
		--	for orgLineID, params in ipairs(orgLines) do
		--		processAddConsoleLine(params[1], params[2], orgLineID)
		--	end
		--	setCurrentChatLine(#chatLines)
		--end

		-- detect team colors changes
		local changedPlayers = {}
		local teams = Spring.GetTeamList()
		for i = 1, #teams do
			local r, g, b = spGetTeamColor(teams[i])
			if teamColorKeys[teams[i]] ~= r .. "_" .. g .. "_" .. b then
				teamColorKeys[teams[i]] = r .. "_" .. g .. "_" .. b
				for _, playerID in ipairs(Spring.GetPlayerList(teams[i])) do
					local name = spGetPlayerInfo(playerID, false)
					name = (
						(WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)
					) or name
					changedPlayers[name] = true
				end
			end
		end
		if WG.ignoredAccounts then
			-- unhide chats from players that used to be ignored
			for accountID_or_name, _ in pairs(ignoredAccounts) do
				if not WG.ignoredAccounts[accountID_or_name] then
					for i = 1, #chatLines do
						if chatLines[i].playerName == accountID_or_name then
							chatLines[i].ignore = nil
							state.uiDirty = true
						end
					end
				end
			end
			-- hide chats from players that are now ignored
			for accountID_or_name, _ in pairs(WG.ignoredAccounts) do
				if not ignoredAccounts[accountID_or_name] then
					for i = 1, #chatLines do
						if chatLines[i].playerName == accountID_or_name and not chatLines[i].shareToMe then
							chatLines[i].ignore = true
							state.uiDirty = true
						end
					end
				end
			end
			ignoredAccounts = table.copy(WG.ignoredAccounts)
		end

		-- add settings option commands
		if not __spectator_chat_addedOptionsList and WG.options and WG.options.getOptionsList then
			local optionsList = WG.options.getOptionsList()
			if optionsList and #optionsList > 0 then
				__spectator_chat_addedOptionsList = true
				for i, option in ipairs(optionsList) do
					autocompleteCommands[#autocompleteCommands + 1] = "option " .. option
				end
			end
		end
	end

	local x, y, _ = spGetMouseState()

	if __spectator_chat_topbarArea then
		scrollingPosY = floor(
			__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
		) / vsy
	end

	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
	if WG.topbar and WG.topbar.showingQuit() then
		historyMode = false
		setCurrentChatLine(#chatLines)
	elseif math_isInRect(x, y, activationArea[1], activationArea[2], activationArea[3], activationArea[4]) then
		local alt, ctrl, meta, shift = Spring.GetModKeyState()
		local _, actCmdID, _, _ = spGetActiveCommand()
		if showHistoryWhenCtrlShift and ctrl and shift and not actCmdID then
			if
				math_isInRect(
					x,
					y,
					__spectator_chat_consoleActivationArea[1],
					__spectator_chat_consoleActivationArea[2],
					__spectator_chat_consoleActivationArea[3],
					__spectator_chat_consoleActivationArea[4]
				)
			then
				historyMode = "console"
			else
				historyMode = "chat"
			end
			maxLinesScroll = maxLinesScrollFull
		end
	elseif
		historyMode
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[2]
		)
	then
		-- do nothing
	else
		if not showHistoryWhenChatInput or not showTextInput then
			historyMode = false
			setCurrentChatLine(#chatLines)
		end
	end
end

function widget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, 18) == "LobbyOverlayActive" then
		__spectator_chat_chobbyInterface = (msg:sub(1, 19) == "LobbyOverlayActive1")
		if not __spectator_chat_chobbyInterface and not state.mapmarkTriggerDown and not state.mapmarkTextInputPending then
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end
	elseif sfind(msg, "gui_chat:chataction:", 1, true) == 1 then
		-- Every client's handler broadcasts the same list, so only our own copy is used.
		if playerID ~= Spring.GetMyPlayerID() then
			return
		end
		local source, mode, cmd = ssub(msg, 21):match("^([^:]+):([^:]+):?(.*)$")
		if source and mode then
			if mode == "snapshot" then
				state.applyAutocompleteCommandSnapshot(source, cmd or "")
			elseif mode == "clear" then
				clearAutocompleteSource(source)
			elseif mode == "add" and cmd ~= "" then
				addAutocompleteCommand(source, cmd)
			elseif mode == "remove" and cmd ~= "" then
				removeAutocompleteCommand(source, cmd)
			end
		end
	end
end

drawChatInputCursor = function()
	if __spectator_chat_textCursorRect then
		local a = 1 - (cursorBlinkTimer * (1 / cursorBlinkDuration)) + 0.15
		glColor(0.7, 0.7, 0.7, a)
		gl.Rect(__spectator_chat_textCursorRect[1], __spectator_chat_textCursorRect[2], __spectator_chat_textCursorRect[3], __spectator_chat_textCursorRect[4])
		glColor(1, 1, 1, 1)
	end
end

drawChatInput = function()
	if showTextInput then
		if __spectator_chat_topbarArea then
			scrollingPosY = floor(
				__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
			) / vsy
		end
		local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
		local inputFontSize = floor(state.scouterWindow.fontSize * state.scouterWindow.scale)
		local inputHeight = floor(inputFontSize * 2.3)
		local leftOffset = floor(lineHeight * 0.7)
		local distance = (historyMode and inputHeight + __spectator_chat_elementMargin + __spectator_chat_elementMargin or __spectator_chat_elementMargin)
		local isLabel = inputMode == "label"
		local isCmd = not isLabel and ssub(inputText, 1, 1) == "/"
		local usedFont = isCmd and __spectator_chat_font3 or font
		local inputBottom = activationArea[2] + chatlogHeightDiff - distance - inputHeight
		local inputTop = activationArea[2] + chatlogHeightDiff - distance
		local noConnection = state.serverGone and not isLabel and not isCmd
		local modeText = i18nStrings.everyone
		if isLabel then
			modeText = i18nStrings.label
		elseif isCmd then
			modeText = i18nStrings.cmd
		elseif noConnection then
			modeText = i18nStrings.noConnection
		elseif inputMode == "a:" then
			modeText = i18nStrings.allies
		elseif inputMode == "s:" then
			modeText = i18nStrings.spectators
		end
		local modeTextPosX = floor(activationArea[1] + __spectator_chat_elementPadding + __spectator_chat_elementPadding + leftOffset)
		local baseTextPosX =
			floor(modeTextPosX + (usedFont:GetTextWidth(modeText) * inputFontSize) + leftOffset + inputFontSize)
		local showEmojiButton = not isCmd and not isLabel
		local emojiButtonSize = (inputTop - __spectator_chat_elementPadding) - (inputBottom + __spectator_chat_elementPadding)
		local emojiButtonSpacing = floor(__spectator_chat_elementPadding * 1.4)
		local buttonReserve = showEmojiButton and (emojiButtonSize + emojiButtonSpacing + __spectator_chat_elementPadding) or 0
		local x2 = activationArea[3]
		if state.scouterWindow.transparency < 1 then state.updateChatInputGuishader(activationArea[1], inputBottom, x2, inputTop) else state.clearChatInputGuishader() end
		__spectator_chat_updateTextInputDlist = false
		__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
		__spectator_chat_textInputDlist = glCreateList(function()
			local modeTextPosX = floor(activationArea[1] + __spectator_chat_elementPadding + __spectator_chat_elementPadding + leftOffset)
			local baseTextPosX =
				floor(modeTextPosX + (usedFont:GetTextWidth(modeText) * inputFontSize) + leftOffset + inputFontSize)
			local textPosX = baseTextPosX
			local emojiButtonY1 = inputBottom + __spectator_chat_elementPadding
			local emojiButtonY2 = inputTop - __spectator_chat_elementPadding
			local textCursorWidth = 1 + mathFloor(inputFontSize / 14)
			if __spectator_chat_inputTextInsertActive then
				textCursorWidth = mathFloor(textCursorWidth * 5)
			end

			-- background
			local r, g, b, a
			local inputAlpha = 1 - state.scouterWindow.transparency
			if showEmojiButton then
				state.emojiButtonRect =
					{ x2 - __spectator_chat_elementPadding - emojiButtonSize, emojiButtonY1, x2 - __spectator_chat_elementPadding, emojiButtonY2 }
			else
				state.emojiButtonRect = nil
				state.emojiPickerOpen = false
				state.emojiPickerRect = nil
			end
			local textCursorPos = floor(
				state.getInputTextWidth(utf8.sub(inputText, 1, __spectator_chat_inputTextPosition), inputFontSize, usedFont, isCmd)
			)
			__spectator_chat_UiElement(activationArea[1], inputBottom, x2, inputTop, nil, nil, nil, nil, nil, nil, nil, nil, inputAlpha)

			-- button background
			state.inputButtonRect = {
				activationArea[1] + __spectator_chat_elementPadding,
				inputBottom + __spectator_chat_elementPadding,
				baseTextPosX - inputFontSize,
				inputTop - __spectator_chat_elementPadding,
			}
			if isCmd then
				r, g, b = 0, 0, 0
			elseif noConnection then
				r, g, b = 0.16, 0, 0
			elseif inputMode == "a:" then
				r, g, b = 0, 0.1, 0
			elseif inputMode == "s:" then
				r, g, b = 0.1, 0.094, 0
			else
				r, g, b = 0, 0, 0
			end
			glColor(r, g, b, 0.3)
			__spectator_chat_RectRound(
				state.inputButtonRect[1],
				state.inputButtonRect[2],
				state.inputButtonRect[3],
				state.inputButtonRect[4],
				__spectator_chat_elementCorner * 0.6,
				1,
				0,
				0,
				1
			)
			glColor(1, 1, 1, 0.033)
			gl.Rect(
				state.inputButtonRect[3] - 1,
				state.inputButtonRect[2],
				state.inputButtonRect[3],
				state.inputButtonRect[4]
			)

			if showEmojiButton then
				state.drawEmojiPickerButton(state.emojiButtonRect, emojiButtonSize)
			end

			-- button text
			usedFont:Begin(true)
			usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
			if isCmd then
				r, g, b = 0.65, 0.65, 0.65
			elseif noConnection then
				r, g, b = 0.9, 0.4, 0.4
			elseif inputMode == "a:" then
				r, g, b = 0.55, 0.72, 0.55
			elseif inputMode == "s:" then
				r, g, b = 0.73, 0.73, 0.54
			else
				r, g, b = 0.7, 0.7, 0.7
			end
			usedFont:SetTextColor(r, g, b, 1)
			usedFont:Print(
				modeText,
				modeTextPosX,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
				inputFontSize,
				"o"
			)

			-- colon
			if not isCmd then
				if noConnection then
					r, g, b = 0.8, 0.36, 0.36
				elseif inputMode == "a:" then
					r, g, b = 0.53, 0.66, 0.53
				elseif inputMode == "s:" then
					r, g, b = 0.66, 0.66, 0.5
				else
					r, g, b = 0.55, 0.55, 0.55
				end
				usedFont:SetTextColor(r, g, b, 1)
				usedFont:Print(
					":",
					state.inputButtonRect[3] - 0.5,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"co"
				)
			end

			-- Keep the caret visible inside the fixed-width input field.
            local clipLeft = textPosX
            local clipRight = x2 - buttonReserve - __spectator_chat_elementPadding
            textPosX = textPosX - math.max(0, textCursorPos - math.max(1, clipRight - clipLeft - textCursorWidth - 2))
            usedFont:End()
            gl.Scissor(mathFloor(clipLeft), mathFloor(inputBottom), math.max(1, mathFloor(clipRight - clipLeft)), math.ceil(inputHeight))
            usedFont:Begin(true)
            -- text selection highlight
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selStartPos =
					floor(state.getInputTextWidth(utf8.sub(inputText, 1, selStart), inputFontSize, usedFont, isCmd))
				local selEndPos =
					floor(state.getInputTextWidth(utf8.sub(inputText, 1, selEnd), inputFontSize, usedFont, isCmd))
				glColor(0.55, 0.55, 0.55, 0.5)
				gl.Rect(
					textPosX + selStartPos,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) - (inputFontSize * 0.6),
					textPosX + selEndPos,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) + (inputFontSize * 0.64)
				)
				glColor(1, 1, 1, 1)
			end

			-- text cursor
			__spectator_chat_textCursorRect = {
				textPosX + textCursorPos,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) - (inputFontSize * 0.6),
				textPosX + textCursorPos + textCursorWidth,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) + (inputFontSize * 0.64),
			}
			--a = 1 - (cursorBlinkTimer * (1 / cursorBlinkDuration)) + 0.15
			--glColor(0.7,0.7,0.7,a)
			--gl.Rect(textPosX + textCursorPos, activationArea[2]+chatlogHeightDiff-distance-(inputHeight*0.5)-(inputFontSize*0.6), textPosX + textCursorPos + textCursorWidth, activationArea[2]+chatlogHeightDiff-distance-(inputHeight*0.5)+(inputFontSize*0.64))
			--glColor(1,1,1,1)

			-- text message
			if isCmd then
				r, g, b = 0.85, 0.85, 0.85
			elseif noConnection then
				r, g, b = 0.6, 0.6, 0.6
			elseif inputMode == "a:" then
				r, g, b = 0.2, 1, 0.2
			elseif inputMode == "s:" then
				r, g, b = 1, 1, 0.2
			else
				r, g, b = 0.95, 0.95, 0.95
			end
			usedFont:End()
			if isCmd then
				usedFont:Begin(true)
				usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
				usedFont:SetTextColor(r, g, b, 1)
				usedFont:Print(
					inputText,
					textPosX,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"o"
				)
				usedFont:End()
			else
				local inputColorPrefix = ColorString and ColorString(r, g, b) or ""
				ChatEmoji.DrawRichText(
					usedFont,
					inputColorPrefix .. inputText,
					textPosX,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"o",
					{ 0.22, 0.22, 0.22, 1 }
				)
			end
			usedFont:Begin(true)
			usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
			if autocompleteText and autocompleteWords[1] then
				usedFont:SetTextColor(r, g, b, 0.35)
				usedFont:Print(
					autocompleteText,
					textPosX + floor(state.getInputTextWidth(inputText, inputFontSize, usedFont, isCmd)),
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					""
				)
			end

			gl.Scissor(false)
			state.drawEmojiPickerGrid(inputAlpha, inputFontSize)

			-- autocomplete multi-suggestions
			if autocompleteText and autocompleteWords[2] then
				--local letters = ''
				--local isCmd = ssub(inputText, 1, 1) == '/'
				--local textWordCount = 0
				--for word in (ssub(inputText, isCmd and 2 or 1)):gmatch("%S+") do
				--	textWordCount = textWordCount + 1
				--	letters = word
				--end

				local letters = state.autocompleteDisplayPrefix
				if not letters then
					letters = getGivecatAutocompletePrefix(inputText)
				end
				if letters == nil then
					letters = ""
					for word in (isCmd and ssub(inputText, 2) or inputText):gmatch("%S+") do
						letters = word
					end
					if ssub(inputText, #inputText) == " " then
						letters = letters .. " "
					elseif prevAutocompleteLetters then
						letters = prevAutocompleteLetters .. letters
					end
				end
				local letterCount = #letters
				local scale = 0.8
				local autocLineHeight = floor(inputFontSize * scale * 1.3)
				local lettersWidth = floor(usedFont:GetTextWidth(letters) * inputFontSize * scale)
				local xPos = floor(textPosX + textCursorPos - lettersWidth)
				local yPos = activationArea[2] + chatlogHeightDiff - distance - inputHeight
				local height = (
					autocLineHeight * mathMin(allowMultiAutocompleteMax, #autocompleteWords - 1) + leftOffset
				) + (#autocompleteWords > allowMultiAutocompleteMax + 1 and autocLineHeight or 0)
				local suggestionRight = x2 - __spectator_chat_elementMargin
				local dx, dy = S.minimapPopupOffset(xPos - leftOffset, yPos - height, suggestionRight, yPos, vsx, vsy)
				if dx then
					xPos, yPos, suggestionRight = xPos + dx, yPos + dy, suggestionRight + dx
					glColor(0, 0, 0, inputAlpha)
					__spectator_chat_RectRound(xPos - leftOffset, yPos - height, suggestionRight, yPos, __spectator_chat_elementCorner * 0.6, 0, 0, 1, 1)
					if WG.guishader then
						WG.guishader.InsertRect(
							xPos - leftOffset,
							yPos - height,
							suggestionRight,
							yPos,
							"chatinputautocomplete",
							widget
						)
					end
					local addHeight = floor((inputFontSize * scale) * 1.35) - autocLineHeight
					for i, word in ipairs(autocompleteWords) do
						if i > 1 then
							addHeight = addHeight + autocLineHeight
							usedFont:SetTextColor(r, g, b, 0.8)
							usedFont:Print(letters, xPos, yPos - addHeight, inputFontSize * scale, "")
							usedFont:SetTextColor(r, g, b, 0.35)
							if i <= allowMultiAutocompleteMax + 1 then
								usedFont:Print(
									ssub(word, letterCount + 1),
									xPos + lettersWidth,
									yPos - addHeight,
									inputFontSize * scale,
									""
								)
							else
								local text = ""
								for i = 1, #word do
									text = text .. "."
								end
								usedFont:Print(text, xPos + lettersWidth, yPos - addHeight, inputFontSize * scale, "")
								break
							end
						end
					end
				elseif WG.guishader then
					WG.guishader.RemoveRect("chatinputautocomplete")
				end
			else
				if WG.guishader then
					WG.guishader.RemoveRect("chatinputautocomplete")
				end
			end

			if state.autocompleteInfoText then
				local infoTop = activationArea[2] + chatlogHeightDiff - distance - inputHeight
				local infoHeight = floor(inputFontSize * 1.6)
				local infoBottom = infoTop - infoHeight
				local infoLeft = activationArea[1] + (__spectator_chat_elementPadding * 10)
				local infoTextX = infoLeft + leftOffset
				local infoTextWidth = floor(usedFont:GetTextWidth(state.autocompleteInfoText) * (inputFontSize * 0.92))
				local infoRight = infoTextX + infoTextWidth + leftOffset
				local dx, dy = S.minimapPopupOffset(infoLeft, infoBottom, infoRight, infoTop, vsx, vsy)
				if dx then
					infoLeft, infoRight, infoTextX = infoLeft + dx, infoRight + dx, infoTextX + dx
					infoBottom, infoTop = infoBottom + dy, infoTop + dy
					glColor(0, 0, 0, inputAlpha * 0.9)
					__spectator_chat_RectRound(infoLeft, infoBottom, infoRight, infoTop, __spectator_chat_elementCorner * 0.45, 0, 1, 1, 1)
					usedFont:SetTextColor(r, g, b, 0.62)
					usedFont:Print(
						state.autocompleteInfoText,
						infoTextX,
						infoBottom + floor(infoHeight * 0.34),
						inputFontSize * 0.92,
						"o"
					)
					if WG.guishader then
						WG.guishader.InsertRect(infoLeft, infoBottom, infoRight, infoTop, "chatinputinfo", widget)
					end
				elseif WG.guishader then
					WG.guishader.RemoveRect("chatinputinfo")
				end
			else
				if WG.guishader then
					WG.guishader.RemoveRect("chatinputinfo")
				end
			end

			usedFont:End()
		end)
	end
end

function widget:FontsChanged()
	__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
	__spectator_chat_updateTextInputDlist = true
	state.uiDirty = true
end

-- draws into uiTex (see state.updateUiCache), noting when the next shown line expires and how far the text reaches
drawUi = function(now)
	local expiry = math.huge
	local textLeft, textRight = math.huge, 0.0
	if not historyMode then
		-- draw background
		if backgroundOpacity > 0 and displayedChatLines > 0 then
			glColor(1, 1, 1, 0.1 * backgroundOpacity)
			local borderSize = 1
			__spectator_chat_RectRound(
				activationArea[1] - borderSize,
				activationArea[2] - borderSize,
				activationArea[3] + borderSize,
				activationArea[2]
					+ borderSize
					+ ((displayedChatLines + 1) * lineHeight)
					+ (displayedChatLines == maxLines and 0 or __spectator_chat_elementPadding),
				__spectator_chat_elementCorner * 1.2
			)

			glColor(0, 0, 0, backgroundOpacity)
			__spectator_chat_RectRound(
				activationArea[1],
				activationArea[2],
				activationArea[3],
				activationArea[2]
					+ ((displayedChatLines + 1) * lineHeight)
					+ (displayedChatLines == maxLines and 0 or __spectator_chat_elementPadding),
				__spectator_chat_elementCorner
			)
			if __spectator_chat_hovering then --and Spring.GetGameFrame() < 30*60*7 then
				font:Begin(true)
				font:SetTextColor(0.1, 0.1, 0.1, 0.66)
				font:Print(
					i18nStrings.shortcut,
					activationArea[3] - __spectator_chat_elementPadding - __spectator_chat_elementPadding,
					activationArea[2] + __spectator_chat_elementPadding + __spectator_chat_elementPadding,
					usedConsoleFontSize,
					"r"
				)
				font:End()
			end
		end

		-- draw console lines
		if consoleLines[1] then
			glPushMatrix()
			local consoleX = (vsx * posX) + backgroundPadding
			glTranslate(consoleX, (__spectator_chat_consolePosY * vsy) + (usedConsoleFontSize * 0.24), 0)
			local checkedLines = 0
			local i = #consoleLines
			while i > 0 do
				if now - consoleLines[i].startTime < lineTTL then
					textRight = math.max(textRight, consoleX + drawConsoleLine(i))
					expiry = mathMin(expiry, consoleLines[i].startTime + lineTTL)
				else
					break
				end
				checkedLines = checkedLines + 1
				if checkedLines >= maxConsoleLines then
					break
				end
				glTranslate(0, consoleLineHeight, 0)
				i = i - 1
			end
			glPopMatrix()
		end
	end

	-- draw chat lines or chat/console history ui panel
	if historyMode or chatLines[currentChatLine] then
		if #chatLines == 0 and historyMode == "chat" then
			font:Begin(true)
			font:SetTextColor(0.35, 0.35, 0.35, 0.66)
			font:Print(
				i18nStrings.nohistory,
				activationArea[1] + (activationArea[3] - activationArea[1]) / 2,
				activationArea[2] + __spectator_chat_elementPadding + __spectator_chat_elementPadding,
				usedConsoleFontSize * 1.1,
				"c"
			)
			font:End()
		end
		local checkedLines = 0
		glPushMatrix()
		local translatedX = (vsx * posX) + backgroundPadding
		local translatedY = vsy * (historyMode and scrollingPosY or posY) + backgroundPadding
		glTranslate(translatedX, translatedY, 0)
		local i = historyMode == "console" and currentConsoleLine or currentChatLine
		local usedMaxLines = maxLines
		if historyMode then
			usedMaxLines = maxLinesScroll
		end
		local width = floor(__spectator_chat_maxTimeWidth + (lineHeight * 0.75))
		while i > 0 do
			if (historyMode and historyMode == "console") or (chatLines[i] and not chatLines[i].ignore) then
				if historyMode or now - chatLines[i].startTime < lineTTL then
					if historyMode == "console" then
						-- R2T mode: no processConsoleLineGL needed
					else
						if chatLines[i].reprocess then
							chatLines[i].reprocess = nil
							local orgLineID = chatLines[i].orgLineID
							local original = orgLines[orgLineID - state.orgLineOffset]
							if original then
								local firstWordrappedChatLine = i
								for c = 1, 6 do
									if
										not chatLines[firstWordrappedChatLine - c]
										or chatLines[firstWordrappedChatLine - c].orgLineID ~= orgLineID
									then
										break
									else
										firstWordrappedChatLine = firstWordrappedChatLine - c
									end
								end
								processAddConsoleLine(
									original[1],
									original[2],
									orgLineID,
									firstWordrappedChatLine
								)
							end
						end
					end
					if historyMode then
						if historyMode == "console" then
							if consoleLines[i] and consoleLines[i].gameFrame then
								drawGameTime(consoleLines[i].gameFrame)
							end
						elseif chatLines[i] and chatLines[i].gameFrame then
							drawGameTime(chatLines[i].gameFrame)
						end
						glTranslate(width, 0, 0)
					else
						expiry = mathMin(expiry, chatLines[i].startTime + lineTTL)
					end
					local lineX = translatedX + (historyMode and width or 0)
					if historyMode == "console" then
						if consoleLines[i] then
							textRight = math.max(textRight, lineX + drawConsoleLine(i))
						end
					elseif chatLines[i] then
						local right, left = drawChatLine(i)
						textLeft = mathMin(textLeft, lineX + left)
						textRight = math.max(textRight, lineX + right)
					end
					if historyMode then
						glTranslate(-width, 0, 0)
					end
				else
					break
				end
				checkedLines = checkedLines + 1
				if checkedLines >= usedMaxLines then
					break
				end
				glTranslate(0, lineHeight, 0)
			end
			i = i - 1
		end
		glPopMatrix()

		-- show newest chat line while browsing history
		if historyMode then
			local lastUnignoredChatLineID = #chatLines
			local i = #chatLines
			while i > 0 do
				if not chatLines[i].ignore then
					lastUnignoredChatLineID = i
					break
				end
				i = i - 1
			end
			if chatLines[lastUnignoredChatLineID] and not chatLines[lastUnignoredChatLineID].ignore then
				if
					currentChatLine < lastUnignoredChatLineID
					and now - chatLines[lastUnignoredChatLineID].startTime < lineTTL
				then
					glPushMatrix()
					glTranslate(vsx * posX, vsy * (scrollingPosY - 0.02) - backgroundPadding, 0)
					local right, left = drawChatLine(lastUnignoredChatLineID)
					textLeft = mathMin(textLeft, vsx * posX + left)
					textRight = math.max(textRight, vsx * posX + right)
					expiry = mathMin(expiry, chatLines[lastUnignoredChatLineID].startTime + lineTTL)
					glPopMatrix()
				end
			end
		end
	end
	state.uiExpiry = expiry
	state.uiTextLeft, state.uiTextRight = textLeft, textRight
end

-- history view panel behind the lines: background element, player name column and scrollbar
function state.drawHistoryPanel(chatlogHeightDiff)
	__spectator_chat_UiElement(activationArea[1], activationArea[2] + chatlogHeightDiff, activationArea[3], activationArea[4])

	-- player name background
	if historyMode == "chat" then
		local gametimeEnd = floor(backgroundPadding + __spectator_chat_maxTimeWidth + (backgroundPadding * 0.75))
		local playernameEnd = gametimeEnd + maxPlayernameWidth + (lineSpaceWidth / 1.8)
		glColor(1, 1, 1, 0.045)
		__spectator_chat_RectRound(
			activationArea[1] + gametimeEnd,
			activationArea[2] + __spectator_chat_elementPadding + chatlogHeightDiff,
			activationArea[1] + playernameEnd,
			activationArea[4] - __spectator_chat_elementPadding,
			__spectator_chat_elementCorner * 0.66,
			0,
			0,
			0,
			0
		)
		-- vertical line at start and end
		glColor(1, 1, 1, 0.045)
		__spectator_chat_RectRound(
			activationArea[1] + playernameEnd - 1,
			activationArea[2] + __spectator_chat_elementPadding + chatlogHeightDiff,
			activationArea[1] + playernameEnd,
			activationArea[4] - __spectator_chat_elementPadding,
			0,
			0,
			0,
			0,
			0
		)
		__spectator_chat_RectRound(
			activationArea[1] + gametimeEnd,
			activationArea[2] + __spectator_chat_elementPadding + chatlogHeightDiff,
			activationArea[1] + gametimeEnd + 1,
			activationArea[4] - __spectator_chat_elementPadding,
			0,
			0,
			0,
			0,
			0
		)
	end

	local totalUnignoredChatLines = 0
	for i = 1, #chatLines do
		if not chatLines[i].ignore then
			totalUnignoredChatLines = totalUnignoredChatLines + 1
		end
	end

	local scrollbarMargin = floor(16 * __spectator_chat_widgetScale)
	local scrollbarWidth = floor(11 * __spectator_chat_widgetScale)
	__spectator_chat_UiScroller(
		floor(activationArea[3] - scrollbarMargin - scrollbarWidth),
		floor(activationArea[2] + chatlogHeightDiff + scrollbarMargin),
		floor(activationArea[3] - scrollbarMargin),
		floor(activationArea[4] - scrollbarMargin),
		historyMode == "console" and #consoleLines * lineHeight or totalUnignoredChatLines * lineHeight,
		historyMode == "console" and (currentConsoleLine - maxLinesScroll) * lineHeight
			or (currentChatLine - maxLinesScroll) * lineHeight
	)
end

-- draws rows bottom..top of the texture covering area, which holds premultiplied alpha
function state.blitUi(tex, area, bottom, top)
	local height = area[4] - area[2]
	gl.Blending(GL.ONE, GL.ONE_MINUS_SRC_ALPHA)
	glColor(1, 1, 1, 1)
	gl.Texture(tex)
	gl.TexRect(area[1], bottom, area[3], top, 0, (bottom - area[2]) / height, 1, (top - area[2]) / height)
	gl.Texture(false)
	gl.Blending(GL.SRC_ALPHA, GL.ONE_MINUS_SRC_ALPHA)
end

-- Redraws the lines into uiTex only when what they show changes: new or ignored lines, a line expiring,
-- scrolling, switching view or hovering (the shortcut hint). Every other frame just blits the texture.
function state.updateUiCache(now, chatlogHeightDiff)
	-- new lines also move the current line; only scrolling through history counts as a view change
	local viewChanged = historyMode ~= prevHistoryMode
		or (historyMode and (currentChatLine ~= prevCurrentChatLine or currentConsoleLine ~= prevCurrentConsoleLine))
		or __spectator_chat_hovering ~= state.uiHovering
		or maxLinesScroll ~= state.uiMaxLinesScroll
		or scrollingPosY ~= state.uiScrollingPosY
	if not viewChanged and not state.uiDirty and now < state.uiExpiry and currentChatLine == prevCurrentChatLine then
		return
	end
	-- content changes can wait for a draw-only frame, and bursts of new lines (console spam) are gathered
	if not viewChanged and (state.skipOptionalDrawWork or now - state.uiBuildTime < 0.05) then
		return
	end
	prevHistoryMode, prevCurrentChatLine, prevCurrentConsoleLine = historyMode, currentChatLine, currentConsoleLine
	state.uiHovering, state.uiMaxLinesScroll, state.uiScrollingPosY = __spectator_chat_hovering, maxLinesScroll, scrollingPosY
	state.uiDirty = false
	state.uiBuildTime = now

	local consoleShown = false
	if historyMode then
		glDeleteList(state.uiHistoryList)
		state.uiHistoryList = glCreateList(state.drawHistoryPanel, chatlogHeightDiff)
	else
		-- the background is sized by the number of chat lines shown, so count them before drawing
		displayedChatLines = 0
		local i = currentChatLine
		while i > 0 and displayedChatLines < maxLines do
			if chatLines[i] and not chatLines[i].ignore then
				if now - chatLines[i].startTime >= lineTTL then
					break
				end
				displayedChatLines = displayedChatLines + 1
			end
			i = i - 1
		end
		local lastConsoleLine = consoleLines[#consoleLines]
		consoleShown = lastConsoleLine and now - lastConsoleLine.startTime < lineTTL or false
		if displayedChatLines == 0 and not consoleShown then
			state.uiExpiry = math.huge
			state.uiShown = false
			return
		end
	end

	-- one texture covers both views: from below the history list (and its newest line notice) to above the console lines
	local historyBottomY = scrollingPosY
	if __spectator_chat_topbarArea then
		historyBottomY = floor(
			__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScrollFull)
		) / vsy
	end
	local bottom = math.max(
		0,
		activationArea[2] + floor(vsy * (historyBottomY - posY)) - floor(0.02 * vsy) - backgroundPadding - lineHeight
	)
	local top = mathMin(vsy, activationArea[4] + 2)
	local outlineMargin = usedFontSize * 0.25
	local left, right
	for _ = 1, 2 do
		-- reach past the panel only for text that does (a long word, a name longer than any at load), and back once it is gone
		left = math.max(0, mathMin(activationArea[1] - 2, floor(state.uiTextLeft - outlineMargin)))
		right = math.max(activationArea[3] + 2, mathMin(vsx, math.ceil(state.uiTextRight + outlineMargin)))
		local area = state.uiArea
		if not area or area[1] ~= left or area[2] ~= bottom or area[3] ~= right or area[4] ~= top then
			if state.uiTex then
				gl.DeleteTexture(state.uiTex)
			end
			state.uiTex = gl.CreateTexture(floor(right - left), floor(top - bottom), {
				target = GL.TEXTURE_2D,
				fbo = true,
			})
			state.uiArea = { left, bottom, right, top }
		end
		if not state.uiTex then
			state.uiShown = false
			return
		end
		gl.R2tHelper.RenderInRect(state.uiTex, left, bottom, right, top, function()
			drawUi(now)
		end, true)
		if
			(left <= 0 or state.uiTextLeft - outlineMargin >= left)
			and (right >= vsx or state.uiTextRight + outlineMargin <= right)
		then
			break
		end
	end

	-- blit only the rows in use: the chat background and/or the console lines
	local blitBottom, blitTop = bottom, top
	if not historyMode then
		if displayedChatLines == 0 then
			blitBottom = math.max(bottom, floor(__spectator_chat_consolePosY * vsy - usedConsoleFontSize))
		else
			blitBottom = math.max(bottom, activationArea[2] - 2)
		end
		if not consoleShown then
			blitTop = mathMin(top, activationArea[2] + 2 + ((displayedChatLines + 1) * lineHeight) + __spectator_chat_elementPadding)
		end
	end
	glDeleteList(state.uiBlitList)
	state.uiBlitList = glCreateList(state.blitUi, state.uiTex, state.uiArea, blitBottom, blitTop)
	state.uiShown = true
end

-- the guishader blur behind the history view, re-registered only when its area changes
function state.setChatBlurArea(left, bottom, right, top)
	local area = state.chatBlurArea
	local guishader = WG.guishader
	if left then
		if
			guishader
			and (
				not area
				or area[1] ~= left
				or area[2] ~= bottom
				or area[3] ~= right
				or area[4] ~= top
				or area[5] ~= guishader
			)
		then
			guishader.InsertRect(left, bottom, right, top, "chat", widget)
			state.chatBlurArea = { left, bottom, right, top, guishader }
		end
	elseif area then
		if guishader then
			guishader.RemoveRect("chat")
		end
		state.chatBlurArea = nil
	end
end

-- Commands (area reclaim, build placement, ...) use the mouse and CTRL themselves,
-- so the chat box must not grab the cursor or clicks while one is active.
function state.hasActiveCommand()
	local _, activeCmdID = spGetActiveCommand()
	return activeCmdID ~= nil
end

drawTextInput = function()
	if handleTextInput then
		if showTextInput and (__spectator_chat_updateTextInputDlist or state.inputMinimapRevision ~= S.minimap.revision) then
			state.inputMinimapRevision = S.minimap.revision
			drawChatInput()
		end
		if showTextInput and __spectator_chat_textInputDlist then
			glCallList(__spectator_chat_textInputDlist)
			drawChatInputCursor()
			-- button hover
			local x, y, _ = spGetMouseState()
			if state.hasActiveCommand() then
				return
			end
			local hoveredEmojiIndex, hoverLeft, hoverBottom, hoverRight, hoverTop = state.getEmojiPickerHoverRect(x, y)
			if hoveredEmojiIndex then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.14)
				__spectator_chat_RectRound(hoverLeft, hoverBottom, hoverRight, hoverTop, __spectator_chat_elementCorner * 0.35, 1, 1, 1, 1)
			end
			if
				state.emojiButtonRect
				and math_isInRect(
					x,
					y,
					state.emojiButtonRect[1],
					state.emojiButtonRect[2],
					state.emojiButtonRect[3],
					state.emojiButtonRect[4]
				)
			then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.075)
				__spectator_chat_RectRound(
					state.emojiButtonRect[1],
					state.emojiButtonRect[2],
					state.emojiButtonRect[3],
					state.emojiButtonRect[4],
					__spectator_chat_elementCorner * 0.6,
					1,
					1,
					1,
					1
				)
			end
			if
				inputMode ~= "label"
				and state.inputButtonRect
				and state.inputButtonRect[1]
				and math_isInRect(
					x,
					y,
					state.inputButtonRect[1],
					state.inputButtonRect[2],
					state.inputButtonRect[3],
					state.inputButtonRect[4]
				)
			then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.075)
				__spectator_chat_RectRound(
					state.inputButtonRect[1],
					state.inputButtonRect[2],
					state.inputButtonRect[3],
					state.inputButtonRect[4],
					__spectator_chat_elementCorner * 0.6,
					1,
					0,
					0,
					1
				)
			end
		elseif __spectator_chat_textInputDlist then
			-- input just closed: drop its list and blur regions once
			state.clearChatInputGuishader()
			if WG.guishader then
				WG.guishader.RemoveRect("chatinputautocomplete")
				WG.guishader.RemoveRect("chatinputinfo")
				WG.guishader.RemoveRect("chatinputemojipicker")
			end
			__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
		end
	end
end

function widget:DrawScreen()
	-- Prefer a draw-only frame for cache rebuilds, but never defer them twice.
	state.skipOptionalDrawWork = state.gameFrameHappened and not state.deferredDrawWork
	state.deferredDrawWork = state.skipOptionalDrawWork
	state.gameFrameHappened = false

	if __spectator_chat_chobbyInterface then
		return
	end
	if not chatLines[1] and not consoleLines[1] and not showTextInput then
		return
	end

	local now = clock()
	local _, ctrl, _, _ = Spring.GetModKeyState()
	local x, y, b = spGetMouseState()
	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0

	if hide and not historyMode then
		state.setChatBlurArea(nil)
		drawTextInput()
		return
	end

	if
		(showHistoryWhenChatInput and showTextInput)
		or math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[4]
		)
		or (
			scrolling
			and math_isInRect(
				x,
				y,
				activationArea[1],
				activationArea[2] + chatlogHeightDiff,
				activationArea[3],
				activationArea[2]
			)
		)
	then
		__spectator_chat_hovering = true
	else
		if not showHistoryWhenChatInput or not showTextInput then
			__spectator_chat_hovering = false
			historyMode = false
			setCurrentChatLine(#chatLines)
		end
	end

	state.updateUiCache(now, chatlogHeightDiff)

	if historyMode then
		glCallList(state.uiHistoryList)
		state.setChatBlurArea(
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[4]
		)
	elseif state.chatBlurArea then
		state.setChatBlurArea(nil)
	end

	local activeCmdID
	if ctrl or historyMode == "chat" then
		activeCmdID = select(2, spGetActiveCommand())
	end
	local ctrlHover = enableShortcutClick
		and ctrl
		and not activeCmdID
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[4]
		)
	if ctrlHover or (historyMode and historyMode == "chat") then
		glPushMatrix()
		local translatedX = (vsx * posX) + backgroundPadding
		local translatedY = vsy * (historyMode and scrollingPosY or posY) + backgroundPadding
		glTranslate(translatedX, translatedY, 0)
		local i = currentChatLine
		local usedMaxLines = maxLines
		if historyMode then
			usedMaxLines = maxLinesScroll
		end
		local width = floor(__spectator_chat_maxTimeWidth + (lineHeight * 0.75))
		local checkedLines = 0
		while i > 0 do
			if chatLines[i] and not chatLines[i].ignore then
				if historyMode or now - chatLines[i].startTime < lineTTL or ctrlHover then
					local isClickableLine = chatLines[i].coords or chatLines[i].selectUnits
					if isClickableLine then
						local lineArea = {
							translatedX + width,
							translatedY + (lineHeight * checkedLines),
							floor(
								translatedX
									+ width
									+ (activationArea[3] - activationArea[1])
									- backgroundPadding
									- backgroundPadding
									- __spectator_chat_maxTimeWidth
									- (38 * __spectator_chat_widgetScale)
							),
							translatedY + (lineHeight * checkedLines) + lineHeight,
						}
						if
							not activeCmdID and math_isInRect(x, y, lineArea[1], lineArea[2], lineArea[3], lineArea[4])
						then
							__spectator_chat_UiSelectHighlight(
								lineArea[1] - translatedX,
								lineArea[2] - translatedY - (lineHeight * checkedLines),
								lineArea[3] - translatedX,
								lineArea[4] - translatedY - (lineHeight * checkedLines),
								nil,
								historyMode and (b and 0.4 or 0.3) or (b and 0.52 or 0.42)
							)
							if b then
								-- mapmark highlight
								if chatLines[i].coords then
									Spring.SetCameraTarget(
										chatLines[i].coords[1],
										chatLines[i].coords[2],
										chatLines[i].coords[3]
									)
								end
								-- unit share
								if chatLines[i].selectUnits then
									Spring.SelectUnitArray(chatLines[i].selectUnits)
									Spring.SendCommands("viewselection")
								end
							end
						end
					end
				else
					break
				end
				checkedLines = checkedLines + 1
				if checkedLines >= usedMaxLines then
					break
				end
				glTranslate(0, lineHeight, 0)
			end
			i = i - 1
		end
		glPopMatrix()
	end

	if state.uiShown then
		glCallList(state.uiBlitList)
	end
	drawTextInput()
end

local function runAutocompleteSet(wordsSet, searchStr, multi, lower)
	autocompleteWords = {}
	local charCount = slen(searchStr)
	for i, word in ipairs(wordsSet) do
		if
			slen(word) > charCount
			and (
				searchStr == ssub(word, 1, charCount)
				or (lower and searchStr:lower() == ssub(word:lower(), 1, charCount))
			)
		then
			autocompleteWords[#autocompleteWords + 1] = word
			if not autocompleteText then
				autocompleteText = ssub(word, charCount + 1)
				if not multi then
					return true
				end
			end
		end
	end
	return autocompleteText ~= nil
end

local loadedAutocompleteCommands = false
__spectator_chat_autocomplete = function(text, fresh)
	if inputMode == "label" then
		autocompleteText = nil
		state.autocompleteInfoText = nil
		state.autocompleteDisplayPrefix = nil
		autocompleteWords = {}
		return
	end

	if not loadedAutocompleteCommands then
		loadedAutocompleteCommands = true
	end
	refreshWidgetAutocompleteCommands()

	autocompleteText = nil
	state.autocompleteInfoText = nil
	state.autocompleteDisplayPrefix = nil
	if fresh then
		autocompleteWords = {}
	end
	if text == "" then
		return
	end
	local letters = ""
	local isCmd = ssub(text, 1, 1) == "/"
	local trailingSpace = ssub(text, -1) == " "
	local rawWords = {}
	local words = {}
	for word in (ssub(text, isCmd and 2 or 1)):gmatch("%S+") do
		rawWords[#rawWords + 1] = word
		words[#words + 1] = word
		letters = word
	end
	if isCmd and rawWords[1] == "set" and ((trailingSpace and #rawWords >= 2) or #rawWords > 2) then
		autocompleteWords = {}
		prevAutocompleteLetters = nil
	end
	if isCmd then
		if rawWords[1] == "luarules" and not state.gadgetAutocompleteRequestSent then
			local hasGadgetActions = false
			for _ in pairs(autocompleteCommandSources.synced) do
				hasGadgetActions = true
				break
			end
			if not hasGadgetActions then
				for _ in pairs(autocompleteCommandSources.unsynced) do
					hasGadgetActions = true
					break
				end
			end
			if not hasGadgetActions then
				state.gadgetAutocompleteRequestSent = true
				requestGadgetAutocompleteCommands()
			end
		end
	end
	local givecatLetters = getGivecatAutocompletePrefix(text)
	-- if there are still suggestions then try to continue before starting fresh with a new word
	if ssub(inputText, #text) == " " then
		letters = letters .. " "
		if autocompleteWords[1] then
			prevAutocompleteLetters = letters
		end
	else
		if prevAutocompleteLetters and autocompleteWords[1] then
			letters = prevAutocompleteLetters .. letters
			if isCmd then
				words = { [1] = letters }
			end
		else
			prevAutocompleteLetters = nil
		end
	end

	-- find autocompleteWords
	local usedCachedAutocompleteSet = false
	if givecatLetters ~= nil then
		state.autocompleteDisplayPrefix = givecatLetters
		runAutocompleteSet(autocompleteGivecatFilters, givecatLetters, allowMultiAutocomplete, true)
		if not autocompleteWords[1] and rawWords[1] == "luarules" and rawWords[2] == "givecat" and #rawWords == 3 then
			runAutocompleteSet(autocompleteUnitCodename, givecatLetters, allowMultiAutocomplete, true)
		end
	elseif autocompleteWords[2] then
		state.autocompleteDisplayPrefix = letters
		usedCachedAutocompleteSet = runAutocompleteSet(autocompleteWords, letters, allowMultiAutocomplete, true)
	else
		usedCachedAutocompleteSet = false
	end

	if not usedCachedAutocompleteSet and givecatLetters == nil then
		if #letters >= 2 then
			state.autocompleteDisplayPrefix = letters
			runAutocompleteSet(autocompletePlayernames, letters)
		end
		if not autocompleteWords[1] then
			local commandNode
			local commandAutocompleteSet
			if isCmd then
				local cmdTree = autocompleteGivecatFilters.cmdTree
				local typedFromLuarulesNode = rawWords[1] == "luarules" and rawWords[2] ~= nil
				if type(cmdTree) == "table" then
					if typedFromLuarulesNode then
						local luarulesNode = cmdTree.luarules
						if type(luarulesNode) == "table" then
							commandNode = luarulesNode[rawWords[2]]
						end
					elseif rawWords[1] then
						commandNode = cmdTree[rawWords[1]]
					end
				end
				if
					rawWords[1] == "set"
					and ((trailingSpace and #rawWords == 1) or (not trailingSpace and #rawWords == 2))
				then
					commandAutocompleteSet = autocompleteGivecatFilters.configParams
				end

				if type(commandNode) == "table" or commandAutocompleteSet then
					local paramNode = commandNode
					local paramStart = typedFromLuarulesNode and 3 or 2
					if not commandAutocompleteSet then
						local paramEnd = trailingSpace and #rawWords or (#rawWords - 1)
						for i = paramStart, paramEnd do
							if type(paramNode) ~= "table" then
								break
							end
							local token = rawWords[i]
							if not token or token == "" then
								break
							end
							local nextNode = paramNode[token]
							if nextNode == nil and ssub(token, 1, 2) == "no" and #token > 2 then
								nextNode = paramNode[ssub(token, 3)]
							end
							if nextNode == nil then
								break
							end
							paramNode = nextNode
						end
					end

					if not commandAutocompleteSet and rawWords[1] ~= "set" and type(paramNode) == "table" then
						local children = {}
						for key, value in pairs(paramNode) do
							if key ~= "_description" and (type(value) == "string" or type(value) == "table") then
								children[#children + 1] = key
							end
						end
						if #children > 0 then
							table.sort(children)
							commandAutocompleteSet = children
						end
					end
					local paramLetters = trailingSpace and "" or letters
					if commandAutocompleteSet and (trailingSpace or paramLetters ~= "") then
						state.autocompleteDisplayPrefix = paramLetters
						runAutocompleteSet(commandAutocompleteSet, paramLetters, allowMultiAutocomplete, true)
					end
				end
			end

			if isCmd then
				if
					not autocompleteWords[1]
					and words[1] == "luarules"
					and (#words == 1 or (#words == 2 and not trailingSpace))
				then
					local luarulesSearch = trailingSpace and "luarules " or "luarules"
					if #words == 2 and not trailingSpace then
						luarulesSearch = "luarules " .. words[2]
					end
					state.autocompleteDisplayPrefix = luarulesSearch
					runAutocompleteSet(autocompleteCommands, luarulesSearch, allowMultiAutocomplete)
				elseif not autocompleteWords[1] and #words <= 1 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteCommands, letters, allowMultiAutocomplete)
				elseif
					not autocompleteWords[1]
					and (
						rawWords[1] == "give"
						or (rawWords[1] == "luarules" and autocompleteGivecatFilters.unitCodenameCommands[rawWords[2]])
					)
				then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteUnitCodename, letters, allowMultiAutocomplete)
				end
			else
				if ssub(letters, 1, 1) == ":" and #letters >= 2 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(emojiAutocompleteAliases, letters, allowMultiAutocomplete)
				elseif #letters >= 2 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteUnitNames, letters, allowMultiAutocomplete, true)
				end
			end
		end
	end

	-- if prev autocomplete words didn't result in suggestions, redo it freshly
	if prevAutocompleteLetters and not autocompleteWords[1] and ssub(inputText, #text) ~= " " then
		prevAutocompleteLetters = nil
		__spectator_chat_autocomplete(text, true)
	elseif isCmd and not autocompleteWords[2] then
		local commandName
		local hasExactTypedCommand = false
		local typedFromLuarules = false
		if rawWords[1] then
			if rawWords[1] == "luarules" and rawWords[2] then
				commandName = rawWords[2]
				typedFromLuarules = true
				local exactLuarules = "luarules " .. commandName
				for i = 1, #autocompleteCommands do
					if autocompleteCommands[i] == exactLuarules then
						hasExactTypedCommand = true
						break
					end
				end
			else
				commandName = rawWords[1]
				for i = 1, #autocompleteCommands do
					if autocompleteCommands[i] == commandName then
						hasExactTypedCommand = true
						break
					end
				end
			end
		end

		if not hasExactTypedCommand and autocompleteWords[1] then
			if ssub(autocompleteWords[1], 1, 9) == "luarules " then
				commandName = ssub(autocompleteWords[1], 10)
				typedFromLuarules = true
			else
				commandName = autocompleteWords[1]:match("^(%S+)")
			end
		end

		if commandName then
			local cmdTree = autocompleteGivecatFilters.cmdTree
			local node
			if type(cmdTree) == "table" then
				if typedFromLuarules then
					local luarulesNode = cmdTree.luarules
					if type(luarulesNode) == "table" then
						node = luarulesNode[commandName]
					end
				else
					node = cmdTree[commandName]
				end
			end
			if type(node) == "string" then
				state.autocompleteInfoText = node
			elseif type(node) == "table" then
				if type(node._description) == "string" then
					state.autocompleteInfoText = node._description
				end
				local paramStart = typedFromLuarules and 3 or 2
				for i = paramStart, #rawWords do
					local token = rawWords[i]
					if not token or token == "" then
						break
					end
					local nextNode = node[token]
					if nextNode == nil and commandName == "set" then
						for key, value in pairs(node) do
							if type(key) == "string" and key:lower() == token:lower() then
								nextNode = value
								break
							end
						end
					end
					if nextNode == nil and ssub(token, 1, 2) == "no" and #token > 2 then
						nextNode = node[ssub(token, 3)]
					end
					if nextNode == nil then
						break
					end
					if type(nextNode) == "string" then
						state.autocompleteInfoText = nextNode
						break
					elseif type(nextNode) == "table" then
						if type(nextNode._description) == "string" then
							state.autocompleteInfoText = nextNode._description
						end
						node = nextNode
					else
						break
					end
				end
			end

			if not state.autocompleteInfoText then
				local isGadgetChatAction = autocompleteCommandSources.synced[commandName]
					or autocompleteCommandSources.unsynced[commandName]
				if typedFromLuarules and isGadgetChatAction then
					local rulesDescriptionKey = "cmd.luarules." .. commandName .. "._description"
					local rulesDescriptionValue = BAR.I18N(rulesDescriptionKey)
					if type(rulesDescriptionValue) == "string" and rulesDescriptionValue ~= rulesDescriptionKey then
						state.autocompleteInfoText = rulesDescriptionValue
					else
						local rulesKey = "cmd.luarules." .. commandName
						local rulesValue = BAR.I18N(rulesKey)
						if type(rulesValue) == "string" and rulesValue ~= rulesKey then
							state.autocompleteInfoText = rulesValue
						end
					end
				else
					local cmdDescriptionKey = "cmd." .. commandName .. "._description"
					local cmdDescriptionValue = BAR.I18N(cmdDescriptionKey)
					if type(cmdDescriptionValue) == "string" and cmdDescriptionValue ~= cmdDescriptionKey then
						state.autocompleteInfoText = cmdDescriptionValue
					else
						local cmdKey = "cmd." .. commandName
						local cmdValue = BAR.I18N(cmdKey)
						if type(cmdValue) == "string" and cmdValue ~= cmdKey then
							state.autocompleteInfoText = cmdValue
						end
					end
				end
			end
		end
	end
end

function state.insertInputTextAtCursor(text)
	if not text or text == "" then
		return
	end
	if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
		local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
		local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
		inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
		__spectator_chat_inputTextPosition = selStart
		inputSelectionStart = nil
	end
	local replaceCharCount = __spectator_chat_inputTextInsertActive and 1 or 0
	if __spectator_chat_inputTextInsertActive then
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
			.. text
			.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1 + replaceCharCount)
	else
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition) .. text .. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
	end
	__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(text)
	if string.len(inputText) > maxTextInputChars then
		inputText = string.sub(inputText, 1, maxTextInputChars)
		if __spectator_chat_inputTextPosition > maxTextInputChars then
			__spectator_chat_inputTextPosition = maxTextInputChars
		end
	end
	inputHistory[#inputHistory] = inputText
	cursorBlinkTimer = 0
	__spectator_chat_autocomplete(inputText)
	__spectator_chat_updateTextInputDlist = true
	if WG.limitidlefps and WG.limitidlefps.update then
		WG.limitidlefps.update()
	end
end

function widget:TextInput(char) -- if it isn't working: chobby probably hijacked it
	if handleTextInput and not __spectator_chat_chobbyInterface and not Spring.IsGUIHidden() and showTextInput then
		if
			inputMode == "label"
			and (state.mapmarkTriggerDown or state.mapmarkTextInputPending or state.mapmarkAwaitingFreshKeyPress)
		then
			return true
		end
		state.insertInputTextAtCursor(char)
		return true
	end
end

function widget:cycleInputMode(reverse)
	local inputModeOrder = mySpec and { "", "s:" } or { "", "s:", "a:" }
	local modeIndex = table.getKeyOf(inputModeOrder, inputMode) or 1
	local direction = reverse and -1 or 1

	inputMode = inputModeOrder[(modeIndex - 1 + direction) % #inputModeOrder + 1]

	__spectator_chat_updateTextInputDlist = true
end

function widget:KeyRelease(key, mods, label, unicode, scanCode)
	-- Since we grab the keyboard, we need to specify a KeyRelease to make sure other release actions can be triggered
	if
		inputMode == "label"
		and state.mapmarkTriggerDown
		and (
			not state.mapmarkTriggerIdentityCaptured
			or key == state.mapmarkTriggerKey
			or (scanCode and scanCode == state.mapmarkTriggerScanCode)
		)
	then
		state.finishMapmarkTriggerWait()
		return true
	end
	if state.mapDrawActive and (key == state.mapDrawKey or (scanCode and scanCode == state.mapDrawScanCode)) then
		state.stopMapDraw()
		return true
	end
	return false
end

function widget:KeyPress(key, mods, isRepeat, label, unicode, scanCode, actions)
	if Spring.IsGUIHidden() or not handleTextInput then
		return
	end
	if
		inputMode == "label"
		and state.mapmarkAwaitingFreshKeyPress
		and not state.mapmarkTriggerDown
		and not state.mapmarkTextInputPending
		and not isRepeat
	then
		state.mapmarkAwaitingFreshKeyPress = false
	end

	local alt, ctrl, _, shift = Spring.GetModKeyState()

	if key == 13 or key == 271 then -- RETURN / keypad enter
		if showTextInput then
			if inputMode == "label" then
				local badWord = findBadWords(inputText)
				if badWord ~= nil and inputText ~= lastMessage then
					alertBadWords(badWord)
					lastMessage = inputText
					inputText = ""
				end
				if state.mapmarkWorldX and state.mapmarkWorldY and state.mapmarkWorldZ then
					Spring.MarkerAddPoint(
						state.mapmarkWorldX,
						state.mapmarkWorldY,
						state.mapmarkWorldZ,
						inputText,
						false
					)
				end
				cancelChatInput()
			elseif ctrl or alt or shift then
				-- switch mode
				if ctrl then
					inputMode = ""
				elseif alt and not mySpec then
					inputMode = (inputMode == "a:" and "" or "a:")
				else
					inputMode = (inputMode == "s:" and "" or "s:")
				end
			else
				-- send chat/cmd
				if inputText ~= "" then
					local executedInput = inputText
					if ssub(inputText, 1, 1) == "/" then
						local command = ssub(inputText, 2)
						if command == "lr" then
							command = "luaui reload"
						elseif command:lower():find("^take%f[%W]") then
							command = "luarules take2" .. ssub(command, 5)
						else
							local configKey, commandSuffix = command:match("^[sS][eE][tT]%s+(%S+)(.*)$")
							if configKey then
								for _, configParam in ipairs(autocompleteGivecatFilters.configParams) do
									if configParam:lower() == configKey:lower() then
										command = "set " .. configParam .. commandSuffix
										break
									end
								end
							end
						end
						commitInputHistory(executedInput)
						cancelChatInput()
						Spring.SendCommands(command)
					else
						local badWord = findBadWords(inputText)
						if badWord ~= nil and inputText ~= lastMessage then
							alertBadWords(badWord)
						else
							if inputMode == "a:" then
								Spring.SendAllyChat(inputText)
							elseif inputMode == "s:" then
								Spring.SendSpectatorChat(inputText)
							else
								Spring.SendPublicChat(inputText)
							end
							if state.serverGone then
								addChatLine(
									Spring.GetGameFrame(),
									LineTypes.System,
									"Connection",
									"\255\255\000\000" .. BAR.I18N("ui.chat.noConnection.prefix"),
									BAR.I18N("ui.chat.noConnection.message")
								)
							end
						end
						lastMessage = inputText
						commitInputHistory(executedInput)
						cancelChatInput()
					end
				else
					ensureInputHistoryDraft()
					cancelChatInput()
				end
			end
		else
			cancelChatInput()
			showTextInput = true
			if showHistoryWhenChatInput then
				historyMode = "chat"
				maxLinesScroll = maxLinesScrollChatInput
			end
			if not widget._handler:OwnText() then showTextInput = false; return false end; state.scouterOwnsText = true -- non handler = true: widget._handler:OwnText()
			ensureInputHistoryDraft()
			if ctrl then
				inputMode = ""
			elseif alt then
				inputMode = mySpec and "s:" or "a:"
			elseif shift then
				inputMode = "s:"
			elseif inputMode == nil then
				-- First time opening chat - default to allies/spectators
				inputMode = mySpec and "s:" or "a:"
			end
			-- again just to be safe, had report locking could still happen
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end

		__spectator_chat_updateTextInputDlist = true
		return true
	end

	-- history view: PGUP/PGDN page through it, HOME/END jump to its oldest/newest line
	-- (while typing HOME/END move the text cursor, so there it takes CTRL + HOME/END)
	if historyMode then
		local page = key == 280 or key == 281
		if page or ((key == 278 or key == 279) and (ctrl or not showTextInput)) then
			state.scrollHistory(key == 280 or key == 278, page and maxLinesScroll or math.huge)
			return true
		end
	end

	if not showTextInput then
		return false
	end

	if ctrl and key == 118 then -- CTRL + V
		-- Delete selection if any
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
			__spectator_chat_inputTextPosition = selStart
			inputSelectionStart = nil
		end
		local clipboardText = Spring.GetClipboard()
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
			.. clipboardText
			.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
		__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(clipboardText)
		if string.len(inputText) > maxTextInputChars then
			inputText = string.sub(inputText, 1, maxTextInputChars)
			if __spectator_chat_inputTextPosition > maxTextInputChars then
				__spectator_chat_inputTextPosition = maxTextInputChars
			end
		end
		inputHistory[#inputHistory] = inputText
		cursorBlinkTimer = 0
		__spectator_chat_autocomplete(inputText, true)
	elseif ctrl and key == 99 then -- CTRL + C
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selectedText = utf8.sub(inputText, selStart + 1, selEnd)
			Spring.SetClipboard(selectedText)
		end
	elseif ctrl and key == 120 then -- CTRL + X
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selectedText = utf8.sub(inputText, selStart + 1, selEnd)
			Spring.SetClipboard(selectedText)
			inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
			__spectator_chat_inputTextPosition = selStart
			inputSelectionStart = nil
			inputHistory[#inputHistory] = inputText
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		end
	elseif ctrl and key == 97 then -- CTRL + A
		inputSelectionStart = 0
		__spectator_chat_inputTextPosition = utf8.len(inputText)
		cursorBlinkTimer = 0
	elseif ctrl and key == 276 then -- CTRL + LEFT (word jump)
		if shift then
			if not inputSelectionStart then
				inputSelectionStart = __spectator_chat_inputTextPosition
			end
		else
			inputSelectionStart = nil
		end
		-- Move to previous word boundary
		local pos = __spectator_chat_inputTextPosition
		-- Skip any spaces before current position
		while pos > 0 and utf8.sub(inputText, pos, pos):match("%s") do
			pos = pos - 1
		end
		-- Skip the word
		while pos > 0 and not utf8.sub(inputText, pos, pos):match("%s") do
			pos = pos - 1
		end
		__spectator_chat_inputTextPosition = pos
		cursorBlinkTimer = 0
	elseif ctrl and key == 275 then -- CTRL + RIGHT (word jump)
		if shift then
			if not inputSelectionStart then
				inputSelectionStart = __spectator_chat_inputTextPosition
			end
		else
			inputSelectionStart = nil
		end
		-- Move to next word boundary
		local textLen = utf8.len(inputText)
		local pos = __spectator_chat_inputTextPosition
		-- Skip the current word
		while pos < textLen and not utf8.sub(inputText, pos + 1, pos + 1):match("%s") do
			pos = pos + 1
		end
		-- Skip any spaces after the word
		while pos < textLen and utf8.sub(inputText, pos + 1, pos + 1):match("%s") do
			pos = pos + 1
		end
		__spectator_chat_inputTextPosition = pos
		cursorBlinkTimer = 0
	elseif not alt and not ctrl then
		if key == 27 then -- ESC
			cancelChatInput()
		elseif key == 8 then -- BACKSPACE
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				-- Delete selection
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
				__spectator_chat_inputTextPosition = selStart
				inputSelectionStart = nil
				inputHistory[#inputHistory] = inputText
				prevAutocompleteLetters = nil
			elseif __spectator_chat_inputTextPosition > 0 then
				local deleteLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, true)
				if deleteLen > 0 then
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition - deleteLen)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
					__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - deleteLen
				else
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition - 1)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
					__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - 1
				end
				inputHistory[#inputHistory] = inputText
				prevAutocompleteLetters = nil
			end
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 127 then -- DELETE
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				-- Delete selection
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
				__spectator_chat_inputTextPosition = selStart
				inputSelectionStart = nil
				inputHistory[#inputHistory] = inputText
			elseif __spectator_chat_inputTextPosition < utf8.len(inputText) then
				local deleteLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, false)
				if deleteLen > 0 then
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + deleteLen + 1)
				else
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition) .. utf8.sub(inputText, __spectator_chat_inputTextPosition + 2)
				end
				inputHistory[#inputHistory] = inputText
			end
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 277 then -- INSERT
			__spectator_chat_inputTextInsertActive = not __spectator_chat_inputTextInsertActive
		elseif key == 276 then -- LEFT
			if shift then
				-- Start or extend selection
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				-- Clear selection
				inputSelectionStart = nil
			end
			local jumpLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, true)
			if jumpLen > 0 then
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - jumpLen
			else
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - 1
			end
			if __spectator_chat_inputTextPosition < 0 then
				__spectator_chat_inputTextPosition = 0
			end
			cursorBlinkTimer = 0
		elseif key == 275 then -- RIGHT
			if shift then
				-- Start or extend selection
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				-- Clear selection
				inputSelectionStart = nil
			end
			local jumpLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, false)
			if jumpLen > 0 then
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + jumpLen
			else
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + 1
			end
			if __spectator_chat_inputTextPosition > utf8.len(inputText) then
				__spectator_chat_inputTextPosition = utf8.len(inputText)
			end
			cursorBlinkTimer = 0
		elseif key == 278 or key == 280 then -- HOME / PGUP
			if shift then
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				inputSelectionStart = nil
			end
			__spectator_chat_inputTextPosition = 0
			cursorBlinkTimer = 0
		elseif key == 279 or key == 281 then -- END / PGDN
			if shift then
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				inputSelectionStart = nil
			end
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
		elseif key == 273 and inputMode ~= "label" then -- UP
			inputSelectionStart = nil
			__spectator_chat_inputHistoryCurrent = __spectator_chat_inputHistoryCurrent - 1
			if __spectator_chat_inputHistoryCurrent < 1 then
				__spectator_chat_inputHistoryCurrent = 1
			end
			if inputHistory[__spectator_chat_inputHistoryCurrent] then
				inputText = inputHistory[__spectator_chat_inputHistoryCurrent]
			end
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
			prevAutocompleteLetters = nil
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 274 and inputMode ~= "label" then -- DOWN
			inputSelectionStart = nil
			__spectator_chat_inputHistoryCurrent = __spectator_chat_inputHistoryCurrent + 1
			if __spectator_chat_inputHistoryCurrent >= #inputHistory then
				__spectator_chat_inputHistoryCurrent = #inputHistory
			end
			inputText = inputHistory[__spectator_chat_inputHistoryCurrent]
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
			prevAutocompleteLetters = nil
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 9 and inputMode ~= "label" then -- TAB
			inputSelectionStart = nil
			if inputText == "" and not isRepeat then
				self:cycleInputMode(shift)
			elseif autocompleteText and autocompleteWords[1] then
				inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
					.. autocompleteText
					.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(autocompleteText)
				inputHistory[#inputHistory] = inputText
				autocompleteText = nil
				autocompleteWords = {}
			end
		else
			-- regular chars/keys handled in widget:TextInput
		end
	end

	__spectator_chat_updateTextInputDlist = true
	return true
end

function widget:MousePress(x, y, button)
	if state.mapDrawActive then
		local worldX, worldY, worldZ = state.getMapmarkWorldPosition(x, y)
		if worldX and worldY and worldZ then
			local now = clock()
			if button == 1 then
				if now - state.mapDrawLastLeftClickTime < 0.3 then
					local triggerKey = state.mapDrawKey
					local triggerScanCode = state.mapDrawScanCode
					state.stopMapDraw()
					state.startMapmarkInput(worldX, worldY, worldZ, triggerKey, triggerScanCode, true)
					return true
				end
				state.mapDrawLastLeftClickTime = now
				state.mapDrawLastX = worldX
				state.mapDrawLastZ = worldZ
				state.mapDrawLastTime = now
			elseif button == 2 then
				Spring.MarkerAddPoint(worldX, worldY, worldZ, "", false)
			elseif button == 3 then
				Spring.MarkerErasePosition(worldX, worldY, worldZ)
				state.mapDrawLastTime = now
			end
		end
		return true
	end

	if button ~= 1 or not handleTextInput or not showTextInput or Spring.IsGUIHidden() then
		return false
	end
	if state.hasActiveCommand() then
		return false
	end
	state.emojiPickerPressFromButton = false

	if
		state.emojiPickerOpen
		and state.emojiPickerRect
		and math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)
	then
		local localX = x - state.emojiPickerRect[1] - state.emojiPickerPadding
		local localY = state.emojiPickerRect[4] - y - state.emojiPickerPadding
		local stride = state.emojiPickerItemSize + state.emojiPickerPadding
		local col = math.floor(localX / stride)
		local row = math.floor(localY / stride)
		if
			col >= 0
			and col < state.emojiPickerColumns
			and row >= 0
			and (localX % stride) < state.emojiPickerItemSize
			and (localY % stride) < state.emojiPickerItemSize
		then
			local index = (row * state.emojiPickerColumns) + col + 1
			local alias = emojiAutocompleteAliases[index]
			if alias then
				state.insertInputTextAtCursor(alias)
				state.closeEmojiPicker()
				return true
			end
		end
	end

	if
		inputButton
		and state.emojiButtonRect
		and math_isInRect(
			x,
			y,
			state.emojiButtonRect[1],
			state.emojiButtonRect[2],
			state.emojiButtonRect[3],
			state.emojiButtonRect[4]
		)
	then
		state.emojiPickerOpenBeforePress = state.emojiPickerOpen
		state.emojiPickerOpen = true
		state.emojiPickerPressFromButton = true
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	if state.emojiPickerOpen then
		state.closeEmojiPicker()
		__spectator_chat_updateTextInputDlist = true
	end

	if
		inputMode ~= "label"
		and inputButton
		and state.inputButtonRect
		and math_isInRect(
			x,
			y,
			state.inputButtonRect[1],
			state.inputButtonRect[2],
			state.inputButtonRect[3],
			state.inputButtonRect[4]
		)
	then
		self:cycleInputMode()
		return true
	end

	return false
end

function widget:MouseMove(x, y, dx, dy, button)
	if not state.mapDrawActive or (button ~= 1 and button ~= 3) then
		return
	end

	local now = clock()
	if now - state.mapDrawLastTime >= 0.05 then
		local worldX, worldY, worldZ = state.getMapmarkWorldPosition(x, y)
		if worldX and worldY and worldZ then
			if button == 1 and state.mapDrawLastX and state.mapDrawLastZ then
				local lastY = Spring.GetGroundHeight(state.mapDrawLastX, state.mapDrawLastZ) + 5
				Spring.MarkerAddLine(worldX, worldY, worldZ, state.mapDrawLastX, lastY, state.mapDrawLastZ, false)
				state.mapDrawLastX = worldX
				state.mapDrawLastZ = worldZ
			elseif button == 3 then
				Spring.MarkerErasePosition(worldX, worldY, worldZ)
			end
			state.mapDrawLastTime = now
		end
	end
	return true
end

function widget:MouseRelease(x, y, button)
	if state.mapDrawActive and (button == 1 or button == 2 or button == 3) then
		state.mapDrawLastX = nil
		state.mapDrawLastZ = nil
		return true
	end

	if button ~= 1 or not handleTextInput or not showTextInput or Spring.IsGUIHidden() then
		return false
	end

	if not state.emojiPickerPressFromButton then
		return false
	end

	state.emojiPickerPressFromButton = false

	local hoveredEmojiIndex = state.getEmojiPickerHoverRect(x, y)
	if hoveredEmojiIndex then
		local alias = emojiAutocompleteAliases[hoveredEmojiIndex]
		if alias then
			state.insertInputTextAtCursor(alias)
		end
		state.closeEmojiPicker()
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	local releasedOnEmojiButton = inputButton
		and state.emojiButtonRect
		and math_isInRect(
			x,
			y,
			state.emojiButtonRect[1],
			state.emojiButtonRect[2],
			state.emojiButtonRect[3],
			state.emojiButtonRect[4]
		)
	local releasedInsidePicker = state.emojiPickerRect
		and math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)

	if releasedOnEmojiButton and not state.emojiPickerOpenBeforePress then
		state.emojiPickerOpenBeforePress = false
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	if releasedInsidePicker then
		state.emojiPickerOpenBeforePress = false
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	state.closeEmojiPicker()
	__spectator_chat_updateTextInputDlist = true
	return true
end

-- scrolls the history view by scrollAmount lines (math.huge: to its oldest/newest line)
function state.scrollHistory(up, scrollAmount)
	if historyMode == "chat" then
		local scrollCount = 0
		local i = currentChatLine
		while i > 0 and i <= #chatLines do
			i = i + (up and -1 or 1)
			if chatLines[i] and not chatLines[i].ignore then
				currentChatLine = i
				scrollCount = scrollCount + 1
				if scrollCount == scrollAmount then
					break
				end
			end
		end
		if currentChatLine < maxLinesScroll then
			currentChatLine = maxLinesScroll
		end
	else
		if up then
			currentConsoleLine = currentConsoleLine - scrollAmount
			if currentConsoleLine < maxLinesScroll then
				currentConsoleLine = maxLinesScroll
				if currentConsoleLine > #consoleLines then
					currentConsoleLine = #consoleLines
				end
			end
		else
			currentConsoleLine = currentConsoleLine + scrollAmount
			if currentConsoleLine > #consoleLines then
				currentConsoleLine = #consoleLines
			end
			currentChatLine = currentChatLine + scrollAmount
			if currentChatLine > #chatLines then
				currentChatLine = #chatLines
			end
		end
	end
end

function widget:MouseWheel(up, value)
	if historyMode and not Spring.IsGUIHidden() then
		local alt, ctrl, meta, shift = Spring.GetModKeyState()
		state.scrollHistory(up, shift and maxLinesScroll or (ctrl and 3 or 1))
		return true
	else
		return false
	end
end

function widget:WorldTooltip(ttType, data1, data2, data3)
	local x, y, _ = spGetMouseState()
	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
	if
		#chatLines > 0
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[4]
		)
	then
		return i18nStrings.scroll
	end
end

function widget:MapDrawCmd(playerID, cmdType, x, y, z, a, b, c)
	-- an ignored player's point is dropped and prints no "added point" line to pair with
	if cmdType == "point" and not (WG.ignoreList and WG.ignoreList.isPlayerIgnored(playerID)) then
		__spectator_chat_lastMapmarkCoords = { x, y, z }
	end
end

function widget:AddConsoleLine(lines, priority)
	if priority and priority == L_DEPRECATED and not isDevSingle then
		return
	end
	lines = lines:match("^%[f=[0-9]+%] (.*)$") or lines
	for line in lines:gmatch("[^\n]+") do
		processAddConsoleLine(spGetGameFrame(), line)
	end
end

-- the spectator chat filter changed (the options, /hidespecchat): the lines already there follow
function widget:SettingChanged(key)
	if key ~= "HideSpecChat" and key ~= "HideSpecChatPlayer" then
		return
	end
	hideSpecChat = (Spring.GetConfigInt("HideSpecChat", 0) == 1)
	hideSpecChatPlayer = (Spring.GetConfigInt("HideSpecChatPlayer", 1) == 1)
	local ignored = WG.ignoredAccounts or {}
	for i = 1, #chatLines do
		local line = chatLines[i]
		local spectatorLine = line.lineType == LineTypes.Spectator
		if not spectatorLine and line.lineType == LineTypes.Mapmark then
			-- spectator map points
			spectatorLine = playernames[line.playerName] and playernames[line.playerName][2] or false
		end
		if spectatorLine then
			if shouldHideSpecMessage() then
				line.ignore = true
			else
				line.ignore = ignored[line.playerName] and true or nil
			end
		end
	end
	state.uiDirty = true
end

function widget:ViewResize()
	vsx, vsy = Spring.GetViewGeometry()
	ui_scale = Spring.GetConfigFloat("ui_scale", 1)
	ui_opacity = Spring.GetConfigFloat("ui_opacity", 0.7)
	state.minimapViewportY = select(4, Spring.GetViewGeometry())

	__spectator_chat_widgetScale = vsy * 0.00075 * ui_scale

	__spectator_chat_UiElement = WG.FlowUI.Draw.Element
	__spectator_chat_UiScroller = WG.FlowUI.Draw.Scroller
	__spectator_chat_UiSelectHighlight = WG.FlowUI.Draw.SelectHighlight
	__spectator_chat_elementCorner = WG.FlowUI.elementCorner
	__spectator_chat_elementPadding = WG.FlowUI.elementPadding
	__spectator_chat_elementMargin = WG.FlowUI.elementMargin
	__spectator_chat_RectRound = WG.FlowUI.Draw.RectRound
	__spectator_chat_charSize = 21 * math.clamp(1 + ((1 - (vsy / 1200)) * 0.5), 1, 1.2) -- increase for small resolutions
	usedFontSize = __spectator_chat_charSize * __spectator_chat_widgetScale * fontsizeMult
	usedConsoleFontSize = usedFontSize * consoleFontSizeMult

	font = WG.fonts.getFont()
	__spectator_chat_font2 = WG.fonts.getFont(2, 1.2, 0.13, 20)
	__spectator_chat_font3 = WG.fonts.getFont(3)

	-- get longest player name and calc its width
	if not font then
		return
	end
	local nameFontSize = usedFontSize * 1.03
	local nameSpaceWidth = __spectator_chat_font2:GetTextWidth(" ") * nameFontSize
	local formerTeamSquareWidth = __spectator_chat_font2:GetTextWidth("■") * nameFontSize
	local nameTagWidth = __spectator_chat_font3:GetTextWidth(getChannelScopeLabel("SPEC")) * usedFontSize * channelTagSize
	local namePrefixWidth = formerTeamSquareWidth + nameSpaceWidth + nameTagWidth + nameSpaceWidth
	maxPlayernameWidth = namePrefixWidth
	for _, playerID in ipairs(playersList) do
		local name = spGetPlayerInfo(playerID, false)
		name = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)) or name
		local nameWidth = namePrefixWidth + __spectator_chat_font2:GetTextWidth(name) * nameFontSize
		if nameWidth > maxPlayernameWidth then
			maxPlayernameWidth = nameWidth
		end
	end
	__spectator_chat_maxTimeWidth = __spectator_chat_font3:GetTextWidth("00:00") * usedFontSize
	lineSpaceWidth = 24 * __spectator_chat_widgetScale
	lineHeight = floor(usedFontSize * lineHeightMult)
	consoleLineHeight = mathFloor(usedConsoleFontSize * lineHeightMult)
	backgroundPadding = __spectator_chat_elementPadding + floor(lineHeight * 0.5)

	local posY2 = 0.94
	if WG.topbar ~= nil then
		__spectator_chat_topbarArea = WG.topbar.GetPosition()
		posY2 = floor(__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin) / vsy
		posX = __spectator_chat_topbarArea[1] / vsx
		scrollingPosY = floor(
			__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
		) / vsy
	end
	__spectator_chat_consolePosY = floor((vsy * posY2) - backgroundPadding - (maxConsoleLines * consoleLineHeight)) / vsy
	posY = floor((__spectator_chat_consolePosY * vsy) - (backgroundPadding * 1.5) - (lineHeight * maxLines)) / vsy

	activationArea = {
		floor(vsx * posX),
		floor(vsy * posY),
		floor(vsx * posX2),
		floor(vsy * posY2),
	}
	__spectator_chat_consoleActivationArea = {
		floor(vsx * posX),
		floor(vsy * __spectator_chat_consolePosY),
		floor(vsx * posX2),
		floor(vsy * posY2),
	}

	local chatPanelWidth = activationArea[3] - activationArea[1]
	local chatTextStartOffset = __spectator_chat_maxTimeWidth + maxPlayernameWidth + lineSpaceWidth
	local chatTextEndMargin = floor(48 * __spectator_chat_widgetScale) -- clear of the history view's scrollbar
	__spectator_chat_lineMaxWidth =
		floor(math.max(120, chatPanelWidth - chatTextStartOffset - chatTextEndMargin - (backgroundPadding * 2)))
	__spectator_chat_consoleLineMaxWidth = floor((activationArea[3] - activationArea[1]) * 0.88)

	state.uiTextLeft, state.uiTextRight = math.huge, 0
	state.uiDirty = true
end

function widget:PlayerChanged(playerID)
	mySpec = spGetSpectatingState()
	__spectator_chat_myTeamID = spGetMyTeamID()
	local allyTeamID = Spring.GetLocalAllyTeamID()
	if __spectator_chat_myAllyTeamID ~= allyTeamID then
		__spectator_chat_myAllyTeamID = allyTeamID
		state.uiDirty = true
	end
	if mySpec and inputMode == "a:" then
		inputMode = "s:"
	end
	local name, _, isSpec, teamID, allyTeamID = spGetPlayerInfo(playerID, false)
	--local historyName = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)) or name
	if not playernames[name] then
		widget:PlayerAdded(playerID)
	else
		playernames[name][1] = allyTeamID
		playernames[name][3] = teamID
		if not isSpec and teamID and teamID ~= Spring.GetGaiaTeamID() then
			playernames[name][5] = { spGetTeamColor(teamID) }
		end
		if isSpec ~= playernames[name][2] then
			playernames[name][2] = isSpec
			if isSpec then
				playernames[name][8] = Spring.GetGameFrame() -- log frame of death
				if (not playernames[name][5]) and teamID and teamID ~= Spring.GetGaiaTeamID() then
					playernames[name][5] = { spGetTeamColor(teamID) }
				end
			end
		end
	end
end

function widget:PlayerAdded(playerID)
	local name, _, isSpec, teamID, allyTeamID = spGetPlayerInfo(playerID, false)
	local historyName = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID))
		or name
	local teamColor = nil
	if teamID and teamID ~= Spring.GetGaiaTeamID() then
		local _, leader = spGetTeamInfo(teamID, false)
		if (not isSpec) or leader == playerID then
			teamColor = { spGetTeamColor(teamID) }
		end
	end
	playernames[name] = {
		allyTeamID,
		isSpec,
		teamID,
		playerID,
		teamColor,
		teamColor and ColorIsDark(teamColor[1], teamColor[2], teamColor[3]) or false,
		historyName,
	}
	autocompletePlayernames[#autocompletePlayernames + 1] = name
	if historyName ~= name then
		autocompletePlayernames[#autocompletePlayernames + 1] = historyName
	end
end

local function clearconsoleCmd(_, _, params)
	for index = #orgLines, 1, -1 do orgLines[index] = nil end
	for index = #chatLines, 1, -1 do chatLines[index] = nil end
	for index = #consoleLines, 1, -1 do consoleLines[index] = nil end
	state.orgLineOffset = 0
	state.scouterWindow.rows, state.scouterWindow.offset, state.scouterWindow.followLatest = {}, 0, true
	currentChatLine = 0
	currentConsoleLine = 0

	state.uiDirty = true
end

local function hidespecchatCmd(_, _, params)
	if params[1] then
		hideSpecChat = (params[1] == "1")
	else
		hideSpecChat = not hideSpecChat
	end
	Spring.SetConfigInt("HideSpecChat", hideSpecChat and 1 or 0)
	if hideSpecChat then
		spEcho("Hiding all spectator chat")
	else
		spEcho("Showing all spectator chat again")
	end
end

local function hidespecchatplayerCmd(_, _, params)
	if params[1] then
		hideSpecChatPlayer = (params[1] == "1")
	else
		hideSpecChatPlayer = not hideSpecChatPlayer
	end
	Spring.SetConfigInt("HideSpecChatPlayer", hideSpecChatPlayer and 1 or 0)
	if hideSpecChat then
		spEcho("Hiding all spectator chat when player")
	else
		spEcho("Showing all spectator chat when player again")
	end
end

local function preventhistorymodeCmd(_, _, params)
	showHistoryWhenCtrlShift = not showHistoryWhenCtrlShift
	enableShortcutClick = not enableShortcutClick
	if not showHistoryWhenCtrlShift then
		spEcho("Preventing toggling historymode via CTRL+SHIFT")
	else
		spEcho("Enabled toggling historymode via CTRL+SHIFT")
	end
end

function widget:Initialize()
	gameOver = Spring.IsGameOver()
	Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!

	-- Ensure ColorString and ColorIsDark are initialized
	if not ColorString and BAR.Utilities and BAR.Utilities.Color then
		ColorString = BAR.Utilities.Color.ToString
		ColorIsDark = BAR.Utilities.Color.ColorIsDark
	end

	if WG.ignoredAccounts then
		ignoredAccounts = table.copy(WG.ignoredAccounts)
	end

	-- Initialize team data
	local gaiaTeamID = Spring.GetGaiaTeamID()
	local teams = Spring.GetTeamList()
	for i = 1, #teams do
		local teamID = teams[i]
		local r, g, b = spGetTeamColor(teamID)
		local _, playerID, _, isAiTeam, _, allyTeamID = spGetTeamInfo(teamID, false)
		teamColorKeys[teamID] = r .. "_" .. g .. "_" .. b
		local aiName
		if isAiTeam then
			aiName = getAIName(teamID)
			playernames[aiName] = { allyTeamID, false, teamID, playerID, { r, g, b }, ColorIsDark(r, g, b), aiName }
		end
		if teamID == gaiaTeamID then
			teamNames[teamID] = "Gaia"
		else
			if isAiTeam then
				teamNames[teamID] = aiName
			else
				local name, _, spec, _ = spGetPlayerInfo(playerID, false)
				name = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID))
					or name
				if not spec then
					teamNames[teamID] = name
				end
			end
		end
	end

	widget:ViewResize()
	widget:PlayerChanged(Spring.GetLocalPlayerID())

	Spring.SendCommands("console 0")

	WG.chat = {}
	WG.chat.isInputActive = function()
		return showTextInput
	end
	WG.chat.isMapDrawActive = function()
		return state.mapDrawActive
	end
	WG.chat.startMapmarkInput = function(x, y, z, triggerKey, triggerScanCode)
		return state.startMapmarkInput(x, y, z, triggerKey, triggerScanCode)
	end
	WG.chat.getInputButton = function()
		return inputButton
	end
	WG.chat.setHide = function(value)
		hide = value
	end
	WG.chat.getHide = function()
		return hide
	end
	WG.chat.setChatInputHistory = function(value)
		showHistoryWhenChatInput = value
	end
	WG.chat.getChatInputHistory = function()
		return showHistoryWhenChatInput
	end
	WG.chat.setInputButton = function(value)
		inputButton = value
	end
	WG.chat.getHandleInput = function()
		return handleTextInput
	end
	WG.chat.setHandleInput = function(value)
		handleTextInput = value
		if not handleTextInput then
			cancelChatInput()
		end
		if not state.mapmarkTriggerDown and not state.mapmarkTextInputPending then
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end
	end
	WG.chat.getChatVolume = function()
		return sndChatFileVolume
	end
	WG.chat.setChatVolume = function(value)
		sndChatFileVolume = value
	end
	WG.chat.getBackgroundOpacity = function()
		return backgroundOpacity
	end
	WG.chat.setBackgroundOpacity = function(value)
		backgroundOpacity = value
		state.uiDirty = true
	end
	WG.chat.getMaxLines = function()
		return maxLines
	end
	WG.chat.setMaxLines = function(value)
		maxLines = value
		widget:ViewResize()
	end
	WG.chat.getMaxConsoleLines = function()
		return maxConsoleLines
	end
	WG.chat.setMaxConsoleLines = function(value)
		maxConsoleLines = value
		widget:ViewResize()
	end
	WG.chat.getFontsize = function()
		return fontsizeMult
	end
	WG.chat.setFontsize = function(value)
		fontsizeMult = value
		widget:ViewResize()
	end
	WG.chat.addChatLine = function(
		gameFrame,
		lineType,
		name,
		nameText,
		text,
		orgLineID,
		ignore,
		chatLineID,
		channelScope
	)
		addChatLine(gameFrame, lineType, name, nameText, text, orgLineID, ignore, chatLineID, true, channelScope)
	end
	WG.chat.addChatProcessor = function(id, func)
		if type(func) == "function" then
			chatProcessors[id] = func
		end
	end
	WG.chat.removeChatProcessor = function(id)
		chatProcessors[id] = nil
	end

	for orgLineID, params in ipairs(orgLines) do
		processAddConsoleLine(params[1], params[2], orgLineID)
	end

	widget._handler:AddAction("drawlabel", state.handleMapmarkAction, nil, "p")
	widget._handler:AddAction("drawinmap", state.handleMapDrawAction, nil, "pRr")
	widget._handler:AddAction("clearconsole", clearconsoleCmd, nil, "t")
	widget._handler:AddAction("hidespecchat", hidespecchatCmd, nil, "t")
	widget._handler:AddAction("hidespecchatplayer", hidespecchatplayerCmd, nil, "t")
	widget._handler:AddAction("preventhistorymode", preventhistorymodeCmd, nil, "t")

	for _, playerID in ipairs(playersList) do
		local name, _, isSpec, teamID, allyTeamID = spGetPlayerInfo(playerID, false)
		local historyName = (
			(WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)
		) or name
		local teamColor = nil
		if teamID and teamID ~= Spring.GetGaiaTeamID() then
			local _, leader = spGetTeamInfo(teamID, false)
			if (not isSpec) or leader == playerID then
				teamColor = { spGetTeamColor(teamID) }
			end
		end
		playernames[name] = {
			allyTeamID,
			isSpec,
			teamID,
			playerID,
			teamColor,
			teamColor and ColorIsDark(teamColor[1], teamColor[2], teamColor[3]) or false,
			historyName,
		}
		autocompletePlayernames[#autocompletePlayernames + 1] = name
		if historyName ~= name then
			autocompletePlayernames[#autocompletePlayernames + 1] = historyName
		end
	end
end

function widget:Shutdown()
	glDeleteList(__spectator_chat_textInputDlist)
	glDeleteList(state.uiBlitList)
	glDeleteList(state.uiHistoryList)
	WG.chat = nil
	state.clearChatInputGuishader()
	if WG.guishader then
		WG.guishader.RemoveRect("chat")
		WG.guishader.RemoveRect("chatinputautocomplete")
		WG.guishader.RemoveRect("chatinputinfo")
	end
	if state.uiTex then
		gl.DeleteTexture(state.uiTex)
		state.uiTex = nil
	end

	widget._handler:RemoveAction("drawlabel", "p")
	widget._handler:RemoveAction("drawinmap", "pRr")
	widget._handler:RemoveAction("clearconsole")
	widget._handler:RemoveAction("hidespecchat")
	widget._handler:RemoveAction("hidespecchatplayer")
	widget._handler:RemoveAction("preventhistorymode")
end

function widget:GameOver()
	gameOver = true
end

local function escapePackedField(str)
	return (tostring(str):gsub("%%", "%%25"):gsub("|", "%%7C"):gsub(";", "%%3B"):gsub("\n", "%%0A"))
end

local function unescapePackedField(str)
	if not str or str == "" then
		return ""
	end
	return (str:gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16))
	end))
end

local function packOrgLines(lines, limit)
	if not lines or #lines == 0 then
		return nil
	end

	local packed = {}
	for i = math.max(1, #lines - limit + 1), #lines do
		local entry = lines[i]
		if type(entry) == "table" and type(entry[1]) == "number" and type(entry[2]) == "string" then
			packed[#packed + 1] = string.format("%d|%s", entry[1], escapePackedField(entry[2]))
		end
	end

	if #packed == 0 then
		return nil
	end

	return table.concat(packed, ";")
end

local function unpackOrgLines(packed)
	if type(packed) ~= "string" or packed == "" then
		return nil
	end

	local lines = {}
	for record in string.gmatch(packed, "([^;]+)") do
		local frameStr, packedText = string.match(record, "^([^|]+)|(.+)$")
		local frame = tonumber(frameStr)
		if frame and packedText then
			lines[#lines + 1] = { frame, unescapePackedField(packedText) }
		end
	end

	return lines
end

function widget:GetConfigData(data)
	local inputHistoryLimited = {}
	for k, v in ipairs(inputHistory) do
		if k >= (#inputHistory - 50) then
			inputHistoryLimited[#inputHistoryLimited + 1] = v
		end
	end


	return {
		gameFrame = Spring.GetGameFrame(),
		gameID = Game.gameID and Game.gameID or Spring.GetGameRulesParam("GameID"),
		orgLinesPacked = gameOver and nil or packOrgLines(orgLines, orgLineCleanupTarget),
		orgLinesPackedFormat = 1,
		inputHistory = inputHistoryLimited,
		maxLines = maxLines,
		maxConsoleLines = maxConsoleLines,
		fontsizeMult = fontsizeMult,
		chatBackgroundOpacity = backgroundOpacity,
		sndChatFileVolume = sndChatFileVolume,
		shutdownTime = os.clock(),
		handleTextInput = handleTextInput,
		inputButton = inputButton,
		hide = hide,
		showHistoryWhenChatInput = showHistoryWhenChatInput,
		showHistoryWhenCtrlShift = showHistoryWhenCtrlShift,
		enableShortcutClick = enableShortcutClick,
		soundErrors = soundErrors,
		playernames = playernames,
		version = 1,
	}
end

function widget:SetConfigData(data)
	local loadedOrgLines = unpackOrgLines(data.orgLinesPacked) or data.orgLines
	if loadedOrgLines ~= nil then
		if
			Spring.GetGameFrame() > 0
			or (data.gameID and data.gameID == (Game.gameID and Game.gameID or Spring.GetGameRulesParam("GameID")))
		then
			if data.playernames then
				playernames = data.playernames
			end
			orgLines, state.orgLines, state.orgLineOffset = loadedOrgLines, loadedOrgLines, 0
			if data.soundErrors then
				soundErrors = data.soundErrors
			end
		elseif data.gameID then
			prevGameID = data.gameID
			prevOrgLines = loadedOrgLines
		end
	end
	if data.inputHistory ~= nil then
		inputHistory = data.inputHistory
		__spectator_chat_inputHistoryCurrent = #inputHistory
	end
	if data.sndChatFileVolume ~= nil then
		sndChatFileVolume = data.sndChatFileVolume
	end
	if data.showHistoryWhenCtrlShift ~= nil then
		showHistoryWhenCtrlShift = data.showHistoryWhenCtrlShift
	end
	if data.enableShortcutClick ~= nil then
		enableShortcutClick = data.enableShortcutClick
	end
	if data.chatBackgroundOpacity ~= nil then
		backgroundOpacity = data.chatBackgroundOpacity
	end
	if data.hide ~= nil then
		hide = data.hide
	end
	if data.showHistoryWhenChatInput ~= nil then
		showHistoryWhenChatInput = data.showHistoryWhenChatInput
	end
	if data.maxLines ~= nil then
		maxLines = data.maxLines
	end
	if data.maxConsoleLines ~= nil then
		maxConsoleLines = data.maxConsoleLines
	end
	if data.fontsizeMult ~= nil then
		fontsizeMult = data.fontsizeMult
	end
	if data.inputButton ~= nil then
		inputButton = data.inputButton
	end
	if data.version ~= nil then
		if data.handleTextInput ~= nil then
			handleTextInput = data.handleTextInput
		end
	end
end

-- Appended inside the native chat factory to retain its parser, input and history.
state.scouterWindow = {
	x = 0.3, y = 0.85, widthUnits = 440, heightUnits = 180, fontSize = 10, bold = true, transparency = 0.2,
	offset = 0, followLatest = true, rows = {}, console = false, showTimestamps = true, nameMode = "Full",
	nativePress = widget.MousePress, nativeMove = widget.MouseMove, nativeRelease = widget.MouseRelease,
	nativeGetConfig = widget.GetConfigData, nativeSetConfig = widget.SetConfigData,
	nativeKeyPress = widget.KeyPress,
}

function state.scouterUiText(value, x, y, size, options)
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(value, x, y, size, options)
	font:End()
	font:SetTextColor(1, 1, 1, 1)
end

function state.scouterName(item)
	local name = item.playerNameText or item.playerName or ""
	if name == "" then return end
	local mode = state.scouterWindow.nameMode
	if mode == "Color" then
		return ChatEmoji.GetLeadingColorPrefix(item.playerFormerTeamSquare or name) .. "■"
	elseif mode == "Short" then
		name = ChatEmoji.GetLeadingColorPrefix(name) .. utf8.sub(stripColorCodes(name), 1, 10)
	end
	if item.playerNameTag then name = name .. " " .. item.playerNameTag end
	if item.channelTag then name = name .. " " .. item.channelTag end
	return name .. ": "
end

function state.scouterLayout(hitTestOnly)
	local window = state.scouterWindow
	local width, height = Spring.GetViewGeometry()
	window.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 460, height / 210)
	window.width = math.min(width, math.max(320 * window.scale, window.widthUnits * window.scale))
	window.height = math.min(height, math.max(100 * window.scale, window.heightUnits * window.scale))
	local size = S.manualFontSizes.chat or S.scaledFontSize(window.width / window.scale, window.height / window.scale, 440, 180, 10)
	if window.fontSize ~= size then
		window.fontSize, state.uiDirty, __spectator_chat_updateTextInputDlist = size, true, true
	end
	window.left = math.max(0, math.min(window.x * width, width - window.width))
	window.top = math.max(window.height, math.min(window.y * height, height))
	window.right, window.bottom = window.left + window.width, window.top - window.height
	window.toolbarScale = S.toolbarScale(window.scale, size, 10, window.width, 320)
	window.headerHeight = 24 * window.toolbarScale
	local visibleBottom = window.hideBody and window.top - window.headerHeight or window.bottom
	if window.adjusting then visibleBottom = math.min(visibleBottom, window.top - 100 * window.toolbarScale) end
	local dx, dy = S.minimapOffset(window.left, visibleBottom, window.right, window.top, width, height)
	if not dx then return false end
	window.left, window.right = window.left + dx, window.right + dx
	window.top, window.bottom = window.top + dy, window.bottom + dy
	if window.lastLeft ~= window.left or window.lastTop ~= window.top or window.lastWidth ~= window.width or window.lastHeight ~= window.height then
		__spectator_chat_updateTextInputDlist, state.uiDirty = true, true
		window.lastLeft, window.lastTop, window.lastWidth, window.lastHeight = window.left, window.top, window.width, window.height
	end
	window.fadeLeft = window.left + 126 * window.toolbarScale
	window.fadeRight = window.fadeLeft + 80 * window.toolbarScale
	window.controlsTop, window.controlsBottom = window.top - window.headerHeight, window.top - window.headerHeight - 76 * window.toolbarScale
	window.fadeY = window.controlsTop - 13 * window.toolbarScale

	if hitTestOnly then return true end
	local face = window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	local selectedFont = WG.fonts.getFont(face, 1, 0.2, 2)
	if font ~= selectedFont then font = selectedFont; state.uiDirty = true; __spectator_chat_updateTextInputDlist = true end
	local inputHeight = math.floor(math.floor(window.fontSize * window.scale) * 2.3)
	window.inputReserve = showTextInput and inputHeight + 8 * window.scale or 0
	activationArea[1], activationArea[2] = window.left + 4 * window.scale, window.bottom + 4 * window.scale + inputHeight + __spectator_chat_elementMargin
	activationArea[3], activationArea[4] = window.right - 4 * window.scale, window.top

	window.textInset = window.showTimestamps
		and math.max(53, font:GetTextWidth("00:00") * (window.fontSize - 1) + 14) or 8
	window.lineHeight = window.fontSize + 4
	window.visibleRows = math.max(1, math.floor((window.height - window.headerHeight - 6 * window.scale - window.inputReserve) / (window.lineHeight * window.scale)))
	local source = window.console and consoleLines or chatLines
	if state.uiDirty or window.source ~= source or window.count ~= #source or window.lastScale ~= window.scale then
		local messages = {}
		for _, item in ipairs(source) do
			if not item.ignore then
				local message = messages[#messages]
				if item.gameFrame or not message or message.id ~= item.orgLineID then
					message = { frame = item.gameFrame or 0, id = item.orgLineID, item = item,
						name = state.scouterName(item), text = "\255\235\235\235" .. item.text }
					messages[#messages + 1] = message
				else message.text = message.text .. " " .. item.text end
			end
		end
		local rows = {}
		for index = 1, #messages do
			local message = messages[index]
			local availableWidth = window.width - (window.textInset + 17) * window.scale
			local nameSize = window.nameMode == "Color" and window.fontSize or window.fontSize - 1
			local nameLines = message.name and ChatEmoji.WordWrapRichText({ message.name }, availableWidth, nameSize * window.scale, font) or {}
			for line = 1, #nameLines - 1 do
				rows[#rows + 1] = { text = "", name = nameLines[line], nameSize = nameSize, frame = line == 1 and message.frame, item = message.item, part = line }
			end
			local name = nameLines[#nameLines]
			local nameWidth = name and ChatEmoji.GetRichTextWidth(name .. " ", nameSize * window.scale, font) or 0
			local wrapped = ChatEmoji.WordWrapRichText({ message.text }, availableWidth, window.fontSize * window.scale, font, nameWidth)
			for line, text in ipairs(wrapped) do
				rows[#rows + 1] = { text = text, name = line == 1 and name, nameSize = nameSize, nameWidth = line == 1 and nameWidth or 0,
					frame = line == 1 and #nameLines <= 1 and message.frame, item = message.item, part = line + math.max(0, #nameLines - 1) }
			end
		end
		if not window.followLatest and window.source == source then
			local previousRow = window.rows[window.offset + 1]
			local anchor = previousRow and previousRow.item
			if anchor then
				window.offset = 0
				local part = previousRow.part
				for index, row in ipairs(rows) do
					if row.item == anchor then
						window.offset = index - 1
						if row.part == part then break end
					end
				end
			end
		end
		window.rows, window.source, window.count, window.lastScale = rows, source, #source, window.scale
		state.uiDirty = false
	end
	window.offset = math.max(0, math.min(window.offset, #window.rows - window.visibleRows))
	if window.followLatest then window.offset = math.max(0, #window.rows - window.visibleRows) end
	window.rowTop = window.controlsTop - 3 * window.scale - math.max(0, window.visibleRows - #window.rows) * window.lineHeight * window.scale
	local scroller = WG.FlowUI and WG.FlowUI.Scroller
	if scroller and scroller.new and not window.scroller then
		window.scroller = scroller.new(function()
			return #window.rows * window.lineHeight * window.scale, window.offset * window.lineHeight * window.scale,
				math.max(0, #window.rows - window.visibleRows)
		end)
	end
	if window.scroller then
		window.scroller:setRect(window.right - 13 * window.scale, window.bottom + window.inputReserve + 4 * window.scale,
			window.right - 6 * window.scale, window.controlsTop - window.scale)
	end
	return true
end

function state.scouterDrawAdjust()
	local window = state.scouterWindow
	local scale, draw = window.toolbarScale, WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	if draw and draw.Element then draw.Element(window.left, window.controlsBottom, window.right, window.controlsTop, 1, 1, 1, 1)
	else gl.Color(0.1, 0.12, 0.14, 1); gl.Rect(window.left, window.controlsBottom, window.right, window.controlsTop) end
	gl.Color(1, 1, 1, 1)
	if draw and draw.Button then
		draw.Button(window.left + 210 * scale, window.controlsTop - 49 * scale, window.left + 290 * scale, window.controlsTop - 29 * scale)
		draw.Button(window.left + 8 * scale, window.controlsTop - 49 * scale, window.left + 98 * scale, window.controlsTop - 29 * scale)
		draw.Button(window.left + 110 * scale, window.controlsTop - 49 * scale, window.left + 198 * scale, window.controlsTop - 29 * scale)
	end
	S.drawFontSlider("chat", window.left, window.controlsBottom + 12 * scale, scale, window.fontSize)
	state.scouterUiText((window.showTimestamps and "\255\160\245\170" or "\255\170\170\170") .. "Time Stamps", window.left + 250 * scale, window.controlsTop - 43 * scale, 10 * scale, "oc")
	state.scouterUiText("Opacity", window.left + 88 * scale, window.controlsTop - 17 * scale, 9 * scale, "o")
	state.scouterUiText(window.bold and "Bold On" or "Bold Off", window.left + 154 * scale, window.controlsTop - 43 * scale, 10 * scale, "oc")
	state.scouterUiText("Names: " .. window.nameMode, window.left + 53 * scale, window.controlsTop - 43 * scale, 10 * scale, "oc")
	gl.Color(0.4, 0.42, 0.44, 1)
	gl.Rect(window.fadeLeft, window.fadeY - scale, window.fadeRight, window.fadeY + scale)
	local knob = window.fadeLeft + (window.fadeRight - window.fadeLeft) * (1 - window.transparency)
	gl.Color(0.8, 0.82, 0.84, 1)
	gl.Rect(knob - 2 * scale, window.fadeY - 4 * scale, knob + 2 * scale, window.fadeY + 4 * scale)
	gl.Color(1, 1, 1, 1)
end

function state.scouterDrawVisibility()
	local window = state.scouterWindow
	local scale, draw = window.toolbarScale, WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	if draw and draw.Button then draw.Button(window.right - 134 * scale, window.top - 22 * scale, window.right - 86 * scale, window.top - 2 * scale)
	else gl.Color(0.2, 0.23, 0.25, 0.9); gl.Rect(window.right - 134 * scale, window.top - 22 * scale, window.right - 86 * scale, window.top - 2 * scale) end
	gl.Color(1, 1, 1, 1)
	state.scouterUiText(window.hideBody and "Show" or "Hide", window.right - 110 * scale, window.top - 17 * scale, S.headerTextSize(scale, 10) * scale, "oc")
end

function widget:IsAbove(x, y)
	if Spring.IsGUIHidden() then return false end
	if not state.scouterLayout(true) then return false end
	local window = state.scouterWindow
	if window.adjusting and x >= window.left and x <= window.right and y >= window.controlsBottom and y <= window.controlsTop then return true end
	return x >= window.left and x <= window.right and y >= (window.hideBody and window.top - window.headerHeight or window.bottom) and y <= window.top
end

function widget:GetTooltip(x, y)
	if not self:IsAbove(x, y) then return "" end
	local window = state.scouterWindow
	if not window.hideBody and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize chat" end
	if window.adjusting and y <= window.controlsTop and y >= window.controlsBottom then
		if y < window.controlsTop - 26 * window.toolbarScale and x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
			return "Timestamps: " .. (window.showTimestamps and "On" or "Off") .. ". Click to toggle."
		end
		if y < window.controlsTop - 26 * window.toolbarScale and x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then return "Switch between regular and bold chat fonts" end
		if y < window.controlsTop - 26 * window.toolbarScale then return "Sender names: Full, Short (10 characters), or Color (colored square). Click to cycle." end
		if x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then return "Chat opacity: " .. math.floor((1 - window.transparency) * 100 + 0.5) .. "%" end
		return "Chat UI adjustments"
	end
	if y >= window.top - window.headerHeight then
		if x >= window.right - 134 * window.toolbarScale and x <= window.right - 86 * window.toolbarScale then return window.hideBody and "Show chat" or "Hide chat" end
		if x >= window.right - 76 * window.toolbarScale and x <= window.right - 2 * window.toolbarScale then return window.adjusting and "Close UI adjustments" or "Adjust chat opacity and timestamps" end
		if x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then return "Switch between chat messages and console output" end
		return "Drag to move chat"
	end
	return "Scroll for chat history"
end

function state.scouterPaintRows(window, usedFont, scale)
	for row = 1, window.visibleRows do
		local item = window.rows[window.offset + row]
		if item then
			local y = window.rowTop - (window.fontSize + (row - 1) * window.lineHeight) * scale
			if window.showTimestamps and item.frame then
				local seconds = math.floor(item.frame / Game.gameSpeed)
				state.scouterUiText(string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60),
					window.left + 8 * scale, y, (window.fontSize - 1) * scale, "o")
			end
		end
	end
	for row = 1, window.visibleRows do
		local item = window.rows[window.offset + row]
		if item then
			local y = window.rowTop - (window.fontSize + (row - 1) * window.lineHeight) * scale
			if item.name then
				ChatEmoji.DrawRichText(usedFont, item.name, window.left + window.textInset * scale,
					y, item.nameSize * scale, "o", { 0, 0, 0, 1 })
			end
			ChatEmoji.DrawRichText(usedFont, item.text, window.left + window.textInset * scale + (item.nameWidth or 0), y,
				window.fontSize * scale, "o", { 0, 0, 0, 1 })
		end
	end
end

function widget:DrawScreen()
	if Spring.IsGUIHidden() or __spectator_chat_chobbyInterface then return end
	if not state.scouterLayout() then return end
	local window = state.scouterWindow
	local visibleBottom = window.hideBody and window.top - window.headerHeight or window.bottom
	if window.adjusting then visibleBottom = math.min(visibleBottom, window.controlsBottom) end
	S.recordWindow(self, window.left, visibleBottom, window.right, window.top)
	local toolbarScale = window.toolbarScale
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	if not window.hideBody then S.drawPanelBackground(window.left, window.bottom, window.right, window.top, 1 - window.transparency) end
	S.drawPanelBackground(window.left, window.top - window.headerHeight, window.right, window.top, 1 - window.transparency, true)
	gl.Color(1, 1, 1, 1)
	if draw and draw.Button then
		draw.Button(window.right - 76 * toolbarScale, window.top - 22 * toolbarScale, window.right - 2 * toolbarScale, window.top - 2 * toolbarScale)
		draw.Button(window.right - 220 * toolbarScale, window.top - 22 * toolbarScale, window.right - 144 * toolbarScale, window.top - 2 * toolbarScale)
	else
		gl.Color(0.2, 0.23, 0.25, 0.9)
		gl.Rect(window.right - 76 * toolbarScale, window.top - 22 * toolbarScale, window.right - 2 * toolbarScale, window.top - 2 * toolbarScale)
		gl.Rect(window.right - 220 * toolbarScale, window.top - 22 * toolbarScale, window.right - 144 * toolbarScale, window.top - 2 * toolbarScale)
	end
	gl.Color(1, 1, 1, 1)
	state.scouterUiText("Chat", window.left + 8 * toolbarScale, window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 12) * toolbarScale, "o")
	state.scouterUiText("Adjust UI", window.right - 39 * toolbarScale, window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
	state.scouterUiText(window.console and "Console" or "Messages", window.right - 182 * toolbarScale, window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
	state.scouterDrawVisibility()
	local scale = window.scale
	if not window.hideBody then
	S.cachedPaint(self.paintCache, "chatRows", state.scouterPaintRows, window, font, scale,
		window.rows, window.visibleRows, window.offset, window.rowTop, window.left, window.fontSize,
		window.lineHeight, window.textInset, window.showTimestamps)
	if window.scroller then
		local x, y = Spring.GetMouseState()
		window.scroller:draw(window.scroller:isOverThumb(x, y))
	end
	gl.Color(0.7, 0.72, 0.75, 0.85)
	S.drawCornerGrips(window.left, window.bottom, window.right, scale)
	gl.Color(1, 1, 1, 1)
	historyMode = false
	showHistoryWhenChatInput, showHistoryWhenCtrlShift = false, false
	state.uiDirty = false
	drawTextInput()
	end
	state.uiDirty = false
	if window.adjusting then state.scouterDrawAdjust() end
	font:SetTextColor(1, 1, 1, 1)
end

function widget:MousePress(x, y, button)
	local window = state.scouterWindow
	local overWindow = self:IsAbove(x, y)
	if (overWindow or showTextInput or state.mapDrawActive) and not state.scouterLayout() then return false end
	if button == 1 and overWindow and y >= window.top - window.headerHeight then
		if x >= window.right - 134 * window.toolbarScale and x <= window.right - 86 * window.toolbarScale then
			window.hideBody = not window.hideBody
			window.adjusting, window.fadeDragging = false, nil
			if window.hideBody and showTextInput then window.pendingDraft = inputText; cancelChatInput() end
			return true
		elseif x >= window.right - 76 * window.toolbarScale and x <= window.right - 2 * window.toolbarScale then
			window.adjusting, window.fadeDragging = not window.adjusting, nil
			return true
		end
	end
	if button == 1 and window.adjusting and overWindow and y >= window.controlsBottom and y <= window.controlsTop then
		if y < window.controlsTop - 26 * window.toolbarScale then
			if x >= window.left + 8 * window.toolbarScale and x <= window.left + 98 * window.toolbarScale then
				window.nameMode = window.nameMode == "Full" and "Short" or window.nameMode == "Short" and "Color" or "Full"
				state.uiDirty = true; state.scouterLayout()
			elseif x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then
				window.bold = not window.bold
				state.uiDirty = true; state.scouterLayout()
			elseif x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
				window.showTimestamps = not window.showTimestamps
				state.uiDirty = true; state.scouterLayout()
			end
		elseif x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then
			window.fadeDragging = true
			window.transparency = 1 - math.max(0, math.min(1, (x - window.fadeLeft) / (window.fadeRight - window.fadeLeft)))
			__spectator_chat_updateTextInputDlist = true
		end
		return true
	end
	if button == 1 and not window.hideBody and overWindow and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
		local width, height = Spring.GetViewGeometry()
		window.x, window.y = window.left / width, window.top / height
		window.resize = S.beginCornerResize(x, y, window.left, window.bottom, window.right, window.scale, width, window.height / window.scale)
		return true
	end
	-- Native input buttons, emoji picker and map-label interactions retain priority.
	if showTextInput or state.mapDrawActive then
		if window.nativePress(self, x, y, button) then return true end
	end
	if not overWindow then return false end
	if button ~= 1 then return true end
	if y >= window.top - window.headerHeight then
		if x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then
			window.console, window.source, window.offset, window.followLatest = not window.console, nil, 0, true
		else window.dragX, window.dragY = x - window.left, y - window.top end
	elseif window.scroller and x >= window.scroller.px and x <= window.scroller.sx
		and y >= window.scroller.py and y <= window.scroller.sy then
		local offset = window.scroller:press(y)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	else
		local row = math.floor((window.rowTop - y) / (window.lineHeight * window.scale)) + 1
		local item = window.rows[window.offset + row]
		if item and item.item.coords then Spring.SetCameraTarget(unpack(item.item.coords)) end
		if item and item.item.selectUnits then Spring.SelectUnitArray(item.item.selectUnits) end
	end
	return true
end

function widget:MouseMove(x, y, ...)
	local window = state.scouterWindow
	if window.fadeDragging then
		window.transparency = 1 - math.max(0, math.min(1, (x - window.fadeLeft) / (window.fadeRight - window.fadeLeft)))
		__spectator_chat_updateTextInputDlist = true
	elseif window.resize then
		local width = Spring.GetViewGeometry()
		window.widthUnits, window.heightUnits = S.cornerResize(window.resize, x, y, 320, 100, 440, 180, 10)
		window.x = S.cornerAnchor(window.resize, window.widthUnits, width)
		state.scouterLayout()
	elseif window.dragX then
		local width, height = Spring.GetViewGeometry()
		window.x, window.y = S.snapWindow(self, x - window.dragX, y - window.dragY, width, height)
	elseif window.scroller and window.scroller:isDragging() then
		local offset = window.scroller:drag(y, true)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	else return window.nativeMove(self, x, y, ...) end
end

function widget:MouseRelease(...)
	local window = state.scouterWindow
	window.dragX, window.dragY = nil, nil
	window.fadeDragging = nil
	window.resize = nil
	if window.scroller then window.scroller:drag(0, false) end
	return window.nativeRelease(self, ...)
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) then return false end
	local window = state.scouterWindow
	if window.hideBody or window.adjusting and y >= window.controlsBottom then return true end
	state.scouterLayout()
	window.offset = math.max(0, math.min(window.offset + (up and -1 or 1), #window.rows - window.visibleRows))
	window.followLatest = window.offset >= #window.rows - window.visibleRows
	return true
end

function widget:KeyPress(key, ...)
	local window = state.scouterWindow
	if key == 13 or key == 271 then window.hideBody = false end
	local handled = window.nativeKeyPress(self, key, ...)
	if (key == 13 or key == 271) and showTextInput and window.pendingDraft then
		local draft = window.pendingDraft; window.pendingDraft = nil
		state.insertInputTextAtCursor(draft)
	end
	return handled
end

function widget:GetConfigData()
	local config = state.scouterWindow.nativeGetConfig(self)
	config.scouterWindow = { x = state.scouterWindow.x, y = state.scouterWindow.y,
		width = state.scouterWindow.widthUnits, height = state.scouterWindow.heightUnits,
		transparency = state.scouterWindow.transparency, showTimestamps = state.scouterWindow.showTimestamps, hideBody = state.scouterWindow.hideBody,
		nameMode = state.scouterWindow.nameMode, bold = state.scouterWindow.bold }
	return config
end

function widget:SetConfigData(config)
	state.scouterWindow.nativeSetConfig(self, config)
	if type(config.scouterWindow) == "table" then
		state.scouterWindow.bold = config.scouterWindow.bold ~= false
		state.scouterWindow.x = tonumber(config.scouterWindow.x) or 0.3
		state.scouterWindow.y = tonumber(config.scouterWindow.y) or 0.85
		state.scouterWindow.widthUnits = tonumber(config.scouterWindow.width) or 440
		state.scouterWindow.heightUnits = tonumber(config.scouterWindow.height) or 180
		state.scouterWindow.transparency = math.max(0, math.min(1, tonumber(config.scouterWindow.transparency) or 0.2))
		state.scouterWindow.showTimestamps = config.scouterWindow.showTimestamps ~= false
		state.scouterWindow.hideBody = config.scouterWindow.hideBody == true
		state.scouterWindow.nameMode = config.scouterWindow.nameMode == "Short" and "Short" or config.scouterWindow.nameMode == "Color" and "Color" or "Full"
		state.uiDirty = true
	end
end

return widget
end

S.factories.indicators = function(widget)
local commanderDefs, rect = {}, {}
local allied, enemy, wind, rotation, elapsed, viewedAlly = 0, 0, 0, 0, 1, nil
local tidalText

local function layout()
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot and hud.GetHeaderSlot("indicators")
	if not slot then return end
	rect[1], rect[2], rect[3], rect[4], rect[5] = slot[2], slot[3], slot[4], slot[1], slot[5]
	rect.commanderLeft, rect.tidalLeft = slot.commanderLeft or slot[2] + 70 * slot[5], slot.tidalLeft
	return rect
end

function widget:Initialize()
	S.tidalOutput = S.mapTidalOutput(Spring, BAR.Lava and BAR.Lava.isLavaMap)
	tidalText = S.tidalOutput and tostring(S.tidalOutput)
	for id, definition in pairs(UnitDefs) do
		local params = definition.customParams or {}
		if params.iscommander or params.isscavcommander then commanderDefs[#commanderDefs + 1] = id end
	end
	WG.scouterIndicators = { GetPosition = layout }
end

function widget:Update(dt)
	wind = select(4, Spring.GetWind()) or 0
	rotation = (rotation + dt * wind * 4) % 360
	elapsed = elapsed + dt
	local getAlly = Spring.GetLocalAllyTeamID or Spring.GetMyAllyTeamID
	local ally = getAlly()
	if elapsed < 1 and viewedAlly == ally then return end
	elapsed, viewedAlly, allied, enemy = 0, ally, 0, 0
	for _, team in ipairs(Spring.GetTeamList()) do
		if team ~= Spring.GetGaiaTeamID() then
			local _, _, _, _, _, teamAlly = Spring.GetTeamInfo(team, false)
			for _, definition in ipairs(commanderDefs) do
				local count = Spring.GetTeamUnitDefCount(team, definition) or 0
				if teamAlly == ally then allied = allied + count else enemy = enemy + count end
			end
		end
	end
end

function widget:IsAbove(x, y)
	local area = layout()
	return area and y >= area[2] and y <= area[4]
		and ((x >= area[1] and x <= area[1] + 66 * area[5]) or (x >= (area.tidalLeft or area.commanderLeft) and x <= area[3]))
end

function widget:MousePress(x, y)
	return self:IsAbove(x, y)
end

function widget:GetTooltip(x, y)
	local area = layout()
	if not area or not self:IsAbove(x, y) then return "" end
	if x < area[1] + 66 * area[5] then
		return string.format("Wind: %.1f\nMinimum: %.1f   Maximum: %.1f", wind, Game.windMin or 0, Game.windMax or 0)
	end
	if area.tidalLeft and x < area.commanderLeft then
		return BAR.I18N("ui.topbar.tidalspeedTooltip", { default = "Tidal (water) speed on this map (always constant)" })
	end
	return "Commanders\nGreen: " .. allied .. " on the viewed team\nRed: " .. enemy .. " on opposing teams"
end

function widget:DrawScreen()
	local area = layout()
	if not area then return end
	local x, b, r, t, scale = unpack(area)
	local mid = (b + t) / 2
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	gl.PushMatrix()
	gl.Translate(x + 13 * scale, mid, 0)
	gl.Rotate(rotation, 0, 0, 1)
	gl.Texture(":n:LuaUI/Images/wind-blades.png")
	gl.TexRect(-11 * scale, -11 * scale, 11 * scale, 11 * scale)
	gl.PopMatrix()
	if area.tidalLeft then
		gl.Texture(":n:LuaUI/Images/tidal-waves.png")
		gl.TexRect(area.tidalLeft, mid - 7 * scale, area.tidalLeft + 14 * scale, mid + 7 * scale)
	end
	gl.Texture(":n:Icons/corcom.png")
	gl.TexRect(area.commanderLeft + 2 * scale, mid - 9 * scale, area.commanderLeft + 20 * scale, mid + 9 * scale)
	gl.Texture(false)
	local font = WG.fonts.getFont(2, 1, 0.2, 2)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(string.format("%.1f", wind), x + 40 * scale, mid - 4 * scale, 13 * scale, "oc")
	font:Print(tostring(Game.windMin or 0), x + 64 * scale, t - 9 * scale, 8 * scale, "or")
	font:Print(tostring(Game.windMax or 0), x + 64 * scale, b + 3 * scale, 8 * scale, "or")
	if area.tidalLeft then
		font:Print(tidalText, area.tidalLeft + 27 * scale, mid - 4 * scale, 12 * scale, "oc")
	end
	font:Print("\255\90\255\90" .. allied, area.commanderLeft + 24 * scale, mid + scale, 9 * scale, "o")
	font:Print("\255\255\100\100" .. enemy, area.commanderLeft + 24 * scale, b + 2 * scale, 9 * scale, "o")
	font:End()
	font:SetTextColor(1, 1, 1, 1)
	gl.Color(1, 1, 1, 1)
end

end

S.playerModel = (function()
local model = {}
model.armyDomains = { "Land", "Sea", "Air" }
model.energyCategories = { "Solar", "Adv Solar", "Fusion", "Adv Fusion", "Tidal", "Wind", "Other" }

function model.definitions(unitDefs, armyDefinitions, classes)
	local definitions = {}
	for id, definition in pairs(unitDefs) do
		local name = (definition.name or ""):lower()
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
			group = (definition.customParams or {}).unitgroup, decoration = (definition.customParams or {}).decoration,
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
			if definition and not definition.decoration then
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

function model.teamArmies(api, definitions)
	local spectator, full = api.GetSpectatingState()
	if not (spectator and full) then return {} end
	local sides = {}
	for _, team in ipairs(api.GetTeamList()) do
		if team ~= api.GetGaiaTeamID() then
			local _, _, _, _, _, ally = api.GetTeamInfo(team, false)
			local side = sides[ally]
			if not side then
				side = { ally = ally, teamID = team, army = {}, armyValue = 0 }
				for _, domain in ipairs(model.armyDomains) do side.army[domain] = { count = 0, value = 0, share = 0 } end
				sides[ally] = side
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

local armyStyles = {
	Land = { color = { 0.5, 0.8, 0.35, 1 }, icon = "icons/vehicle.png" },
	Sea = { color = { 0.25, 0.65, 1, 1 }, icon = "icons/ship.png" },
	Air = { color = { 1, 0.7, 0.3, 1 }, icon = "icons/air.png" },
}

function S.drawArmyGraphic(data, left, top, chartRight, font, fontSize, scale, labelColor)
	local function number(value)
		return value >= 1000 and string.format("%.1fk", value / 1000) or string.format("%.0f", value)
	end
	local function label(value, x, y, size, options, neutral)
		gl.Color(1, 1, 1, 1)
		font:Begin()
		if neutral or not labelColor then
			font:SetTextColor(1, 1, 1, 1)
		else
			font:SetTextColor(unpack(labelColor))
		end
		font:SetOutlineColor(0, 0, 0, 1)
		font:Print(value, x, y, size * scale, options or "o"); font:End(); font:SetTextColor(1, 1, 1, 1)
	end
	local chartWidth = chartRight - left
	local fontPadding = math.max(0, fontSize - 11)
	local barTop = top - (22 + fontPadding) * scale
	local barBottom = barTop - (fontSize + 3) * scale
	gl.Texture(false); gl.Color(0.03, 0.04, 0.05, 0.9); gl.Rect(left, barBottom, chartRight, barTop)
	local cursor, tooltip = left, { "Army makeup by value (metal + energy/60). Includes construction progress." }
	for index, domain in ipairs(S.playerModel.armyDomains) do
		local group, style = data.army[domain], armyStyles[domain]
		local cellWidth = chartWidth / 3
		local iconSize = math.min((fontSize + 3) * scale, cellWidth * 0.24)
		local domainSize = math.min(fontSize - 1, (cellWidth - iconSize - 6 * scale) / (font:GetTextWidth(domain) * scale))
		local groupWidth = iconSize + 4 * scale + font:GetTextWidth(domain) * domainSize * scale
		local x = left + (index - 0.5) * cellWidth - groupWidth / 2
		local labelY = top - (13 + fontPadding) * scale
		gl.Color(unpack(style.color)); gl.Texture(style.icon)
		gl.TexRect(x, labelY - 2 * scale, x + iconSize, labelY - 2 * scale + iconSize); gl.Texture(false)
		label(domain, x + iconSize + 4 * scale, labelY, domainSize)
		label(string.format("%.0f%%", group.share * 100), left + (index - 0.5) * cellWidth, barBottom - (fontSize + 3) * scale, fontSize - 1, "oc", true)
		local edge = cursor + chartWidth * group.share
		if edge > cursor then
			gl.Color(unpack(style.color)); gl.Rect(cursor, barBottom + scale, edge, barTop - scale)
			gl.Color(1, 1, 1, 0.25); gl.Rect(cursor, barTop - 2 * scale, edge, barTop - scale)
		end
		cursor = edge
		tooltip[#tooltip + 1] = domain .. ": " .. group.count .. " units, " .. number(group.value) .. " value, " .. string.format("%.1f%%", group.share * 100)
	end
	if data.armyValue == 0 then label("No army observed", left + chartWidth / 2, barBottom + 3 * scale, fontSize - 1, "oc") end
	tooltip[#tooltip + 1] = "Land includes hovers and amphibious units; Sea includes ships and submarines. Excludes commanders, builders and static defenses."
	return table.concat(tooltip, "\n")
end

local neutralArmyColor = { 0.45, 0.45, 0.45 }

do
local low, high = { 0, 0, 0, 1 }, { 0, 0, 0, 1 }
function S.drawArmyBadge(scale, x1, y1, x2, y2, r, g, b)
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Color(0.025, 0.025, 0.025, 1)
	if draw and draw.RectRound then
		draw.RectRound(x1, y1, x2, y2, 2 * scale, 1, 1, 1, 1)
		low[1], low[2], low[3] = r * 0.45, g * 0.45, b * 0.45
		high[1], high[2], high[3] = r * 0.85, g * 0.85, b * 0.85
		draw.RectRound(x1 + scale, y1 + scale, x2 - scale, y2 - scale, scale, 1, 1, 1, 1,
			low, high)
	else
		gl.Rect(x1, y1, x2, y2)
		gl.Color(r * 0.6, g * 0.6, b * 0.6, 1)
		gl.Rect(x1 + scale, y1 + scale, x2 - scale, y2 - scale)
		gl.Color(r * 0.85, g * 0.85, b * 0.85, 1)
		gl.Rect(x1 + scale, y2 - 2 * scale, x2 - scale, y2 - scale)
	end
end
end

function S.drawArmyComparison(domain, a, b, left, right, y, font, fontSize, scale, colors, label, teamLabels, labelWidth, showLabels, skipTooltip)
	local function compact(value)
		if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
		return value >= 1000 and string.format("%.1fk", value / 1000) or string.format("%.0f", value)
	end
	local x1 = left + labelWidth
	local share, lead = S.bars.balance(a.value, b.value)
	local split = x1 + (right - x1) * share
	gl.Texture(false); gl.Color(0.025, 0.025, 0.025, 1)
	gl.Rect(x1 - scale, y - 4 * scale, right + scale, y + fontSize * scale)
	gl.Color(0.14, 0.15, 0.16, 1); gl.Rect(x1, y - 3 * scale, right, y + (fontSize - 1) * scale)
	for index = 1, 2 do
		local start, finish = index == 1 and x1 or split, index == 1 and split or right
		local color = (index == 1 and a.value or b.value) > 0 and colors[index] or neutralArmyColor
		gl.Color(color[1] * 0.4, color[2] * 0.4, color[3] * 0.4, 1)
		gl.Rect(start, y - 3 * scale, finish, y + (fontSize - 1) * scale)
		gl.Color(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, 1)
		gl.Rect(start, y + scale, finish, y + (fontSize - 5) * scale)
	end
	local aText, bText = compact(a.value), compact(b.value)
	local endWidth = math.max(42, font:GetTextWidth(aText) * (fontSize - 1) + 8, font:GetTextWidth(bText) * (fontSize - 1) + 8) * scale
	S.drawArmyBadge(scale, x1, y - 4 * scale, x1 + endWidth, y + fontSize * scale, unpack(colors[1]))
	S.drawArmyBadge(scale, right - endWidth, y - 4 * scale, right, y + fontSize * scale, unpack(colors[2]))
	local center = math.max(x1 + endWidth + 22 * scale, math.min(right - endWidth - 22 * scale, split))
	local leadColor = a.value == b.value and neutralArmyColor or colors[a.value > b.value and 1 or 2]
	S.drawArmyBadge(scale, center - 20 * scale, y - 4 * scale, center + 20 * scale, y + fontSize * scale, unpack(leadColor))
	gl.Color(1, 1, 1, 1); gl.Texture(armyStyles[domain].icon)
	gl.TexRect(left, y - 4 * scale, left + 18 * scale, y + 14 * scale); gl.Texture(false)
	if showLabels then label(domain, left + 22 * scale, y, fontSize - 1) end
	label(aText, x1 + 4 * scale, y, fontSize - 1)
	label(bText, right - 4 * scale, y, fontSize - 1, "or")
	label(lead, center, y, fontSize - 2, "oc")
	if skipTooltip then return end
	return domain .. " army\n" .. (teamLabels and teamLabels[1] or "Team 1") .. ": " .. a.count .. " units, " .. aText .. " value\n" .. (teamLabels and teamLabels[2] or "Team 2") .. ": " .. b.count .. " units, " .. bText
		.. " value\nCenter: percentage lead. Values include construction progress."
end

function S.drawArmyStacked(domain, sides, left, right, y, font, fontSize, scale, colors, label, labelWidth, showLabels, skipTooltip)
	local x1, total = left + labelWidth, 0
	for _, side in ipairs(sides) do total = total + side.army[domain].value end
	gl.Texture(false); gl.Color(0.025, 0.025, 0.025, 1)
	gl.Rect(x1 - scale, y - 4 * scale, right + scale, y + fontSize * scale)
	gl.Color(0.14, 0.15, 0.16, 1); gl.Rect(x1, y - 3 * scale, right, y + (fontSize - 1) * scale)
	local cursor, tooltip = x1, not skipTooltip and { domain .. " army: all teams" }
	for _, side in ipairs(sides) do
		local army, color = side.army[domain], colors[side.teamID]
		local share = total > 0 and army.value / total or 0
		local edge = cursor + (right - x1) * share
		if edge > cursor then
			gl.Color(color[1] * 0.4, color[2] * 0.4, color[3] * 0.4, 1)
			gl.Rect(cursor, y - 3 * scale, edge, y + (fontSize - 1) * scale)
			gl.Color(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, 1)
			gl.Rect(cursor, y + scale, edge, y + (fontSize - 5) * scale)
			local text = "T" .. (side.ally + 1) .. " " .. string.format("%.0f%%", share * 100)
			if font:GetTextWidth(text) * (fontSize - 2) * scale > edge - cursor - 4 * scale then text = "T" .. (side.ally + 1) end
			if font:GetTextWidth(text) * (fontSize - 2) * scale <= edge - cursor - 4 * scale then
				label(text, (cursor + edge) / 2, y, fontSize - 2, "oc")
			end
		end
		cursor = edge
		if tooltip then
			tooltip[#tooltip + 1] = "Team " .. (side.ally + 1) .. ": " .. army.count .. " units, "
				.. string.format("%.0f", army.value) .. " value, " .. string.format("%.1f%%", share * 100)
		end
	end
	gl.Color(1, 1, 1, 1); gl.Texture(armyStyles[domain].icon)
	gl.TexRect(left, y - 4 * scale, left + 18 * scale, y + 14 * scale); gl.Texture(false)
	if showLabels then label(domain, left + 22 * scale, y, fontSize - 1) end
	if total == 0 then label("No army observed", (x1 + right) / 2, y, fontSize - 1, "oc") end
	return tooltip and table.concat(tooltip, "\n")
end

S.factories.teamArmy = function(widget)
local window = { width = 480, height = 92, hidden = false, fontSize = 11, bold = true,
	opacity = Spring.GetConfigFloat("ui_opacity", 0.7) }
window.showMetrics = S.preferences.teamBarsEnabled ~= false
window.showLabels = true
window.vertical = true
window.orientationSizes = {}
local domainOrder = { "Land", "Air", "Sea" }
local sides, hits, elapsed = {}, {}, 5
local drawText = { entries = {}, count = 0, widths = {} }
local colors, comparisonColors, comparisonNames, comparisonBars = {}, {}, {}, {}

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
	drawText.queue(value, x, y, size * window.toolbarScale, options)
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
local definitions = S.playerModel.definitions(UnitDefs, S.model.definitions(UnitDefs, Game.speedModClasses), Game.speedModClasses)

local lossFrames = {}

function widget:UnitDestroyed(unitID, unitDefID, teamID)
	local definition = definitions[unitDefID]
	if not definition or not definition.armyDomain then return end
	local spectator, full = Spring.GetSpectatingState()
	if not spectator or not full or teamID == Spring.GetGaiaTeamID() then return end
	local ally = Spring.GetTeamAllyTeamID(teamID)
	if ally == nil then return end
	local frame = Spring.GetGameFrame()
	local _, _, _, _, progress = Spring.GetUnitHealth(unitID)
	local losses = lossFrames[frame]
	if not losses then
		losses = {}
		lossFrames[frame] = losses
	end
	losses[ally] = (losses[ally] or 0) + definition.armyCost * (progress or 1)
end

local function sampleLosses()
	local frame = Spring.GetGameFrame()
	local cutoff = frame - 60 * Game.gameSpeed
	local totals = {}
	for lossFrame, losses in pairs(lossFrames) do
		if type(lossFrame) ~= "number" or lossFrame <= cutoff or lossFrame > frame or type(losses) ~= "table" then
			lossFrames[lossFrame] = nil
		else
			for ally, amount in pairs(losses) do
				if type(amount) == "number" then totals[ally] = (totals[ally] or 0) + amount end
			end
		end
	end
	for _, side in ipairs(metricBars or {}) do side.values.armyLosses = totals[side.id] or 0 end
end

local function sample()
	drawText.widths = {}
	sides = S.playerModel.teamArmies(Spring, definitions)
	metricBars = window.showMetrics and teamBarModel.collect(Spring, metricDefinitions, select(2, Spring.GetSpectatingState()), Game.mapSizeX, Game.mapSizeZ) or nil
	sampleLosses()
end

local function teamName(side)
	return "Team " .. (side.ally + 1)
end

local function selectedPair()
	local a, b
	for _, side in ipairs(sides) do
		if side.ally == window.leftAlly then a = side end
		if side.ally == window.rightAlly then b = side end
	end
	a = a or sides[1]
	if b == a then b = nil end
	if not b then for _, side in ipairs(sides) do if side ~= a then b = side; break end end end
	window.leftAlly, window.rightAlly = a and a.ally, b and b.ally
	return a, b
end

local function allTeams()
	return window.viewMode == "stacked" or (window.viewMode ~= "comparison" and #sides > 2)
end

local function compact(value)
	if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
	if value >= 1000 then return string.format("%.1fk", value / 1000) end
	return tostring(math.floor(value + 0.5))
end


local function drawTeamBars(teamBars, metrics, left, right, metricTop, label, font, labelWidth)
	if not teamBars then return end
	local mouseX, mouseY = Spring.GetMouseState()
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
		if WG.tooltip and mouseY >= window.bodyBottom and mouseY < window.controlsTop and mouseX >= left and mouseX <= x2
			and mouseY >= cy - 5 * scale and mouseY < cy + math.max(14, window.fontSize) * scale then
			local description = metric.description
			if #teamBars > 2 then
				for _, side in ipairs(teamBars) do
					local value = side.values[metric.key]
					description = description .. "\nTeam " .. (side.id + 1) .. ": "
						.. (value and (metric.percent and string.format("%.0f%%", value) or compact(value)) or "?")
				end
			end
			WG.tooltip.ShowTooltip("scouter_team_bar", description)
		end

	end
end

local function paneWidths()
	if window.vertical then return 360, 480 end
	return 720, 880
end

local function setVertical(enabled)
	window.orientationSizes[window.vertical and "vertical" or "horizontal"] = { width = window.width, height = window.height }
	window.vertical, window.offset = enabled, 0
	local saved = window.orientationSizes[enabled and "vertical" or "horizontal"]
	local _, referenceWidth = paneWidths()
	window.width, window.height = saved and tonumber(saved.width) or referenceWidth, saved and tonumber(saved.height) or 92
	window.teamMenu = nil
end

local function layout()
	local width, height = Spring.GetViewGeometry()
	local minWidth, referenceWidth = paneWidths()
	window.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / minWidth)
	window.w = math.min(width, math.max(minWidth, window.width) * window.scale)
	window.fontSize = S.manualFontSizes.teamArmy or S.scaledFontSize(window.w / window.scale, math.min(height / window.scale, window.height), referenceWidth, 92, 11)
	window.rowHeight = window.fontSize + 9
	local toolbarScale = S.toolbarScale(window.scale, window.fontSize, 11, window.w, 360)
	window.toolbarScale = toolbarScale
	local rows = #domainOrder
	if metricBars then
		if window.vertical then rows = rows + metricCount
		else rows = math.max(#primaryMetrics, #secondaryMetrics + #mapMetrics + rows) end
		if allTeams() and #metricBars > 2 then rows = rows + 1 end
	end
	window.w = math.min(width, math.max(minWidth, window.width) * window.scale)
	window.toolbarScale = S.toolbarScale(window.scale, window.fontSize, 11, window.w, 360)
	toolbarScale = window.toolbarScale
	local contentHeight = 24 * toolbarScale + (8 + window.rowHeight * rows) * window.scale
	-- Saved height controls growth above the default height for the current number of rows.
	local preferredHeight = (32 + 20 * rows + window.height - 92) * window.scale
	window.h = math.min(height, math.max(contentHeight, preferredHeight))
	if not window.x then window.x, window.y = (width - window.w) / (2 * width), (height - 8 * window.scale) / height end
	window.left = math.max(0, math.min(window.x * width, width - window.w))
	window.top = math.max(window.h, math.min(window.y * height, height))
	window.right, window.bottom = window.left + window.w, window.top - (window.hidden and 24 * toolbarScale or window.h)
	selectedPair()
	local other = window.teamMenu == "left" and window.rightAlly or window.leftAlly
	if window.choiceSides ~= sides or window.choiceOther ~= other then
		window.teamChoices = {}
		for _, side in ipairs(sides) do if side.ally ~= other then window.teamChoices[#window.teamChoices + 1] = side end end
		window.choiceSides, window.choiceOther = sides, other
	end
	window.teamMenuRows = math.min(8, #window.teamChoices)
	window.menuOffset = math.max(0, math.min(window.menuOffset or 0, #window.teamChoices - window.teamMenuRows))
	local visibleBottom = window.bottom
	if window.adjusting then visibleBottom = math.min(visibleBottom, window.top - 126 * toolbarScale) end
	if window.teamMenu then visibleBottom = math.min(visibleBottom, window.top - (126 + window.teamMenuRows * 18) * toolbarScale) end
	local dx, dy = S.minimapOffset(window.left, visibleBottom, window.right, window.top, width, height)
	if not dx then return false end
	window.left, window.right = window.left + dx, window.right + dx
	window.top, window.bottom = window.top + dy, window.bottom + dy
	window.controlsTop, window.controlsBottom = window.top - 24 * toolbarScale, window.top - 126 * toolbarScale
	local visibleRows = (window.h - 24 * toolbarScale) / window.scale - 8
	local contentRows = rows * window.rowHeight
	local viewport = math.max(1, visibleRows - (not window.vertical and contentRows > visibleRows and 12 or 0))
	window.offset = math.max(0, math.min(window.offset or 0, contentRows - viewport))
	window.bodyBottom = window.bottom + (not window.vertical and contentRows > viewport and 16 or 4) * window.scale
	S.setContentScrollbar(window, not window.vertical, window.left, window.bottom, window.right, window.controlsTop - 3 * window.scale,
		window.scale, viewport, math.max(0, contentRows - viewport))
	window.hideLeft, window.hideRight = window.right - 134 * toolbarScale, window.right - 86 * toolbarScale
	window.adjustLeft, window.adjustRight = window.right - 76 * toolbarScale, window.right - 2 * toolbarScale
	window.fadeLeft, window.fadeRight = window.left + 66 * toolbarScale, window.left + 146 * toolbarScale

	window.multiTeamScale = math.min(toolbarScale, window.w / 454)
	window.teamMenuLeft = window.left + (window.teamMenu == "left" and 228 or 342) * window.multiTeamScale
	window.teamMenuRight = window.left + (window.teamMenu == "left" and 332 or 446) * window.multiTeamScale
	window.teamMenuTop = window.controlsBottom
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

local function drawAdjust(label, font)
	local scale, draw = window.toolbarScale, WG.FlowUI.Draw
	if window.adjusting then
		gl.Texture(false); gl.Color(1, 1, 1, 1)
		draw.Element(window.left, window.controlsBottom, window.right, window.controlsTop, 1, 1, 1, 1)
		if draw.Button then
			draw.Button(window.left + 162 * scale, window.controlsTop - 25 * scale, window.left + 214 * scale, window.controlsTop - 3 * scale)
			draw.Button(window.left + 218 * scale, window.controlsTop - 25 * scale, window.left + 282 * scale, window.controlsTop - 3 * scale)
			draw.Button(window.left + 286 * scale, window.controlsTop - 25 * scale, window.left + 354 * scale, window.controlsTop - 3 * scale)
		end
		label("Opacity", window.left + 8 * scale, window.controlsTop - 18 * scale, 10)
		label(window.bold and "Bold On" or "Bold Off", window.left + 188 * scale, window.controlsTop - 18 * scale, 10, "oc")
		label(BAR.I18N(window.showMetrics and "ui.scouter.team_metrics_on" or "ui.scouter.team_metrics_off", { default = window.showMetrics and "Team bars on" or "Team bars off" }), window.left + 320 * scale, window.controlsTop - 18 * scale, 10, "oc")
		label(BAR.I18N(window.showLabels and "ui.scouter.labels_on" or "ui.scouter.labels_off", { default = window.showLabels and "Labels on" or "Labels off" }), window.left + 250 * scale, window.controlsTop - 18 * scale, 10, "oc")
		local toggleY = window.controlsTop - 65 * scale
		label(BAR.I18N("ui.scouter.team_armies_vertical", { default = "Vertical" }), window.left + 8 * scale, toggleY - 3 * scale, 10)
		local toggleLeft = window.left + 94 * scale
		local mx, my = Spring.GetMouseState()
		if draw.Toggle then
			draw.Toggle(toggleLeft, toggleY - 7 * scale, toggleLeft + 36 * scale, toggleY + 7 * scale,
				window.vertical, mx >= toggleLeft and mx <= toggleLeft + 36 * scale and math.abs(my - toggleY) <= 7 * scale)
		else
			draw.Button(toggleLeft, toggleY - 9 * scale, toggleLeft + 36 * scale, toggleY + 9 * scale)
			label(BAR.I18N(window.vertical and "ui.scouter.menu_on" or "ui.scouter.menu_off"), toggleLeft + 18 * scale, toggleY - 4 * scale, 9, "oc")
		end
		local a, b = selectedPair()
		local rowScale = window.multiTeamScale
		if draw.Button then
			draw.Button(window.left + 116 * rowScale, window.controlsTop - 51 * scale, window.left + 218 * rowScale, window.controlsTop - 29 * scale)
			draw.Button(window.left + 228 * rowScale, window.controlsTop - 51 * scale, window.left + 332 * rowScale, window.controlsTop - 29 * scale)
			draw.Button(window.left + 342 * rowScale, window.controlsTop - 51 * scale, window.left + 446 * rowScale, window.controlsTop - 29 * scale)
		end
		local y = window.controlsTop - 44 * scale
		local labelSize = 10 * rowScale / scale
		local multiTeamLabel = BAR.I18N("ui.scouter.multi_team_tool", { default = "Multi Team Tool" })
		label(multiTeamLabel, window.left + 8 * rowScale, y,
			math.min(labelSize, 100 * rowScale / (scale * math.max(1, font:GetTextWidth(multiTeamLabel)))))
		label(allTeams() and "All teams" or "Compare", window.left + 167 * rowScale, y, labelSize, "oc")
		label("Left: " .. teamName(a), window.left + 280 * rowScale, y, labelSize, "oc")
		label("Right: " .. teamName(b), window.left + 394 * rowScale, y, labelSize, "oc")
		drawText.flush()
		S.drawFontSlider("teamArmy", window.left, window.controlsBottom + 12 * scale, scale, window.fontSize)
		local sliderY = window.controlsTop - 14 * scale
		gl.Color(0.4, 0.42, 0.44, 1); gl.Rect(window.fadeLeft, sliderY - scale, window.fadeRight, sliderY + scale)
		local knob = window.fadeLeft + (window.fadeRight - window.fadeLeft) * window.opacity
		gl.Color(0.8, 0.82, 0.84, 1); gl.Rect(knob - 2 * scale, sliderY - 4 * scale, knob + 2 * scale, sliderY + 4 * scale)
	end

	if window.teamMenu then
		gl.Texture(false); gl.Color(0.1, 0.12, 0.14, 1)
		gl.Rect(window.teamMenuLeft, window.teamMenuTop - window.teamMenuRows * 18 * scale, window.teamMenuRight, window.teamMenuTop)
		for row = 1, window.teamMenuRows do
			local side = window.teamChoices[window.menuOffset + row]
			local top = window.teamMenuTop - (row - 1) * 18 * scale
			if draw.Button then draw.Button(window.teamMenuLeft, top - 18 * scale, window.teamMenuRight, top) end
			label(teamName(side), window.teamMenuLeft + 6 * scale, top - 13 * scale, 10)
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
	if overTeamMenu(x, y) then return "Choose a team for the comparison. Scroll for more teams." end
	if overAdjust(x, y) then
		if y < window.controlsTop - 54 * window.toolbarScale then return BAR.I18N("ui.scouter.team_armies_vertical_hint", { default = "Switch between one column and two columns" }) end
		if y < window.controlsTop - 28 * window.toolbarScale then return "All teams: stacked shares. Compare: choose distinct left and right teams for tug-of-war bars." end
		if x >= window.left + 286 * window.toolbarScale then return BAR.I18N("ui.scouter.team_metrics", { default = "Team comparison bars" }) end
		if x >= window.left + 218 * window.toolbarScale then return BAR.I18N("ui.scouter.labels_hint", { default = "Show or hide army and metric labels" }) end
		if x >= window.left + 162 * window.toolbarScale then return "Switch regular/bold team-army fonts" end
		return "Team-army background opacity"
	end
	if y >= window.top - 24 * window.toolbarScale and x >= window.adjustLeft and x <= window.adjustRight then return "Open/close team-army UI adjustments" end
	if y >= window.top - 24 * window.toolbarScale then return "Drag to move team armies. Hide/Show keeps the header available." end
	if S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize team armies" end
	if y >= window.bodyBottom then
		for index = 1, #domainOrder do
			local hit = hits[index]
			if hit and hit.text and x >= hit[1] and x <= hit[3] and y >= hit[2] and y <= hit[4] then return hit.text end
		end
	end
	return "Team army makeup: Land / Sea / Air"
end

function widget:DrawScreen()
	if not layoutIfAvailable() then return end
	S.recordWindow(self, window.left, window.bottom, window.right, window.top)
	local scale, toolbarScale, draw = window.scale, window.toolbarScale, WG.FlowUI.Draw
	local font = WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
	if drawText.font ~= font then
		drawText.font, drawText.widths, drawText.widest = font, {}, nil
	end
	local toolbarLabel = drawText.toolbarLabel
	gl.Texture(false); gl.Color(1, 1, 1, 1)
	if not window.hidden then S.drawPanelBackground(window.left, window.bottom, window.right, window.top, window.opacity) end
	S.drawPanelBackground(window.left, window.top - 24 * toolbarScale, window.right, window.top, window.opacity, true)
	if draw.Button then
		draw.Button(window.hideLeft, window.top - 22 * toolbarScale, window.hideRight, window.top - 2 * toolbarScale)
		draw.Button(window.adjustLeft, window.top - 22 * toolbarScale, window.adjustRight, window.top - 2 * toolbarScale)
	end
	toolbarLabel("Team armies", window.left + 8 * toolbarScale, window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 12))
	toolbarLabel("Adjust UI", (window.adjustLeft + window.adjustRight) / 2, window.top - 16 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc")
	toolbarLabel(window.hidden and "Show" or "Hide", (window.hideLeft + window.hideRight) / 2, window.top - 16 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc")
	drawText.flush()
	if window.hidden then
		for _, hit in ipairs(hits) do hit.text = nil end
		drawAdjust(toolbarLabel, drawText)
		return
	end
	local a, b = selectedPair()
	local stacked = allTeams()
	for _, side in ipairs(sides) do
		local color = teamColor(side.teamID)
		color[1], color[2], color[3] = Spring.GetTeamColor(side.teamID)
	end
	if metricBars then
		for _, side in ipairs(metricBars) do
			local color = teamColor(side.teamID)
			color[1], color[2], color[3] = Spring.GetTeamColor(side.teamID)
		end
	end
	gl.Scissor(math.floor(window.left), math.floor(window.bodyBottom), math.floor(window.w), math.max(0, math.floor(window.controlsTop - window.bodyBottom)))
	local labelWidth = 24 * scale
	if window.showLabels then
		if not drawText.widest then
			local widest = 0
			for _, domain in ipairs(domainOrder) do widest = math.max(widest, drawText:GetTextWidth(domain)) end
			for _, metrics in ipairs(metricGroups) do
				for _, metric in ipairs(metrics) do widest = math.max(widest, drawText:GetTextWidth(metric.label or "")) end
			end
			drawText.widest = widest
		end
		labelWidth = (28 + drawText.widest * (window.fontSize - 1)) * scale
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
	local left, right = window.left + 8 * scale, window.right - 8 * scale
	local rowPitch = window.rowHeight * scale
	local metricTop = window.controlsTop + window.offset * scale
	if bars and #bars > 2 then
		metricTop = metricTop - rowPitch
		drawText.metricLabel(BAR.I18N("ui.scouter.team_metrics", { default = "Team comparison bars" }), left, metricTop, 11)
	end

	local domainTop = metricTop
	local domainLeft = left
	if bars then
		if window.vertical then
			drawTeamBars(bars, primaryMetrics, left, right, metricTop, drawText.metricLabel, drawText, labelWidth)
			local secondaryTop = metricTop - #primaryMetrics * rowPitch
			drawTeamBars(bars, secondaryMetrics, left, right, secondaryTop, drawText.metricLabel, drawText, labelWidth)
			domainTop = secondaryTop - #secondaryMetrics * rowPitch
			drawTeamBars(bars, mapMetrics, left, right, domainTop - #domainOrder * rowPitch, drawText.metricLabel, drawText, labelWidth)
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
		comparisonNames[1], comparisonNames[2] = teamName(a), teamName(b)
	end
	for index, domain in ipairs(domainOrder) do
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
	drawText.flush()
	gl.Scissor(false)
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
	if window.teamMenu then
		if overTeamMenu(x, y) then
			local bar = window.teamScroller
			if bar and x >= bar.px and x <= bar.sx and y >= bar.py and y <= bar.sy then
				local offset = bar:press(y); if offset then window.menuOffset = offset end
				return true
			end
			local row = math.min(window.teamMenuRows, 1 + math.floor((window.teamMenuTop - y) / (18 * window.toolbarScale)))
			local side = window.teamChoices[window.menuOffset + row]
			if window.teamMenu == "left" then window.leftAlly = side.ally else window.rightAlly = side.ally end
			window.viewMode, window.teamMenu = "comparison", nil
			layout(); return true
		end
		window.teamMenu = nil
	end
	if overAdjust(x, y) then
		if y < window.controlsTop - 54 * window.toolbarScale then
			local scale = window.toolbarScale
			if x >= window.left + 94 * scale and x <= window.left + 130 * scale
				and math.abs(y - (window.controlsTop - 65 * scale)) <= 9 * scale then
				setVertical(not window.vertical)
				layout()
			end
			return true
		end
		if y < window.controlsTop - 28 * window.toolbarScale then
			if x >= window.left + 116 * window.multiTeamScale and x <= window.left + 218 * window.multiTeamScale then
				window.viewMode = allTeams() and "comparison" or "stacked"
			elseif x >= window.left + 228 * window.multiTeamScale and x <= window.left + 332 * window.multiTeamScale then
				window.teamMenu, window.menuOffset = "left", 0
			elseif x >= window.left + 342 * window.multiTeamScale and x <= window.left + 446 * window.multiTeamScale then
				window.teamMenu, window.menuOffset = "right", 0
			end
			layout(); return true
		end
		if x >= window.left + 286 * window.toolbarScale and x <= window.left + 354 * window.toolbarScale then
			window.showMetrics = not window.showMetrics
			sample()
		elseif x >= window.left + 218 * window.toolbarScale and x <= window.left + 282 * window.toolbarScale then
			window.showLabels = not window.showLabels
		elseif x >= window.left + 162 * window.toolbarScale and x <= window.left + 214 * window.toolbarScale then window.bold = not window.bold
		elseif x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then
			window.fadeDragging = true
			window.opacity = math.max(0, math.min(1, (x - window.fadeLeft) / (window.fadeRight - window.fadeLeft)))
		end
		return true
	end
	local width, height = Spring.GetViewGeometry()
	if y >= window.top - 24 * window.toolbarScale then
		if x >= window.hideLeft and x <= window.hideRight then window.hidden, window.adjusting, window.teamMenu = not window.hidden, false, nil
		elseif x >= window.adjustLeft and x <= window.adjustRight then window.adjusting, window.teamMenu = not window.adjusting, nil
		else window.dragX, window.dragY = x - window.left, y - window.top end
	elseif S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
		window.x, window.y = window.left / width, window.top / height
		window.resize = S.beginCornerResize(x, y, window.left, window.bottom, window.right, window.scale, width, window.height)
	elseif not window.hidden then S.pressContentScrollbar(window, x, y)
	end
	return true
end

function widget:MouseMove(x, y)
	local width, height = Spring.GetViewGeometry()
	if window.teamScroller and window.teamScroller:isDragging() then
		local offset = window.teamScroller:drag(y, true); if offset then window.menuOffset = offset end
	elseif S.dragContentScrollbar(window, x, y, true) then return true
	elseif window.fadeDragging then window.opacity = math.max(0, math.min(1, (x - window.fadeLeft) / (window.fadeRight - window.fadeLeft)))
	elseif window.dragX then window.x, window.y = S.snapWindow(self, x - window.dragX, y - window.dragY, width, height)
	elseif window.resize then
		local start = window.resize
		local minWidth, referenceWidth = paneWidths()
		window.width, window.height = S.cornerResize(start, x, y, minWidth, 92, referenceWidth, 92, 11)
		window.x = S.cornerAnchor(start, window.width, width)
	end
	layout()
end

function widget:MouseRelease()
	window.fadeDragging = nil
	if window.teamScroller then window.teamScroller:drag(0, false) end
	window.dragX, window.dragY, window.resize = nil, nil, nil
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
		showMetrics = window.showMetrics, showLabels = window.showLabels, lossFrames = lossFrames, viewMode = window.viewMode, leftAlly = window.leftAlly, rightAlly = window.rightAlly }
end

function widget:SetConfigData(config)
	if type(config.x) == "number" and type(config.y) == "number" then window.x, window.y = config.x, config.y end
	local savedHeight = tonumber(config.height) or 92
	if not config.layoutVersion and (savedHeight == 108 or savedHeight == 106) then savedHeight = 92 end
	window.vertical = config.vertical ~= false
	window.orientationSizes = type(config.orientationSizes) == "table" and config.orientationSizes or {}
	local minWidth, referenceWidth = paneWidths()
	window.width, window.height = math.max(minWidth, tonumber(config.width) or referenceWidth), math.max(92, savedHeight)
	window.hidden = config.hidden == true
	window.showLabels = config.showLabels ~= false
	if config.showMetrics ~= nil then window.showMetrics = config.showMetrics ~= false end
	window.bold = config.bold ~= false
	window.opacity = math.max(0, math.min(1, tonumber(config.opacity) or Spring.GetConfigFloat("ui_opacity", 0.7)))
	window.adjusting, window.teamMenu = false, nil
	window.viewMode, window.leftAlly, window.rightAlly = nil, nil, nil
	lossFrames = Game.gameID and config.gameID == Game.gameID and type(config.lossFrames) == "table" and config.lossFrames or {}
	if config.gameID == Game.gameID then
		window.viewMode = config.viewMode == "comparison" and "comparison" or config.viewMode == "stacked" and "stacked" or nil
		window.leftAlly = type(config.leftAlly) == "number" and config.leftAlly or nil
		window.rightAlly = type(config.rightAlly) == "number" and config.rightAlly or nil
	end
end

function widget:Shutdown()
	WG.scouterTeamArmy = nil
end

end

S.factories.player = function(widget)
local panel = { x = 0.64, y = 0.76, width = 440, height = 360, offset = 0, hidden = false,
	fontSize = 11, bold = true, defaultPlaced = false, opacity = Spring.GetConfigFloat("ui_opacity", 0.7), showLabs = true, showUnits = true }
panel.vertical, panel.orientationSizes, panel.nameMode = true, {}, "Full"
panel.unitScroll = { offset = 0, maximum = 0 }
local definitions = S.playerModel.definitions(UnitDefs, S.model.definitions(UnitDefs, Game.speedModClasses), Game.speedModClasses)
local data, rows, apm, expanded = nil, {}, {}, {}
local hits, hitCount = {}, 0
local iconGrid = { cells = {}, count = 0 }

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
			if source.count > 0 then add({ kind = "energy", name = category, count = source.count, output = source.output, share = source.share }, 17) end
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
	panel.left = math.max(0, math.min(panel.x * width, width - panel.widthPixels))
	panel.top = math.max(panel.heightPixels, math.min(panel.y * height, height))
	panel.right, panel.bottom = panel.left + panel.widthPixels, panel.top - panel.heightPixels
	panel.adjustScale = math.min(toolbarScale, panel.widthPixels / 360)
	panel.controlsTop = panel.top - 24 * toolbarScale
	panel.controlsBottom = panel.controlsTop - 76 * panel.adjustScale
	local visibleBottom = panel.hidden and panel.controlsTop or panel.bottom
	if panel.adjusting then visibleBottom = math.min(visibleBottom, panel.controlsBottom) end
	local dx, dy = S.minimapOffset(panel.left, visibleBottom, panel.right, panel.top, width, height)
	if not dx then return false end
	panel.left, panel.right = panel.left + dx, panel.right + dx
	panel.top, panel.bottom = panel.top + dy, panel.bottom + dy
	panel.controlsTop, panel.controlsBottom = panel.controlsTop + dy, panel.controlsBottom + dy
	panel.fadeLeft, panel.fadeRight, panel.fadeY = panel.left + 66 * panel.adjustScale, panel.left + 146 * panel.adjustScale,
		panel.controlsTop - 13 * panel.adjustScale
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

local function toolbarText(value, x, y, size, align, neutral)
	text(value, x, y, size * panel.toolbarScale / panel.scale, align, neutral)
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
		gl.Color(0.4, 0.42, 0.44, 1); gl.Rect(panel.fadeLeft, panel.fadeY - scale, panel.fadeRight, panel.fadeY + scale)
		local knob = panel.fadeLeft + (panel.fadeRight - panel.fadeLeft) * panel.opacity
		gl.Color(0.8, 0.82, 0.84, 1); gl.Rect(knob - 2 * scale, panel.fadeY - 4 * scale, knob + 2 * scale, panel.fadeY + 4 * scale)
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

function widget:DrawScreen()
	if not layout() then return end
	font = WG.fonts.getFont(panel.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
	local scale, draw = panel.scale, WG.FlowUI and WG.FlowUI.Draw
	local toolbarScale = panel.toolbarScale
	local bottom = panel.hidden and panel.controlsTop or panel.bottom
	S.recordWindow(self, panel.left, bottom, panel.right, panel.top)
	gl.Texture(false); gl.Color(1, 1, 1, 1)
	if not panel.hidden then S.drawPanelBackground(panel.left, bottom, panel.right, panel.top, panel.opacity) end
	S.drawPanelBackground(panel.left, panel.controlsTop, panel.right, panel.top, panel.opacity, true)
	if data and panel.nameMode == "Color" then
		local r, g, b = Spring.GetTeamColor(data.team)
		gl.Color(r, g, b, 1)
		gl.Rect(panel.left + 8 * toolbarScale, panel.top - 18 * toolbarScale,
			panel.left + 20 * toolbarScale, panel.top - 6 * toolbarScale)
		gl.Color(1, 1, 1, 1)
	else
		local title = panel.name or "Player"
		if panel.nameMode == "Short" then title = S.shortPlayerName(title, "") end
		local titleSize = math.min(S.headerTextSize(toolbarScale, 12), (panel.widthPixels / toolbarScale - 150) / math.max(1, font:GetTextWidth(title)))
		toolbarText(title, panel.left + 8 * toolbarScale, panel.top - 17 * toolbarScale, titleSize)
	end
	if draw and draw.Button then
		draw.Button(panel.right - 134 * toolbarScale, panel.top - 22 * toolbarScale, panel.right - 86 * toolbarScale, panel.top - 2 * toolbarScale)
		draw.Button(panel.right - 76 * toolbarScale, panel.top - 22 * toolbarScale, panel.right - 2 * toolbarScale, panel.top - 2 * toolbarScale)
	end
	toolbarText(panel.hidden and "Show" or "Hide", panel.right - 110 * toolbarScale, panel.top - 16 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc", true)
	toolbarText("Adjust UI", panel.right - 39 * toolbarScale, panel.top - 16 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc", true)
	hitCount = 0
	if panel.hidden then finishPlayerHits(); drawAdjust(); return end
	local bodyTop = panel.controlsTop - 4 * scale
	gl.Scissor(math.floor(panel.left), math.floor(panel.bodyBottom), math.floor(panel.widthPixels), math.max(0, math.floor(bodyTop - panel.bodyBottom)))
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
					local labelWidth = font:GetTextWidth(value[1])
					local combinedWidth = labelWidth + font:GetTextWidth(value[2])
					local size = math.min(panel.fontSize, (width - 4 * scale) / (math.max(1, combinedWidth) * scale))
					local y = top - (15 + panel.fontSize - 11) * scale
					text(value[1], start, y, size)
					text(value[2], start + labelWidth * size * scale, y, size, "o", true)
					start = start + width
				end
			elseif row.kind == "text" or row.kind == "lab" then
				local size = math.min(panel.fontSize, (columnWidth / scale - 30) / math.max(1, font:GetTextWidth(row.text)))
				text(row.text, left, top - (15 + panel.fontSize - 11) * scale, size)
				if row.factory then addPlayerHit(left, rowBottom, columnRight - 8 * scale, top, row.factory.unit) end
			elseif row.kind == "energyHeader" or row.kind == "energy" then
				local header = row.kind == "energyHeader"
				local y = top - (13 + panel.fontSize - 11) * scale
				local usable = columnWidth - 26 * scale
				local source = header and "Energy source" or row.name
				local count = header and "Count" or tostring(row.count)
				local output = header and "E/s" or number(row.output)
				local share = header and "% E" or string.format("%.1f%%", row.share * 100)
				local countRight, outputRight = left + usable * 0.58, left + usable * 0.80
				local sourceSize = math.min(panel.fontSize - (header and 1 or 0), usable * 0.36 / (math.max(1, font:GetTextWidth(source)) * scale))
				local valueSize = math.min(panel.fontSize - 1,
					usable * 0.17 / (math.max(1, font:GetTextWidth(count), font:GetTextWidth(output), font:GetTextWidth(share)) * scale))
				text(source, left, y, sourceSize)
				text(count, countRight, y, valueSize, "or", not header)
				text(output, outputRight, y, valueSize, "or", not header)
				text(share, left + usable, y, valueSize, "or", not header)
			elseif row.kind == "armyGraphic" then
				local color = { Spring.GetTeamColor(data.team) }; color[4] = 1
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
					local durationWidth = font:GetTextWidth(entry.duration) * size * scale
					local nameSize = math.min(size, (durationRight - durationWidth - nameX - 5 * scale)
						/ (math.max(1, font:GetTextWidth(entry.name)) * scale))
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
				local durationWidth = font:GetTextWidth(row.duration) * size * scale
				local nameSize = math.min(size, (durationRight - durationWidth - nameX - 6 * scale) /
					(math.max(1, font:GetTextWidth(row.name)) * scale))
				drawFocusFill(left, barRight, y - 3 * scale, top - scale, row)
				text(row.name, nameX, y, nameSize, "o", true)
				text(row.duration, durationRight, y, size, "or", true)

			end
		end
	end
	finishPlayerHits()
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
	local toolbarScale = panel.toolbarScale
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
		elseif x >= panel.fadeLeft - 4 * adjustScale and x <= panel.fadeRight + 4 * adjustScale then
			panel.fadeDragging = true
			panel.opacity = math.max(0, math.min(1, (x - panel.fadeLeft) / (panel.fadeRight - panel.fadeLeft)))
		end
		return true
	end
	if y >= panel.controlsTop then
		if x >= panel.right - 134 * toolbarScale and x <= panel.right - 86 * toolbarScale then panel.hidden, panel.adjusting = not panel.hidden, false
		elseif x >= panel.right - 76 * toolbarScale and x <= panel.right - 2 * toolbarScale then panel.adjusting = not panel.adjusting
		else
			local width, height = Spring.GetViewGeometry()
			panel.dragX, panel.dragY = x - panel.left, y - panel.top
		end
	elseif S.cornerDirection(x, y, panel.left, panel.bottom, panel.right, scale) then
		local width, height = Spring.GetViewGeometry()
		panel.x = panel.left / width
		panel.y = panel.top / height
		panel.resize = S.beginCornerResize(x, y, panel.left, panel.bottom, panel.right, panel.scale, width, panel.height)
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
	if panel.fadeDragging then panel.opacity = math.max(0, math.min(1, (x - panel.fadeLeft) / (panel.fadeRight - panel.fadeLeft)))
	elseif panel.resize then
		local start = panel.resize
		local minWidth, referenceWidth = playerPaneWidths()
		panel.width, panel.height = S.cornerResize(start, x, y, minWidth, 220, referenceWidth, 360, PLAYER_FONT_BASE, true)
		panel.x = S.cornerAnchor(start, panel.width, Spring.GetViewGeometry())
		layout()
	elseif panel.dragX then
		local width, height = Spring.GetViewGeometry(); panel.x, panel.y = S.snapWindow(self, x - panel.dragX, y - panel.dragY, width, height)
	else S.dragContentScrollbar(panel.scrollTarget, x, y, true) end
end

function widget:MouseRelease()
	panel.dragX, panel.dragY, panel.resize = nil, nil, nil
	panel.fadeDragging = nil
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


S.factories.events = function(widget)
	local window = { x = 0.015, y = 0.72, width = 300, height = 220, offset = 0, lines = {}, opacity = 0.8 }
	local font, fontSize
local function wrapMessage(message, maxWidth)
	local lines, line = {}, ""
	local measure = font and function(s) return font:GetTextWidth(s) end or gl.GetTextWidth
	for word in message:gsub("\255...", ""):gmatch("%S+") do
		local joined = line == "" and word or line .. " " .. word
		if measure(joined) * (fontSize - 1) <= maxWidth then
			line = joined
		else
			if line ~= "" then lines[#lines + 1], line = line, "" end
			for character in word:gmatch("[\1-\127\194-\244][\128-\191]*") do
				if line ~= "" and measure(line .. character) * (fontSize - 1) > maxWidth then
					lines[#lines + 1], line = line, ""
				end
				line = line .. character
			end
		end
	end
	if line ~= "" then lines[#lines + 1] = line end
	return lines
end

local function timestamp(frame)
	local seconds = math.floor(frame / Game.gameSpeed)
	return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function eventColor(event)
	if event.kind == "commander_died" then font:SetTextColor(0.95, 0.45, 0.40, 1)
	elseif event.kind == "commander_selfd" then font:SetTextColor(1, 0.65, 0.25, 1)
	elseif event.kind == "commander_resurrected" then font:SetTextColor(0.9, 0.5, 1, 1)
	elseif event.kind == "started" or event.kind == "construction" then font:SetTextColor(0.35, 0.95, 0.45, 1)
	else font:SetTextColor(0.96, 0.85, 0.4, 1) end
end


	local function headerMetrics(width, height)
		local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 260, height / 120)
		local w, h = math.min(width, window.width * scale), math.min(height, window.height * scale)
		local size = S.manualFontSizes.events or S.scaledFontSize(window.width, window.height, 300, 220, 11)
		return scale, w, h, size, S.toolbarScale(scale, size, 11, w, 260)
	end

	function widget:GetHeaderTextScale()
		local _, _, _, _, toolbarScale = headerMetrics(Spring.GetViewGeometry())
		return toolbarScale
	end

	local function layout()
		local width, height = Spring.GetViewGeometry()
		local scale, w, h, size, toolbarScale = headerMetrics(width, height)
		fontSize = size
		local left = math.max(0, math.min(width - w, window.x * width))
		local top = math.max(h, math.min(height, window.y * height))
		local visibleHeight = window.hidden and 24 * toolbarScale or h
		local adjustHeight = window.adjusting and 52 * toolbarScale or 0
		local dx, dy = S.eventWindowOffset(left, top - math.max(visibleHeight, 24 * toolbarScale + adjustHeight), left + w, top, width, height)
		if not dx then return false end
		window.left, window.top = left + dx, top + dy
		window.right, window.bottom = window.left + w, window.top - visibleHeight
		window.scale, window.toolbarScale = scale, toolbarScale
		window.header = window.top - 24 * toolbarScale
		window.contentTop = window.header - adjustHeight
		window.fadeLeft, window.fadeRight = window.left + 66 * toolbarScale, window.left + 146 * toolbarScale
		return true
	end

	local function rebuildLines()
		local history = S.children.core:GetEventHistory()
		local scale = window.scale
		local titleWidth = math.max(46, font:GetTextWidth("00:00") * (fontSize - 1) + 14)
		local textWidth = (window.right - window.left) / scale - titleWidth - 20
		if window.history ~= history or window.count ~= #history or window.wrapWidth ~= textWidth
			or window.wrapSize ~= fontSize or window.wrapFont ~= font then
			local anchor = window.offset > 0 and window.history == history and window.lines[window.offset + 1]
			local lines, offset = {}, 0
			for index = #history, 1, -1 do
				local event = history[index]
				for part, text in ipairs(wrapMessage(event.message, textWidth)) do
					lines[#lines + 1] = { event = event, part = part, text = text }
					if anchor and anchor.event == event and anchor.part == part then offset = #lines - 1 end
				end
			end
			window.lines, window.offset = lines, offset
			window.history, window.count, window.wrapWidth, window.wrapSize, window.wrapFont = history, #history, textWidth, fontSize, font
		end
		window.titleWidth = titleWidth
		window.rows = math.max(0, math.floor((window.contentTop - window.bottom - 8 * scale) / ((fontSize + 3) * scale)))
		window.offset = math.max(0, math.min(window.offset, #window.lines - window.rows))
		S.setContentScrollbar(window, false, window.left, window.bottom, window.right, window.contentTop - 3 * scale,
			scale, window.rows, math.max(0, #window.lines - window.rows))
	end

	function window.paintRows(font, scale)
		font:Begin()
		font:SetOutlineColor(0, 0, 0, 1)
		for row = 1, window.rows do
			local line = window.lines[window.offset + row]
			if not line then break end
			local y = window.contentTop - (row * (fontSize + 3) + 3) * scale
			if line.part == 1 or row == 1 then
				font:SetTextColor(0.78, 0.82, 0.86, 1)
				font:Print(timestamp(line.event.frame), window.left + 7 * scale, y, (fontSize - 1) * scale, "o")
			end
			eventColor(line.event)
			font:Print(line.text, window.left + window.titleWidth * scale, y, (fontSize - 1) * scale, "o")
		end
		font:End()
	end

	function widget:IsAbove(x, y)
		return layout() and x >= window.left and x <= window.right and y >= math.min(window.bottom, window.contentTop) and y <= window.top
	end

	function widget:DrawScreen()
		if not layout() then return end
		S.recordWindow(self, window.left, math.min(window.bottom, window.contentTop), window.right, window.top)
		font = WG.fonts.getFont("fonts/exo2/Exo2-Bold.ttf", 1, 0.2, 2)
		local scale, toolbarScale, draw = window.scale, window.toolbarScale, WG.FlowUI.Draw
		gl.Texture(false)
		gl.Color(1, 1, 1, 1)
		if not window.hidden then S.drawPanelBackground(window.left, window.bottom, window.right, window.top, window.opacity) end
		S.drawPanelBackground(window.left, window.header, window.right, window.top, window.opacity, true)
		draw.Button(window.right - 134 * toolbarScale, window.top - 22 * toolbarScale, window.right - 86 * toolbarScale, window.top - 2 * toolbarScale)
		draw.Button(window.right - 76 * toolbarScale, window.top - 22 * toolbarScale, window.right - 2 * toolbarScale, window.top - 2 * toolbarScale)
		if window.adjusting then
			S.drawPanelBackground(window.left, window.contentTop, window.right, window.header, window.opacity, true)
			S.drawFontSlider("events", window.left, window.contentTop + 12 * toolbarScale, toolbarScale, fontSize)
			local y = window.header - 14 * toolbarScale
			gl.Color(0.4, 0.42, 0.44, 1)
			gl.Rect(window.fadeLeft, y - toolbarScale, window.fadeRight, y + toolbarScale)
			local knob = window.fadeLeft + (window.fadeRight - window.fadeLeft) * window.opacity
			gl.Color(0.8, 0.82, 0.84, 1)
			gl.Rect(knob - 2 * toolbarScale, y - 4 * toolbarScale, knob + 2 * toolbarScale, y + 4 * toolbarScale)
		end
		font:Begin()
		font:SetOutlineColor(0, 0, 0, 1)
		font:SetTextColor(1, 1, 1, 1)
		local title = BAR.I18N("ui.scouter.events", { default = "Scouter Events" })
		local titleSize = math.min(12 * toolbarScale, (window.right - window.left - 146 * toolbarScale)
			/ math.max(1, font:GetTextWidth(title)))
		font:Print(title, window.left + 8 * toolbarScale, window.top - 17 * toolbarScale, titleSize, "o")
		font:Print(BAR.I18N("ui.scouter.adjust_ui", { default = "Adjust UI" }),
			window.right - 39 * toolbarScale, window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
		if window.adjusting then
			font:Print(BAR.I18N("ui.scouter.opacity", { default = "Opacity" }),
				window.left + 8 * toolbarScale, window.header - 18 * toolbarScale, 10 * toolbarScale, "o")
		end
		font:Print(BAR.I18N(window.hidden and "ui.scouter.show" or "ui.scouter.hide", { default = window.hidden and "Show" or "Hide" }),
			window.right - 110 * toolbarScale, window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
		font:End()
		if not window.hidden then
			rebuildLines()
			S.cachedPaint(self.paintCache, "eventRows", window.paintRows, font, scale, window.lines,
				window.rows, window.offset, window.left, window.contentTop, window.titleWidth, fontSize)
		end
		font:SetTextColor(1, 1, 1, 1)
		gl.Color(1, 1, 1, 1)
		if not window.hidden then
			S.drawContentScrollbar(window)
			S.drawCornerGrips(window.left, window.bottom, window.right, scale)
		end
	end

	local function setOpacity(x)
		local fraction = (x - window.fadeLeft) / (window.fadeRight - window.fadeLeft)
		window.opacity = math.max(0, math.min(1, fraction))
	end

	function widget:MousePress(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return false end
		if y >= window.header then
			local scale = window.toolbarScale
			if x >= window.right - 134 * scale and x <= window.right - 86 * scale then
				window.hidden, window.adjusting = not window.hidden, false
			elseif x >= window.right - 76 * scale and x <= window.right - 2 * scale then
				window.adjusting = not window.adjusting
			else
				window.dragX, window.dragY = x - window.left, y - window.top
			end
		elseif window.adjusting and y >= window.contentTop then
			if x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then
				window.fadeDragging = true
				setOpacity(x)
			end
		elseif not window.hidden and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
			local width, height = Spring.GetViewGeometry()
			window.x, window.y = window.left / width, window.top / height
			window.resize = S.beginCornerResize(x, y, window.left, window.bottom, window.right, window.scale, width, window.height)
		elseif not window.hidden then S.pressContentScrollbar(window, x, y)
		end
		return true
	end

	function widget:MouseMove(x, y)
		local width, height = Spring.GetViewGeometry()
		if window.fadeDragging then setOpacity(x); return true end
		if S.dragContentScrollbar(window, x, y, true) then return true end
		if window.dragX then window.x, window.y = S.snapWindow(self, x - window.dragX, y - window.dragY, width, height)
		elseif window.resize then
			window.width, window.height = S.cornerResize(window.resize, x, y, 260, 120, 300, 220, 11)
			window.x = S.cornerAnchor(window.resize, window.width, width)
		end
	end

	function widget:MouseRelease()
		window.dragX, window.dragY, window.resize, window.fadeDragging = nil, nil, nil, nil
		S.dragContentScrollbar(window, 0, 0, false)
	end

	function widget:MouseWheel(up)
		local x, y = Spring.GetMouseState()
		if window.hidden or not self:IsAbove(x, y) or not font then return false end
		rebuildLines()
		window.offset = math.max(0, math.min(window.offset + (up and 1 or -1), #window.lines - window.rows))
		return true
	end

	function widget:GetConfigData()
		return { x = window.x, y = window.y, width = window.width, height = window.height, hidden = window.hidden, opacity = window.opacity }
	end

	function widget:SetConfigData(data)
		window.x, window.y = tonumber(data.x) or window.x, tonumber(data.y) or window.y
		window.width, window.height = math.max(260, tonumber(data.width) or 300), math.max(120, tonumber(data.height) or 220)
		window.hidden = data.hidden == true
		window.opacity = math.max(0, math.min(1, tonumber(data.opacity) or 0.8))
	end
end

S.factories.replay = function(widget)
	local window = { x = 0.50, y = 0.75, opacity = 0.7 }
	widget.disabled = not Spring.IsReplay()
	local speeds = { 0.5, 1, 2, 3, 4, 6, 8, 10, 15, 20 }
	local labels, commands = {}, {}
	for index, speed in ipairs(speeds) do
		labels[index], commands[index] = speed .. "×", "setspeed " .. speed
	end

	local function label(key, fallback)
		return BAR.I18N("ui.scouter." .. key, { default = fallback })
	end

	local function layout()
		local width, height = Spring.GetViewGeometry()
		local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 340, height / 166)
		local content = (window.hidden and 0 or 92) + (window.adjusting and 44 or 0)
		local w, h = 340 * scale, (24 + content) * scale
		local left = math.max(0, math.min(width - w, window.x * width))
		local top = math.max(h, math.min(height, window.y * height))
		local dx, dy = S.minimapOffset(left, top - h, left + w, top, width, height)
		if not dx then return false end
		window.left, window.top, window.scale = left + dx, top + dy, scale
		window.right, window.bottom = window.left + w, window.top - h
		window.header = window.top - 24 * scale
		window.body = window.header - (window.adjusting and 44 * scale or 0)
		return true
	end

	local function speedPosition(index)
		local scale = window.scale
		return window.left + (8 + ((index - 1) % 5) * 65) * scale,
			window.body - (29 + math.floor((index - 1) / 5) * 27) * scale
	end

	function window.paintPresets(button, left, right, body, scale)
		gl.Color(1, 1, 1, 1)
		for index = 1, #speeds do
			local x, y = speedPosition(index)
			button(x, y, x + 59 * scale, y + 23 * scale)
		end
		button(left + 8 * scale, body - 85 * scale, right - 8 * scale, body - 61 * scale)
	end

	function widget:IsAbove(x, y)
		return layout() and x >= window.left and x <= window.right and y >= window.bottom and y <= window.top
	end

	function widget:DrawScreen()
		if not layout() then return end
		S.recordWindow(self, window.left, window.bottom, window.right, window.top)
		local scale = window.scale
		local draw = WG.FlowUI.Draw
		local font = WG.fonts.getFont("fonts/exo2/Exo2-Bold.ttf")
		local wantedSpeed, _, paused = Spring.GetGameSpeed()
		local size = (S.manualFontSizes.replay or 12) * scale
		local function printText(value, x, y, maxWidth, fontSize, center)
			font:Print(value, x, y, math.min(fontSize, maxWidth / math.max(1, font:GetTextWidth(value))), center and "oc" or "o")
		end

		if window.bottom < window.header then
			S.drawPanelBackground(window.left, window.bottom, window.right, window.header, window.opacity)
		end
		S.drawPanelBackground(window.left, window.header, window.right, window.top, window.opacity, true)
		draw.Button(window.right - 134 * scale, window.header + 2 * scale, window.right - 86 * scale, window.top - 2 * scale)
		draw.Button(window.right - 76 * scale, window.header + 2 * scale, window.right - 2 * scale, window.top - 2 * scale)
		if window.adjusting then
			S.drawFontSlider("replay", window.left, window.header - 12 * scale, scale, 12)
			local x, y = window.left + 100 * scale, window.header - 32 * scale
			gl.Color(0.4, 0.42, 0.44, 1)
			gl.Rect(x, y - scale, x + 102 * scale, y + scale)
			x = x + 102 * scale * window.opacity
			gl.Color(0.8, 0.82, 0.84, 1)
			gl.Rect(x - 2 * scale, y - 5 * scale, x + 2 * scale, y + 5 * scale)
		end
		if not window.hidden then
			local flow = WG.FlowUI
			S.cachedPaint(self.paintCache, "replayPresets", window.paintPresets, draw.Button,
				window.left, window.right, window.body, scale,
				flow.vsx, flow.vsy, flow.buttonPadding, flow.elementCorner, flow.opacity)
		end

		gl.Color(1, 1, 1, 1)
		font:Begin()
		font:SetOutlineColor(0, 0, 0, 1)
		font:SetTextColor(1, 1, 1, 1)
		printText(label("replay_controls", "Replay Controls"), window.left + 8 * scale, window.top - 16 * scale, 190 * scale, 12 * scale)
		printText(window.hidden and label("show", "Show") or label("hide", "Hide"), window.right - 110 * scale,
			window.top - 16 * scale, 44 * scale, 10 * scale, true)
		printText(label("adjust_ui", "Adjust UI"), window.right - 39 * scale, window.top - 16 * scale, 68 * scale, 10 * scale, true)
		if window.adjusting then
			printText(label("opacity", "Opacity"), window.left + 8 * scale, window.header - 35 * scale, 86 * scale, 10 * scale)
		end
		if not window.hidden then
			for index, speed in ipairs(speeds) do
				local x, y = speedPosition(index)
				if speed == wantedSpeed then font:SetTextColor(0.5, 1, 0.5, 1)
				else font:SetTextColor(1, 1, 1, 1) end
				printText(labels[index], x + 29.5 * scale, y + 7 * scale, 53 * scale, size, true)
			end
			font:SetTextColor(1, 1, 1, 1)
			local playback = Spring.GetGameFrame() <= 1 and label("replay_skip", "Skip")
				or (paused and label("replay_resume", "Resume") or label("replay_pause", "Pause"))
			printText(playback, window.left + 170 * scale, window.body - 78 * scale, 306 * scale, size, true)
		end
		font:End()
	end

	local function setOpacity(x)
		window.opacity = math.max(0, math.min(1, ((x - window.left) / window.scale - 100) / 102))
	end

	function widget:MousePress(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return false end
		local scale = window.scale
		if y >= window.header then
			if x >= window.right - 76 * scale then
				window.adjusting = not window.adjusting
			elseif x >= window.right - 134 * scale and x <= window.right - 86 * scale then
				window.hidden, window.adjusting = not window.hidden, false
			else
				window.dragX, window.dragY = x - window.left, y - window.top
			end
		elseif window.adjusting and y >= window.body then
			local localX, localY = (x - window.left) / scale, (window.header - y) / scale
			if localX >= 96 and localX <= 206 and math.abs(localY - 32) <= 8 then
				window.fadeDragging = true
				setOpacity(x)
			end
		elseif not window.hidden then
			for index, command in ipairs(commands) do
				local left, bottom = speedPosition(index)
				if x >= left and x <= left + 59 * scale and y >= bottom and y <= bottom + 23 * scale then
					Spring.SendCommands(command)
					return true
				end
			end
			if x >= window.left + 8 * scale and x <= window.right - 8 * scale
				and y >= window.body - 85 * scale and y <= window.body - 61 * scale then
				local _, _, paused = Spring.GetGameSpeed()
				Spring.SendCommands(Spring.GetGameFrame() <= 1 and "skip 1" or (paused and "pause 0" or "pause 1"))
			end
		end
		return true
	end

	function widget:MouseMove(x, y)
		if window.fadeDragging then
			setOpacity(x)
		elseif window.dragX then
			local width, height = Spring.GetViewGeometry()
			window.x, window.y = S.snapWindow(self, x - window.dragX, y - window.dragY, width, height)
		end
	end

	function widget:MouseRelease()
		window.dragX, window.dragY, window.fadeDragging = nil, nil, nil
	end

	function widget:GetConfigData()
		return { x = window.x, y = window.y, hidden = window.hidden, opacity = window.opacity }
	end

	function widget:SetConfigData(data)
		window.x, window.y = tonumber(data.x) or 0.50, tonumber(data.y) or 0.75
		window.hidden = data.hidden == true
		window.opacity = math.max(0, math.min(1, tonumber(data.opacity) or 0.7))
	end
end

S.factories.vote = function(widget)
-- Localized functions for performance
local mathFloor = math.floor

-- Localized Spring API for performance
local spGetMouseState = Spring.GetMouseState
local spGetViewGeometry = Spring.GetViewGeometry

local L_DEPRECATED = LOG.DEPRECATED

local titlecolor = "\255\190\190\190"

-- dont show vote buttons for specs when containing the following keywords (use lowercase)
local globalVoteWords = { "forcestart", "stop", "joinas", "kickban", "gkick", "bkick", "nospecchat" }

local INDIVIDUAL_RESIGN_VOTE_PATTERN = 'called a vote for command "resign ([^%s]+)"'
local TEAM_RESIGN_VOTE_PATTERN = 'called a vote for command "resign ([^%s]+) TEAM"'

local voteEndDelay = 4
local voteTimeout = 75 -- fallback timeout in case vote is aborted undetected

local vsx, vsy = spGetViewGeometry()

local ui_scale = tonumber(Spring.GetConfigFloat("ui_scale", 1) or 1)

local myPlayerID = Spring.GetLocalPlayerID()
local myPlayerName, _, mySpec, myTeamID, myAllyTeamID = Spring.GetPlayerInfo(myPlayerID, false)

local isreplay = Spring.IsReplay()

local ColorString = BAR.Utilities.Color.ToString
local math_isInRect = math.isInRect
local sfind = string.find
local ssub = string.sub
local slower = string.lower

local RectRound, UiElement, UiButton, bgpadding, elementCorner, widgetSpaceMargin
local voteDlist, font, font2, gameStarted
local weAreVoteOwner, hovered, voteName, windowArea, closeButtonArea, yesButtonArea, noButtonArea
local voteEndTime, voteEndText

local eligibleToVote = false

local votesRequired, votesEligible
local votesCountYes = 0
local votesCountNo = 0
local minimized = false
local voteStartTime -- when the host last said the vote runs: the fallback timeout counts from it
local positionX, positionY, dragX, dragY, minimapRevision, minimapBlocked

local function isTeamPlayer(playerName)
	local players = Spring.GetPlayerList()
	for _, pID in ipairs(players) do
		local name, _, _, _, allyTeamID = Spring.GetPlayerInfo(pID, false)
		if name == playerName then
			if allyTeamID == myAllyTeamID then
				return true
			end
		end
	end
	return false
end

local function CloseVote()
	voteEndTime = nil
	voteEndText = nil
	voteStartTime = nil
	if voteDlist then
		votesRequired = nil
		votesEligible = nil
		votesCountYes = 0
		votesCountNo = 0
		minimized = false
		gl.DeleteList(voteDlist)
		voteDlist = nil
		voteName = nil
		weAreVoteOwner = nil
		eligibleToVote = false

	end
end

-- the button under the mouse, as the window's list marks it (hovered)
local function buttonAt(x, y)
	if not (eligibleToVote and not minimized and not voteEndText and windowArea) then
		return nil
	end
	if
		not weAreVoteOwner
		and math_isInRect(x, y, yesButtonArea[1], yesButtonArea[2], yesButtonArea[3], yesButtonArea[4])
	then
		return "y"
	elseif math_isInRect(x, y, noButtonArea[1], noButtonArea[2], noButtonArea[3], noButtonArea[4]) then
		return "n"
	elseif math_isInRect(x, y, closeButtonArea[1], closeButtonArea[2], closeButtonArea[3], closeButtonArea[4]) then
		return "esc"
	end
	return nil
end

local function StartVote(name) -- when called without params its just to refresh (when hovering over buttons)
	if name then
		CloseVote()
		voteStartTime = os.clock()
	end
	if voteDlist then
		gl.DeleteList(voteDlist)
	end
	voteDlist = gl.CreateList(function()
		if name then
			voteName = name
		end

		local color1, color2, w
		local x, y, _ = spGetMouseState()

		local width = mathFloor((vsy / 6) * ui_scale) * 2 -- *2 so it ensures number can be divided cleanly by 2
		local height = mathFloor((vsy / 23) * ui_scale) * 2 -- *2 so it ensures number can be divided cleanly by 2

		local progressbarHeight = math.ceil(height * 0.055)

		local fontSize = height / 5 -- title only
		local maxWidth = mathFloor(vsx * 0.5)
		local minWidth = font:GetTextWidth("  " .. voteName .. "  ") * fontSize
		if minWidth > maxWidth then
			local ellipsis = "..."
			local truncated = voteName
			while #truncated > 1 and font:GetTextWidth("  " .. truncated .. ellipsis .. "  ") * fontSize > maxWidth do
				truncated = truncated:sub(1, -2)
			end
			voteName = truncated .. ellipsis
			minWidth = maxWidth
		end
		if width < minWidth then
			width = minWidth
		end

		local buttonMargin = mathFloor(width / 32)
		local buttonHeight = mathFloor(height * 0.55)
		if not eligibleToVote or minimized then
			height = height - buttonHeight
		end
		-- make sure height is dividable by 2
		if height % 2 == 1 then
			height = height + 1
		end

		local xpos = mathFloor(width / 2)
		local ypos = mathFloor(vsy - (height / 2))

		if WG.topbar ~= nil then
			local topbarArea = WG.topbar.GetPosition()
			xpos = mathFloor(topbarArea[1] + (width / 2) + widgetSpaceMargin + ((topbarArea[3] - topbarArea[1]) / 2))
			ypos = mathFloor(topbarArea[2] - widgetSpaceMargin - (height / 2))
		end

		xpos = math.max(width / 2, math.min(vsx - width / 2, positionX and positionX * vsx + width / 2 or xpos))
		ypos = math.max(height / 2, math.min(vsy - height / 2, positionY and positionY * vsy - height / 2 or ypos))
		local dx, dy = S.minimapOffset(xpos - width / 2, ypos - height / 2, xpos + width / 2, ypos + height / 2, vsx, vsy)
		minimapBlocked, minimapRevision = not dx, S.minimap.revision
		if dx then xpos, ypos = xpos + dx, ypos + dy end
		hovered = nil

		windowArea = { xpos - (width / 2), ypos - (height / 2), xpos + (width / 2), ypos + (height / 2) }
		closeButtonArea = {
			(xpos + (width / 2)) - (height / 2),
			ypos + mathFloor(height / 6),
			xpos + (width / 2),
			ypos + (height / 2),
		}
		yesButtonArea = {
			xpos - (width / 2) + buttonMargin,
			ypos - (height / 2) + buttonMargin + progressbarHeight,
			xpos - (buttonMargin / 2),
			ypos - (height / 2) + buttonHeight - buttonMargin + progressbarHeight,
		}
		noButtonArea = {
			xpos + (buttonMargin / 2),
			ypos - (height / 2) + buttonMargin + progressbarHeight,
			xpos + (width / 2) - buttonMargin,
			ypos - (height / 2) + buttonHeight - buttonMargin + progressbarHeight,
		}

		if not voteEndText then
			UiElement(
				windowArea[1],
				windowArea[2],
				windowArea[3],
				windowArea[4],
				1,
				1,
				1,
				1,
				1,
				1,
				1,
				1,
				WG.FlowUI.clampedOpacity
			)
		end

		-- progress bar
		if votesEligible then
			if votesRequired then
				-- progress bar: required for
				w = mathFloor(((windowArea[3] - windowArea[1] - bgpadding - bgpadding) / votesEligible) * votesRequired)
				color1 = { 0, 0.6, 0, 0.1 }
				color2 = { 0, 1, 0, 0.1 }
				RectRound(
					windowArea[1] + bgpadding,
					windowArea[2] + bgpadding,
					windowArea[1] + bgpadding + w,
					windowArea[2] + bgpadding + progressbarHeight,
					elementCorner * 0.6,
					0,
					0,
					0,
					1,
					color1,
					color2
				)
				if votesEligible ~= votesRequired then
					-- progress bar: required minority against
					color1 = { 0.6, 0, 0, 0.1 }
					color2 = { 1, 0, 0, 0.1 }
					RectRound(
						windowArea[1] + bgpadding + w,
						windowArea[2] + bgpadding,
						windowArea[3] - bgpadding,
						windowArea[2] + bgpadding + progressbarHeight,
						elementCorner * 0.6,
						0,
						0,
						1,
						0,
						color1,
						color2
					)
				end
			end

			-- progress bar: for
			if votesCountYes > 0 then
				w = mathFloor(((windowArea[3] - windowArea[1] - bgpadding - bgpadding) / votesEligible) * votesCountYes)
				color1 = { 0, 0.33, 0, 1 }
				color2 = { 0, 0.6, 0, 1 }
				RectRound(
					windowArea[1] + bgpadding,
					windowArea[2] + bgpadding,
					windowArea[1] + bgpadding + w,
					windowArea[2] + bgpadding + progressbarHeight,
					elementCorner * 0.6,
					0,
					0,
					0,
					1,
					color1,
					color2
				)
				-- highlight
				color1 = { 1, 1, 1, 0 }
				color2 = { 1, 1, 1, 0.15 }
				RectRound(
					windowArea[1] + bgpadding,
					windowArea[2] + bgpadding + (progressbarHeight / 2),
					windowArea[1] + bgpadding + w,
					windowArea[2] + bgpadding + progressbarHeight,
					0,
					0,
					0,
					0,
					1,
					color1,
					color2
				)
				color1 = { 1, 1, 1, 0.08 }
				color2 = { 1, 1, 1, 0 }
				RectRound(
					windowArea[1] + bgpadding,
					windowArea[2] + bgpadding,
					windowArea[1] + bgpadding + w,
					windowArea[2] + bgpadding + (progressbarHeight / 2),
					0,
					0,
					0,
					0,
					1,
					color1,
					color2
				)
			end
			-- progress bar: against
			if votesCountNo > 0 then
				w = mathFloor(((windowArea[3] - windowArea[1] - bgpadding - bgpadding) / votesEligible) * votesCountNo)
				color1 = { 0.33, 0, 0, 1 }
				color2 = { 0.6, 0, 0, 1 }
				RectRound(
					windowArea[3] - bgpadding - w,
					windowArea[2] + bgpadding,
					windowArea[3] - bgpadding,
					windowArea[2] + bgpadding + progressbarHeight,
					elementCorner * 0.6,
					0,
					0,
					1,
					0,
					color1,
					color2
				)
				-- highlight
				color1 = { 1, 1, 1, 0 }
				color2 = { 1, 1, 1, 0.15 }
				RectRound(
					windowArea[3] - bgpadding - w,
					windowArea[2] + bgpadding + (progressbarHeight / 2),
					windowArea[3] - bgpadding,
					windowArea[2] + bgpadding + progressbarHeight,
					0,
					0,
					0,
					1,
					0,
					color1,
					color2
				)
				color1 = { 1, 1, 1, 0.08 }
				color2 = { 1, 1, 1, 0 }
				RectRound(
					windowArea[3] - bgpadding - w,
					windowArea[2] + bgpadding,
					windowArea[3] - bgpadding,
					windowArea[2] + bgpadding + (progressbarHeight / 2),
					0,
					0,
					0,
					1,
					0,
					color1,
					color2
				)
			end

			-- progress bar: highlight
			color1 = { 1, 1, 1, 0 }
			color2 = { 1, 1, 1, 0.085 }
			RectRound(
				windowArea[1] + bgpadding,
				windowArea[2] + bgpadding + (progressbarHeight / 2),
				windowArea[3] - bgpadding,
				windowArea[2] + bgpadding + progressbarHeight,
				0,
				0,
				0,
				0,
				0,
				color1,
				color2
			)
			color1 = { 1, 1, 1, 0.023 }
			color2 = { 1, 1, 1, 0 }
			RectRound(
				windowArea[1] + bgpadding,
				windowArea[2] + bgpadding,
				windowArea[3] - bgpadding,
				windowArea[2] + bgpadding + (progressbarHeight / 2),
				0,
				0,
				0,
				0,
				0,
				color1,
				color2
			)
		end

		fontSize = fontSize * 0.85
		gl.Color(0, 0, 0, 1)

		-- vote name
		font:Begin()
		font:Print(
			titlecolor .. voteName,
			windowArea[1] + ((windowArea[3] - windowArea[1]) / 2),
			windowArea[4] - bgpadding - bgpadding - bgpadding - fontSize,
			fontSize,
			"con"
		)
		font:End()

		if eligibleToVote and not minimized and not voteEndText then
			-- ESC
			local color1, color2
			if math_isInRect(x, y, closeButtonArea[1], closeButtonArea[2], closeButtonArea[3], closeButtonArea[4]) then
				hovered = "esc"
				color1 = { 0.6, 0.6, 0.6, 0.6 }
				color2 = { 1, 1, 1, 0.6 }
			else
				color1 = { 0.6, 0.6, 0.6, 0.08 }
				color2 = { 1, 1, 1, 0.08 }
			end
			RectRound(
				closeButtonArea[1] + bgpadding,
				closeButtonArea[2] + bgpadding,
				closeButtonArea[3] - bgpadding,
				closeButtonArea[4] - bgpadding,
				elementCorner * 0.66,
				0,
				1,
				0,
				1,
				color1,
				color2
			)
			font2:Begin()
			font2:SetOutlineColor(1, 1, 1, 0.2)
			font2:SetTextColor(0, 0, 0, 0.7)
			font2:Print(
				"\255\000\000\000X",
				closeButtonArea[1] + ((closeButtonArea[3] - closeButtonArea[1]) / 2),
				closeButtonArea[2] + ((closeButtonArea[4] - closeButtonArea[2]) / 2) - (fontSize / 3),
				fontSize,
				"cn"
			)

			-- NO / End Vote
			local color1, color2, mult
			if math_isInRect(x, y, noButtonArea[1], noButtonArea[2], noButtonArea[3], noButtonArea[4]) then
				hovered = "n"
				color1 = { 0.5, 0.07, 0.07, 0.8 }
				color2 = { 0.7, 0.1, 0.1, 0.8 }
				mult = 1.15
			else
				color1 = { 0.4, 0, 0, 0.75 }
				color2 = { 0.5, 0, 0, 0.75 }
				mult = 1
			end
			UiButton(
				noButtonArea[1],
				noButtonArea[2],
				noButtonArea[3],
				noButtonArea[4],
				1,
				1,
				1,
				1,
				1,
				1,
				1,
				1,
				nil,
				color1,
				color2,
				elementCorner * 0.4
			)

			fontSize = fontSize * 0.85
			font2:SetOutlineColor(0, 0, 0, 0.4)
			font2:SetTextColor(1, 1, 1, 1)
			font2:Print(
				(weAreVoteOwner and BAR.I18N("ui.voting.endVote") or BAR.I18N("ui.voting.no")),
				noButtonArea[1] + ((noButtonArea[3] - noButtonArea[1]) / 2),
				noButtonArea[2] + ((noButtonArea[4] - noButtonArea[2]) / 2) - (fontSize / 3),
				fontSize,
				"con"
			)

			-- YES
			if not weAreVoteOwner then
				if math_isInRect(x, y, yesButtonArea[1], yesButtonArea[2], yesButtonArea[3], yesButtonArea[4]) then
					hovered = "y"
					color1 = { 0.035, 0.4, 0.035, 0.8 }
					color2 = { 0.05, 0.6, 0.5, 0.8 }
					mult = 1.15
				else
					color1 = { 0, 0.4, 0, 0.38 }
					color2 = { 0, 0.5, 0, 0.38 }
					mult = 1
				end
				UiButton(
					yesButtonArea[1],
					yesButtonArea[2],
					yesButtonArea[3],
					yesButtonArea[4],
					1,
					1,
					1,
					1,
					1,
					1,
					1,
					1,
					nil,
					color1,
					color2,
					elementCorner * 0.4
				)
				font2:Print(
					BAR.I18N("ui.voting.yes"),
					yesButtonArea[1] + ((yesButtonArea[3] - yesButtonArea[1]) / 2),
					yesButtonArea[2] + ((yesButtonArea[4] - yesButtonArea[2]) / 2) - (fontSize / 3),
					fontSize,
					"con"
				)
			end
			font2:End()
		end

		if voteEndText then
			UiElement(
				windowArea[1],
				windowArea[2],
				windowArea[3],
				windowArea[4],
				1,
				1,
				1,
				1,
				1,
				1,
				1,
				1,
				WG.FlowUI.clampedOpacity
			)
			font:Begin()
			font:Print(
				titlecolor .. voteEndText,
				windowArea[1] + ((windowArea[3] - windowArea[1]) / 2),
				windowArea[2] + ((windowArea[4] - windowArea[2]) / 2) - (fontSize * 0.3),
				fontSize * 1.1,
				"con"
			)
			font:End()
		end

		gl.Color(1, 1, 1, 1)
	end)

end

local function MinimizeVote()
	minimized = true
	StartVote()
end

function widget:ViewResize()
	vsx, vsy = spGetViewGeometry()
	ui_scale = Spring.GetConfigFloat("ui_scale", 1)

	widgetSpaceMargin = WG.FlowUI.elementMargin
	bgpadding = WG.FlowUI.elementPadding
	elementCorner = WG.FlowUI.elementCorner

	RectRound = WG.FlowUI.Draw.RectRound
	UiElement = WG.FlowUI.Draw.Element
	UiButton = WG.FlowUI.Draw.Button

	font = WG.fonts.getFont("fonts/exo2/Exo2-Bold.ttf")
	font2 = font

	if voteDlist then
		StartVote() -- the open vote is drawn again at the new size
	end
end

function widget:PlayerChanged(playerID)
	mySpec = Spring.GetSpectatingState()
	myPlayerName, _, mySpec, myTeamID, myAllyTeamID = Spring.GetPlayerInfo(myPlayerID, false)
end

function widget:Update()
	if not voteEndTime and voteStartTime and (voteStartTime + voteTimeout < os.clock()) then
		voteEndTime = os.clock() + (voteEndDelay * 0.5)
		voteEndText = "-----"
		MinimizeVote()
		--CloseVote()
	end

	if voteEndTime and os.clock() > voteEndTime then
		CloseVote()
	end
end

function widget:Initialize()
	widget:ViewResize()
	WG.scouterVote = { GetPosition = function()
		if voteDlist and not minimapBlocked then return windowArea end
	end }
end

function widget:GameFrame(n)
	if n > 0 and not gameStarted then
		gameStarted = true
		myPlayerID = Spring.GetLocalPlayerID()
		myPlayerName, _, mySpec, myTeamID, myAllyTeamID = Spring.GetPlayerInfo(myPlayerID, false)
	end
	widget._handler:RemoveCallIn("GameFrame")
end

local function colourNames(teamID)
	local nameColourR, nameColourG, nameColourB, _ = Spring.GetTeamColor(teamID)
	--if (not mySpecStatus) and anonymousMode ~= "disabled" and teamID ~= myTeamID then
	--	nameColourR, nameColourG, nameColourB = anonymousTeamColor[1], anonymousTeamColor[2], anonymousTeamColor[3]
	--end
	return ColorString(nameColourR, nameColourG, nameColourB)
end

function widget:AddConsoleLine(lines, priority)
	if priority and priority == L_DEPRECATED then
		return
	end
	if not WG.rejoin or not WG.rejoin.showingRejoining() then
		lines = lines:match("^%[f=[0-9]+%] (.*)$") or lines
		for line in lines:gmatch("[^\n]+") do
			-- system message
			if ssub(line, 1, 1) == ">" and ssub(line, 3, 3) ~= "<" then
				-- vote called
				-- > [teh]cluster1[00] * [teh]N0by called a vote for command "stop" [!vote y, !vote n, !vote b]
				-- > [teh]cluster2[06] * [ur]mum called a vote for command "stop please" [!vote y, !vote n, !vote b]
				if sfind(line, " called a vote ", nil, true) and sfind(line, ' "', nil, true) then
					-- find who started the vote, and see if we're allied
					local ownerPlayername = false
					local alliedWithVoteOwner = false
					local players = Spring.GetPlayerList()
					for _, playerID in ipairs(players) do
						local playerName, _, spec, teamID, allyTeamID = Spring.GetPlayerInfo(playerID, false)
						if sfind(line, string.gsub(playerName, "%p", "%%%1") .. " called a vote ") then
							ownerPlayername = playerName
							if allyTeamID == myAllyTeamID then
								alliedWithVoteOwner = true
							end
							break
						end
					end
					weAreVoteOwner = (ownerPlayername == myPlayerName)

					-- Host may truncate very long vote commands, omitting the closing quote / [!vote ...] suffix
					local titleStart = sfind(line, ' "')
					local titleEnd = sfind(line, '" ', nil, true)
					local title
					if titleEnd then
						title = ssub(line, titleStart + 2, titleEnd - 1)
					else
						title = ssub(line, titleStart + 2) .. "..."
					end
					title = title .. "?"
					title = title:sub(1, 1):upper() .. title:sub(2)

					if not isreplay then
						eligibleToVote = alliedWithVoteOwner
						if not eligibleToVote then
							for _, keyword in pairs(globalVoteWords) do
								if sfind(slower(title), keyword, nil, true) then
									eligibleToVote = true
									break
								end
							end
						end
						if mySpec then
							eligibleToVote = false
						end
					end

					local individualResignTarget = string.match(line, INDIVIDUAL_RESIGN_VOTE_PATTERN)
					local teamResignTarget = string.match(line, TEAM_RESIGN_VOTE_PATTERN)

					local isIndividualResignVote = individualResignTarget ~= nil
					local isTeamResignVote = teamResignTarget ~= nil

					local isResignVote = isIndividualResignVote or isTeamResignVote
					local isResignVoteMyTeam = mySpec
						or (isIndividualResignVote and isTeamPlayer(individualResignTarget))
						or (isTeamResignVote and isTeamPlayer(teamResignTarget))

					-- colorize playername
					if isResignVote or isResignVoteMyTeam then
						local players = Spring.GetPlayerList()
						for _, pID in ipairs(players) do
							local name, _, _, teamID, _ = Spring.GetPlayerInfo(pID, false)
							name = (
								(WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(pID)
							) or name
							local pos = sfind(title, " " .. name .. " ", nil, true)
							if pos then
								title = ssub(title, 1, pos - 1)
									.. colourNames(teamID)
									.. " "
									.. name
									.. " "
									.. titlecolor
									.. ssub(title, pos + string.len(" " .. name .. " "))
								break
							end
						end
					end

					if not isResignVote or isResignVoteMyTeam then
						votesRequired = nil
						votesEligible = nil
						votesCountYes = 0
						votesCountNo = 0
						minimized = false
						StartVote(title)
					end
				elseif voteDlist and not voteEndTime then
					-- > [teh]cluster1[00] * Vote for command "stop" passed.
					-- > [teh]cluster1[01] * Vote for command "forcestart" passed (delay expired, away vote mode activated for ArkanisLupus,ROBOTRONIC,d
					if sfind(line, "* Vote for command", nil, true) then
						voteEndTime = os.clock() + voteEndDelay
						if sfind(line, " passed", nil, true) then
							voteEndText = BAR.I18N("ui.voting.votepassed")
						elseif sfind(line, " failed", nil, true) then
							voteEndText = BAR.I18N("ui.voting.votefailed")
						end
						MinimizeVote()
					end
					-- > [teh]cluster1[01] * Vote cancelled by stown13
					-- > [teh]cluster1[01] * Game starting, cancelling "forceStart" vote
					-- > [teh]cluster2[00] * Cancelling "gKick Raiser" vote (command executed directly by Flaka)
					if
						sfind(line, "* Vote cancelled", nil, true)
						or sfind(line, "* Game starting, cancelling ", nil, true)
						or sfind(line, " vote (command executed directly by ", nil, true)
					then
						voteEndTime = os.clock() + voteEndDelay
						voteEndText = BAR.I18N("ui.voting.votecancelled")
						MinimizeVote()
					end
					-- > [teh]cluster2[00] * [Z]kynet, you cannot vote currently, there is no vote in progress.
					if sfind(line, ", you cannot vote currently, there is no vote in progress.", nil, true) then
						voteEndTime = os.clock() + (voteEndDelay * 0.5)
						voteEndText = "-----"
						MinimizeVote()
					end
				end

				-- > [teh]cluster1[00] * 10 users allowed to vote.
				local allowed = voteDlist and slower(line):match("%* (%d+) users allowed to vote%.")
				if allowed then
					votesEligible = tonumber(allowed)
				end

				-- > [teh]cluster1[00] * Vote in progress: "stop" [y:1/4, n:1/3] (43s remaining)
				-- > [teh]cluster2[00] * Vote in progress: "resign Raghna TEAM" [y:2/4(3), n:0/2(3)] (57s remaining)
				-- > [teh]cluster2[00] * Vote in progress: "resign [teh]Teddy TEAM" [y:1/1(4), n:0/1(3), votes:1/3] (40s remaining)
				-- (the counts are in the brackets after the quoted command; a line in another shape is left alone)
				local counts = voteDlist and slower(line):match('vote in progress: ".*" %[(.-)%]')
				if counts then
					local yesVotes, yesVotesNeeded = counts:match("y:(%d+)/(%d+)")
					local noVotes, noVotesNeeded = counts:match("n:(%d+)/(%d+)")
					if yesVotes and noVotes then
						yesVotesNeeded = tonumber(yesVotesNeeded)
						noVotesNeeded = tonumber(noVotesNeeded)
						votesCountYes = tonumber(yesVotes)
						votesCountNo = tonumber(noVotes)
						votesRequired = yesVotesNeeded
						if not votesEligible then
							if (yesVotesNeeded + noVotesNeeded) % 2 == 1 then
								votesEligible = yesVotesNeeded + noVotesNeeded - 2
							else
								votesEligible = yesVotesNeeded + noVotesNeeded - 1
							end
						end
						voteStartTime = os.clock()
						StartVote()
					end
				end
			end
		end
	end
end

function widget:IsAbove(x, y)
	if voteDlist and minimapRevision ~= S.minimap.revision then StartVote() end
	return voteDlist and not minimapBlocked and not (WG.topbar and WG.topbar.showingQuit())
		and math_isInRect(x, y, windowArea[1], windowArea[2], windowArea[3], windowArea[4])
end

function widget:MousePress(x, y, button)
	if button ~= 1 or not self:IsAbove(x, y) then return false end
	if not buttonAt(x, y) then
		dragX, dragY = x - windowArea[1], y - windowArea[4]
		return true
	end
	if voteDlist and eligibleToVote and not voteEndText and button == 1 then
		if math_isInRect(x, y, windowArea[1], windowArea[2], windowArea[3], windowArea[4]) then
			-- (nothing while minimized: its buttons do not show)
			local pressed = buttonAt(x, y)
			if pressed == "y" then
				Spring.SendCommands("say !vote y")
				MinimizeVote()
			elseif pressed == "n" then
				Spring.SendCommands(weAreVoteOwner and "say !endvote" or "say !vote n")
				MinimizeVote()
			elseif pressed == "esc" then
				Spring.SendCommands("say !vote b")
				MinimizeVote()
			end
			return true
		end
	end
end

function widget:MouseMove(x, y)
	if dragX and voteDlist then
		positionX, positionY = S.snapWindow(self, x - dragX, y - dragY, vsx, vsy)
		StartVote()
	end
end

function widget:MouseRelease()
	dragX, dragY = nil, nil
end

function widget:GetConfigData()
	return { x = positionX, y = positionY }
end

function widget:SetConfigData(data)
	positionX, positionY = tonumber(data.x), tonumber(data.y)
end

function widget:Shutdown()
	WG.scouterVote = nil
	CloseVote()
end

function widget:DrawScreen()
	if voteDlist then
		if minimapRevision ~= S.minimap.revision then StartVote() end
		if not minimapBlocked and (not WG.topbar or not WG.topbar.showingQuit()) then
			if eligibleToVote then
				-- drawn again when the mouse comes onto another button or leaves one
				local x, y, _ = spGetMouseState()
				if buttonAt(x, y) ~= hovered then
					StartVote() -- refresh
				end
			end
			S.recordWindow(self, unpack(windowArea))
			gl.CallList(voteDlist)
		end
	end
end

end

S.nativeWidgets = {
	gui_spectator_hud = "Spectator HUD",
	gui_ecostats = "Ecostats",
	gui_chat = "Chat",
	gui_top_bar = "Top Bar",
	gui_converter_usage = "Converter Usage", gui_rejoinprogress = "Rejoin progress", gui_vote_interface = "Vote interface",
	gui_advplayerslist = "AdvPlayersList", gui_advplayerslist_gameinfo = "AdvPlayersList Game Info",
	gui_advplayerslist_unittotals = "AdvPlayersList Unit Totals", gui_advplayerslist_music_new = "AdvPlayersList Music Player New",
	camera_player_tv = "Player-TV", gui_clearmapmarks = "Clearmapmarks button", gui_info = "Info",
	gui_buildmenu = "Build menu", gui_gridmenu = "Grid menu", gui_ordermenu = "Order menu", gui_scouter = "Scouter",
}
S.componentOrder = { "core", "events", "vote", "teamArmy", "clock", "totals", "music", "rejoin", "camera", "clear", "info", "chat", "indicators", "player", "replay" }
if Spring.IsReplay() then
	S.nativeWidgets.gui_replaybuttons = "Replay buttons"
end
S.headerComponents = { clock = true, totals = true, camera = true, indicators = true, clear = true }
S.componentAPIs = { vote = "scouterVote", teamArmy = "scouterTeamArmy", core = "spectatorHUD", clock = "displayinfo", totals = "unittotals", music = "music", rejoin = "rejoin", camera = "playertv", clear = "clearmapmarks", info = "info", chat = "chat", indicators = "scouterIndicators", player = "scouterPlayer" }
S.preferences = { vertical = false, x = 0, y = 0.3 }

S.layoutPresets = {
	{
		width = 1366, height = 768,
		core = { x = 0.01, y = 0.27, width = 1328, height = 190 },
		events = { x = 0.01, y = 0.71, width = 260, height = 195 },
		teamArmy = { x = 0.195, y = 0.97, width = 720, height = 92 },
		player = { x = 0.73, y = 0.87, width = 350, height = 279 },
		chat = { x = 0.225, y = 0.49, width = 440, height = 150 },
		info = { x = 0.73, y = 0.49, width = 350, height = 125 },
		music = { x = 0.73, y = 0.92, width = 350, height = 26 },
	},
	{
		width = 1920, height = 1080,
		core = { x = 0.02, y = 0.28, width = 1844, height = 260 },
		events = { x = 0.015, y = 0.73, width = 340, height = 225 },
		teamArmy = { x = 0.22, y = 0.97, width = 928, height = 100 },
		player = { x = 0.73, y = 0.89, width = 480, height = 345 },
		chat = { x = 0.23, y = 0.49, width = 550, height = 180 },
		info = { x = 0.73, y = 0.55, width = 480, height = 190 },
		music = { x = 0.73, y = 0.94, width = 480, height = 30 },
	},
	{
		width = 3440, height = 1440,
		core = { x = 0.15, y = 0.25, width = 2400, height = 300 },
		events = { x = 0.01, y = 0.69, width = 460, height = 300 },
		teamArmy = { x = 0.27, y = 0.97, width = 1580, height = 116 },
		player = { x = 0.77, y = 0.91, width = 730, height = 490 },
		chat = { x = 0.02, y = 0.46, width = 640, height = 210 },
		info = { x = 0.77, y = 0.55, width = 730, height = 230 },
		music = { x = 0.77, y = 0.95, width = 730, height = 32 },
	},
}

S.builtInLayouts = {
	["1366x768"] = {
		height = 736,
		layout = {
			chat = {
				bold = true,
				height = 208.421036,
				hideBody = false,
				nameMode = "Short",
				showTimestamps = false,
				transparency = 0.59254372,
				width = 437.894745,
				x = 0.44428152,
				y = 0.26902172,
			},
			core = {
				bold = true,
				hidden = false,
				playerIdentityOptions = {
					horizontal = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
					vertical = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
				},
				rosterNameModes = {
					horizontal = "Full",
					vertical = "Full",
				},
				scaleMultiplier = 1,
				showFocus = true,
				showResources = true,
				showValues = true,
				transparency = 0.42307621,
				vertical = true,
				windowHeights = {
					horizontal = 286.200012,
					vertical = 432.042084,
				},
				windowWidths = {
					horizontal = 910.585083,
					vertical = 366.828979,
				},
				x = 0,
				y = 0.55766302,
			},
			events = {
				height = 209.35791,
				hidden = false,
				opacity = 0.33706456,
				width = 267.368469,
				x = 0.25548938,
				y = 0.27023101,
			},
			fontSizes = {
				chat = 14,
			},
			hiddenWindows = {},
			info = {
				bold = true,
				height = 131.35965,
				hidden = false,
				nativeDisplay = {
					alwaysShow = false,
					displayMapPosition = false,
					showBuilderBuildlist = true,
				},
				opacity = 0.60000002,
				width = 363.671112,
				x = 0.38801742,
				y = 1,
			},
			largeFonts = false,
			music = {
				height = 30.4386177,
				nativeDisplay = {
					showGUI = true,
				},
				width = 239.460449,
				x = 0.83322036,
				y = 0.96619564,
			},
			player = {
				bold = true,
				height = 433.026306,
				hidden = false,
				nameMode = "Full",
				opacity = 0.40043864,
				orientationSizes = {},
				placementVersion = 1,
				showLabs = true,
				showUnits = true,
				vertical = true,
				width = 243.671097,
				x = 0.83028769,
				y = 0.92690665,
			},
			teamArmy = {
				bold = true,
				height = 100.936859,
				hidden = false,
				layoutVersion = 2,
				opacity = 0.17850879,
				orientationSizes = {},
				showLabels = true,
				showMetrics = true,
				vertical = true,
				width = 360,
				x = 0.74926686,
				y = 0.36939231,
			},
			vote = {
				x = 0.45668605,
				y = 0.81527776,
			},
		},
		uiScale = 0.95,
		width = 1364,
	},
	["1920x1080"] = {
		height = 1048,
		layout = {
			chat = {
				bold = true,
				height = 177.855743,
				hideBody = false,
				nameMode = "Full",
				showTimestamps = true,
				transparency = 0.59254372,
				width = 792.028564,
				x = 0.30813348,
				y = 1,
			},
			core = {
				bold = true,
				hidden = false,
				playerIdentityOptions = {
					horizontal = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
					vertical = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
				},
				rosterNameModes = {
					horizontal = "Full",
					vertical = "Full",
				},
				scaleMultiplier = 1,
				showFocus = true,
				showResources = true,
				showValues = true,
				transparency = 0.42307621,
				vertical = false,
				windowHeights = {
					horizontal = 301.473663,
					vertical = 388.336914,
				},
				windowWidths = {
					horizontal = 1330.60974,
					vertical = 955.263184,
				},
				x = 0.20907195,
				y = 0.27328244,
			},
			events = {
				height = 299.298218,
				hidden = false,
				opacity = 0.33706456,
				width = 268.048157,
				x = 0.86723369,
				y = 0.27131042,
			},
			fontSizes = {
				core = 15,
			},
			hiddenWindows = {},
			info = {
				bold = true,
				height = 196.179352,
				hidden = false,
				nativeDisplay = {
					alwaysShow = false,
					displayMapPosition = false,
					showBuilderBuildlist = true,
				},
				opacity = 0.60000002,
				width = 342.631592,
				x = 0.83029199,
				y = 0.93226039,
			},
			largeFonts = false,
			music = {
				height = 38.0116692,
				nativeDisplay = {
					showGUI = true,
				},
				width = 342.631592,
				x = 0.83029199,
				y = 0.96671754,
			},
			player = {
				bold = true,
				height = 699.999939,
				hidden = false,
				nameMode = "Full",
				opacity = 0.40043864,
				orientationSizes = {
					horizontal = {
						height = 531.345032,
						width = 600,
					},
				},
				placementVersion = 1,
				showLabs = true,
				showUnits = true,
				vertical = true,
				width = 342.631592,
				x = 0.83029199,
				y = 0.90585232,
			},
			teamArmy = {
				bold = true,
				height = 121.473694,
				hidden = false,
				layoutVersion = 2,
				opacity = 0.17850879,
				orientationSizes = {
					horizontal = {
						height = 230.526321,
						width = 758.982544,
					},
				},
				showLabels = true,
				showMetrics = true,
				vertical = true,
				width = 422.105255,
				x = 0,
				y = 0.27328244,
			},
			vote = {
				x = 0.43720931,
				y = 0.85694444,
			},
		},
		uiScale = 0.95,
		width = 1918,
	},
	["3440x1440"] = {
		height = 1440,
		layout = {
			chat = {
				bold = true,
				height = 475.78952,
				hideBody = false,
				nameMode = "Full",
				showTimestamps = true,
				transparency = 0.59254372,
				width = 746.754211,
				x = 0,
				y = 0.61388892,
			},
			core = {
				bold = true,
				hidden = false,
				playerIdentityOptions = {
					horizontal = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
					vertical = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
				},
				rosterNameModes = {
					horizontal = "Full",
					vertical = "Full",
				},
				scaleMultiplier = 1,
				showFocus = true,
				showResources = true,
				showValues = true,
				transparency = 0.42307621,
				vertical = true,
				windowHeights = {
					horizontal = 508.828827,
					vertical = 842.736877,
				},
				windowWidths = {
					horizontal = 1740,
					vertical = 588.421082,
				},
				x = 0.83749998,
				y = 0.55597222,
			},
			events = {
				height = 350.526367,
				hidden = false,
				opacity = 0.33706456,
				width = 471.578949,
				x = 0.86976743,
				y = 0.78674239,
			},
			fontSizes = {
				core = 19,
				player = 21,
				teamArmy = 15,
			},
			hiddenWindows = {},
			info = {
				bold = true,
				height = 191.578934,
				hidden = false,
				nativeDisplay = {
					alwaysShow = false,
					displayMapPosition = false,
					showBuilderBuildlist = true,
				},
				opacity = 0.60000002,
				width = 474.736847,
				x = 0.86889535,
				y = 0.93472224,
			},
			largeFonts = false,
			music = {
				height = 51.578949,
				nativeDisplay = {
					showGUI = true,
				},
				width = 474.736847,
				x = 0.86889535,
				y = 0.96875,
			},
			player = {
				bold = true,
				height = 454.736877,
				hidden = false,
				nameMode = "Full",
				opacity = 0.40043864,
				orientationSizes = {
					vertical = {
						height = 892.631531,
						width = 545.391296,
					},
				},
				placementVersion = 1,
				showLabs = true,
				showUnits = true,
				vertical = false,
				width = 1066.3158,
				x = 0,
				y = 0.30000001,
			},
			teamArmy = {
				bold = true,
				height = 117.052612,
				hidden = false,
				layoutVersion = 2,
				opacity = 0.17850879,
				orientationSizes = {
					horizontal = {
						height = 438.105255,
						width = 720,
					},
					vertical = {
						height = 92,
						width = 1212.63159,
					},
				},
				showLabels = true,
				showMetrics = true,
				vertical = false,
				width = 1243.15796,
				x = 0.32587209,
				y = 1,
			},
			vote = {
				x = 0.43720931,
				y = 0.85694444,
			},
		},
		uiScale = 0.95,
		width = 3440,
	},
}

function S.defaultLayout(width, height)
	local best, bestDistance
	for _, preset in ipairs(S.layoutPresets) do
		local distance = math.log(width / preset.width)^2 + math.log(height / preset.height)^2
		if not bestDistance or distance < bestDistance then best, bestDistance = preset, distance end
	end
	return best
end

function S.defaultPanelConfig(preset, key, width, height, uiScale)
	if key == "replay" then return { x = 0.50, y = 0.75, hidden = false, opacity = 0.7 } end
	local rect = preset[key]
	if not rect then return end
	local w, h = rect.width / preset.width * width / uiScale, rect.height / preset.height * height / uiScale
	local config = { x = rect.x, y = rect.y, width = w, height = h }
	if key == "core" then
		config.vertical = false
		config.windowWidths = { horizontal = w, vertical = preset.player.width / preset.width * width / uiScale }
		config.windowHeights = { horizontal = h, vertical = height * 0.54 / uiScale }
	elseif key == "player" then
		config.placementVersion = 1
		config.vertical = preset.width < 3440
	elseif key == "teamArmy" then
		config.height = rect.height
		config.vertical = false
		config.layoutVersion = 1
	elseif key == "chat" or key == "info" or key == "music" then
		return { scouterWindow = config }
	end
	return config
end
S.legacy = {}
S.resolutionLayouts, S.customDefaultLayouts = {}, {}
S.layoutFields = {
	core = { "x", "y", "windowWidths", "windowHeights" },
	events = { "x", "y", "width", "height" },
	teamArmy = { "x", "y", "width", "height", "orientationSizes", "layoutVersion" },
	player = { "x", "y", "width", "height", "orientationSizes", "placementVersion" },
	chat = { "x", "y", "width", "height" },
	info = { "x", "y", "width", "height" },
	music = { "x", "y", "width", "height" },
	vote = { "x", "y" },
	replay = { "x", "y" },
}

function S.layoutCopy(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, entry in pairs(value) do copy[key] = S.layoutCopy(entry) end
	return copy
end

function S.resolutionKey(width, height)
	return width .. "x" .. height
end

function S.builtInLayout(preset, width, height, uiScale)
	local source = S.builtInLayouts[S.resolutionKey(preset.width, preset.height)]
	if not source then return end
	local snapshot = S.layoutCopy(source.layout)
	local horizontal = width / source.width * source.uiScale / uiScale
	local vertical = height / source.height * source.uiScale / uiScale
	local function resizePanel(panel, baselineHeight)
		if panel.width then panel.width = panel.width * horizontal end
		if panel.height then panel.height = baselineHeight + (panel.height - baselineHeight) * vertical end
	end
	for key in pairs(S.layoutFields) do
		local panel = snapshot[key]
		if panel then
			local baselineHeight = key == "teamArmy" and 92 or 0
			resizePanel(panel, baselineHeight)
			for _, size in pairs(panel.orientationSizes or {}) do resizePanel(size, baselineHeight) end
			for mode, size in pairs(panel.windowWidths or {}) do panel.windowWidths[mode] = size * horizontal end
			for mode, size in pairs(panel.windowHeights or {}) do panel.windowHeights[mode] = size * vertical end
		end
	end
	return snapshot
end

function S.layoutContainer(key, config)
	if key == "chat" or key == "info" or key == "music" then return config.scouterWindow end
	return config
end

function S.readLayoutFontSizes(sizes)
	local fonts = {}
	for key, value in pairs(type(sizes) == "table" and sizes or {}) do
		if type(value) == "number" and value >= 10 and value <= 24 then fonts[key] = math.floor(value + 0.5) end
	end
	return fonts
end

S.layoutCollapseFields = {
	core = "hidden",
	events = "hidden",
	teamArmy = "hidden",
	player = "hidden",
	info = "hidden",
	chat = "hideBody",
	replay = "hidden",
}

S.layoutDisplayOptions = {
	core = { "showResources", "showValues", "showFocus", "playerIdentityOptions", "rosterNameModes", "bold", "scaleMultiplier" },
	chat = { "showTimestamps", "nameMode", "bold" },
	player = { "showLabs", "showUnits", "nameMode", "bold" },
	teamArmy = { "showLabels", "showMetrics", "bold" },
	info = { "bold" },
}
S.layoutNativeDisplayOptions = {
	info = { "showBuilderBuildlist", "displayMapPosition", "alwaysShow" },
	music = { "showGUI" },
}

S.layoutOpacityFields = {
	core = "transparency",
	chat = "transparency",
	events = "opacity",
	teamArmy = "opacity",
	player = "opacity",
	info = "opacity",
	replay = "opacity",
}

function S.captureResolutionLayout()
	local snapshot = {
		fontSizes = S.readLayoutFontSizes(S.manualFontSizes),
		largeFonts = (S.fontMultiplier or 1) > 1,
		hiddenWindows = S.layoutCopy(S.hiddenWindows),
	}
	for key, fields in pairs(S.layoutFields) do
		local child = S.children[key]
		local config = child and child:GetConfigData() or (key == "core" and S.preferences or S.saved[key])
		local source = config and S.layoutContainer(key, config)
		if source then
			local geometry = {}
			for _, field in ipairs(fields) do geometry[field] = S.layoutCopy(source[field]) end
			if key == "core" or key == "teamArmy" or key == "player" then geometry.vertical = source.vertical end
			local displayOptions = S.layoutDisplayOptions[key]
			if displayOptions then
				for _, field in ipairs(displayOptions) do geometry[field] = S.layoutCopy(source[field]) end
			end
			local nativeOptions = S.layoutNativeDisplayOptions[key]
			if nativeOptions then
				geometry.nativeDisplay = {}
				for _, field in ipairs(nativeOptions) do geometry.nativeDisplay[field] = S.layoutCopy(config[field]) end
			end
			local collapseField = S.layoutCollapseFields[key]
			if collapseField then geometry[collapseField] = source[collapseField] == true end
			local opacityField = S.layoutOpacityFields[key]
			if opacityField then geometry[opacityField] = source[opacityField] end
			snapshot[key] = geometry
		end
	end
	return snapshot
end

function S.saveResolutionLayout()
	if S.layoutResolution then S.resolutionLayouts[S.layoutResolution] = S.captureResolutionLayout() end
end

function S.saveDefaultLayout()
	local width, height = Spring.GetViewGeometry()
	if width < 1 or height < 1 then return end
	local resolution = S.resolutionKey(width, height)
	S.customDefaultLayouts[resolution] = S.captureResolutionLayout()
	S.layoutDefaultSavedUntil = os.clock() + 2
end

function S.applyLayoutGeometry(key, config, snapshot, preset, width, height, uiScale, restoreVisibility)
	local fields = S.layoutFields[key]
	if not fields then return config end
	local geometry = type(snapshot) == "table" and snapshot[key]
	local savedGeometry = type(geometry) == "table" and geometry
	if not savedGeometry then
		local defaults = S.defaultPanelConfig(preset, key, width, height, uiScale)
		if not defaults then return config end
		geometry = S.layoutContainer(key, defaults)
		if key == "player" and config.vertical == false and defaults.vertical then
			geometry.width = math.max(600, geometry.width)
			geometry.x = math.max(0, 1 - geometry.width * uiScale / width - 0.02)
		elseif key == "teamArmy" and config.vertical then
			geometry.width = math.max(360, geometry.width * 0.5)
		end
	end
	local target = S.layoutContainer(key, config)
	if not target then
		target = {}
		config.scouterWindow = target
	end
	for _, field in ipairs(fields) do target[field] = S.layoutCopy(geometry[field]) end
	local collapseField = S.layoutCollapseFields[key]
	if restoreVisibility and collapseField then target[collapseField] = geometry[collapseField] == true end
	if savedGeometry then
		local opacityField = S.layoutOpacityFields[key]
		if opacityField and type(geometry[opacityField]) == "number" then target[opacityField] = geometry[opacityField] end
		if type(geometry.vertical) == "boolean" then target.vertical = geometry.vertical end
		local displayOptions = S.layoutDisplayOptions[key]
		if displayOptions then
			for _, field in ipairs(displayOptions) do
				if geometry[field] ~= nil then target[field] = S.layoutCopy(geometry[field]) end
			end
		end
		local nativeOptions = S.layoutNativeDisplayOptions[key]
		if nativeOptions and type(geometry.nativeDisplay) == "table" then
			for _, field in ipairs(nativeOptions) do
				if geometry.nativeDisplay[field] ~= nil then config[field] = S.layoutCopy(geometry.nativeDisplay[field]) end
			end
		end
	end
	return config
end

function S.updateResolution(dt)
	local width, height = Spring.GetViewGeometry()
	if width < 1 or height < 1 then return end
	local resolution = S.resolutionKey(width, height)
	if resolution == S.layoutResolution then
		S.pendingResolution = nil
		return
	end
	if S.pendingResolution ~= resolution then
		S.pendingResolution, S.resolutionDelay = resolution, 0.15
		return
	end
	S.resolutionDelay = S.resolutionDelay - dt
	if S.resolutionDelay > 0 then return end

	S.saveResolutionLayout()
	S.applyResolutionLayout(width, height, S.resolutionLayouts[resolution] or S.customDefaultLayouts[resolution], true, true)
end

function S.restoreLayoutFonts(snapshot)
	S.manualFontSizes = S.readLayoutFontSizes(type(snapshot) == "table" and snapshot.fontSizes)
	if type(snapshot) == "table" and type(snapshot.largeFonts) == "boolean" then
		S.fontMultiplier = snapshot.largeFonts and 1.25 or 1
	end
end

function S.applyResolutionLayout(width, height, snapshot, restoreFonts, restoreVisibility)
	local preset = S.defaultLayout(width, height)
	local uiScale = math.max(0.4, Spring.GetConfigFloat("ui_scale", 1))
	if not snapshot then
		snapshot = S.builtInLayout(preset, width, height, uiScale)
		if snapshot then restoreFonts, restoreVisibility = true, true end
	end
	if restoreFonts then S.restoreLayoutFonts(snapshot) end
	if restoreVisibility then
		local hidden = type(snapshot) == "table" and snapshot.hiddenWindows
		S.hiddenWindows = type(hidden) == "table" and S.layoutCopy(hidden) or {}
	end
	for _, key in ipairs(S.componentOrder) do
		local child = S.children[key]
		if S.layoutFields[key] and child and child.GetConfigData and child.SetConfigData then
			child:SetConfigData(S.applyLayoutGeometry(key, child:GetConfigData(), snapshot, preset, width, height, uiScale, restoreVisibility))
		end
	end
	local info = S.children.info
	if info and info.ViewResize then info:ViewResize() end
	S.layoutResolution, S.pendingResolution = S.resolutionKey(width, height), nil
end

function S.resetResolutionLayout()
	local width, height = Spring.GetViewGeometry()
	if width < 1 or height < 1 then return end
	local resolution = S.resolutionKey(width, height)
	if S.layoutResolution ~= resolution then S.saveResolutionLayout() end
	S.resolutionLayouts[resolution] = nil
	local snapshot = S.customDefaultLayouts[resolution]
	S.applyResolutionLayout(width, height, snapshot,
		type(snapshot) == "table" and type(snapshot.fontSizes) == "table",
		type(snapshot) == "table" and type(snapshot.hiddenWindows) == "table")
end

S.layoutFile = "LuaUI/Config/scouter-layouts.json"
S.layoutFileLimit = 256 * 1024

function S.layoutNumber(value, lower, upper)
	if type(value) == "number" and value >= lower and value <= upper then return value end
end

function S.cleanLayoutSnapshot(source)
	if type(source) ~= "table" or type(source.core) ~= "table" then return end
	local result = {
		fontSizes = {},
		hiddenWindows = {},
		largeFonts = source.largeFonts == true,
	}
	local fonts = S.readLayoutFontSizes(source.fontSizes)
	for key in pairs(S.layoutOpacityFields) do result.fontSizes[key] = fonts[key] end
	for _, entry in ipairs(S.windowControls) do
		local key = entry[1]
		if type(source.hiddenWindows) == "table" and source.hiddenWindows[key] == true then result.hiddenWindows[key] = true end
	end
	if type(source.hiddenWindows) == "table" and source.hiddenWindows.replay == true then result.hiddenWindows.replay = true end
	for key, fields in pairs(S.layoutFields) do
		local input = source[key]
		if type(input) == "table" then
			local panel = {}
			for _, field in ipairs(fields) do
				local value = input[field]
				if field == "x" or field == "y" then
					panel[field] = S.layoutNumber(value, 0, 1)
				elseif field == "windowWidths" or field == "windowHeights" or field == "orientationSizes" then
					if type(value) == "table" then
						panel[field] = {}
						for _, mode in ipairs({ "vertical", "horizontal" }) do
							local saved = value[mode]
							if field == "orientationSizes" then
								if type(saved) == "table" then
									local width = S.layoutNumber(saved.width, 1, 32768)
									local height = S.layoutNumber(saved.height, 1, 32768)
									if width and height then panel[field][mode] = { width = width, height = height } end
								end
							else
								panel[field][mode] = S.layoutNumber(saved, 1, 32768)
							end
						end
					end
				else
					panel[field] = S.layoutNumber(value, 1, 32768)
				end
			end
			local collapse = S.layoutCollapseFields[key]
			if collapse and type(input[collapse]) == "boolean" then panel[collapse] = input[collapse] end
			local opacity = S.layoutOpacityFields[key]
			if opacity then panel[opacity] = S.layoutNumber(input[opacity], 0, 1) end
			if type(input.vertical) == "boolean" then panel.vertical = input.vertical end
			for _, field in ipairs(S.layoutDisplayOptions[key] or {}) do
				local value = input[field]
				if field == "rosterNameModes" or field == "playerIdentityOptions" then
					if type(value) == "table" then
						panel[field] = {}
						for _, mode in ipairs({ "vertical", "horizontal" }) do
							local saved = value[mode]
							if field == "rosterNameModes" then
								if saved == "Full" or saved == "Short" or saved == "Color" then panel[field][mode] = saved end
							elseif type(saved) == "table" then
								panel[field][mode] = {}
								for _, icon in ipairs({ "ping", "flag", "rank", "skill" }) do
									if type(saved[icon]) == "boolean" then panel[field][mode][icon] = saved[icon] end
								end
							end
						end
					end
				elseif field == "nameMode" then
					if value == "Full" or value == "Short" or value == "Color" then panel[field] = value end
				elseif field == "scaleMultiplier" then
					panel[field] = S.layoutNumber(value, 0.75, 1.5)
				elseif type(value) == "boolean" then
					panel[field] = value
				end
			end
			if type(input.nativeDisplay) == "table" and S.layoutNativeDisplayOptions[key] then
				panel.nativeDisplay = {}
				for _, field in ipairs(S.layoutNativeDisplayOptions[key]) do
					local value = input.nativeDisplay[field]
					if type(value) == "boolean" then panel.nativeDisplay[field] = value end
				end
			end
			result[key] = panel
		end
	end
	if not result.core.x or not result.core.y then return end
	return result
end

function S.cleanLayoutProfiles(profiles)
	local cleaned = {}
	if type(profiles) == "table" then
		for key, snapshot in pairs(profiles) do
			if type(key) == "string" then
				local w, h = key:match("^([1-9]%d*)x([1-9]%d*)$")
				if S.layoutNumber(tonumber(w), 1, 32768) and S.layoutNumber(tonumber(h), 1, 32768) then
					cleaned[key] = S.cleanLayoutSnapshot(snapshot)
				end
			end
		end
	end
	return cleaned
end

function S.layoutFeedback(key, fallback)
	Spring.Echo(BAR.I18N("ui.scouter." .. key, { default = fallback }) .. " " .. S.layoutFile)
end

function S.exportLayouts()
	S.saveResolutionLayout()
	local ok, encoded = pcall(Json.encode, {
		version = 1,
		layouts = S.cleanLayoutProfiles(S.resolutionLayouts),
		defaults = S.cleanLayoutProfiles(S.customDefaultLayouts),
	})
	if not ok or type(encoded) ~= "string" or #encoded > S.layoutFileLimit then
		S.layoutFeedback("layout_export_error", "Could not export Scouter layouts.")
		return
	end
	local file = io.open(S.layoutFile, "wb")
	if file then
		local wrote = file:write(encoded)
		local closed = file:close()
		if wrote and closed then
			S.layoutFeedback("layout_exported", "Exported Scouter layouts to")
			return
		end
	end
	S.layoutFeedback("layout_export_error", "Could not export Scouter layouts.")
end

function S.importLayouts()
	local file = io.open(S.layoutFile, "rb")
	if not file then
		S.layoutFeedback("layout_import_error", "Could not import Scouter layouts from")
		return
	end
	local encoded = file:read(S.layoutFileLimit + 1) or ""
	file:close()
	local ok, decoded
	if #encoded <= S.layoutFileLimit then ok, decoded = pcall(Json.decode, encoded) end
	if not ok or type(decoded) ~= "table" or decoded.version ~= 1 then
		S.layoutFeedback("layout_import_error", "Could not import Scouter layouts from")
		return
	end
	local layouts, defaults = S.cleanLayoutProfiles(decoded.layouts), S.cleanLayoutProfiles(decoded.defaults)
	if not next(layouts) and not next(defaults) then
		S.layoutFeedback("layout_import_error", "Could not import Scouter layouts from")
		return
	end
	for resolution, snapshot in pairs(layouts) do S.resolutionLayouts[resolution] = snapshot end
	for resolution, snapshot in pairs(defaults) do S.customDefaultLayouts[resolution] = snapshot end
	local width, height = Spring.GetViewGeometry()
	local resolution = S.resolutionKey(width, height)
	local current = layouts[resolution] or defaults[resolution]
	if current then S.applyResolutionLayout(width, height, current, true, true) end
	S.layoutFeedback("layout_imported", "Imported Scouter layouts from")
end

S.metricIconPaths = {
	metalIncome = "metal", energyIncome = "energy",
	armyValue = "weapon", buildPower = "builder", damageDealt = "weaponexplo",
}

function S.drawMetricIcon(metric, x1, y1, x2, y2)
	local paths = S.metricIconPaths
	local w, h = x2 - x1, y2 - y1
	if metric.key == "metalProduced" then
		gl.Texture(false)
		for row = 0, 2 do
			local y = y1 + (0.13 + row * 0.24) * h
			local inset = (0.09 + row * 0.065) * w
			gl.Color(0.22, 0.27, 0.32, 1)
			gl.Rect(x1 + inset, y, x2 - inset, y + 0.19 * h)
			gl.Color(0.72, 0.81, 0.87, 1)
			gl.Rect(x1 + inset + 0.05 * w, y + 0.06 * h, x2 - inset - 0.05 * w, y + 0.15 * h)
		end
	elseif metric.key == "energyProduced" then
		gl.Texture(false)
		gl.Color(0.93, 0.70, 0.24, 1)
		gl.Rect(x1 + 0.40 * w, y1 + 0.78 * h, x1 + 0.60 * w, y1 + 0.92 * h)
		gl.Rect(x1 + 0.25 * w, y1 + 0.10 * h, x1 + 0.75 * w, y1 + 0.81 * h)
		gl.Color(0.20, 0.15, 0.08, 1)
		gl.Rect(x1 + 0.32 * w, y1 + 0.17 * h, x1 + 0.68 * w, y1 + 0.74 * h)
		gl.Color(1, 0.82, 0.32, 1)
		for charge = 0, 2 do
			local y = y1 + (0.22 + charge * 0.17) * h
			gl.Rect(x1 + 0.37 * w, y, x1 + 0.63 * w, y + 0.11 * h)
		end
	elseif metric.key == "mapControl" then
		gl.Texture(false)
		gl.Color(0.18, 0.21, 0.24, 1)
		gl.Rect(x1, y1, x2, y2)
		for row = 0, 2 do
			for column = 0, 2 do
				if row + column < 2 then gl.Color(0.65, 0.84, 0.67, 1)
				elseif row == 2 and column == 2 then gl.Color(0.9, 0.68, 0.54, 1)
				else gl.Color(0.45, 0.49, 0.51, 1) end
				gl.Rect(x1 + column * w / 3 + w / 20, y1 + row * h / 3 + h / 20,
					x1 + (column + 1) * w / 3 - w / 20, y1 + (row + 1) * h / 3 - h / 20)
			end
		end
	else
		gl.Color(1, 1, 1, 1)
		local icon = paths[metric.key]
		if not icon and metric.key ~= "armyLosses" then return end
		gl.Texture(icon and (":lc:LuaUI/Images/groupicons/" .. icon .. ".png") or ":l:LuaUI/Images/skull.dds")
		gl.TexRect(x1, y1, x2, y2)
		gl.Texture(false)
		local badge = ({ metalIncome = "^", energyIncome = "^", damageDealt = "+" })[metric.key]
		if badge then
			gl.Color(0.09, 0.12, 0.15, 1)
			gl.Rect(x1 + w * 0.48, y1, x2, y1 + h * 0.58)
			gl.Color(1, 0.95, 0.76, 1)
			gl.Text(badge, x1 + w * 0.75, y1 + h * 0.08, h * 0.5, "oc")
		end
	end
	gl.Color(1, 1, 1, 1)
end

function S.activeNativeWidgets()
	local files = widgetHandler:GetActiveWidgetFiles()
	assert(type(files) == "table", "Spectator HUD requires BAR's active-widget inventory API")
	local result = {}
	for _, file in ipairs(files) do
		local basename = file:lower():gsub("\\", "/"):match("([^/]+)%.lua$")
		local name = S.nativeWidgets[basename]
		if name then result[name] = true end
	end
	return result
end

function S.componentHandler(component)
	return setmetatable({
		RemoveWidget = function() component.disabled = true end,
		RemoveCallIn = function(_, name) component[name] = nil end,
		UpdateCallIn = function() end,
		RegisterGlobal = function(_, name, callback) return widgetHandler:RegisterGlobal(name, callback) end,
		DeregisterGlobal = function(_, name) return widgetHandler:DeregisterGlobal(name) end,
		AddAction = function(_, ...) return widgetHandler:AddAction(...) end,
		RemoveAction = function(_, ...) return widgetHandler:RemoveAction(...) end,
	}, { __index = function(_, key)
		local value = widgetHandler[key]
		if type(value) == "function" then return function(_, ...) return value(widgetHandler, ...) end end
		return value
	end })
end

function S.selectPlayer(playerID)
	if not Spring.GetSpectatingState() then return false end
	local name, _, spectator, teamID, _, _, _, _, _, _, options = Spring.GetPlayerInfo(playerID)
	if not name or spectator then return false end
	local alt, ctrl = Spring.GetModKeyState()
	if ctrl then
		Spring.SendCommands("toggleignore " .. ((options and options.accountid) or name))
		return true
	elseif alt then
		for offset = 1, 5 do
			local index = ((S.lastPip or 0) + offset - 1) % 5 + 1
			local pip = WG["pip" .. index]
			if pip and pip.TrackPlayer and pip.TrackPlayer(playerID) then S.lastPip = index; break end
		end
		return true
	end
	local now = os.clock()
	if S.lastPlayer == playerID and now - S.lastClick < 0.4 then
		S.selection = nil
		if WG.lockcamera and WG.lockcamera.SetPlayerID then WG.lockcamera.SetPlayerID(playerID) end
		S.lastPlayer = nil
	else
		S.selection = { player = playerID, team = teamID, time = now }
		S.lastPlayer = playerID
	end
	S.lastClick = now
	return true
end

function S.applySelection()
	local selection = S.selection
	if not selection or os.clock() - selection.time <= 0.4 then return end
	S.selection = nil
	local _, _, spectator, teamID = Spring.GetPlayerInfo(selection.player)
	if spectator or teamID ~= selection.team then return end
	local mode = Spring.GetMapDrawMode()
	Spring.SendCommands("specteam " .. teamID)
	if mode == "los" and Spring.GetMapDrawMode() ~= "los" then Spring.SendCommands("togglelos") end
	if WG.lockcamera and WG.lockcamera.GetPlayerID and WG.lockcamera.GetPlayerID() then
		WG.lockcamera.SetPlayerID(selection.player)
	end
end

function S.startComponents()
	local width, height = Spring.GetViewGeometry()
	local preset = S.defaultLayout(width, height)
	local uiScale = math.max(0.4, Spring.GetConfigFloat("ui_scale", 1))
	local resolution = S.resolutionKey(width, height)
	local changedResolution = S.layoutResolution and S.layoutResolution ~= resolution
	local needsDefaults = not S.hasCoreLayout
	local snapshot = S.resolutionLayouts[resolution] or S.customDefaultLayouts[resolution]
	if changedResolution then S.saveResolutionLayout() end
	if changedResolution or needsDefaults then
		snapshot = snapshot or S.builtInLayout(preset, width, height, uiScale)
		S.restoreLayoutFonts(snapshot)
		local hidden = type(snapshot) == "table" and snapshot.hiddenWindows
		S.hiddenWindows = type(hidden) == "table" and S.layoutCopy(hidden) or {}
	end
	if not S.hasCoreLayout then
		S.preferences = S.defaultPanelConfig(preset, "core", width, height, uiScale)
		S.hasCoreLayout = true
	end
	S.preferences.visible = true
	S.playerAPI = {
		SelectPlayer = S.selectPlayer,
		GetSelectedTeam = function() return S.selection and S.selection.team or Spring.GetLocalTeamID() end,
		GetPosition = function()
			local hud = WG.spectatorHUD
			local position = hud and hud.GetPosition and hud.GetPosition() or { 0, 0, 0, 0, 1 }
			return { position[1], position[2], position[1], position[4], position[5] }
		end,
	}
	WG.advplayerlist_api = S.playerAPI
	S.ownedAPIs = { advplayerlist_api = S.playerAPI }
	for _, key in ipairs(S.componentOrder) do
		local component = {}
		component._handler = S.componentHandler(component)
		S.children[key] = component
		S.factories[key](component)
		if component.SetConfigData then
			local config = key == "core" and S.preferences or S.saved[key] or S.defaultPanelConfig(preset, key, width, height, uiScale)
			if (changedResolution or needsDefaults) and type(snapshot) == "table" and (config or snapshot[key]) then
				config = S.applyLayoutGeometry(key, config or {}, snapshot, preset, width, height, uiScale, true)
			end
			if config then component:SetConfigData(config) end
		end
		component.initialized = true
		if component.Initialize then component:Initialize() end
		local apiName = S.componentAPIs[key]
		if apiName then S.ownedAPIs[apiName] = WG[apiName] end
	end
	S.layoutResolution, S.pendingResolution = resolution, nil
	S.phase = "active"
	local selected = Spring.GetSelectedUnits and Spring.GetSelectedUnits() or {}
	if S.children.info.SelectionChanged then S.children.info:SelectionChanged(selected) end
end

function S.stopComponents()
	S.mouseOwner, S.selection, S.lastPlayer = nil, nil, nil
	for index = #S.componentOrder, 1, -1 do
		local key = S.componentOrder[index]
		local component = S.children[key]
		if component then
			if component.GetConfigData then
				local ok, config = pcall(component.GetConfigData, component)
				if ok then if key == "core" then S.preferences = config else S.saved[key] = config end end
			end
			if component.initialized and component.Shutdown then
				local ok, message = pcall(component.Shutdown, component)
				if not ok then Spring.Echo("Spectator HUD cleanup: " .. tostring(message)) end
			end
			S.deletePaintCache(component.paintCache)
			S.children[key] = nil
			if S.clearGlobals[key] then S.clearGlobals[key]() end
		end
	end
	if WG.advplayerlist_api == S.playerAPI then WG.advplayerlist_api = nil end
	for key, api in pairs(S.ownedAPIs or {}) do if WG[key] == api then WG[key] = nil end end
	S.ownedAPIs = nil
	S.playerAPI = nil
	S.phase = "idle"
end

function S.wantsTakeover()
	return Spring.GetSpectatingState() and Spring.GetConfigInt(S.enabledKey, 1) == 1
end

function S.requestToggle()
	if S.reloadRequested or S.phase == "reloading" then return end
	Spring.SetConfigInt(S.enabledKey, Spring.GetConfigInt(S.enabledKey, 1) == 1 and 0 or 1)
	S.reloadRequested = true
end

function S.tickTakeover()
	if not S.wantsTakeover() then
		if S.phase == "active" then S.reloadRequested = true end
		return
	end
	if S.phase == "idle" then
		local active = S.activeNativeWidgets()
		if next(active) then
			S.reloadRequested = true
			return
		end
		S.startComponents()
	end
end

function S.controlRect()
	local width, height = Spring.GetViewGeometry()
	local area = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
	local scale = area and area[5] or Spring.GetConfigFloat("ui_scale", 1)
	scale = math.max(0.5, math.min(scale, width / 40, height / 30))
	local infoHeight = area and area[4] - area[2] or 0
	local buttonHeight = math.min(height, infoHeight > 0 and infoHeight or 28.6 * scale)
	local size, gap = math.min(width, buttonHeight), 3 * scale
	local top = area and area[4] or height - gap
	local right = area and area[1] - gap or width - gap
	if right < size then right, top = width - gap, (area and area[2] or top) - gap end
	top = math.max(buttonHeight, math.min(height, top))
	local left, bottom = math.max(0, right - size), top - buttonHeight
	local dx, dy = S.minimapOffset(left, bottom, right, top, width, height)
	if not dx then return end
	return left + dx, bottom + dy, right + dx, top + dy
end

function S.overControl(x, y)
	if not Spring.GetSpectatingState() or Spring.IsGUIHidden() then return false end
	local left, bottom, right, top = S.controlRect()
	return left and x >= left and x <= right and y >= bottom and y <= top
end

function S.drawControl()
	if not Spring.GetSpectatingState() then return end
	local l, b, r, t = S.controlRect()
	if not l then return end
	local w, h = r - l, t - b
	local enabled = Spring.GetConfigInt(S.enabledKey, 1) == 1
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(0.12, 0.14, 0.16, 0.95)
	if draw and draw.Button then draw.Button(l, b, r, t) else gl.Rect(l, b, r, t) end
	local function box(x1, y1, x2, y2, red, green, blue)
		gl.Color(red, green, blue, 1)
		gl.Rect(l + x1 * w, b + y1 * h, l + x2 * w, b + y2 * h)
	end
	box(0.54, 0.12, 0.87, 0.91, 0.08, 0.09, 0.1)
	box(0.59, 0.19, 0.84, 0.85, 0.76, 0.79, 0.79)
	box(0.74, 0.31, 0.79, 0.72, 0.24, 0.27, 0.28)
	box(0.42, 0.29, 0.66, 0.65, 0.55, 0.59, 0.6)
	box(0.07, 0.25, 0.54, 0.75, 0.12, 0.12, 0.13)
	box(0.11, 0.3, 0.51, 0.71, enabled and 0.18 or 0.98, enabled and 0.85 or 0.19, 0.22)
	box(0.15, 0.63, 0.47, 0.67, enabled and 0.65 or 1, enabled and 1 or 0.61, enabled and 0.7 or 0.51)
	box(0.18, 0.38, 0.3, 0.42, 1, 0.78, 0.26)
	box(0.34, 0.49, 0.46, 0.53, 1, 0.78, 0.26)
	gl.Color(1, 1, 1, 1)
end

S.windowControls = {
	{ "events", "events", "Scouter Events" }, { "teamArmy", "team_armies", "Team Armies" },
	{ "player", "player_details", "Player Details" }, { "info", "unit_details", "Unit Details" },
	{ "chat", "chat_window", "Chat" }, { "music", "music_window", "Music" },
	{ "clock", "game_clock", "Game Clock" }, { "totals", "unit_totals", "Unit Totals" },
	{ "indicators", "wind_commanders", "Wind and Commanders" }, { "camera", "player_camera", "Player Camera" },
	{ "clear", "clear_markers", "Clear Map Markers" }, { "rejoin", "catchup", "Catch-up Progress" },
	{ "vote", "vote_window", "Votes and Team Resign" },
}
S.drawOrder = { "core", "music", "clear", "info", "chat", "player", "teamArmy", "rejoin", "events", "vote", "replay" }
S.mouseOrder = { "replay", "vote", "events", "teamArmy", "player", "chat", "indicators", "info", "camera", "clear", "music", "core" }
if Spring.IsReplay() then
	S.windowControls[#S.windowControls + 1] = { "replay", "replay_controls", "Replay Controls" }
end
S.wheelOrder = { "events", "teamArmy", "player", "chat", "core" }
function S.visibleChild(key)
	local child = S.children[key]
	if child and not child.disabled and (key == "core" or not S.hiddenWindows[key]) and (not S.headerComponents[key] or S.headerVisible(key)) then return child end
end

local toolbarReadouts = { "clock", "totals", "indicators" }

function S.drawToolbarReadouts(collapsed)
	if not collapsed then
		for _, key in ipairs(toolbarReadouts) do
			local child = S.visibleChild(key)
			if child then child:DrawScreen() end
		end
	end
	local camera = S.visibleChild("camera")
	if camera then camera:DrawScreen() end
end

function S.forward(name, ...)
	if S.phase ~= "active" then return end
	for _, key in ipairs(S.componentOrder) do
		local child = S.children[key]
		if child and not child.disabled and child[name] then child[name](child, ...) end
	end
end

function S.inPosition(position, x, y)
	return position and x >= position[2] and x <= position[4] and y >= position[3] and y <= position[1]
end

function S.headerVisible(key)
	local hud = WG.spectatorHUD
	if not hud then return false end
	local section = key == "clock" and "gameinfo" or key == "totals" and "unittotals" or key == "clear" and "clearmapmarks" or key
	return hud.GetHeaderSlot and hud.GetHeaderSlot(section) ~= nil
end

function widget:Initialize()
	S.phase = "idle"
end

function widget:Shutdown()
	S.stopComponents()
end

function widget:Update(dt)
	if S.reloadRequested then
		S.reloadRequested = nil
		S.phase = "reloading"
		Spring.SendCommands("luaui reload")
		return
	end
	if S.phase == "reloading" then return end
	S.readMinimap()
	S.tickTakeover()
	if S.reloadRequested then return end
	if S.phase == "active" then S.updateResolution(dt) end
	S.applySelection()
	S.forward("Update", dt)
end

function widget:DrawScreen()
	if Spring.IsGUIHidden() then return end
	S.readMinimap()
	S.drawEpoch = S.drawEpoch + 1
	if S.minimap.maximized then return end
	if S.phase == "active" then
		for _, key in ipairs(S.drawOrder) do
			local child = S.visibleChild(key)
			if child and child.DrawScreen then
				child.paintCache = child.paintCache or {}
				S.paintOwner, S.paintIndex = child, 1
				child:DrawScreen()
				S.paintOwner = nil
			end
		end
	end
	S.drawControl()
end

function S.windowAt(x, y)
	if S.phase ~= "active" then return end
	for _, key in ipairs(S.mouseOrder) do
		local child = S.visibleChild(key)
		if child and child.IsAbove and child:IsAbove(x, y) then return child, key end
		if child and key == "camera" and WG.playertv and S.inPosition(WG.playertv.GetPosition(), x, y) then return child end
	end
end

function widget:IsAbove(x, y)
	S.readMinimap()
	if S.overMinimap(x, y) then return false end
	return S.overControl(x, y) or S.windowAt(x, y) ~= nil
end

function widget:GetTooltip(x, y)
	S.readMinimap()
	if S.overMinimap(x, y) then return "" end
	if S.overControl(x, y) then return BAR.I18N("ui.scouter.menu_hint", { default = "Enable Scouter or restore the original BAR interface." }) end
	local child, key = S.windowAt(x, y)
	if key and S.overFontSlider(key, x, y) then
		return BAR.I18N("ui.scouter.font_slider_hint", { default = "Drag to set the font size. Right-click to restore automatic scaling." })
	end
	return child and child.GetTooltip and child:GetTooltip(x, y) or ""
end

function widget:MousePress(x, y, button)
	S.readMinimap()
	if S.overMinimap(x, y) then return false end
	if button == 1 and S.overControl(x, y) then S.controlPressed = true; return true end
	if S.phase ~= "active" then return false end
	for _, key in ipairs(S.mouseOrder) do
		local child = S.visibleChild(key)
		if child and (button == 1 or button == 3) and S.overFontSlider(key, x, y) then
			if button == 3 then
				S.setManualFontSize(key, nil)
			else
				local slider = S.fontSliders[key]
				S.fontSliderDrag = { key = key, left = slider.left, right = slider.right }
				S.dragFontSlider(x)
			end
			return true
		end
		if child and child.MousePress and child:MousePress(x, y, button) then
			S.mouseOwner = child
			return true
		end
	end
	return false
end

function widget:MouseMove(...)
	if S.fontSliderDrag then S.dragFontSlider(...); return true end
	if S.mouseOwner and S.mouseOwner.MouseMove then
		S.readMinimap()
		return S.mouseOwner:MouseMove(...)
	end
end

function widget:MouseRelease(x, y, button)
	if S.fontSliderDrag then S.fontSliderDrag = nil; return true end
	if S.controlPressed then
		S.controlPressed = nil
		if button == 1 and S.overControl(x, y) then S.requestToggle() end
		return
	end
	local owner = S.mouseOwner
	S.mouseOwner = nil
	if owner and owner.MouseRelease then return owner:MouseRelease(x, y, button) end
end

function widget:MouseWheel(up, ...)
	S.readMinimap()
	if S.overMinimap(Spring.GetMouseState()) then return false end
	if S.phase ~= "active" then return false end
	for _, key in ipairs(S.wheelOrder) do
		local child = S.visibleChild(key)
		if child and child.MouseWheel and child:MouseWheel(up, ...) then return true end
	end
	return false
end

for _, name in ipairs({ "KeyPress", "KeyRelease", "TextInput" }) do
	widget[name] = function(_, ...)
		local chat = S.phase == "active" and S.visibleChild("chat")
		if chat and chat[name] then return chat[name](chat, ...) end
		return false
	end
end

function widget:TextCommand(command)
	if command == "scouter" or command == "spectatorhud" then
		S.requestToggle()
		return true
	end
end

function widget:GetConfigData()
	local config = S.children.core and S.children.core:GetConfigData() or S.preferences
	for key, child in pairs(S.children) do
		if key ~= "core" and child.GetConfigData then S.saved[key] = child:GetConfigData() end
	end
	S.saveResolutionLayout()
	config.standalone = { version = 3, components = S.saved, hiddenWindows = S.hiddenWindows, largeFonts = S.fontMultiplier > 1,
		layoutResolution = S.layoutResolution, resolutionLayouts = S.resolutionLayouts, customDefaultLayouts = S.customDefaultLayouts,
		manualFontSizes = S.manualFontSizes }
	for _, key in ipairs({ "widgetScale", "widgetConfig", "metricsEnabled", "oneTimeEcostatsEnableDone" }) do
		config[key] = S.legacy[key]
	end
	return config
end

function widget:SetConfigData(config)
	if type(config) ~= "table" then return end
	S.legacy = config
	if config.vertical ~= nil or config.standalone then
		S.preferences, S.hasCoreLayout = config, true
	end
	local saved = config.standalone
	if type(saved) == "table" then
		S.saved = type(saved.components) == "table" and saved.components or {}
		S.layoutResolution = type(saved.layoutResolution) == "string" and saved.layoutResolution or nil
		S.resolutionLayouts = type(saved.resolutionLayouts) == "table" and saved.resolutionLayouts or {}
		S.customDefaultLayouts = type(saved.customDefaultLayouts) == "table" and saved.customDefaultLayouts or {}
		local activeLayout = S.layoutResolution and S.resolutionLayouts[S.layoutResolution]
		local activeFonts = type(activeLayout) == "table" and activeLayout.fontSizes
		S.manualFontSizes = S.readLayoutFontSizes(activeFonts or saved.manualFontSizes)
		local hidden = type(activeLayout) == "table" and activeLayout.hiddenWindows or saved.hiddenWindows
		S.hiddenWindows = type(hidden) == "table" and S.layoutCopy(hidden) or {}
		local largeFonts = saved.largeFonts == true
		if type(activeLayout) == "table" and type(activeLayout.largeFonts) == "boolean" then largeFonts = activeLayout.largeFonts end
		S.fontMultiplier = largeFonts and 1.25 or 1
		if (tonumber(saved.version) or 0) < 3 then
			S.preferences.bold = true
			for _, key in ipairs({ "player", "teamArmy" }) do
				if type(S.saved[key]) == "table" then S.saved[key].bold = true end
			end
			for _, key in ipairs({ "info", "chat" }) do
				local component = S.saved[key]
				if type(component) == "table" and type(component.scouterWindow) == "table" then
					component.scouterWindow.bold = true
				end
			end
		end
	end
end

for _, name in ipairs({ "ViewResize", "LanguageChanged", "PlayerChanged", "TeamDied", "GameFrame", "GameStart", "GameOver", "GameProgress",
	"SettingChanged", "SelectionChanged", "UnitCreated", "UnitDestroyed", "UnitDamaged", "UnitFinished", "UnitGiven", "UnitTaken",
	"UnitFromFactory", "UnitEnteredLos", "UnitLeftLos", "MapDrawCmd", "AddConsoleLine", "RecvLuaMsg", "PlayerAdded", "FontsChanged", "ApmEvent" }) do
	widget[name] = function(_, ...) return S.forward(name, ...) end
end

-- Scouter standalone widget source. GPL-2.0-or-later.
-- Install this file in LuaUI/Widgets; enable Scouter_Spectator once, then use its top-menu icon.
local widget = widget
BAR = BAR or { Utilities = Spring.Utilities, I18N = Spring.I18N }
local S = { factories = {}, children = {}, saved = {}, privateGlobals = {}, clearGlobals = {}, enabledKey = "ScouterSpectatorEnabled" }
function widget:GetInfo()
	local version = "1.1"
	local replaces = {}
	if Spring.GetSpectatingState() and Spring.GetConfigInt(S.enabledKey, 1) == 1 then
		replaces = {
			"Spectator HUD", "AdvPlayersList", "AdvPlayersList Game Info", "AdvPlayersList Unit Totals",
			"Build menu", "Grid menu", "Order menu", "Scouter", "Ecostats", "Top Bar", "Converter Usage", "Clearmapmarks button", "Info",
		}
		if Spring.IsReplay() then replaces[#replaces + 1] = "Replay buttons" end
	end
	return { name = "Scouter_Spectator", version = version,
		desc = "v" .. version .. " Performance Overhaul. Spectator controls and analysis. Use the Scouter icon beside the top menu to switch on/off.",
		author = "26Projects, Codex; BAR controls by their original authors", date = "December 2026",
		license = "GNU GPL, v2 or later", layer = 0, enabled = false,
		replaces = replaces }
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

function S.recordWindow(component, left, bottom, right, top, hitBottom)
	local bounds = component.snapBounds
	if not bounds then
		bounds = {}
		component.snapBounds = bounds
	end
	bounds.left, bounds.bottom, bounds.right, bounds.top = left, bottom, right, top
	bounds.epoch, bounds.hitBottom = S.drawEpoch, hitBottom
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

function S.snapWindow(component, left, top, width, height, allowMinimapOverlap)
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
	if not allowMinimapOverlap then
		local mapX, mapY = S.minimapOffset(sx, sy, sx + w, sy + h, width, height)
		if mapX ~= 0 or mapY ~= 0 then return x / width, (y + h) / height end
	end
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

function S.eventWindowOffset(left, bottom, right, top, width, height, allowMinimapOverlap)
	local dx, dy = 0, 0
	if not allowMinimapOverlap then dx, dy = S.minimapOffset(left, bottom, right, top, width, height) end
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
	if allowMinimapOverlap then return dx, dy end
	local mapDX, mapDY = S.minimapOffset(left + dx, bottom + dy, right + dx, top + dy, width, height)
	if not mapDX then return end
	return dx + mapDX, dy + mapDY
end

function S.overMinimap(x, y)
	local minimap = WG and WG.minimap
	if minimap and minimap.getScreenBounds and minimap.isPipMinimapActive and minimap.isPipMinimapActive()
		and not (minimap.isMinimized and minimap.isMinimized()) then
		local left, bottom, right, top = minimap.getScreenBounds()
		return left and bottom and right and top and x >= left and x <= right and y >= bottom and y <= top
	end
	if Spring.IsAboveMiniMap then return Spring.IsAboveMiniMap(x, y) end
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
		if S.profile and S.profilePanel then S.profilePanel.rebuilds = S.profilePanel.rebuilds + 1 end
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

local function paintShellButton(font, text, x, y, size, maxWidth)
	if maxWidth then size = math.min(size, maxWidth / math.max(1, font:GetTextWidth(text))) end
	font:Print(text, x, y, size, "oc")
end

S.windowShell = {}

function S.windowShell.setOrientation(window, vertical, defaultWidth, defaultHeight)
	window.orientationSizes[window.vertical and "vertical" or "horizontal"] = { width = window.width, height = window.height }
	window.vertical = vertical
	local saved = window.orientationSizes[vertical and "vertical" or "horizontal"]
	window.width = saved and tonumber(saved.width) or defaultWidth
	window.height = saved and tonumber(saved.height) or defaultHeight
	window.offset = 0
end

function S.windowShell.avoidMinimap(left, bottom, right, top, viewportWidth, viewportHeight, offset, avoidanceBottom, allowMinimapOverlap)
	if allowMinimapOverlap and not offset then return left, bottom, right, top end
	local dx, dy = (offset or S.minimapOffset)(left, avoidanceBottom or bottom, right, top, viewportWidth, viewportHeight, allowMinimapOverlap)
	if not dx then return end
	return left + dx, bottom + dy, right + dx, top + dy
end

function S.windowShell.place(window, viewportWidth, viewportHeight, width, height, visibleHeight, avoidanceHeight, offset, anchorX, anchorY)
	local left = math.max(0, math.min(viewportWidth - width, (anchorX or window.x) * viewportWidth))
	local top = math.max(height, math.min(viewportHeight, (anchorY or window.y) * viewportHeight))
	local placedLeft, bottom, right, placedTop = S.windowShell.avoidMinimap(left, top - visibleHeight,
		left + width, top, viewportWidth, viewportHeight, offset, top - math.max(visibleHeight, avoidanceHeight), window.allowMinimapOverlap)
	if not placedLeft then return false end
	window.left, window.bottom, window.right, window.top = placedLeft, bottom, right, placedTop
	window.header = window.top - 24 * window.toolbarScale
	return true
end

function S.windowShell.adjustBounds(window, fade, scale)
	scale = scale or window.toolbarScale
	window.fadeLeft = window.left + fade.left * scale
	window.fadeRight = window.left + (fade.left + fade.width) * scale
	window.fadeY = window.header - fade.drop * scale
end

function S.windowShell.drawBackground(window, bodyBehindHeader, headerOnly)
	local bodyTop = bodyBehindHeader and window.top or window.header
	if not headerOnly and (not window.hidden or (not bodyBehindHeader and window.bottom < window.header)) then
		S.drawPanelBackground(window.left, window.bottom, window.right, bodyTop, window.opacity)
	end
	S.drawPanelBackground(window.left, window.header, window.right, window.top, window.opacity, true)
end

function S.windowShell.drawHeaderButton(window, draw, left, right, fallbackColor, buttonDepth)
	local scale = window.toolbarScale
	local bottom = window.top - (buttonDepth or 22) * scale
	if draw and draw.Button then
		draw.Button(window.right - left * scale, bottom, window.right - right * scale, window.top - 2 * scale)
	elseif fallbackColor then
		gl.Color(unpack(fallbackColor))
		gl.Rect(window.right - left * scale, bottom, window.right - right * scale, window.top - 2 * scale)
	end
end

function S.windowShell.drawButton(window, draw, adjust, fallbackColor, buttonDepth)
	S.windowShell.drawHeaderButton(window, draw, adjust and 76 or 134, adjust and 2 or 86, fallbackColor, buttonDepth)
end

function S.windowShell.drawFrame(window, draw, bodyBehindHeader)
	S.windowShell.drawBackground(window, bodyBehindHeader)
	S.windowShell.drawButton(window, draw, false)
	S.windowShell.drawButton(window, draw, true)
end

function S.windowShell.drawOrientationToggle(draw, label, left, y, scale, vertical)
	if draw and draw.Toggle then
		local mouseX, mouseY = Spring.GetMouseState()
		draw.Toggle(left, y - 7 * scale, left + 36 * scale, y + 7 * scale,
			vertical, mouseX >= left and mouseX <= left + 36 * scale and math.abs(mouseY - y) <= 7 * scale)
	elseif draw and draw.Button then
		draw.Button(left, y - 9 * scale, left + 36 * scale, y + 9 * scale)
		label(BAR.I18N(vertical and "ui.scouter.menu_on" or "ui.scouter.menu_off"), left + 18 * scale, y - 4 * scale, 9, "oc")
	end
end

function S.windowShell.drawOpacity(window, scale, knobHeight)
	local y = window.fadeY
	gl.Color(0.4, 0.42, 0.44, 1)
	gl.Rect(window.fadeLeft, y - scale, window.fadeRight, y + scale)
	local knob = window.fadeLeft + (window.fadeRight - window.fadeLeft) * window.opacity
	gl.Color(0.8, 0.82, 0.84, 1)
	gl.Rect(knob - 2 * scale, y - knobHeight * scale, knob + 2 * scale, y + knobHeight * scale)
end

function S.windowShell.drawSliders(window, key, fontSliderY, knobHeight, scale)
	scale = scale or window.toolbarScale
	S.drawFontSlider(key, window.left, fontSliderY, scale, window.fontSize)
	S.windowShell.drawOpacity(window, scale, knobHeight)
end

local function boldBounds(window, width, scale)
	local left = window.left + 162 * scale
	return left, window.controlsTop - 25 * scale, left + width * scale, window.controlsTop - 3 * scale
end

function S.windowShell.drawBold(window, draw, label, width, scale)
	local left, bottom, right, top = boldBounds(window, width, scale)
	if draw and draw.Button then draw.Button(left, bottom, right, top) end
	label(window.bold and "Bold On" or "Bold Off", (left + right) / 2, top - 15 * scale, 10, "oc")
end

function S.windowShell.overBold(window, x, y, width, scale)
	local left, bottom, right, top = boldBounds(window, width, scale)
	return x >= left and x <= right and y >= bottom and y <= top
end

function S.windowShell.setOpacity(window, x)
	window.opacity = math.max(0, math.min(1, (x - window.fadeLeft) / (window.fadeRight - window.fadeLeft)))
end

function S.windowShell.pressOpacity(window, x, y, hitHeight, scale)
	scale = scale or window.toolbarScale
	if x >= window.fadeLeft - 4 * scale and x <= window.fadeRight + 4 * scale
		and (not hitHeight or math.abs(y - window.fadeY) <= hitHeight * scale) then
		window.fadeDragging = true
		S.windowShell.setOpacity(window, x)
		return true
	end
end

function S.windowShell.beginDrag(window, x, y)
	window.dragX, window.dragY = x - window.left, y - window.top
end

function S.windowShell.moveDrag(window, widget, x, y, width, height)
	window.allowMinimapOverlap = true
	return S.snapWindow(widget, x - window.dragX, y - window.dragY, width, height, true)
end

function S.windowShell.pressHeader(window, x, y, adjustEdge, buttonsOnly)
	local scale = window.toolbarScale
	if x >= window.right - 134 * scale and x <= window.right - 86 * scale then
		window.hidden, window.adjusting = not window.hidden, false
	elseif x >= window.right - 76 * scale and x <= window.right - adjustEdge * scale then
		window.adjusting = not window.adjusting
	elseif buttonsOnly then
		return false
	else
		S.windowShell.beginDrag(window, x, y)
	end
	return true
end

function S.windowShell.beginResize(window, x, y, startHeight, resizeScale)
	local width, height = Spring.GetViewGeometry()
	window.x, window.y = window.left / width, window.top / height
	window.resize = S.beginCornerResize(x, y, window.left, window.bottom, window.right,
		resizeScale or window.scale, width, startHeight or window.height)
end

function S.windowShell.move(window, widget, x, y, minWidth, minHeight, referenceWidth, referenceHeight, baseFontSize, independentHeight)
	if window.fadeDragging then
		S.windowShell.setOpacity(window, x)
	elseif window.dragX then
		local width, height = Spring.GetViewGeometry()
		window.x, window.y = S.windowShell.moveDrag(window, widget, x, y, width, height)
	elseif window.resize then
		local width = Spring.GetViewGeometry()
		window.width, window.height = S.cornerResize(window.resize, x, y, minWidth, minHeight, referenceWidth, referenceHeight,
			baseFontSize or 11, independentHeight)
		window.x = S.cornerAnchor(window.resize, window.width, width)
	end
end

function S.windowShell.release(window)
	window.dragX, window.dragY, window.resize, window.fadeDragging = nil, nil, nil, nil
end

function S.windowShell.drawHeading(window, options, font)
	local scale = window.toolbarScale
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetOutlineColor(0, 0, 0, 1)
	font:SetTextColor(1, 1, 1, 1)
	local y = window.top - options.titleDrop * scale
	local buttonY = window.top - (options.buttonDrop or options.titleDrop) * scale
	local buttonSize = (options.fitButtons and 10 or S.headerTextSize(scale, 10)) * scale
	if options.drawTitle then
		options.drawTitle(font, window.left + 8 * scale, y, scale)
	else
		local title = options.titleKey and BAR.I18N("ui.scouter." .. options.titleKey, { default = options.title }) or options.title
		local titleWidth = options.titleWidth and options.titleWidth * scale or window.right - window.left - 146 * scale
		local titleSize = options.titleKey and math.min(12 * scale, titleWidth / math.max(1, font:GetTextWidth(title)))
			or S.headerTextSize(scale, 12) * scale
		font:Print(title, window.left + 8 * scale, y, titleSize, "o")
	end
	paintShellButton(font, options.titleKey and BAR.I18N("ui.scouter.adjust_ui", { default = "Adjust UI" }) or "Adjust UI",
		window.right - 39 * scale, buttonY, buttonSize, options.fitButtons and 68 * scale)
	if window.adjusting and options.opacityLabelDrop then
		local opacityLabel = BAR.I18N("ui.scouter.opacity", { default = "Opacity" })
		local size = options.fitButtons and math.min(10, 86 / math.max(1, font:GetTextWidth(opacityLabel))) or 10
		font:Print(opacityLabel, window.left + 8 * scale, window.header - options.opacityLabelDrop * scale, size * scale, "o")
	end
	local visibility = window.hidden and "Show" or "Hide"
	if options.titleKey then
		visibility = BAR.I18N(window.hidden and "ui.scouter.show" or "ui.scouter.hide", { default = visibility })
	end
	paintShellButton(font, visibility,
		window.right - 110 * scale, buttonY, buttonSize, options.fitButtons and 44 * scale)
	if not window.hidden and options.drawLabels then options.drawLabels(font) end
	font:End()
end

-- Panels supply their content and dimensions. The shell owns chrome, placement, and pointer capture.
function S.attachWindowShell(widget, window, options)
	local defaultX, defaultY, defaultOpacity = window.x, window.y, window.opacity
	local resize, fade = options.resize, options.fade
	window.bold = true

	local function layout()
		local width, height = Spring.GetViewGeometry()
		local scale, w, h, toolbarScale, fontSize = options.measure(width, height)
		local headerHeight = 24 * toolbarScale
		local adjustHeight = window.adjusting and options.adjustHeight * toolbarScale or 0
		local visibleHeight = window.hidden and options.collapseToHeader and headerHeight or h
		window.scale, window.toolbarScale, window.fontSize = scale, toolbarScale, fontSize
		if not S.windowShell.place(window, width, height, w, h, visibleHeight, headerHeight + adjustHeight, options.offset) then
			return false
		end
		window.controlsTop, window.contentTop = window.header, window.header - adjustHeight
		S.windowShell.adjustBounds(window, fade)
		return true
	end

	function widget:IsAbove(x, y)
		return layout() and x >= window.left and x <= window.right and y <= window.top
			and y >= math.min(window.bottom, window.contentTop)
	end

	function widget:DrawScreen()
		if not layout() then return end
		local hitBottom = math.min(window.bottom, window.contentTop)
		S.recordWindow(self, window.left, hitBottom, window.right, window.top, hitBottom)
		local scale = window.toolbarScale
		local draw = WG.FlowUI.Draw
		local font = options.getFont()
		S.windowShell.drawFrame(window, draw, options.bodyBehindHeader)

		if window.adjusting then
			if options.adjustBackground then
				S.drawPanelBackground(window.left, window.contentTop, window.right, window.header, window.opacity, true)
			end
			S.windowShell.drawSliders(window, options.key, window.header - options.fontSliderDrop * scale, fade.knobHeight)
			S.windowShell.drawBold(window, draw, function(value, x, y, size, align)
				font:Begin()
				font:SetTextColor(1, 1, 1, 1)
				font:SetOutlineColor(0, 0, 0, 1)
				font:Print(value, x, y, size * scale, align)
				font:End()
			end, 80, scale)
		end

		if not window.hidden and options.drawControls then options.drawControls(draw) end
		S.windowShell.drawHeading(window, options, font)

		if not window.hidden and options.drawContent then options.drawContent(self) end
		font:SetTextColor(1, 1, 1, 1)
		gl.Color(1, 1, 1, 1)
		if not window.hidden then
			if options.scrollbar then S.drawContentScrollbar(window) end
			if resize then S.drawCornerGrips(window.left, window.bottom, window.right, window.scale) end
		end
	end

	function widget:MousePress(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return false end
		if y >= window.header then
			S.windowShell.pressHeader(window, x, y, options.adjustEdge)
		elseif window.adjusting and y >= window.contentTop then
			if S.windowShell.overBold(window, x, y, 80, window.toolbarScale) then
				window.bold = not window.bold
			else
				S.windowShell.pressOpacity(window, x, y, fade.hitHeight or 8)
			end
		elseif not window.hidden then
			if resize and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
				S.windowShell.beginResize(window, x, y)
			elseif options.scrollbar then
				S.pressContentScrollbar(window, x, y)
			elseif options.pressContent then
				options.pressContent(x, y)
			end
		end
		return true
	end

	function widget:MouseMove(x, y)
		if options.scrollbar and not window.fadeDragging and S.dragContentScrollbar(window, x, y, true) then return true end
		if window.resize then
			S.windowShell.move(window, self, x, y, resize.minWidth, resize.minHeight, resize.width, resize.height)
		else
			S.windowShell.move(window, self, x, y)
			if window.fadeDragging and options.scrollbar then return true end
		end
	end

	function widget:MouseRelease()
		S.windowShell.release(window)
		if options.scrollbar then S.dragContentScrollbar(window, 0, 0, false) end
	end

	function widget:GetConfigData()
		return { x = window.x, y = window.y, width = window.width, height = window.height, hidden = window.hidden, opacity = window.opacity, bold = window.bold }
	end

	function widget:SetConfigData(data)
		window.x = tonumber(data.x) or (options.resetPosition and defaultX or window.x)
		window.y = tonumber(data.y) or (options.resetPosition and defaultY or window.y)
		if resize then
			window.width = math.max(resize.minWidth, tonumber(data.width) or resize.width)
			window.height = math.max(resize.minHeight, tonumber(data.height) or resize.height)
		end
		window.hidden = data.hidden == true
		window.bold = data.bold ~= false
		window.opacity = math.max(0, math.min(1, tonumber(data.opacity) or defaultOpacity))
	end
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
	local placedLeft, placedBottom, placedRight, placedTop = shell.avoidMinimap(left, bottom, right, top,
		screenWidth or width, screenHeight or height, nil, lowerEdge, rosterWindow.allowMinimapOverlap)
	if not placedLeft then return false, right - left, top - lowerEdge end
	left, bottom, right, top = placedLeft, placedBottom, placedRight, placedTop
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
	rosterWindow.left, rosterWindow.bottom, rosterWindow.right, rosterWindow.top = left, bottom, right, top
	rosterWindow.header, rosterWindow.toolbarScale = rowLayout.toolbarBottom, rowLayout.toolbarScale
	layoutHeaderSlots()
	toggleLeft, transparencyY = left + 94 * rowLayout.toolbarScale, rowLayout.toolbarBottom - 152 * rowLayout.toolbarScale
	verticalY = rowLayout.toolbarBottom - 38 * rowLayout.toolbarScale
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
			if S.profilePanel then S.profilePanel.rebuilds = S.profilePanel.rebuilds + 1 end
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
		S.recordWindow(self, left, bottom, right, top, adjusting and
			math.min(bottom, rowLayout.toolbarBottom - rowLayout.adjustHeight * rowLayout.toolbarScale) or bottom)
		local toolbarScale = rowLayout.toolbarScale
		rosterWindow.hidden, rosterWindow.opacity = rowLayout.hidden, 1 - transparency
		shell.drawBackground(rosterWindow, true)
		color(0.95, 0.95, 0.95, 1)
		printControlText("Scouter", left + 8 * toolbarScale, top - 15 * toolbarScale, S.headerTextSize(toolbarScale, 12))
		local draw = WG.FlowUI and WG.FlowUI.Draw
		if draw and draw.Button then color(1, 1, 1, 1) end
		shell.drawButton(rosterWindow, draw, true, headerButtonFallback, 20)
		color(adjusting and 1 or 0.9, adjusting and 0.85 or 0.93, adjusting and 0.4 or 0.96, 1)
		printControlText("Adjust UI", right - 39 * toolbarScale, top - 15 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc")
		color(1, 1, 1, 1)
		shell.drawButton(rosterWindow, draw, false, headerButtonFallback, 20)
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
					rowLayout.toolbarBottom - 14 * toolbarScale, rowLayout.layoutButtonLeft, rowLayout.resetButtonRight)
				local saved = S.layoutDefaultSavedUntil and os.clock() < S.layoutDefaultSavedUntil
				local saveLabel = saved and BAR.I18N("ui.scouter.layout_default_saved", { default = "Saved" })
					or BAR.I18N("ui.scouter.save_layout_default", { default = "Save as Default" })
				drawLayoutButton(saveLabel, rowLayout.toolbarBottom - 14 * toolbarScale, rowLayout.saveButtonLeft, rowLayout.layoutButtonRight)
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
				S.drawFontSlider("core", left, rowLayout.toolbarBottom - 174 * toolbarScale, toolbarScale, fontSize)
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
	if adjusting and math.abs(y - (rowLayout.toolbarBottom - 14 * toolbarScale)) <= 9 * toolbarScale then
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
	elseif adjusting and math.abs(y - (rowLayout.toolbarBottom - 14 * toolbarScale)) <= 9 * toolbarScale and x >= rowLayout.layoutButtonLeft and x <= rowLayout.resetButtonRight then
		S.resetResolutionLayout()
	elseif adjusting and math.abs(y - (rowLayout.toolbarBottom - 14 * toolbarScale)) <= 9 * toolbarScale and x >= rowLayout.saveButtonLeft and x <= rowLayout.layoutButtonRight then
		S.saveDefaultLayout()
	elseif overOpacitySlider(x, y) then
		transparencyDragging = true
		setTransparency(x)
	elseif overAdjust(x, y) then
		return true
	elseif y > top - 22 * toolbarScale then
		rosterWindow.hidden, rosterWindow.adjusting = rowLayout.hidden, adjusting
		shell.pressHeader(rosterWindow, x, y, 2)
		if rosterWindow.hidden ~= rowLayout.hidden then
			rowLayout.hidden, adjusting = rosterWindow.hidden, rosterWindow.adjusting
			layout()
		elseif rosterWindow.adjusting ~= adjusting then
			adjusting = rosterWindow.adjusting
			rowLayout.windowControls = false
			transparencyDragging = false
			rosterWindow.dragX, rosterWindow.dragY = nil, nil
			layout()
		end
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
		local key = vertical and "vertical" or "horizontal"
		shell.beginResize(rosterWindow, x, y, windowHeights[key] or (top - bottom) / scale, scale)
		anchorX, anchorY = rosterWindow.x, rosterWindow.y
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
	local resize = rosterWindow.resize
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
	elseif rosterWindow.dragX then
		shell.move(rosterWindow, self, x, y)
		anchorX, anchorY = rosterWindow.x, rosterWindow.y
	end
end

function widget:MouseRelease()
	rowLayout.scroll.grab = nil
	if rowLayout.pager then S.dragContentScrollbar(rowLayout.pager, 0, 0, false) end
	shell.release(rosterWindow)
	transparencyDragging = false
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
		gameID = Game.gameID, perspective = perspective, labs = labs, history = history, focusFrames = focusFrames,
		powerMilestones = rowLayout.powerMilestones }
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

S.factories.rejoin = function(widget)
	local backend

	local function placeProgress(viewWidth, viewHeight, width, height, uiScale)
		local panel = WG.scouterTeamArmy and WG.scouterTeamArmy.GetPosition()
		local center = math.floor(viewWidth * 0.5)
		local halfWidth = math.floor(width * 0.5)
		local drawnHeight = 2 * math.floor(height * 0.5)
		local gap = 30
		local defaultTop = math.max(drawnHeight, viewHeight - 8 * uiScale)
		local function tryPlacement(top)
			if top < drawnHeight or top > viewHeight then return end
			local left, bottom, right, placedTop = S.windowShell.avoidMinimap(center - halfWidth, top - drawnHeight,
				center + halfWidth, top, viewWidth, viewHeight)
			if left and (not panel or placedTop <= panel[3] or bottom >= panel[1] or right <= panel[2]
				or (panel[4] and left >= panel[4])) then
				return left, bottom, right, placedTop
			end
		end
		local left, bottom, right, placedTop
		if panel then
			left, bottom, right, placedTop = tryPlacement(panel[3] - gap)
			if not left then left, bottom, right, placedTop = tryPlacement(panel[1] + gap + drawnHeight) end
		end
		if not left then left, bottom, right, placedTop = tryPlacement(defaultTop) end
		if not left then return end
		S.recordWindow(widget, left, bottom, right, placedTop)
		return left, bottom, right, placedTop
	end

	local function connectBackend()
		local rejoin = WG.rejoin
		if rejoin == backend then return end
		backend = nil
		if rejoin and rejoin.SetPlacementProvider and rejoin.DrawAtExternalPlacement then
			backend = rejoin
			backend.SetPlacementProvider(placeProgress)
		end
	end

	widget.Initialize = connectBackend
	widget.Update = connectBackend

	function widget:DrawScreen()
		if backend then backend.DrawAtExternalPlacement() end
	end

	function widget:Shutdown()
		if backend and WG.rejoin == backend then backend.SetPlacementProvider(nil) end
		backend = nil
	end

	return widget
end

S.factories.music = function(widget)
local musicWindow = {}
local musicShell = S.windowShell
local backend
local buttons, trackText = {}, {}
local left, bottom, right, top, widgetScale, vsy
local font, UiSlider, UiSliderKnob, draggingSlider, mouseover
local currentTrackDisplayName, trackScrollStarted, trackRevision = "", 0, nil
local playing, playedTime, totalTime, volume, maxMusicVolume
local showGUI, updateDrawing = true, true
local widgetHeight = 22
local function texture(name) return ":l:LuaUI/Images/music/" .. name .. ".png" end
local playTex, pauseTex, nextTex, musicTex, volumeTex = texture("play"), texture("pause"), texture("next"), texture("music"), texture("volume")
local mathFloor, mathCeil, mathMax, mathMin = math.floor, math.ceil, math.max, math.min
local glColor, glTexture, glTexRect = gl.Color, gl.Texture, gl.TexRect

local function connectBackend()
	local music = WG.music
	if music == backend then return end
	if backend then backend.SetExternalToolbar(false) end
	backend, draggingSlider = nil, nil
	if music and music.SetExternalToolbar and music.GetPlaybackState and music.TogglePlayback
		and music.NextTrack and music.GetFaderPosition and music.SetFaderPosition then
		backend = music
		backend.SetExternalToolbar(true)
		updateDrawing = true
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

local function paintTrackName(name, trackFont, x, y, size)
	trackFont:Begin()
	trackFont:SetTextColor(1, 1, 1, 1)
	trackFont:SetOutlineColor(0.15, 0.15, 0.15, 0.8)
	trackFont:Print(name, x, y, size, "no")
	trackFont:End()
	trackFont:SetTextColor(1, 1, 1, 1)
end

local function drawScrollingTrackName()
	if mouseover or draggingSlider or not playing or volume <= 0 or playedTime >= totalTime then return end
	local textsize = 11 * widgetScale * math.clamp(1 + ((1 - (vsy / 1200)) * 0.4), 1, 1.15)
	local x = buttons.playpause[3] + mathCeil(mathFloor(2.5 * widgetScale) * 1.1)
	local edge = right - 14 * widgetScale
	if trackText.font ~= font or trackText.name ~= currentTrackDisplayName then
		trackText.font, trackText.name = font, currentTrackDisplayName
		trackText.width = font:GetTextWidth(currentTrackDisplayName)
		trackText.label = "\255\225\225\225" .. currentTrackDisplayName
	end
	local overflow = mathMax(0, trackText.width * textsize - (edge - x))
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
	local y = (top + bottom) / 2 - textsize * 0.35
	if offset == 0 or offset == overflow then
		S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, offset == 0 and "trackStart" or "trackEnd",
			paintTrackName, trackText.label, font, x - offset, y, textsize)
	else
		paintTrackName(trackText.label, font, x - offset, y, textsize)
	end
	gl.Scissor(false)
end

local function layoutMusicControls()
	local padding = mathFloor(1.5 * widgetScale) -- button background margin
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
				+ (buttons.musicvolume[3] - buttons.musicvolume[1]) * (backend.GetFaderPosition(maxMusicVolume / 99))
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
			buttons.volume[1] + (buttons.volume[3] - buttons.volume[1]) * (backend.GetFaderPosition(volume / 80))
		)
	)

end

local function stockMusic()
	local music = WG.music
	if music and not music.SetExternalToolbar then return music end
end

local function updatePosition()
	local width, height = Spring.GetViewGeometry()
	vsy = height
	local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
	if not musicWindow.x then
		local area = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		musicWindow.width = area and (area[3] - area[1]) / scale or 240
		musicWindow.x = (area and area[1] or width - musicWindow.width * scale) / width
		musicWindow.y = ((area and area[2] or height) - 4 * scale) / height
	end
	local w = math.min(width, math.max(210, musicWindow.width) * scale)
	local h = math.min(height, (musicWindow.height or 26) * scale)
	if stockMusic() then
		-- Leave a strip below the native toolbar for the resize grips.
		scale = math.min(h / (widgetHeight + 6), w / 230)
		h = mathCeil(widgetHeight * scale) + mathCeil(6 * scale)
	else
		local size = S.scaledFontSize(w / scale, h / scale, 280, 26, 11)
		scale = math.min(scale * size / 11, w / 210, h / 22)
	end
	musicWindow.scale, musicWindow.toolbarScale = scale, scale
	if not musicShell.place(musicWindow, width, height, w, h, h, 0) then return false end
	local changed = left ~= musicWindow.left or right ~= musicWindow.right or top ~= musicWindow.top
		or bottom ~= musicWindow.bottom or widgetScale ~= scale
	left, right, top, bottom, widgetScale = musicWindow.left, musicWindow.right, musicWindow.top, musicWindow.bottom, scale
	if changed then updateDrawing = true end
	return true
end

local function musicPosition()
	if not backend or not showGUI or not backend.GetShowGui() or not updatePosition() then return end
	return { top, left, bottom, right, widgetScale }
end

function widget:GetStockDock()
	if not stockMusic() then return end
	local dock = musicWindow.stockDock
	if not updatePosition() then return dock end
	local dockBottom = bottom + mathCeil(6 * widgetScale)
	local dockLeft = left + (right - left) * 0.06
	if not dock or dock[1] ~= dockBottom or dock[2] ~= dockLeft or dock[4] ~= right or dock[5] ~= widgetScale then
		dock = { dockBottom, dockLeft, dockBottom, right, widgetScale }
		musicWindow.stockDock = dock
	end
	return dock
end

function widget:Initialize()
	WG.scouterMusicWindow = { GetPosition = musicPosition }
	connectBackend()
end

function widget:Update()
	connectBackend()
end

local function overMusic(x, y)
	local music = backend or stockMusic()
	if not music or not showGUI or not music.GetShowGui or not music.GetShowGui() or not updatePosition() then return false end
	return x >= left and x <= right and y >= bottom and y <= top
end

function widget:IsAbove(x, y)
	if not overMusic(x, y) then return false end
	if backend then return true end
	local dock = self:GetStockDock()
	return x < dock[2] or (y < dock[1] and S.cornerDirection(x, y, left, bottom, right, widgetScale) ~= nil)
end

function widget:GetTooltip(x, y)
	if S.cornerDirection(x, y, left, bottom, right, widgetScale) then return "Drag to resize music" end
	return x <= left + 12 * widgetScale and "Drag to move music" or "Hover for audio controls. Right-drag to move music."
end

local function paintBackground(element, x1, y1, x2, y2)
	element(x1, y1, x2, y2, 1, 0, 0, 1, 1, 1, 0, 1)
end

local function drawWindowGrips(self)
	S.recordWindow(self, left, bottom, right, top, bottom)
	S.drawCornerGrips(left, bottom, right, widgetScale)
	gl.Texture(false); gl.Color(0.65, 0.67, 0.7, 0.8)
	for i = 1, 3 do
		gl.Rect(left + 3 * widgetScale, (bottom + top) / 2 + (i * 3 - 6) * widgetScale,
			left + 9 * widgetScale, (bottom + top) / 2 + (i * 3 - 5) * widgetScale)
	end
	gl.Color(1, 1, 1, 1)
end

function widget:DrawScreen()
	if not backend then
		local music = stockMusic()
		if showGUI and music and music.GetShowGui and music.GetShowGui() then
			local dock = self:GetStockDock()
			if dock then
				gl.Texture(false)
				gl.Color(0.15, 0.16, 0.17, 0.9)
				gl.Rect(left, bottom, dock[2], top)
				gl.Rect(dock[2], bottom, right, dock[1])
				drawWindowGrips(self)
			end
		end
		return
	end
	if not backend or not showGUI or not backend.GetShowGui() or not updatePosition() then return end
	font = WG.fonts.getFont()
	local draw = WG.FlowUI.Draw
	UiSlider, UiSliderKnob = draw.Slider, draw.SliderKnob
	local name, active, elapsed, duration, master, music, revision = backend.GetPlaybackState()
	if name ~= currentTrackDisplayName or revision ~= trackRevision then
		currentTrackDisplayName, trackScrollStarted, trackRevision = name, os.clock(), revision
	end
	if master ~= volume or music ~= maxMusicVolume then updateDrawing = true end
	playing, playedTime, totalTime, volume, maxMusicVolume = active, elapsed, duration, master, music
	if updateDrawing then layoutMusicControls(); updateDrawing = false end
	local mouseX, mouseY = Spring.GetMouseState()
	mouseover = not (WG.topbar and WG.topbar.showingQuit and WG.topbar.showingQuit())
		and mouseX >= left and mouseX <= right and mouseY >= bottom and mouseY <= top
	local flow = WG.FlowUI
	S.cachedPaint(self.paintCache, "musicBackground", paintBackground, draw.Element, left, bottom, right, top,
		flow.vsx, flow.vsy, flow.scale, flow.elementPadding, flow.elementCorner, flow.tileSize, flow.tileOpacity, flow.opacity)
	if mouseover and totalTime > 0 then
		local progress = math.max(0, math.min(1, playedTime / totalTime))
		glColor(1, 1, 1, 0.12)
		gl.Rect(left + 2 * widgetScale, bottom + 2 * widgetScale,
			left + (right - left - 4 * widgetScale) * progress + 2 * widgetScale, bottom + 4 * widgetScale)
	end
	local playingTrack = playing and volume > 0 and playedTime < totalTime
	S.cachedPaint(self.paintCache, "musicControls", drawContent, buttons.playpause, buttons.musicvolume[5], buttons.volume[5],
		playing, playingTrack, mouseover, draggingSlider, UiSlider, UiSliderKnob)
	drawScrollingTrackName()
	drawWindowGrips(self)
end

local function overButton(rect, x, y, margin)
	return x >= rect[1] - margin and x <= rect[3] + margin and y >= rect[2] and y <= rect[4]
end

local function moveFader(x)
	local rect = buttons[draggingSlider]
	backend.SetFaderPosition(draggingSlider, math.max(0, math.min(1, (x - rect[1]) / (rect[3] - rect[1]))))
end

function widget:MousePress(x, y, button)
	if not overMusic(x, y) then return false end
	local dock = not backend and self:GetStockDock()
	if button == 1 and (not dock or y < dock[1]) and S.cornerDirection(x, y, left, bottom, right, widgetScale) then
		local width = Spring.GetViewGeometry()
		local baseScale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
		musicShell.beginResize(musicWindow, x, y, (top - bottom) / baseScale, baseScale)
		return true
	end
	if not backend then
		if button == 3 or (button == 1 and x < dock[2]) then
			musicShell.beginDrag(musicWindow, x, y)
			return true
		end
		return false
	end
	if not buttons.playpause then return false end
	if button == 3 or (button == 1 and (x <= left + 12 * widgetScale or x >= buttons.volume[3] + 4 * widgetScale)) then
		musicShell.beginDrag(musicWindow, x, y)
		return true
	end
	if button ~= 1 then return false end
	local margin = 3.3 * widgetScale
	if overButton(buttons.musicvolume, x, y, margin) then
		draggingSlider = "musicvolume"
	elseif overButton(buttons.volume, x, y, margin) then
		draggingSlider = "volume"
	elseif overButton(buttons.playpause, x, y, 0) then
		backend.TogglePlayback()
	elseif overButton(buttons.next, x, y, 0) then
		backend.NextTrack()
	end
	if draggingSlider then moveFader(x) end
	return true
end

function widget:MouseMove(x, y)
	if musicWindow.resize or musicWindow.dragX then
		local resizing = musicWindow.resize ~= nil
		musicShell.move(musicWindow, self, x, y, 210, 22, 280, 26)
		updatePosition()
		if resizing then return true end
	elseif draggingSlider and backend then
		moveFader(x)
		return true
	end
end

function widget:MouseRelease(x, y, button)
	if musicWindow.resize or musicWindow.dragX then
		musicShell.release(musicWindow)
		return true
	end
	draggingSlider = nil
end

function widget:GetConfigData()
	local config = { showGUI = showGUI }
	config.scouterWindow = { x = musicWindow.x, y = musicWindow.y, width = musicWindow.width, height = musicWindow.height }
	return config
end

function widget:SetConfigData(config)
	showGUI = config.showGUI ~= false
	local saved = config.scouterWindow
	if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
		musicWindow.x, musicWindow.y, musicWindow.width = saved.x, saved.y, math.max(210, tonumber(saved.width) or 240)
		musicWindow.height = math.max(22, tonumber(saved.height) or 26)
	end
end

function widget:Shutdown()
	WG.scouterMusicWindow = nil
	if backend then backend.SetExternalToolbar(false) end
	backend = nil
end

return widget
end

S.factories.camera = function(widget)
local backend, legacySettings
local viewButton, cameraButton, tvButton
local playerView, tracking, tvLabel

local function connectBackend()
	local playerTV = WG.playertv
	if playerTV == backend then return end
	if backend then backend.SetExternalToolbar(false) end
	backend = nil
	if not playerTV or not playerTV.SetExternalToolbar or not playerTV.GetToolbarState
		or not playerTV.TogglePlayerView or not playerTV.TogglePlayerCamera or not playerTV.TogglePlayerTV then return end
	backend = playerTV
	backend.SetExternalToolbar(true)
	if legacySettings and backend.RestoreToolbarSettings then
		backend.RestoreToolbarSettings(legacySettings)
		legacySettings = nil
	end
end

local function paintCameraButton(button, buttonFont, l, b, r, t, label, active, ready, scale, maxSize)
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
	S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, key, paintCameraButton,
		flow.Draw.Button, WG.fonts.getFont(), l, b, r, t, label, active, ready, scale, S.headerTextSize(scale, 10) * scale,
		flow.vsx, flow.vsy, flow.scale, flow.buttonPadding, flow.elementCorner, flow.opacity)
end

local function layoutButtons()
	viewButton, cameraButton, tvButton = nil, nil, nil
	if not backend then return end
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot("camera")
	if not slot then return end
	local spectator, view, showTV, showCamera, active, label = backend.GetToolbarState()
	if not spectator then return end
	playerView, tracking, tvLabel = view, active, label
	local top, left, bottom, right, scale = unpack(slot)
	if showTV then
		tvButton = { right - 56 * scale, bottom, right, top }
		right = right - 60 * scale
	end
	if showCamera then
		cameraButton = { right - 94 * scale, bottom, right, top }
		right = right - 98 * scale
	end
	viewButton = { math.max(left, right - 86 * scale), bottom, right, top }
	return scale
end

local function overButton(button, x, y)
	return button and x >= button[1] and x <= button[3] and y >= button[2] and y <= button[4]
end

function widget:Initialize()
	connectBackend()
end

function widget:Update()
	connectBackend()
end

function widget:DrawScreen()
	local scale = layoutButtons()
	if not scale then return end
	toolbarCameraButton("playerView", viewButton, BAR.I18N(playerView and "ui.playerTV.globalView" or "ui.playerTV.playerView"),
		playerView, false, scale)
	if cameraButton then
		toolbarCameraButton("playerCamera", cameraButton, BAR.I18N("ui.playerTV.playerCamera"), false, false, scale)
	end
	if tvButton then
		toolbarCameraButton("playerTV", tvButton, BAR.I18N(tvLabel), tracking, not tracking, scale)
	end
end

function widget:IsAbove(x, y)
	layoutButtons()
	return overButton(viewButton, x, y) or overButton(cameraButton, x, y) or overButton(tvButton, x, y)
end

function widget:MousePress(x, y, button)
	layoutButtons()
	local toggle
	if overButton(tvButton, x, y) then toggle = backend.TogglePlayerTV
	elseif overButton(viewButton, x, y) then toggle = backend.TogglePlayerView
	elseif overButton(cameraButton, x, y) then toggle = backend.TogglePlayerCamera end
	if not toggle then return false end
	if button == 1 then toggle() end
	return true
end

function widget:SetConfigData(config)
	if not config.usesNativePlayerTV then legacySettings = config end
end

function widget:GetConfigData()
	return legacySettings or { usesNativePlayerTV = true }
end

function widget:Shutdown()
	if backend then backend.SetExternalToolbar(false) end
	backend = nil
end

return widget
end

S.factories.clear = function(widget)
	local state = { continuous = false }

	local function slot()
		local hud = WG.spectatorHUD
		if hud and not S.hiddenWindows.clear then return hud.GetHeaderSlot("clearmapmarks") end
	end

	local function paint(left, bottom, right, top, continuous)
		gl.Texture(false)
		if continuous then gl.Color(0.20, 0.43, 0.18, 1)
		else gl.Color(0.14, 0.15, 0.17, 1) end
		gl.Rect(left, bottom, right, top)
		gl.Color(1, 1, 1, 1)
		gl.Texture(":n:LuaUI/Images/mapmarksfx/eraser.dds")
		gl.TexRect(left + 2, bottom + 2, right - 2, top - 2)
		gl.Texture(false)
	end

	function widget:Initialize()
		WG.clearmapmarks = state
	end

	function widget:DrawScreen()
		local area = slot()
		if area then S.cachedPaint(self.paintCache, "eraser", paint, area[2], area[3], area[4], area[1], state.continuous) end
	end

	function widget:IsAbove(x, y)
		local area = slot()
		return area and x >= area[2] and x <= area[4] and y >= area[3] and y <= area[1]
	end

	function widget:GetTooltip()
		return BAR.I18N("ui.clearMapmarks.tooltip") .. "\n" .. BAR.I18N("ui.clearMapmarks.tooltipctrl")
	end

	function widget:MousePress(x, y, button)
		return button == 1 and self:IsAbove(x, y)
	end

	function widget:MouseRelease(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return end
		Spring.SendCommands({ "clearmapmarks" })
		if Script.LuaUI("ClearMapMarks") then Script.LuaUI.ClearMapMarks() end
		local _, ctrl = Spring.GetModKeyState()
		if ctrl then state.continuous = not state.continuous end
	end

	function widget:Shutdown()
		if WG.clearmapmarks == state then WG.clearmapmarks = nil end
	end

	return widget
end

function S.unitDetailsCard()
	local card = { count = 0, groups = {}, offset = 0 }
	local elapsed = 0.12
	local preview, customHover, hoverUnit, details, grid

	local function number(value)
		if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
		if value >= 10000 then return string.format("%.1fk", value / 1000) end
		return string.format("%.0f", value)
	end

	local function stat(key, value)
		return BAR.I18N("ui.info." .. key) .. "  " .. value
	end

	function card.select(counts)
		local count, metal, energy, power = 0, 0, 0, 0
		local groups = {}
		for id, units in pairs(counts or {}) do
			local def = UnitDefs[id]
			if def and #units > 0 then
				count = count + #units
				metal = metal + #units * (def.metalCost or 0)
				energy = energy + #units * (def.energyCost or 0)
				power = power + #units * (def.buildSpeed or 0)
				groups[#groups + 1] = { id = id, units = units, count = tostring(#units) }
			end
		end
		table.sort(groups, function(a, b)
			if #a.units ~= #b.units then return #a.units > #b.units end
			return a.id < b.id
		end)
		card.count, card.groups, card.offset, preview, grid = count, groups, 0, nil, nil
		details, elapsed = nil, 0.12
		card.summary = stat("metal", number(metal)) .. "     " .. stat("energy", number(energy))
			.. (power > 0 and ("     " .. stat("buildpower", number(power))) or "")
	end

	function card.preview(id)
		preview, details, elapsed = UnitDefs[id] and id or nil, nil, 0.12
	end

	function card.setHover(kind, unit)
		customHover = kind == "unit" and unit or nil
	end

	function card.selectionCount()
		return preview and 0 or card.count
	end

	function card.update(dt)
		if not preview and card.count > 1 then return end
		elapsed = elapsed + dt
		if elapsed < 0.12 then return end
		elapsed = 0
		hoverUnit = customHover
		if not preview and not hoverUnit and card.count == 0 then
			local x, y, _, _, _, offScreen = Spring.GetMouseState()
			if not offScreen and not S.overMinimap(x, y) and not S.windowAt(x, y, true) then
				local kind, unit = Spring.TraceScreenRay(x, y)
				if kind == "unit" then hoverUnit = unit end
			end
		end
		local group = card.groups[1]
		local unit = not preview and (card.count == 1 and group.units[1] or hoverUnit) or nil
		local id = preview or (unit and Spring.GetUnitDefID(unit))
		local def = UnitDefs[id]
		if not def then details = nil; return end
		local health, maxHealth, _, _, progress
		if unit then health, maxHealth, _, _, progress = Spring.GetUnitHealth(unit) end
		local rows = {
			stat("health", health and maxHealth and number(health) .. " / " .. number(maxHealth) or number(def.health or 0)),
			stat("metal", number(def.metalCost or 0)) .. "     " .. stat("energy", number(def.energyCost or 0)),
		}
		local traits = {}
		for _, item in ipairs({ { "weaponrange", def.maxWeaponRange }, { "speed", def.speed },
			{ "buildpower", def.buildSpeed }, { "los", def.sightDistance } }) do
			if item[2] and item[2] > 0 then traits[#traits + 1] = stat(item[1], number(item[2])) end
		end
		for index = 1, #traits, 2 do
			rows[#rows + 1] = table.concat(traits, "     ", index, math.min(index + 1, #traits))
		end
		if progress and progress < 1 then
			rows[#rows + 1] = BAR.I18N("ui.scouter.unit_build_progress", { default = "Build progress" }) .. "  " .. number(progress * 100) .. "%"
		end
		details = { id = id, name = def.translatedHumanName or def.humanName or def.name, rows = rows }
	end

	local function portrait(id, left, top, size)
		gl.Color(1, 1, 1, 1)
		gl.Texture("#" .. id)
		gl.TexRect(left, top - size, left + size, top)
		gl.Texture(false)
	end

	function card.visible()
		return details ~= nil or card.count > 1
	end

	function card.draw(style)
		grid = nil
		local font, size = style.font, style.fontSize
		local left, top = style.left + 8, style.bottom + style.height - 8
		local width = style.width - 16
		font:SetTextColor(1, 1, 1, 1)
		font:SetOutlineColor(0, 0, 0, 1)
		local function printLine(value, x, y, fontSize, maxWidth, options)
			font:Print(value, x, y, math.min(fontSize, maxWidth / math.max(1, font:GetTextWidth(value))), options or "o")
		end
		if not preview and card.count > 1 then
			local pitch = math.max(27, size * 3)
			local columns = math.max(1, math.floor(width / pitch))
			local rows = math.max(1, math.floor((style.height - size * 1.8 - 16) / pitch))
			grid = { left = left, top = top - size * 1.8, pitch = pitch, columns = columns, rows = rows }
			grid.maxOffset = math.max(0, math.ceil(#card.groups / columns) - rows)
			card.offset = math.min(card.offset, grid.maxOffset)
			local first = card.offset * columns + 1
			local last = math.min(#card.groups, first + rows * columns - 1)
			for index = first, last do
				local slot = index - first
				local x = left + slot % columns * pitch
				local y = grid.top - math.floor(slot / columns) * pitch
				portrait(card.groups[index].id, x, y, pitch - 3)
			end
			font:Begin()
			printLine(card.summary, left, top - size, size, width)
			for index = first, last do
				local slot = index - first
				local x = left + slot % columns * pitch
				local y = grid.top - math.floor(slot / columns) * pitch
				printLine(card.groups[index].count, x + pitch - 5, y - pitch + 6, size, pitch - 6, "or")
			end
			font:End()
		elseif details then
			local iconSize = math.min(width * 0.27, style.height - 16, size * 4)
			portrait(details.id, left, top, iconSize)
			local textLeft = left + iconSize + 8
			local lineHeight = math.min(size * 1.32, (style.height - 16) / (#details.rows + 1))
			font:Begin()
			printLine(details.name, textLeft, top - lineHeight * 0.82, size * 1.1, width - iconSize - 8)
			for index, row in ipairs(details.rows) do
				printLine(row, textLeft, top - lineHeight * (index + 0.82), size, width - iconSize - 8)
			end
			font:End()
		end
	end

	function card.groupAt(x, y)
		if not grid then return end
		local column = math.floor((x - grid.left) / grid.pitch)
		local row = math.floor((grid.top - y) / grid.pitch)
		if column >= 0 and column < grid.columns and row >= 0 and row < grid.rows then
			return card.groups[(card.offset + row) * grid.columns + column + 1]
		end
	end

	function card.scroll(up)
		if not grid or grid.maxOffset == 0 then return false end
		card.offset = math.max(0, math.min(grid.maxOffset, card.offset + (up and -1 or 1)))
		return true
	end

	return card
end

S.factories.info = function(widget)
local unitWindow = { hidden = false, fontSize = 11, bold = true, opacity = Spring.GetConfigFloat("ui_opacity", 0.7) }
local cardStyle = {}
local card = S.unitDetailsCard()
local infoAPI, previousInfo, selectionInfo
local shell = S.windowShell
local header = { titleDrop = 17, buttonDrop = 16 }
local fade = { left = 66, width = 80, drop = 14 }
local function layoutUnitWindow()
	local screenWidth, screenHeight = Spring.GetViewGeometry()
	unitWindow.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), screenWidth / 300, screenHeight / 140)
	unitWindow.fontSize = S.manualFontSizes.info or S.scaledFontSize(unitWindow.width, unitWindow.height, 320, 160, 11)
	unitWindow.minimumWidth = 260
	unitWindow.minimumHeight = math.max(80, math.ceil(unitWindow.fontSize * 4.62 + 16))
	local w = math.min(screenWidth, math.max(unitWindow.minimumWidth * unitWindow.scale,
		unitWindow.width and unitWindow.width * unitWindow.scale or math.floor(0.2125 * 1.78 * screenHeight * unitWindow.scale)))
	unitWindow.toolbarScale = S.toolbarScale(unitWindow.scale, unitWindow.fontSize, 11, w, 260)
	local h = math.min(screenHeight - 24 * unitWindow.toolbarScale, math.max(unitWindow.minimumHeight * unitWindow.scale,
		unitWindow.height and unitWindow.height * unitWindow.scale or math.floor(0.14 * screenHeight * unitWindow.scale)))
	cardStyle.width, cardStyle.height = w, h
	local x, y = unitWindow.x, unitWindow.y
	if not x then
		local player = WG.scouterPlayer and WG.scouterPlayer.GetPosition()
		local menu = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		x = math.max(0, (player and player[4] or menu and menu[3] or screenWidth) - w) / screenWidth
		y = ((player and player[3] or menu and menu[2] or screenHeight) - 4 * unitWindow.scale) / screenHeight
		if unitWindow.ready then unitWindow.x, unitWindow.y = x, y end
	end
	local headerHeight = 24 * unitWindow.toolbarScale
	local fullHeight = h + headerHeight
	local visibleHeight = unitWindow.hidden and headerHeight or fullHeight
	unitWindow.adjustScale = math.min(unitWindow.toolbarScale, w / 248)
	local adjustHeight = 74 * unitWindow.adjustScale
	local avoidanceHeight = unitWindow.adjusting and headerHeight + adjustHeight or 0
	if not shell.place(unitWindow, screenWidth, screenHeight, w, fullHeight, visibleHeight, avoidanceHeight, nil, x, y) then return end
	unitWindow.controlsTop = unitWindow.header
	unitWindow.controlsBottom = unitWindow.header - adjustHeight
	shell.adjustBounds(unitWindow, fade, unitWindow.adjustScale)
	unitWindow.fadeY = unitWindow.controlsBottom + 34 * unitWindow.adjustScale

	return { unitWindow.top, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale }
end

function widget:Initialize()
	unitWindow.ready = true
	WG.scouterUnitWindow = { GetPosition = layoutUnitWindow, PreviewUnitDef = card.preview }
	previousInfo = WG.info
	infoAPI = {
		setCustomHover = card.setHover,
		clearCustomHover = function() card.setHover() end,
		displayUnitDefID = card.preview,
		clearDisplayUnitDefID = function() card.preview() end,
		getIsShowing = function() return not unitWindow.hidden and not S.hiddenWindows.info and card.visible() end,
	}
	WG.info = infoAPI
	if Spring.GetDrawSelectionInfo then selectionInfo = Spring.GetDrawSelectionInfo() end
	if Spring.SetDrawSelectionInfo then Spring.SetDrawSelectionInfo(false) end
	Spring.SendCommands("tooltip 0")
end

function widget:Update(dt)
	if not unitWindow.hidden and not S.hiddenWindows.info then card.update(dt) end
end

function widget:SelectionChanged()
	card.select(Spring.GetSelectedUnitsSorted())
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
		label("Opacity", unitWindow.left + 8 * scale, unitWindow.fadeY - 4 * scale, 10 * scale / unitWindow.toolbarScale)
		label(unitWindow.bold and "Bold On" or "Bold Off", unitWindow.left + 202 * scale, unitWindow.controlsTop - 18 * scale, 10 * scale / unitWindow.toolbarScale, "oc")
		shell.drawSliders(unitWindow, "info", unitWindow.controlsBottom + 12 * scale, 4, scale)
	end
	gl.Color(1, 1, 1, 1)
end

local function drawFrame(headerOnly)
	local scale = unitWindow.toolbarScale
	local left, right = unitWindow.left, unitWindow.right
	local divider = unitWindow.controlsTop
	shell.drawBackground(unitWindow, false, headerOnly)
	if not headerOnly and unitWindow.opacity > 0 then
		gl.Color(0.65, 0.7, 0.76, 0.28 * unitWindow.opacity)
		gl.Rect(left + 8 * scale, divider, right - 8 * scale, divider + scale)
	end
	gl.Color(1, 1, 1, 1)
end

function header.drawTitle(labelFont, x, y, scale)
	local title = BAR.I18N("ui.scouter.unit_details", { default = "Unit details" })
	local selectedCount = card.selectionCount()
	if selectedCount > 0 then
		title = BAR.I18N("ui.info.selectedunits", { default = "Selected units" }) .. " (" .. selectedCount .. ")"
	end
	local titleWidth = (unitWindow.right - unitWindow.left) / scale - 140
	local size = math.min(S.headerTextSize(scale, 12), titleWidth / math.max(1, labelFont:GetTextWidth(title)))
	labelFont:Print(title, x, y, size * scale, "o")
end

function widget:DrawScreen()
	if not layoutUnitWindow() then return end
	S.recordWindow(self, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.top)
	local face = unitWindow.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	cardStyle.font = WG.fonts.getFont(face)
	cardStyle.fontSize = unitWindow.fontSize * unitWindow.scale
	cardStyle.left, cardStyle.bottom = unitWindow.left, unitWindow.header - cardStyle.height
	local showContent = not unitWindow.hidden and card.visible()
	drawFrame(not showContent)
	if showContent then card.draw(cardStyle) end
	local scale, draw = unitWindow.toolbarScale, WG.FlowUI.Draw
	shell.drawButton(unitWindow, draw, false)
	if not unitWindow.hidden then
		gl.Color(0.75, 0.77, 0.8, 1)
		S.drawCornerGrips(unitWindow.left, unitWindow.bottom, unitWindow.right, scale)
	end
	local labelFont = cardStyle.font
	local function label(value, x, y, size, options)
		gl.Color(1, 1, 1, 1); labelFont:Begin(); labelFont:SetTextColor(1, 1, 1, 1); labelFont:SetOutlineColor(0, 0, 0, 1)
		labelFont:Print(value, x, y, size * scale, options or "o"); labelFont:End(); labelFont:SetTextColor(1, 1, 1, 1)
	end
	shell.drawButton(unitWindow, draw, true)
	shell.drawHeading(unitWindow, header, labelFont)
	drawUnitAdjust(label)
end

function widget:IsAbove(x, y)
	if not layoutUnitWindow() then return false end
	if overUnitAdjust(x, y) then return true end
	if x < unitWindow.left or x > unitWindow.right or y < unitWindow.bottom or y > unitWindow.top then return false end
	return y >= unitWindow.header or card.visible()
		or S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) ~= nil
end

function widget:GetTooltip(x, y)
	if overUnitAdjust(x, y) then return "Adjust selected-unit opacity and bold" end
	if not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then return "Drag to resize selected-unit details" end
	if y >= unitWindow.header then
		if x >= unitWindow.right - 76 * unitWindow.toolbarScale and x <= unitWindow.right - 2 * unitWindow.toolbarScale then return "Open/close selected-unit UI adjustments" end
		if x >= unitWindow.right - 134 * unitWindow.toolbarScale and x <= unitWindow.right - 86 * unitWindow.toolbarScale then return unitWindow.hidden and "Show selected-unit details" or "Hide selected-unit details" end
		return "Drag to move selected-unit details"
	end
	local group = not unitWindow.hidden and y > unitWindow.bottom and card.groupAt(x, y)
	if group then
		local def = UnitDefs[group.id]
		return def.translatedHumanName or def.humanName or def.name
	end
	return "Selected-unit details"
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then
		return false
	end
	if overUnitAdjust(x, y) then
		if button == 1 then
			if shell.overBold(unitWindow, x, y, 80, unitWindow.adjustScale) then
				unitWindow.bold = not unitWindow.bold
			else
				shell.pressOpacity(unitWindow, x, y, 8, unitWindow.adjustScale)
			end
		end
		unitWindow.headerPressed = true
		return true
	end
	if y >= unitWindow.header then
		unitWindow.headerPressed = true
		if button == 1 then shell.pressHeader(unitWindow, x, y, 2) end
		return true
	end
	if button == 1 and not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then
		unitWindow.headerPressed = true
		shell.beginResize(unitWindow, x, y, cardStyle.height / unitWindow.scale)
		return true
	end
	local group = button == 1 and not unitWindow.hidden and card.groupAt(x, y)
	if group then
		Spring.SelectUnitArray(group.units)
		return true
	end
	return false
end

function widget:MouseMove(x, y)
	if unitWindow.fadeDragging or unitWindow.resize then
		shell.move(unitWindow, self, x, y, unitWindow.minimumWidth, unitWindow.minimumHeight, 320, 160)
	elseif unitWindow.dragX then
		shell.move(unitWindow, self, x, y)
		layoutUnitWindow()
	end
end

function widget:MouseRelease()
	shell.release(unitWindow)
	if unitWindow.headerPressed then
		unitWindow.headerPressed = nil
		return true
	end
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	return not unitWindow.hidden and not overUnitAdjust(x, y) and self:IsAbove(x, y)
		and y < unitWindow.header and card.scroll(up)
end

function widget:GetConfigData()
	return { scouterWindow = { x = unitWindow.x, y = unitWindow.y, hidden = unitWindow.hidden,
		width = unitWindow.width, height = unitWindow.height, bold = unitWindow.bold, opacity = unitWindow.opacity } }
end

function widget:SetConfigData(config)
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
	if WG.info == infoAPI then WG.info = previousInfo end
	if selectionInfo ~= nil then Spring.SetDrawSelectionInfo(selectionInfo) end
	Spring.SendCommands("tooltip 1")
end

return widget
end

function S.restoreStockChatDisplay(display)
	local chat = WG.chat
	if not (display and chat and chat.setHide) then return false end
	chat.setHide(display.hidden)
	if display.inputHistory ~= nil and chat.setChatInputHistory then chat.setChatInputHistory(display.inputHistory) end
	return true
end

S.factories.chat = function(widget)
local ChatEmoji
local state = {}
local font, backend, legacyHistory
local chatAPI, stockDisplay
local inputArea = {}
local inputLayout = { area = inputArea }
local host = { PlacePopup = S.minimapPopupOffset }

state.scouterWindow = {
	x = 0.3, y = 0.85, width = 440, height = 180, fontSize = 10, bold = true, opacity = 0.8,
	offset = 0, followLatest = true, rows = {}, console = false, showTimestamps = true, nameMode = "Full",
}

function host.OpenInput()
	if S.hiddenWindows.chat then return false end
	local window = state.scouterWindow
	window.hidden = false
	local draft = window.pendingDraft
	window.pendingDraft = nil
	return true, draft
end

local function attachStockChat(chat)
	if not (chat.addChatProcessor and chat.removeChatProcessor and chat.getHide and chat.setHide) then return end
	local history = {}
	local processor = "Scouter_Spectator"
	stockDisplay = stockDisplay or { hidden = chat.getHide() }
	if chat.setChatInputHistory and stockDisplay.inputHistory == nil and chat.getChatInputHistory then
		stockDisplay.inputHistory = chat.getChatInputHistory()
	end
	chat.setHide(true)
	if stockDisplay.inputHistory ~= nil then chat.setChatInputHistory(false) end
	chat.addChatProcessor(processor, function(frame, _, name, coloredName, message, _, ignored)
		if message and message ~= "" and not ignored then
			history[#history + 1] = { gameFrame = frame, playerName = name, playerNameText = coloredName ~= "" and coloredName or nil, text = message }
			if #history > 200 then table.remove(history, 1) end
			state.uiDirty = true
		end
		return message
	end)
	local function noop() end
	local anchor, proxy = {}, {}
	local anchorLeft, anchorTop, anchorWidth, anchorHeight
	proxy.GetPosition = function() return anchor end
	local function dockInput(window, width, height)
		if not (chat.getFontsize and chat.setFontsize and chat.getMaxLines and chat.getMaxConsoleLines) then return end
		local scale = Spring.GetConfigFloat("ui_scale", 1)
		local font = chat.getFontsize()
		local size = 21 * math.max(1, math.min(1.2, 1 + (1 - height / 1200) * 0.5)) * height * 0.00075 * scale * font
		local lineHeight = math.floor(size * 1.36)
		local inputHeight = math.floor(math.floor(size * 1.03) * 2.3)
		local margin, padding = WG.FlowUI.elementMargin or 0, WG.FlowUI.elementPadding or 0
		local background = padding + math.floor(lineHeight * 0.5)
		local left = math.floor(math.min(window.left, width * 0.74 - 8, math.max(0, width - 280 * scale)))
		local top = math.floor(window.visibleBottom)
		if top < inputHeight then top = math.min(height, math.ceil(window.top + inputHeight)) end
		local dx, dy = S.minimapPopupOffset(left, top - inputHeight, math.max(left + 1, window.right), top, width, height)
		if dx then left, top = left + dx, top + dy end
		-- Stock Chat derives the editor position from its top-bar anchor during ViewResize.
		local y = top + 2 * margin + background + math.ceil(background * 1.5)
			+ chat.getMaxConsoleLines() * math.floor(size * 0.85 * 1.36) + chat.getMaxLines() * lineHeight
		if left ~= anchorLeft or y ~= anchorTop or width ~= anchorWidth or height ~= anchorHeight then
			anchor[1], anchor[2], anchor[3], anchor[4] = left, y, window.right, y
			local topbar = WG.topbar
			WG.topbar = proxy
			local ok, message = pcall(chat.setFontsize, font)
			WG.topbar = topbar
			if not ok then
				Spring.Echo("Scouter Chat editor placement: " .. tostring(message))
			end
			anchorLeft, anchorTop, anchorWidth, anchorHeight = left, y, width, height
		end
		if chat.isInputActive and chat.isInputActive() then return top - inputHeight end
	end
	return {
		stock = true,
		GetHistory = function() return history end,
		GetInputState = function() return false, false, false, 0 end,
		DockInput = dockInput,
		UpdateInput = noop, DrawInput = noop, MouseMove = noop, MouseRelease = noop,
		SetHost = function()
			chat.removeChatProcessor(processor)
			if WG.chat == chat then S.restoreStockChatDisplay(stockDisplay) end
			stockDisplay = nil
		end,
	}
end

local function connectBackend()
	local chat = WG.chat
	if chat == chatAPI then return end
	if backend and (backend.stock or (chatAPI and WG.chat == chatAPI)) then backend.SetHost(nil) end
	chatAPI = chat
	backend = chat and (chat.ExternalWindow or attachStockChat(chat))
	if backend then
		ChatEmoji = ChatEmoji or require("luaui/Include/chat_emoji")
		if not backend.stock then
			if S.restoreStockChatDisplay(stockDisplay) then stockDisplay = nil end
			backend.SetHost(host)
		end
		if legacyHistory and backend.ImportHistory then
			backend.ImportHistory(legacyHistory)
			legacyHistory = nil
		end
		state.scouterWindow.source, state.scouterWindow.console = nil, false
		state.uiDirty = true
	end
end

widget.Initialize = connectBackend
function widget:Update()
	connectBackend()
	if backend and S.hiddenWindows.chat and backend.GetInputState() then
		state.scouterWindow.pendingDraft = backend.SuspendInput()
	end
end

function widget:Shutdown()
	if backend and (backend.stock or WG.chat == chatAPI) then backend.SetHost(nil) end
	backend, chatAPI = nil, nil
end

local chatShell = S.windowShell
local chatHeader = { title = "Chat", titleDrop = 17 }
local chatFade = { left = 66, width = 80, drop = 13 }
local chatButtonColor = { 0.2, 0.23, 0.25, 0.9 }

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
		name = ChatEmoji.GetLeadingColorPrefix(name) .. utf8.sub((name:gsub("\255...", "")), 1, 10)
	end
	if item.playerNameTag then name = name .. " " .. item.playerNameTag end
	if item.channelTag then name = name .. " " .. item.channelTag end
	return name .. ": "
end

function state.scouterLayout(hitTestOnly)
	if not backend then return false end
	local window = state.scouterWindow
	local width, height = Spring.GetViewGeometry()
	window.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 460, height / 210)
	window.widthPixels = math.min(width, math.max(320 * window.scale, window.width * window.scale))
	window.heightPixels = math.min(height, math.max(100 * window.scale, window.height * window.scale))
	local size = S.manualFontSizes.chat or S.scaledFontSize(window.widthPixels / window.scale, window.heightPixels / window.scale, 440, 180, 10)
	if window.fontSize ~= size then
		window.fontSize, state.uiDirty, state.inputDirty = size, true, true
	end
	window.toolbarScale = S.toolbarScale(window.scale, size, 10, window.widthPixels, 320)
	window.headerHeight = 24 * window.toolbarScale
	local visibleHeight = window.hidden and window.headerHeight or window.heightPixels
	local avoidanceHeight = window.adjusting and 100 * window.toolbarScale or 0
	if not chatShell.place(window, width, height, window.widthPixels, window.heightPixels, visibleHeight, avoidanceHeight) then return false end
	window.bottom = window.top - window.heightPixels
	if window.lastLeft ~= window.left or window.lastTop ~= window.top or window.lastWidth ~= window.widthPixels or window.lastHeight ~= window.heightPixels then
		state.inputDirty = true
		if window.lastWidth ~= window.widthPixels then state.uiDirty = true end
		window.lastLeft, window.lastTop, window.lastWidth, window.lastHeight = window.left, window.top, window.widthPixels, window.heightPixels
	end
	window.controlsTop, window.controlsBottom = window.header, window.header - 76 * window.toolbarScale
	chatShell.adjustBounds(window, chatFade)
	window.visibleBottom = window.hidden and window.header or window.bottom
	if window.adjusting then window.visibleBottom = math.min(window.visibleBottom, window.controlsBottom) end

	if hitTestOnly then return true end
	local face = window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	local selectedFont = WG.fonts.getFont(face, 1, 0.2, 2)
	if font ~= selectedFont then font = selectedFont; state.uiDirty = true; state.inputDirty = true end
	local showInput, _, _, margin = backend.GetInputState()
	local inputSize = math.floor(window.fontSize * window.scale)
	local inputHeight = math.floor(inputSize * 2.3)
	window.inputReserve = showInput and inputHeight + 8 * window.scale or 0
	inputArea[1], inputArea[2] = window.left + 4 * window.scale, window.bottom + 4 * window.scale + inputHeight + margin
	inputArea[3], inputArea[4] = window.right - 4 * window.scale, window.top
	inputLayout.size, inputLayout.opacity, inputLayout.font = inputSize, window.opacity, font
	backend.UpdateInput(inputLayout, state.inputDirty or window.inputMinimapRevision ~= S.minimap.revision)
	window.inputMinimapRevision = S.minimap.revision
	state.inputDirty = false
	window.stockInputBottom = backend.stock and backend.DockInput(window, width, height) or nil

	window.textInset = window.showTimestamps
		and math.max(53, font:GetTextWidth("00:00") * (window.fontSize - 1) + 14) or 8
	window.lineHeight = window.fontSize + 4
	window.visibleRows = math.max(1, math.floor((window.heightPixels - window.headerHeight - 6 * window.scale - window.inputReserve) / (window.lineHeight * window.scale)))
	local source, dirty = backend.GetHistory(window.console)
	if dirty or state.uiDirty or window.source ~= source or window.count ~= #source or window.lastScale ~= window.scale then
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
			local availableWidth = window.widthPixels - (window.textInset + 17) * window.scale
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
		draw.Button(window.left + 210 * scale, window.controlsTop - 73 * scale, window.left + 290 * scale, window.controlsTop - 53 * scale)
		draw.Button(window.left + 8 * scale, window.controlsTop - 73 * scale, window.left + 98 * scale, window.controlsTop - 53 * scale)
		draw.Button(window.left + 110 * scale, window.controlsTop - 73 * scale, window.left + 198 * scale, window.controlsTop - 53 * scale)
	end
	state.scouterUiText((window.showTimestamps and "\255\160\245\170" or "\255\170\170\170") .. "Time Stamps", window.left + 250 * scale, window.controlsTop - 67 * scale, 10 * scale, "oc")
	state.scouterUiText("Opacity", window.left + 8 * scale, window.controlsTop - 17 * scale, 9 * scale, "o")
	state.scouterUiText(window.bold and "Bold On" or "Bold Off", window.left + 154 * scale, window.controlsTop - 67 * scale, 10 * scale, "oc")
	state.scouterUiText("Names: " .. window.nameMode, window.left + 53 * scale, window.controlsTop - 67 * scale, 10 * scale, "oc")
	chatShell.drawSliders(window, "chat", window.controlsTop - 37 * scale, 4)
	gl.Color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if Spring.IsGUIHidden() then return false end
	if not state.scouterLayout(true) then return false end
	local window = state.scouterWindow
	if window.adjusting and x >= window.left and x <= window.right and y >= window.controlsBottom and y <= window.controlsTop then return true end
	return x >= window.left and x <= window.right and y >= (window.hidden and window.header or window.bottom) and y <= window.top
end

function widget:GetTooltip(x, y)
	if not self:IsAbove(x, y) then return "" end
	local window = state.scouterWindow
	if not window.hidden and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize chat" end
	if window.adjusting and y <= window.controlsTop and y >= window.controlsBottom then
		if y <= window.controlsTop - 53 * window.toolbarScale and x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
			return "Timestamps: " .. (window.showTimestamps and "On" or "Off") .. ". Click to toggle."
		end
		if y <= window.controlsTop - 53 * window.toolbarScale and x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then return "Switch between regular and bold chat fonts" end
		if y <= window.controlsTop - 53 * window.toolbarScale then return "Sender names: Full, Short (10 characters), or Color (colored square). Click to cycle." end
		if x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then return "Chat opacity: " .. math.floor(window.opacity * 100 + 0.5) .. "%" end
		return "Chat UI adjustments"
	end
	if y >= window.header then
		if x >= window.right - 134 * window.toolbarScale and x <= window.right - 86 * window.toolbarScale then return window.hidden and "Show chat" or "Hide chat" end
		if x >= window.right - 76 * window.toolbarScale and x <= window.right - 2 * window.toolbarScale then return window.adjusting and "Close UI adjustments" or "Adjust chat opacity and timestamps" end
		if not backend.stock and x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then return "Switch between chat messages and console output" end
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
	if not backend or Spring.IsGUIHidden() or select(3, backend.GetInputState()) then return end
	if not state.scouterLayout() then return end
	local window = state.scouterWindow
	S.recordWindow(self, window.left, math.min(window.visibleBottom, window.stockInputBottom or window.visibleBottom),
		window.right, window.top, window.visibleBottom)
	local toolbarScale = window.toolbarScale
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	chatShell.drawBackground(window, true)
	chatShell.drawButton(window, draw, true, chatButtonColor)
	if not backend.stock then chatShell.drawHeaderButton(window, draw, 220, 144, chatButtonColor) end
	chatShell.drawButton(window, draw, false, chatButtonColor)
	chatShell.drawHeading(window, chatHeader, font)
	if not backend.stock then
		state.scouterUiText(window.console and "Console" or "Messages", window.right - 182 * toolbarScale,
		window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
	end
	local scale = window.scale
	if not window.hidden then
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
	backend.DrawInput()
	end
	state.uiDirty = false
	if window.adjusting then state.scouterDrawAdjust() end
	font:SetTextColor(1, 1, 1, 1)
end

function widget:MousePress(x, y, button)
	if not backend then return false end
	local showTextInput, mapDrawActive = backend.GetInputState()
	local window = state.scouterWindow
	local overWindow = self:IsAbove(x, y)
	if (overWindow or showTextInput or mapDrawActive) and not state.scouterLayout() then return false end
	local wasHidden = window.hidden
	if button == 1 and overWindow and y >= window.header and chatShell.pressHeader(window, x, y, 2, true) then
		window.fadeDragging = nil
		if not wasHidden and window.hidden and showTextInput then window.pendingDraft = backend.SuspendInput() end
		return true
	end
	if button == 1 and window.adjusting and overWindow and y >= window.controlsBottom and y <= window.controlsTop then
		if y <= window.controlsTop - 53 * window.toolbarScale then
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
		elseif chatShell.pressOpacity(window, x, y, 8) then
			state.inputDirty = true
		end
		return true
	end
	if button == 1 and not window.hidden and overWindow and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
		chatShell.beginResize(window, x, y, window.heightPixels / window.scale)
		return true
	end
	-- Native input buttons, emoji picker and map-label interactions retain priority.
	if showTextInput or mapDrawActive then
		if backend.MousePress(x, y, button) then return true end
	end
	if not overWindow then return false end
	if button ~= 1 then return true end
	if y >= window.header then
		if not backend.stock and x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then
			window.console, window.source, window.offset, window.followLatest = not window.console, nil, 0, true
		else chatShell.pressHeader(window, x, y, 2) end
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
		chatShell.move(window, self, x, y)
		state.inputDirty = true
	elseif window.resize then
		chatShell.move(window, self, x, y, 320, 100, 440, 180, 10)
		state.scouterLayout()
	elseif window.dragX then
		chatShell.move(window, self, x, y)
	elseif window.scroller and window.scroller:isDragging() then
		local offset = window.scroller:drag(y, true)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	elseif backend then return backend.MouseMove(x, y, ...) end
end

function widget:MouseRelease(...)
	local window = state.scouterWindow
	chatShell.release(window)
	if window.scroller then window.scroller:drag(0, false) end
	if backend then return backend.MouseRelease(...) end
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) then return false end
	local window = state.scouterWindow
	if window.hidden or window.adjusting and y >= window.controlsBottom then return true end
	state.scouterLayout()
	window.offset = math.max(0, math.min(window.offset + (up and -1 or 1), #window.rows - window.visibleRows))
	window.followLatest = window.offset >= #window.rows - window.visibleRows
	return true
end

function widget:GetConfigData()
	local config = legacyHistory or {}
	config.stockDisplay = stockDisplay
	config.scouterWindow = { x = state.scouterWindow.x, y = state.scouterWindow.y,
		width = state.scouterWindow.width, height = state.scouterWindow.height,
		transparency = 1 - state.scouterWindow.opacity, showTimestamps = state.scouterWindow.showTimestamps, hideBody = state.scouterWindow.hidden,
		nameMode = state.scouterWindow.nameMode, bold = state.scouterWindow.bold }
	return config
end

function widget:SetConfigData(config)
	if not backend and type(config.stockDisplay) == "table" then stockDisplay = config.stockDisplay end
	if not backend and (config.orgLines or config.orgLinesPacked or config.inputHistory) then
		legacyHistory = {
			orgLines = config.orgLines, orgLinesPacked = config.orgLinesPacked, gameID = config.gameID,
			playernames = config.playernames, inputHistory = config.inputHistory,
		}
	end
	if type(config.scouterWindow) == "table" then
		state.scouterWindow.bold = config.scouterWindow.bold ~= false
		state.scouterWindow.x = tonumber(config.scouterWindow.x) or 0.3
		state.scouterWindow.y = tonumber(config.scouterWindow.y) or 0.85
		state.scouterWindow.width = tonumber(config.scouterWindow.width) or 440
		state.scouterWindow.height = tonumber(config.scouterWindow.height) or 180
		state.scouterWindow.opacity = 1 - math.max(0, math.min(1, tonumber(config.scouterWindow.transparency) or 0.2))
		state.scouterWindow.showTimestamps = config.scouterWindow.showTimestamps ~= false
		state.scouterWindow.hidden = config.scouterWindow.hideBody == true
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

local function comparisonBounds()
	local scale = window.multiTeamScale
	local top = window.controlsTop
	return window.left, top, scale, window.toolbarScale
end

local function comparisonControl(x, y)
	local left, top, rowScale, scale = comparisonBounds()
	local column, row = (x - left) / rowScale, (top - y) / scale
	if row >= 53 and row <= 75 then
		if column >= 116 and column <= 198 then return "teams" end
		if column >= 204 and column <= 286 then return "players" end
		if not window.comparePlayers and column >= 292 and column <= 446 then return "view" end
	elseif row >= 79 and row <= 101 then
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
	local rows = #domainOrder
	if metricBars then
		if window.vertical then rows = rows + metricCount
		else rows = math.max(#primaryMetrics, #secondaryMetrics + #mapMetrics + rows) end
	end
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
	if window.choiceSides ~= sides or window.choiceOther ~= other then
		window.teamChoices = {}
		for _, side in ipairs(sides) do if side.ally ~= other then window.teamChoices[#window.teamChoices + 1] = side end end
		window.choiceSides, window.choiceOther = sides, other
	end
	local adjustHeight = 170 * toolbarScale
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
	window.fadeY = window.controlsBottom + 34 * toolbarScale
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
	window.teamMenuTop = window.controlsTop - 101 * toolbarScale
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
	if window.adjusting then
		gl.Texture(false); gl.Color(1, 1, 1, 1)
		draw.Element(window.left, window.controlsBottom, window.right, window.controlsTop, 1, 1, 1, 1)
		if draw.Button then
			draw.Button(window.left + 218 * scale, window.controlsTop - 25 * scale, window.left + 282 * scale, window.controlsTop - 3 * scale)
			draw.Button(window.left + 286 * scale, window.controlsTop - 25 * scale, window.left + 354 * scale, window.controlsTop - 3 * scale)
		end
		label("Opacity", window.left + 8 * scale, window.fadeY - 4 * scale, 10)
		shell.drawBold(window, draw, label, 52, scale)
		label(BAR.I18N(window.showMetrics and "ui.scouter.team_metrics_on" or "ui.scouter.team_metrics_off", { default = window.showMetrics and "Team bars on" or "Team bars off" }), window.left + 320 * scale, window.controlsTop - 18 * scale, 10, "oc")
		label(BAR.I18N(window.showLabels and "ui.scouter.labels_on" or "ui.scouter.labels_off", { default = window.showLabels and "Labels on" or "Labels off" }), window.left + 250 * scale, window.controlsTop - 18 * scale, 10, "oc")
		local toggleY = window.controlsTop - 37 * scale
		label(BAR.I18N("ui.scouter.team_armies_vertical", { default = "Vertical" }), window.left + 8 * scale, toggleY - 3 * scale, 10)
		shell.drawOrientationToggle(draw, label, window.left + 94 * scale, toggleY, scale, window.vertical)
		local a, b = selectedPair()
		local leftName, rightName = a and teamName(a) or "", b and teamName(b) or ""
		local left, top, rowScale = comparisonBounds()
		local function button(first, last, drop, text, selected)
			local buttonTop = top - drop * scale
			if draw.Button then draw.Button(left + first * rowScale, buttonTop - 22 * scale, left + last * rowScale, buttonTop) end
			local size = math.min(10, (last - first - (drop == 79 and 40 or 12)) * rowScale / (scale * math.max(1, font:GetTextWidth(text))))
			label(selected and "\255\165\245\170" .. text or text,
				left + (first + last) * rowScale / 2, buttonTop - 15 * scale, size, "oc")
		end
		local multiTeamLabel = BAR.I18N("ui.scouter.multi_team_tool", { default = "Multi Team Tool" })
		label(multiTeamLabel, left + 8 * rowScale, top - 68 * scale,
			math.min(10, 100 * rowScale / (scale * math.max(1, font:GetTextWidth(multiTeamLabel)))))
		button(116, 198, 53, BAR.I18N("ui.scouter.comparison_teams", { default = "Teams" }), not window.comparePlayers)
		button(204, 286, 53, BAR.I18N("ui.scouter.comparison_players", { default = "Players" }), window.comparePlayers)
		if not window.comparePlayers then
			button(292, 446, 53, allTeams() and "All teams" or "Compare")
		end
		button(8, 224, 79, BAR.I18N("ui.scouter.comparison_left", { name = leftName, default = "Left: " .. leftName }), window.teamMenu == "left")
		button(230, 446, 79, BAR.I18N("ui.scouter.comparison_right", { name = rightName, default = "Right: " .. rightName }), window.teamMenu == "right")

		drawSideColor(a, left + 14 * rowScale, top - 90 * scale, 9 * rowScale)
		drawSideColor(b, left + 236 * rowScale, top - 90 * scale, 9 * rowScale)

		drawText.flush()
		shell.drawSliders(window, "teamArmy", window.controlsBottom + 12 * scale, 4)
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
	if overTeamMenu(x, y) then return BAR.I18N("ui.scouter.comparison_picker_hint", { default = "Choose a side for the comparison. Scroll for more options." }) end
	if overAdjust(x, y) then
		if math.abs(y - window.fadeY) <= 8 * window.toolbarScale then return "Team-army background opacity" end
		if math.abs(y - (window.controlsTop - 37 * window.toolbarScale)) <= 9 * window.toolbarScale then return BAR.I18N("ui.scouter.team_armies_vertical_hint", { default = "Switch between one column and two columns" }) end
		if y < window.controlsTop - 28 * window.toolbarScale then return "All teams: stacked shares. Compare: choose distinct left and right teams for tug-of-war bars." end
		if x >= window.left + 286 * window.toolbarScale then return BAR.I18N("ui.scouter.team_metrics", { default = "Team comparison bars" }) end
		if x >= window.left + 218 * window.toolbarScale then return BAR.I18N("ui.scouter.labels_hint", { default = "Show or hide army and metric labels" }) end
		if shell.overBold(window, x, y, 52, window.toolbarScale) then return "Switch regular/bold team-army fonts" end
		return "Team-army background opacity"
	end
	if y >= window.header and x >= window.adjustLeft and x <= window.adjustRight then return "Open/close team-army UI adjustments" end
	if y >= window.header then return "Drag to move team armies. Hide/Show keeps the header available." end
	if S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize team armies" end
	if not window.hidden and y >= window.bodyBottom then
		for index = 1, #domainOrder do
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
			for _, domain in ipairs(domainOrder) do widest = math.max(widest, drawText:GetTextWidth(domain)) end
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
		window.controlsTop, window.offset, window.scale, window.fontSize, window.vertical, window.showLabels, font)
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
		if shell.pressOpacity(window, x, y, 8) then return true end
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
			and math.abs(y - (window.controlsTop - 37 * scale)) <= 9 * scale then
			setVertical(not window.vertical)
		end
		if y < window.controlsTop - 28 * scale then
			layout()
			return true
		end
		if x >= window.left + 286 * window.toolbarScale and x <= window.left + 354 * window.toolbarScale then
			window.showMetrics = not window.showMetrics
			sample()
		elseif x >= window.left + 218 * window.toolbarScale and x <= window.left + 282 * window.toolbarScale then
			window.showLabels = not window.showLabels
		elseif shell.overBold(window, x, y, 52, window.toolbarScale) then window.bold = not window.bold
		end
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
		showMetrics = window.showMetrics, showLabels = window.showLabels, lossFrames = lossFrames, viewMode = window.viewMode, leftAlly = window.leftAlly, rightAlly = window.rightAlly,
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

local function playerPaneWidths(vertical)
	if vertical then return 180, 440 end
	return 600, 760
end

local function setPlayerVertical(enabled)
	local _, referenceWidth = playerPaneWidths(enabled)
	shell.setOrientation(panel, enabled, referenceWidth, 360)
	panel.unitScroll.offset, dirty = 0, true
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
	local minWidth, referenceWidth = playerPaneWidths(panel.vertical)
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
	local avoidanceHeight = panel.adjusting and 24 * toolbarScale + 98 * panel.adjustScale or 0
	if not shell.place(panel, width, height, panel.widthPixels, panel.heightPixels, visibleHeight, avoidanceHeight) then return false end
	panel.bottom = panel.top - panel.heightPixels
	panel.controlsTop = panel.header
	panel.controlsBottom = panel.header - 98 * panel.adjustScale
	shell.adjustBounds(panel, fade, panel.adjustScale)
	panel.fadeY = panel.controlsBottom + 34 * panel.adjustScale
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
			draw.Button(panel.left + 8 * scale, panel.controlsTop - 49 * scale, panel.left + 118 * scale, panel.controlsTop - 29 * scale)
			draw.Button(panel.left + 126 * scale, panel.controlsTop - 49 * scale, panel.left + 252 * scale, panel.controlsTop - 29 * scale)
			draw.Button(panel.left + 260 * scale, panel.controlsTop - 49 * scale, panel.left + 354 * scale, panel.controlsTop - 29 * scale)
		end
		label("Opacity", panel.left + 8 * scale, panel.fadeY - 4 * scale, 10)
		shell.drawBold(panel, draw, label, 80, scale)
		label(panel.showLabs and "Labs On" or "Labs Off", panel.left + 63 * scale, panel.controlsTop - 43 * scale, 10, "oc")
		label(panel.showUnits and "Total Units On" or "Total Units Off", panel.left + 189 * scale, panel.controlsTop - 43 * scale, 10, "oc")
		local nameLabel = BAR.I18N("ui.scouter.player_names_" .. panel.nameMode:lower(), { default = "Names: " .. panel.nameMode })
		label(nameLabel, panel.left + 307 * scale, panel.controlsTop - 43 * scale,
			math.min(10, 84 / math.max(1, font:GetTextWidth(nameLabel))), "oc")
		local toggleLeft, toggleY = panel.left + 274 * scale, panel.controlsTop - 17 * scale
		label(BAR.I18N("ui.scouter.team_armies_vertical", { default = "Vertical" }), toggleLeft, toggleY - 3 * scale, 10, "o")
		shell.drawOrientationToggle(draw, label, toggleLeft + 44 * scale, toggleY, scale, panel.vertical)
		shell.drawSliders(panel, "player", panel.controlsBottom + 12 * scale, 4, scale)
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

local function drawValueMarker(x, y, size, red, green, blue)
	if not red then return end
	gl.Texture(false)
	gl.Color(red, green, blue, 1)
	gl.Rect(x, y + size * 0.12, x + size * 0.46, y + size * 0.58)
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
					local combinedWidth = labelWidth + 0.75 + measuredWidth(value[2])
					local size = math.min(panel.fontSize, (width - 4 * scale) / (math.max(1, combinedWidth) * scale))
					local y = top - (15 + panel.fontSize - 11) * scale
					local markerX = start + labelWidth * size * scale
					text(value[1], start, y, size, "o", true)
					drawValueMarker(markerX, y, size * scale, r, g, b)
					text(value[2], markerX + 0.75 * size * scale, y, size, "o", true)
					start = start + width
				end
			elseif row.kind == "text" or row.kind == "lab" then
				local size = math.min(panel.fontSize, (columnWidth / scale - 30) / math.max(1, measuredWidth(row.text)))
				text(row.text, left, top - (15 + panel.fontSize - 11) * scale, size, "o", true)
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
				text(source, left, y, sourceSize, "o", true)
				text(count, countRight, y, valueSize, "or", true)
				text(output, outputRight, y, valueSize, "or", true)
				text(share, left + usable, y, valueSize, "or", true)
			elseif row.kind == "armyGraphic" then
				local chartRight = columnRight - 18 * scale
				local tooltip = S.drawArmyGraphic(data, left, top, chartRight, font, panel.fontSize, scale)
				addPlayerHit(left, rowBottom, chartRight, top, nil, tooltip)
			elseif row.kind == "focusList" then
				local size = panel.fontSize - 1
				local y = top - (size + 3) * scale
				local cellWidth = (columnRight - 18 * scale - left) / row.columns
				gl.Texture(false)
				for index, entry in ipairs(row.entries) do
					local cellLeft = left + (index - 1) * cellWidth
					local nameX = cellLeft + 5 * scale
					local durationRight = cellLeft + cellWidth - 4 * scale
					local durationWidth = measuredWidth(entry.duration) * size * scale
					local nameSize = math.min(size, (durationRight - durationWidth - nameX - 5 * scale - size * scale)
						/ (math.max(1, measuredWidth(entry.name)) * scale))
					local barRight = cellLeft + cellWidth - 2 * scale
					drawFocusFill(cellLeft, barRight, y - 3 * scale, top - scale, entry)
					drawValueMarker(durationRight - durationWidth - size * scale * 0.75, y, size * scale,
						entry.color[1], entry.color[2], entry.color[3])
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
				local nameSize = math.min(size, (durationRight - durationWidth - nameX - 6 * scale - size * scale) /
					(math.max(1, measuredWidth(row.name)) * scale))
				drawFocusFill(left, barRight, y - 3 * scale, top - scale, row)
				drawValueMarker(durationRight - durationWidth - size * scale * 0.75, y, size * scale,
					row.color[1], row.color[2], row.color[3])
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
		if shell.overBold(panel, x, y, 80, panel.adjustScale) then return "Switch between regular and bold player-panel fonts" end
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
		if shell.pressOpacity(panel, x, y, 8, adjustScale) then return true end
		if y <= panel.controlsTop - 29 * adjustScale and y >= panel.controlsTop - 49 * adjustScale then
			if x >= panel.left + 8 * adjustScale and x <= panel.left + 118 * adjustScale then panel.showLabs, dirty = not panel.showLabs, true
			elseif x >= panel.left + 126 * adjustScale and x <= panel.left + 252 * adjustScale then panel.showUnits, dirty = not panel.showUnits, true
			elseif x >= panel.left + 260 * adjustScale and x <= panel.left + 354 * adjustScale then
				panel.nameMode = panel.nameMode == "Full" and "Short" or panel.nameMode == "Short" and "Color" or "Full"
			end
			layout()
		elseif x >= panel.left + 318 * adjustScale and x <= panel.left + 354 * adjustScale
			and math.abs(y - (panel.controlsTop - 17 * adjustScale)) <= 9 * adjustScale then setPlayerVertical(not panel.vertical)
		elseif shell.overBold(panel, x, y, 80, adjustScale) then panel.bold, dirty = not panel.bold, true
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
			elseif hit.cell.option and WG.scouterUnitWindow then WG.scouterUnitWindow.PreviewUnitDef(hit.cell.def)
			elseif hit.cell.units then Spring.SelectUnitArray(hit.cell.units)
			elseif hit.cell.unit then Spring.SelectUnitArray({ hit.cell.unit }) end
		end
	end
	return true
end

function widget:MouseMove(x, y)
	if panel.resize then
		local minWidth, referenceWidth = playerPaneWidths(panel.vertical)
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
	local minWidth, referenceWidth = playerPaneWidths(panel.vertical)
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

	local powerColors = {
		geo = { 0.38, 0.94, 0.77, 1 },
		fusion = { 0.47, 0.77, 1, 1 },
		afus = { 1, 0.58, 0.85, 1 },
	}

	local function eventColor(event)
		local powerColor = event.kind == "power_milestone" and powerColors[event.milestone]
		if powerColor then font:SetTextColor(unpack(powerColor))
		elseif event.kind == "commander_died" then font:SetTextColor(0.95, 0.45, 0.40, 1)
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

	local function rebuildLines()
		local history = S.children.core:GetEventHistory()
		local scale = window.scale
		if window.wrapFont ~= font or window.wrapSize ~= fontSize then
			window.titleWidth = math.max(46, font:GetTextWidth("00:00") * (fontSize - 1) + 14)
		end
		local titleWidth = window.titleWidth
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

	S.attachWindowShell(widget, window, {
		key = "events", titleKey = "events", title = "Scouter Events",
		titleDrop = 17, adjustEdge = 2, adjustHeight = 74, fontSliderDrop = 62, opacityLabelDrop = 39,
		bodyBehindHeader = true, adjustBackground = true, collapseToHeader = true,
		scrollbar = true, offset = S.eventWindowOffset,
		fade = { left = 66, width = 80, drop = 35, knobHeight = 4 },
		resize = { minWidth = 260, minHeight = 120, width = 300, height = 220 },
		measure = function(width, height)
			local scale, w, h, size, toolbarScale = headerMetrics(width, height)
			fontSize = size
			return scale, w, h, toolbarScale, size
		end,
		getFont = function()
			font = WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
			return font
		end,
		drawContent = function(self)
			rebuildLines()
			S.cachedPaint(self.paintCache, "eventRows", window.paintRows, font, window.scale, window.lines,
				window.rows, window.offset, window.left, window.contentTop, window.titleWidth, fontSize)
		end,
	})

	function widget:MouseWheel(up)
		local x, y = Spring.GetMouseState()
		if window.hidden or not self:IsAbove(x, y) or not font then return false end
		rebuildLines()
		window.offset = math.max(0, math.min(window.offset + (up and 1 or -1), #window.lines - window.rows))
		return true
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

	local function speedPosition(index)
		local scale = window.scale
		return window.left + (8 + ((index - 1) % 5) * 65) * scale,
			window.contentTop - (29 + math.floor((index - 1) / 5) * 27) * scale
	end

	function window.paintPresets(button, left, right, body, scale)
		gl.Color(1, 1, 1, 1)
		for index = 1, #speeds do
			local x, y = speedPosition(index)
			button(x, y, x + 59 * scale, y + 23 * scale)
		end
		button(left + 8 * scale, body - 85 * scale, right - 8 * scale, body - 61 * scale)
	end

	local function drawLabels(font)
		local scale = window.scale
		local size = (S.manualFontSizes.replay or 12) * scale
		local wantedSpeed, _, paused = Spring.GetGameSpeed()
		for index, speed in ipairs(speeds) do
			local x, y = speedPosition(index)
			if speed == wantedSpeed then font:SetTextColor(0.5, 1, 0.5, 1)
			else font:SetTextColor(1, 1, 1, 1) end
			local width = math.max(1, font:GetTextWidth(labels[index]))
			font:Print(labels[index], x + 29.5 * scale, y + 7 * scale, math.min(size, 53 * scale / width), "oc")
		end
		font:SetTextColor(1, 1, 1, 1)
		local playback = Spring.GetGameFrame() <= 1 and label("replay_skip", "Skip")
			or (paused and label("replay_resume", "Resume") or label("replay_pause", "Pause"))
		local width = math.max(1, font:GetTextWidth(playback))
		font:Print(playback, window.left + 170 * scale, window.contentTop - 78 * scale, math.min(size, 306 * scale / width), "oc")
	end

	local function pressContent(x, y)
		local scale = window.scale
		for index, command in ipairs(commands) do
			local left, bottom = speedPosition(index)
			if x >= left and x <= left + 59 * scale and y >= bottom and y <= bottom + 23 * scale then
				Spring.SendCommands(command)
				return true
			end
		end
		if x >= window.left + 8 * scale and x <= window.right - 8 * scale
			and y >= window.contentTop - 85 * scale and y <= window.contentTop - 61 * scale then
			local _, _, paused = Spring.GetGameSpeed()
			Spring.SendCommands(Spring.GetGameFrame() <= 1 and "skip 1" or (paused and "pause 0" or "pause 1"))
		end
	end

	S.attachWindowShell(widget, window, {
		key = "replay", titleKey = "replay_controls", title = "Replay Controls",
		titleDrop = 16, titleWidth = 190, fitButtons = true,
		adjustEdge = 0, adjustHeight = 74, fontSliderDrop = 62, opacityLabelDrop = 39, resetPosition = true,
		fade = { left = 66, width = 80, drop = 35, knobHeight = 4, hitHeight = 8 },
		measure = function(width, height)
			local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 340, height / 190)
			local content = (window.hidden and 0 or 92) + (window.adjusting and 74 or 0)
			return scale, 340 * scale, (24 + content) * scale, scale, 12
		end,
		getFont = function()
			return WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf")
		end,
		drawControls = function(draw)
			local flow = WG.FlowUI
			S.cachedPaint(widget.paintCache, "replayPresets", window.paintPresets, draw.Button,
				window.left, window.right, window.contentTop, window.scale,
				flow.vsx, flow.vsy, flow.buttonPadding, flow.elementCorner, flow.opacity)
		end,
		drawLabels = drawLabels,
		pressContent = pressContent,
	})
end

S.factories.vote = function(widget)
	local shell, window = S.windowShell, {}
	local backend, minimapRevision

	local function placeVote(left, bottom, right, top, viewWidth, viewHeight)
		local width, height = right - left, top - bottom
		left = math.max(0, math.min(viewWidth - width, window.x and window.x * viewWidth or left))
		top = math.max(height, math.min(viewHeight, window.y and window.y * viewHeight or top))
		minimapRevision = S.minimap.revision
		return shell.avoidMinimap(left, top - height, left + width, top, viewWidth, viewHeight,
			nil, nil, window.allowMinimapOverlap)
	end

	local function getPosition()
		if not backend then return end
		if minimapRevision ~= S.minimap.revision then
			minimapRevision = S.minimap.revision
			backend.RefreshPlacement()
		end
		return backend.GetPosition()
	end

	local function connectBackend()
		local votes = WG.voteInterface
		if votes == backend then return end
		backend = nil
		if votes and votes.SetPlacementProvider and votes.GetPosition and votes.RefreshPlacement
			and votes.DrawAtExternalPlacement and votes.IsButton and votes.PressButton then
			backend = votes
			backend.SetPlacementProvider(placeVote)
		end
	end

	function widget:Initialize()
		WG.scouterVote = { GetPosition = getPosition }
		connectBackend()
	end

	widget.Update = connectBackend

	function widget:DrawScreen()
		local area = getPosition()
		if not area then return end
		S.recordWindow(self, unpack(area))
		backend.DrawAtExternalPlacement()
	end

	function widget:IsAbove(x, y)
		local area = getPosition()
		return area and x >= area[1] and x <= area[3] and y >= area[2] and y <= area[4]
	end

	function widget:MousePress(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return false end
		if backend.IsButton(x, y) then return backend.PressButton(x, y, button) end
		local area = backend.GetPosition()
		window.left, window.top = area[1], area[4]
		shell.beginDrag(window, x, y)
		return true
	end

	function widget:MouseMove(x, y)
		if window.dragX and getPosition() then
			local width, height = Spring.GetViewGeometry()
			window.x, window.y = shell.moveDrag(window, self, x, y, width, height)
			backend.RefreshPlacement()
		end
	end

	function widget:MouseRelease()
		shell.release(window)
	end

	function widget:GetConfigData()
		return { x = window.x, y = window.y }
	end

	function widget:SetConfigData(data)
		window.x, window.y = tonumber(data.x), tonumber(data.y)
		if backend then backend.RefreshPlacement() end
	end

	function widget:Shutdown()
		if backend and WG.voteInterface == backend then backend.SetPlacementProvider(nil) end
		backend = nil
		WG.scouterVote = nil
	end

	return widget
end

S.nativeWidgets = {
	gui_spectator_hud = "Spectator HUD",
	gui_ecostats = "Ecostats",
	gui_info = "Info",
	gui_top_bar = "Top Bar",
	gui_converter_usage = "Converter Usage",
	gui_clearmapmarks = "Clearmapmarks button",
	gui_advplayerslist = "AdvPlayersList", gui_advplayerslist_gameinfo = "AdvPlayersList Game Info",
	gui_advplayerslist_unittotals = "AdvPlayersList Unit Totals",
	gui_buildmenu = "Build menu", gui_gridmenu = "Grid menu", gui_ordermenu = "Order menu", gui_scouter = "Scouter",
}
S.componentOrder = { "core", "events", "vote", "teamArmy", "clock", "totals", "music", "rejoin", "camera", "clear", "info", "chat", "indicators", "player", "replay" }
if Spring.IsReplay() then
	S.nativeWidgets.gui_replaybuttons = "Replay buttons"
end
S.headerComponents = { clock = true, totals = true, camera = true, indicators = true, clear = true }
S.componentAPIs = { vote = "scouterVote", teamArmy = "scouterTeamArmy", core = "spectatorHUD", clock = "displayinfo", totals = "unittotals", music = "scouterMusicWindow", indicators = "scouterIndicators", player = "scouterPlayer" }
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
				height = 208.421036,
				nameMode = "Short",
				showTimestamps = false,
				transparency = 0.59254372,
				width = 437.894745,
				x = 0.44428152,
				y = 0.26902172,
			},
			core = {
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
				opacity = 0.33706456,
				width = 267.368469,
				x = 0.25548938,
				y = 0.27023101,
			},
			fontSizes = {
				chat = 14,
			},
			info = {
				height = 131.35965,
				width = 363.671112,
				x = 0.38801742,
				y = 1,
			},
			music = {
				height = 30.4386177,
				width = 239.460449,
				x = 0.83322036,
				y = 0.96619564,
			},
			player = {
				height = 433.026306,
				opacity = 0.40043864,
				orientationSizes = {},
				vertical = true,
				width = 243.671097,
				x = 0.83028769,
				y = 0.92690665,
			},
			teamArmy = {
				height = 100.936859,
				opacity = 0.17850879,
				orientationSizes = {},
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
				height = 177.855743,
				nameMode = "Full",
				showTimestamps = true,
				transparency = 0.59254372,
				width = 792.028564,
				x = 0.30813348,
				y = 1,
			},
			core = {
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
				opacity = 0.33706456,
				width = 268.048157,
				x = 0.86723369,
				y = 0.27131042,
			},
			fontSizes = {
				core = 15,
			},
			info = {
				height = 196.179352,
				width = 342.631592,
				x = 0.83029199,
				y = 0.93226039,
			},
			music = {
				height = 38.0116692,
				width = 342.631592,
				x = 0.83029199,
				y = 0.96671754,
			},
			player = {
				height = 699.999939,
				opacity = 0.40043864,
				orientationSizes = {
					horizontal = {
						height = 531.345032,
						width = 600,
					},
				},
				vertical = true,
				width = 342.631592,
				x = 0.83029199,
				y = 0.90585232,
			},
			teamArmy = {
				height = 121.473694,
				opacity = 0.17850879,
				orientationSizes = {
					horizontal = {
						height = 230.526321,
						width = 758.982544,
					},
				},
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
				height = 475.78952,
				nameMode = "Full",
				showTimestamps = true,
				transparency = 0.59254372,
				width = 746.754211,
				x = 0,
				y = 0.61388892,
			},
			core = {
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
			info = {
				height = 191.578934,
				width = 474.736847,
				x = 0.86889535,
				y = 0.93472224,
			},
			music = {
				height = 51.578949,
				width = 474.736847,
				x = 0.86889535,
				y = 0.96875,
			},
			player = {
				height = 454.736877,
				opacity = 0.40043864,
				orientationSizes = {
					vertical = {
						height = 892.631531,
						width = 545.391296,
					},
				},
				vertical = false,
				width = 1066.3158,
				x = 0,
				y = 0.30000001,
			},
			teamArmy = {
				height = 117.052612,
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

for _, preset in pairs(S.builtInLayouts) do
	local layout = preset.layout
	layout.hiddenWindows, layout.largeFonts = {}, false
	local common = {
		chat = { bold = true, hideBody = false },
		core = {
			bold = true, hidden = false, scaleMultiplier = 1, showFocus = true, showResources = true, showValues = true,
			rosterNameModes = { horizontal = "Full", vertical = "Full" },
		},
		events = { hidden = false },
		info = {
			bold = true, hidden = false, opacity = 0.60000002,
			nativeDisplay = { alwaysShow = false, displayMapPosition = false, showBuilderBuildlist = true },
		},
		music = { nativeDisplay = { showGUI = true } },
		player = { bold = true, hidden = false, nameMode = "Full", placementVersion = 1, showLabs = true, showUnits = true },
		teamArmy = { bold = true, hidden = false, layoutVersion = 2, showLabels = true, showMetrics = true },
	}
	for panel, defaults in pairs(common) do
		for key, value in pairs(defaults) do
			if layout[panel][key] == nil then layout[panel][key] = value end
		end
	end
end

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

function S.resolveLayout(preset, width, height, uiScale, snapshot)
	local defaults = S.builtInLayout(preset, width, height, uiScale)
	if not snapshot then return defaults end
	if not defaults then return snapshot end
	local resolved = S.layoutCopy(snapshot)
	for key in pairs(S.layoutFields) do
		if type(resolved[key]) ~= "table" then resolved[key] = defaults[key] end
	end
	return resolved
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
	teamArmy = { "showLabels", "showMetrics", "bold", "comparePlayers" },
	info = { "bold" },
	events = { "bold" },
	replay = { "bold" },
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
	if (key == "events" or key == "replay") and geometry.bold == nil then target.bold = true end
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
	local saved = snapshot
	snapshot = S.resolveLayout(preset, width, height, uiScale, snapshot)
	if not saved and snapshot then restoreFonts, restoreVisibility = true, true end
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
		snapshot = S.resolveLayout(preset, width, height, uiScale, snapshot)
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
			local music = S.children.music
			local stockDock = music and music.GetStockDock and music:GetStockDock()
			if stockDock then return stockDock end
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
		if S.phase == "active" then
			S.reloadRequested = true
		elseif S.saved.chat and S.restoreStockChatDisplay(S.saved.chat.stockDisplay) then
			S.saved.chat.stockDisplay = nil
		end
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

local control = { paint = {} }

local function controlRect()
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

function S.refreshControl()
	S.controlDirty = nil
	control.left = nil
	if not Spring.GetSpectatingState() then return end
	control.left, control.bottom, control.right, control.top = controlRect()
	control.enabled = Spring.GetConfigInt(S.enabledKey, 1) == 1
end

function S.overControl(x, y)
	return control.left and x >= control.left and x <= control.right and y >= control.bottom and y <= control.top
		and not Spring.IsGUIHidden() and not S.overMinimap(x, y)
end

local function paintControl(l, b, r, t, enabled, button)
	local w, h = r - l, t - b
	gl.Texture(false)
	gl.Color(0.12, 0.14, 0.16, 0.95)
	if button then button(l, b, r, t) else gl.Rect(l, b, r, t) end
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


function S.drawControl()
	if not control.left then return end
	local flow = WG.FlowUI
	local button = flow and flow.Draw and flow.Draw.Button
	S.cachedPaint(control.paint, "icon", paintControl, control.left, control.bottom, control.right, control.top,
		control.enabled, button, flow and flow.vsx, flow and flow.vsy, flow and flow.scale,
		flow and flow.buttonPadding, flow and flow.elementCorner, flow and flow.opacity)
end

function S.clearControlPaint()
	S.deletePaintCache(control.paint)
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
S.drawOrder = { "core", "music", "clear", "info", "chat", "player", "teamArmy", "events", "rejoin", "vote", "replay" }
S.mouseOrder = { "replay", "vote", "events", "teamArmy", "player", "chat", "indicators", "info", "camera", "clear", "music", "core" }
if Spring.IsReplay() then
	S.windowControls[#S.windowControls + 1] = { "replay", "replay_controls", "Replay Controls" }
end
S.wheelOrder = { "events", "teamArmy", "player", "info", "chat", "core" }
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

local function profilePanel(key)
	local panel = S.profile.panels[key]
	if not panel then
		panel = { draw = 0, draws = 0, hit = 0, hits = 0, rebuilds = 0 }
		S.profile.panels[key] = panel
	end
	return panel
end


local function profileCallin(key, name, callback, child, ...)
	local profile = S.profile
	local panel = profilePanel(key)
	local stats = panel[name]
	if not stats then
		stats = { total = 0, peak = 0, calls = 0, slow = 0 }
		panel[name] = stats
	end
	local start = Spring.GetTimer()
	callback(child, ...)
	local duration = Spring.DiffTimers(Spring.GetTimer(), start)
	stats.total = stats.total + duration
	stats.peak = math.max(stats.peak, duration)
	stats.calls = stats.calls + 1
	if duration >= 0.001 then
		local offset = Spring.DiffTimers(start, profile.start)
		stats.slow = stats.slow + 1
		stats.first = stats.first or offset
		stats.last = offset
	end
end

function S.forward(name, ...)
	if S.phase ~= "active" then return end
	local measure = S.profile and (name == "Update" or name == "GameFrame")
	for _, key in ipairs(S.componentOrder) do
		local child = S.children[key]
		local callback = child and not child.disabled and child[name]
		if callback then
			if measure then profileCallin(key, name, callback, child, ...)
			else callback(child, ...) end
		end
	end
end

function S.headerVisible(key)
	local hud = WG.spectatorHUD
	if not hud then return false end
	local section = key == "clock" and "gameinfo" or key == "totals" and "unittotals" or key == "clear" and "clearmapmarks" or key
	return hud.GetHeaderSlot and hud.GetHeaderSlot(section) ~= nil
end

function widget:Initialize()
	S.phase = "idle"
	S.controlDirty = true
	S.idleElapsed = 0
end

function widget:Shutdown()
	S.clearControlPaint()
	S.stopComponents()
end

local function finishProfile()
	local profile = S.profile
	local elapsed = math.max(0.001, Spring.DiffTimers(Spring.GetTimer(), profile.start))
	Spring.Echo(string.format("[Scouter profile] %.1fs, frame %d to %d, %.1f FPS average",
		elapsed, profile.frame, Spring.GetGameFrame(), profile.draws / elapsed))
	for _, key in ipairs(S.componentOrder) do
		local panel = profile.panels[key]
		if panel then
			Spring.Echo(string.format("[Scouter profile] %s draw %.2f ms/s (%d), hit %.2f ms/s (%d), cache rebuilds %d",
				key, panel.draw * 1000 / elapsed, panel.draws, panel.hit * 1000 / elapsed, panel.hits, panel.rebuilds))
			for _, name in ipairs({ "Update", "GameFrame" }) do
				local stats = panel[name]
				if stats then
					local cadence = stats.slow > 1 and string.format(", %.2fs average spacing", (stats.last - stats.first) / (stats.slow - 1)) or ""
					Spring.Echo(string.format("[Scouter profile] %s %s %.2f ms/s (%d), peak %.2f ms, %d calls >= 1 ms%s",
						key, name, stats.total * 1000 / elapsed, stats.calls, stats.peak * 1000, stats.slow, cadence))
				end
			end
		end
	end
	S.profile = nil
end

function widget:Update(dt)
	if S.reloadRequested then
		S.reloadRequested = nil
		S.phase = "reloading"
		Spring.SendCommands("luaui reload")
		return
	end
	if S.phase == "reloading" then return end
	if S.phase == "idle" then
		S.idleElapsed = S.idleElapsed + dt
		if S.controlDirty or S.idleElapsed >= 0.25 then
			S.idleElapsed = 0
			S.refreshControl()
			S.tickTakeover()
		end
		return
	end
	if S.profile and Spring.DiffTimers(Spring.GetTimer(), S.profile.start) >= 10 then finishProfile() end
	S.tickTakeover()
	if S.reloadRequested then return end
	if S.phase == "active" then S.updateResolution(dt) end
	S.applySelection()
	S.forward("Update", dt)
end

function widget:DrawScreen()
	if Spring.IsGUIHidden() then return end
	if S.phase ~= "active" then
		S.drawControl()
		return
	end
	if not S.minimapSampled then
		S.readMinimap()
		S.minimapSampled = not S.minimap.maximized
	end
	S.drawEpoch = S.drawEpoch + 1
	if S.minimap.maximized then return end
	if S.profile then S.profile.draws = S.profile.draws + 1 end
	if S.phase == "active" then
		for _, key in ipairs(S.drawOrder) do
			local child = S.visibleChild(key)
			if child and child.DrawScreen then
				child.paintCache = child.paintCache or {}
				S.paintOwner, S.paintIndex = child, 1
				if S.profile then
					local panel, start = profilePanel(key), Spring.GetTimer()
					S.profilePanel = panel
					child:DrawScreen()
					S.profilePanel = nil
					panel.draw, panel.draws = panel.draw + Spring.DiffTimers(Spring.GetTimer(), start), panel.draws + 1
				else
					child:DrawScreen()
				end
				S.paintOwner = nil
			end
		end
	end
	S.refreshControl()
	S.drawControl()
end

local function isAbovePanel(child, key, x, y, useDrawnBounds)
	local bounds = useDrawnBounds and child.snapBounds
	if bounds and bounds.hitBottom and bounds.epoch == S.drawEpoch
		and (x < bounds.left or x > bounds.right or y < bounds.hitBottom or y > bounds.top) then return false end
	if not S.profile then return child:IsAbove(x, y) end
	local panel, start = profilePanel(key), Spring.GetTimer()
	local hit = child:IsAbove(x, y)
	panel.hit, panel.hits = panel.hit + Spring.DiffTimers(Spring.GetTimer(), start), panel.hits + 1
	return hit
end

function S.windowAt(x, y, useDrawnBounds)
	if S.phase ~= "active" then return end
	for _, key in ipairs(S.mouseOrder) do
		local child = S.visibleChild(key)
		if child and child.IsAbove and isAbovePanel(child, key, x, y, useDrawnBounds) then return child, key end
	end
end

function widget:IsAbove(x, y)
	if S.overControl(x, y) then return true end
	if S.phase ~= "active" or S.overMinimap(x, y) then return false end
	return S.windowAt(x, y, true) ~= nil
end

function widget:GetTooltip(x, y)
	if S.overControl(x, y) then return BAR.I18N("ui.scouter.menu_hint", { default = "Enable Scouter or restore the original BAR interface." }) end
	if S.phase ~= "active" or S.overMinimap(x, y) then return "" end
	local child, key = S.windowAt(x, y)
	if key and S.overFontSlider(key, x, y) then
		return BAR.I18N("ui.scouter.font_slider_hint", { default = "Drag to set the font size. Right-click to restore automatic scaling." })
	end
	return child and child.GetTooltip and child:GetTooltip(x, y) or ""
end

function widget:MousePress(x, y, button)
	if button == 1 and S.overControl(x, y) then S.controlPressed = true; return true end
	if S.phase ~= "active" or S.overMinimap(x, y) then return false end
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
	if S.phase ~= "active" or S.overMinimap(Spring.GetMouseState()) then return false end
	for _, key in ipairs(S.wheelOrder) do
		local child = S.visibleChild(key)
		if child and child.MouseWheel and child:MouseWheel(up, ...) then return true end
	end
	return false
end

function widget:TextCommand(command)
	if command == "scouterprofile" and S.phase == "active" then
		S.profile = { start = Spring.GetTimer(), frame = Spring.GetGameFrame(), panels = {}, draws = 0 }
		Spring.Echo("[Scouter profile] Sampling for 10 seconds")
		return true
	end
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

function widget:MapDrawCmd(...)
	S.forward("MapDrawCmd", ...)
	return S.phase == "active" and WG.clearmapmarks and WG.clearmapmarks.continuous
end

function widget:ViewResize(...)
	S.controlDirty = true
	S.minimapSampled = false
	return S.forward("ViewResize", ...)
end

for _, name in ipairs({ "LanguageChanged", "PlayerChanged", "TeamDied", "GameFrame", "GameStart", "GameOver", "GameProgress",
	"SettingChanged", "SelectionChanged", "UnitCreated", "UnitDestroyed", "UnitDamaged", "UnitFinished", "UnitGiven", "UnitTaken",
	"UnitFromFactory", "UnitEnteredLos", "UnitLeftLos", "AddConsoleLine", "RecvLuaMsg", "PlayerAdded", "FontsChanged", "ApmEvent" }) do
	widget[name] = function(_, ...) return S.forward(name, ...) end
end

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

function S.toolbarScale(scale, _fontSize, _baseSize, width, controlsWidth)
	return math.min(scale * 0.8, width / controlsWidth)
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
	return (nominalSize + 1) * math.min(1.2, reference / toolbarScale)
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
		S.windowShell.adjustTextSize() * scale, "o")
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

function S.windowShell.adjustTextSize()
	return 12
end

function S.openPanelInfo(topic)
	local help = S.children and S.children.help
	if not help or not help.Open then return false end
	help:Open(topic)
	return true
end

function S.windowShell.infoBounds(window, scale)
	scale = scale or window.toolbarScale
	local left = window.left + (window.infoLeft or 8) * scale
	local center = window.controlsTop - (window.infoDrop or 61) * scale
	return left, center - 10 * scale, left + 80 * scale, center + 10 * scale
end

function S.windowShell.drawInfoButton(window, draw, label, scale)
	scale = scale or window.toolbarScale
	local left, bottom, right, top = S.windowShell.infoBounds(window, scale)
	if draw and draw.Button then draw.Button(left, bottom, right, top) end
	label("Info", (left + right) / 2, top - 14 * scale, S.windowShell.adjustTextSize(), "oc")
end

function S.windowShell.overInfoButton(window, x, y, scale)
	local left, bottom, right, top = S.windowShell.infoBounds(window, scale)
	return x >= left and x <= right and y >= bottom and y <= top
end

function S.windowShell.pressInfoButton(window, topic, x, y, scale)
	if not S.windowShell.overInfoButton(window, x, y, scale) then return false end
	if not S.openPanelInfo(topic) then return false end
	window.adjusting = false
	S.windowShell.release(window)
	return true
end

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
	local left = window.left + (window.boldLeft or 162) * scale
	local center = window.controlsTop - (window.boldDrop or 61) * scale
	return left, center - 11 * scale, left + width * scale, center + 11 * scale
end

function S.windowShell.drawBold(window, draw, label, width, scale)
	local left, bottom, right, top = boldBounds(window, width, scale)
	if draw and draw.Button then draw.Button(left, bottom, right, top) end
	label(window.bold and "Bold On" or "Bold Off", (left + right) / 2, top - 15 * scale, S.windowShell.adjustTextSize(), "oc")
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
	local buttonSize = S.headerTextSize(scale, 10) * scale
	if options.drawTitle then
		options.drawTitle(font, window.left + 8 * scale, y, scale)
	else
		local title = options.titleKey and BAR.I18N("ui.scouter." .. options.titleKey, { default = options.title }) or options.title
		local titleWidth = options.titleWidth and options.titleWidth * scale or window.right - window.left - 146 * scale
		local titleSize = options.titleKey and math.min(S.headerTextSize(scale, 12) * scale, titleWidth / math.max(1, font:GetTextWidth(title)))
			or S.headerTextSize(scale, 12) * scale
		font:Print(title, window.left + 8 * scale, y, titleSize, "o")
	end
	paintShellButton(font, options.titleKey and BAR.I18N("ui.scouter.adjust_ui", { default = "Adjust UI" }) or "Adjust UI",
		window.right - 39 * scale, buttonY, buttonSize, options.fitButtons and 68 * scale)
	if window.adjusting and options.opacityLabelDrop then
		local opacityLabel = BAR.I18N("ui.scouter.opacity", { default = "Opacity" })
		local size = S.windowShell.adjustTextSize()
		font:Print(opacityLabel, window.left + 8 * scale, window.header - options.opacityLabelDrop * scale, size * scale, "o")
	end
	local visibility = options.close and "Close" or (window.hidden and "Show" or "Hide")
	if options.titleKey and not options.close then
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

	function widget:GetTooltip(x, y)
		if window.adjusting and options.infoTopic ~= false and S.windowShell.overInfoButton(window, x, y) then
			return "Open this panel's explanations and calculations."
		end
		return ""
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
			local function label(value, x, y, size, align)
				font:Begin()
				font:SetTextColor(1, 1, 1, 1)
				font:SetOutlineColor(0, 0, 0, 1)
				font:Print(value, x, y, size * scale, align)
				font:End()
			end
			S.windowShell.drawBold(window, draw, label, 80, scale)
			if options.infoTopic ~= false then S.windowShell.drawInfoButton(window, draw, label, scale) end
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
			if options.close and x >= window.right - 134 * window.toolbarScale and x <= window.right - 86 * window.toolbarScale then
				options.close()
				return true
			end
			S.windowShell.pressHeader(window, x, y, options.adjustEdge)
		elseif window.adjusting and y >= window.contentTop then
			if options.infoTopic ~= false and S.windowShell.pressInfoButton(window, options.infoTopic or options.key, x, y) then return true end
			if S.windowShell.overBold(window, x, y, 80, window.toolbarScale) then
				window.bold = not window.bold
			else
				S.windowShell.pressOpacity(window, x, y, fade.hitHeight or 8)
			end
		elseif not window.hidden then
			if resize and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
				S.windowShell.beginResize(window, x, y)
			elseif options.scrollbar and S.pressContentScrollbar(window, x, y) then
				return true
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



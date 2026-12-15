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
	local cameraRight = right - 220 * toolbarScale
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
	headerSlots.clearmapmarks = { clearTop, right - 216 * toolbarScale, clearTop - 22 * toolbarScale, right - 194 * toolbarScale, toolbarScale }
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
	local readoutBreakpoint = 1004 + (S.tidalOutput and S.tidalReadoutWidth or 0)
	local readoutsNeedRow = vertical or math.max(panelWidth, extraWidth) < readoutBreakpoint * toolbarFactor
	headerExtra = 2 * toolbarFactor + (readoutsNeedRow and (vertical and 28 or 22) * toolbarFactor or 0)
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

	if rowLayout.showSpectators then
		local specs = rowLayout.spectators
		specs.visibleRows = math.max(1, math.floor((listTop - bottom - 8 * scale) / (rowLayout.height * scale)))
		specs.columns = vertical and 1 or math.max(1, math.min(#groups, math.floor((right - left) / (math.max(180, fontSize * 16) * scale))))
		specs.columnWidth = (right - left - 16 * scale) / specs.columns
		specs.columnRows = math.ceil(#specs.list / specs.columns)
		specs.maximum = math.max(0, specs.columnRows - specs.visibleRows)
		specs.offset = math.max(0, math.min(specs.offset, specs.maximum))
		S.setContentScrollbar(specs, false, left, bottom, right, listTop, scale, specs.visibleRows, rowLayout.hidden and 0 or specs.maximum)
	end

	rowLayout.toolbarScale = toolbarFactor * scale
	rowLayout.toolbarBottom = top - (22 + controlsHeight) * scale
	rosterWindow.left, rosterWindow.bottom, rosterWindow.right, rosterWindow.top = left, bottom, right, top
	rosterWindow.header, rosterWindow.toolbarScale = rowLayout.toolbarBottom, rowLayout.toolbarScale
	layoutHeaderSlots()
	toggleLeft, transparencyY = left + 114 * rowLayout.toolbarScale, rowLayout.toolbarBottom - 13 * rowLayout.toolbarScale
	verticalY = rowLayout.toolbarBottom - 61 * rowLayout.toolbarScale
	boldY = verticalY - 22 * rowLayout.toolbarScale
	rowLayout.layoutButtonLeft = left + math.min((right - left) / 2, 180 * rowLayout.toolbarScale) + 8 * rowLayout.toolbarScale
	rowLayout.layoutButtonRight = math.min(right - 4 * rowLayout.toolbarScale, rowLayout.layoutButtonLeft + 128 * rowLayout.toolbarScale)
	rowLayout.resetButtonRight, rowLayout.saveButtonLeft = rowLayout.layoutButtonRight, left + 8 * rowLayout.toolbarScale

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
		or cache.showSpectators ~= rowLayout.showSpectators or cache.spectators ~= rowLayout.spectators.list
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
		cache.showSpectators, cache.spectators = rowLayout.showSpectators, rowLayout.spectators.list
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
	printControlText("Opacity", left + 8 * toolbarScale, y - 3 * toolbarScale, shell.adjustTextSize())
	printControlText(math.floor(opacity * 100 + 0.5) .. "%", sliderRight + 8 * toolbarScale, y - 3 * toolbarScale, shell.adjustTextSize())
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
	printControlText(label, left + 8 * toolbarScale + offset, y - 3 * toolbarScale, shell.adjustTextSize())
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
	local size = shell.adjustTextSize()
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
		local y = rowLayout.toolbarBottom - 221 * toolbarScale
		local first = left + 8 * toolbarScale
		local width = math.min(104 * toolbarScale, (right - first - 8 * toolbarScale) / 3)
		button(BAR.I18N("ui.scouter.layout_windows", { default = "Windows" }), y, first, first + width - 4 * toolbarScale, "windows")
		button(BAR.I18N("ui.scouter.layout_export", { default = "Export Layouts" }), y, first + width, first + width * 2 - 4 * toolbarScale, "export")
		button(BAR.I18N("ui.scouter.layout_import", { default = "Import Layouts" }), y, first + width * 2, first + width * 3 - 4 * toolbarScale, "import")
		button("Info", rowLayout.toolbarBottom - 245 * toolbarScale, first, first + width - 4 * toolbarScale, "info")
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


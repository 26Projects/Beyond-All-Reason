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

function rowLayout.spectatorAt(x, y)
	local specs = rowLayout.spectators
	local row = math.floor((top - (rowLayout.baseline + controlsHeight) * scale + (fontSize + 2) * scale - y) / (rowLayout.height * scale))
	local column = math.floor((x - left - 8 * scale) / specs.columnWidth)
	if column >= 0 and column < specs.columns and row >= 0 and row < specs.visibleRows
		and specs.offset + row < specs.columnRows then
		return specs.list[column * specs.columnRows + specs.offset + row + 1]
	end
end

function rowLayout.drawSpectators()
	local specs = rowLayout.spectators
	specs.nameBounds = {}
	color(0.95, 0.95, 0.95, 1)
	printText("Spectators (" .. #specs.list .. ")", left + 8 * scale,
		top - (rowLayout.headerBaseline + controlsHeight) * scale, 10)
	if #specs.list == 0 then
		printText("No spectators connected", left + 8 * scale, top - (rowLayout.baseline + controlsHeight) * scale, 11)
	end
	for column = 0, specs.columns - 1 do
		for row = 1, specs.visibleRows do
			local player = specs.list[column * specs.columnRows + specs.offset + row]
			if not player then break end
			if specs.offset + row <= specs.columnRows then
				local ratingWidth = math.max(26, measureText(player.skill) * (fontSize - 1) + 8) * scale
				local measured = math.max(1, measureText(player.name))
				local size = math.min(fontSize, (specs.columnWidth - ratingWidth - 32 * scale) / (scale * measured))
				local nameX = left + 8 * scale + column * specs.columnWidth
				local nameY = top - (rowLayout.baseline + controlsHeight + (row - 1) * rowLayout.height) * scale
				specs.nameBounds[player.id] = { left = nameX, right = nameX + measured * size * scale, y = nameY }
				color(0.95, 0.95, 0.95, 1)
				printText(player.name, nameX, nameY, size - fontSize + 11)
				color(player.inferred and 190 / 255 or 0.87, player.inferred and 140 / 255 or 0.87, player.inferred and 140 / 255 or 0.87, 1)
				printText(player.skill, left + (column + 1) * specs.columnWidth - 4 * scale,
					top - (rowLayout.baseline + controlsHeight + (row - 1) * rowLayout.height) * scale, 10, "or")
			end
		end
	end
end

function rowLayout.drawSpectatorOverlay()
	local camera = WG.lockcamera
	local watched = camera and camera.GetPlayerID and camera.GetPlayerID()
	local bounds = rowLayout.spectators.nameBounds
	local name = watched and bounds and bounds[watched]
	if not name then return end
	color(1, 1, 1, 0.75)
	gl.Rect(name.left - 3 * scale, name.y - 3 * scale, name.right + 3 * scale, name.y - 2 * scale)
	color(1, 1, 1, 1)
	gl.Texture(":lc:LuaUI/Images/advplayerslist/camera.dds")
	gl.TexRect(name.right + 4 * scale, name.y - 2 * scale, name.right + 16 * scale, name.y + 10 * scale)
	gl.Texture(false)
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
		shell.drawHeaderButton(rosterWindow, draw, 188, 140, headerButtonFallback, 20)
		color(rowLayout.showSpectators and 1 or 0.95, rowLayout.showSpectators and 0.85 or 0.95, rowLayout.showSpectators and 0.4 or 0.95, 1)
		printControlText("Specs", right - 164 * toolbarScale, top - 15 * toolbarScale, S.headerTextSize(toolbarScale, 10), "oc")
		if S.drawToolbarReadouts then S.drawToolbarReadouts(rowLayout.hidden) end


		if not rowLayout.hidden then
		if rowLayout.showSpectators then
			local specs = rowLayout.spectators
			S.cachedPaint(specs.paint, "list", rowLayout.drawSpectators, specs.list, specs.offset, specs.visibleRows,
				left, right, top, scale, controlsHeight, fontSize, font, specs.columns, specs.columnRows)
			rowLayout.drawSpectatorOverlay()
			S.drawContentScrollbar(specs)
		else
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
					rowLayout.toolbarBottom - 173 * toolbarScale, rowLayout.layoutButtonLeft, rowLayout.resetButtonRight)
				local saved = S.layoutDefaultSavedUntil and os.clock() < S.layoutDefaultSavedUntil
				local saveLabel = saved and BAR.I18N("ui.scouter.layout_default_saved", { default = "Saved" })
					or BAR.I18N("ui.scouter.save_layout_default", { default = "Save as Default" })
				drawLayoutButton(saveLabel, rowLayout.toolbarBottom - 197 * toolbarScale, rowLayout.saveButtonLeft, rowLayout.layoutButtonRight)
				drawToggle("Vertical", vertical, verticalY, 1)
				local nameLabel = BAR.I18N("ui.scouter.player_names_" .. rowLayout.nameMode:lower(), { default = "Names: " .. rowLayout.nameMode })
				drawLayoutButton(nameLabel, rowLayout.toolbarBottom - 173 * toolbarScale, left + 8 * toolbarScale, left + 138 * toolbarScale)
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
				S.drawFontSlider("core", left, rowLayout.toolbarBottom - 37 * toolbarScale, toolbarScale, fontSize)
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
	if not rowLayout.showSpectators and not rowLayout.hidden and overHorizontalBar(x, y) then return "Drag or scroll sideways to view more teams" end

	if not rowLayout.hidden and not overAdjust(x, y) and S.cornerDirection(x, y, left, bottom, right, scale) then return "Drag to resize Scouter" end
	if rowLayout.overSpecs(x, y) then return rowLayout.showSpectators and "Show player lists" or "Show connected spectators" end
	if y > top - 22 * toolbarScale and x >= right - 134 * toolbarScale and x <= right - 86 * toolbarScale then return rowLayout.hidden and "Show Scouter player lists" or "Hide Scouter player lists" end
	if y > top - 22 * toolbarScale and x >= right - 76 * toolbarScale and x <= right - 2 * toolbarScale then
		return adjusting and "Close UI adjustments" or "Open opacity and layout controls"
	end
	if toggleHit(x, y, verticalY, 1) then
		return "Vertical stacks the teams in one list. Turn it off to view teams side by side."
	end
	if adjusting and math.abs(y - (rowLayout.toolbarBottom - 173 * toolbarScale)) <= 9 * toolbarScale and x >= left + 8 * toolbarScale and x <= left + 138 * toolbarScale then
		return BAR.I18N("ui.scouter.player_names_hint", { default = "Cycle between full names, short names, and team-color squares." })
	end
	if adjusting and math.abs(y - (rowLayout.toolbarBottom - 173 * toolbarScale)) <= 9 * toolbarScale then
		if x >= rowLayout.layoutButtonLeft and x <= rowLayout.resetButtonRight then
			return BAR.I18N("ui.scouter.reset_layout_hint", { default = "Restore the default layout for this resolution." })
		end
	elseif adjusting and math.abs(y - (rowLayout.toolbarBottom - 197 * toolbarScale)) <= 9 * toolbarScale then
		if x >= rowLayout.saveButtonLeft and x <= rowLayout.layoutButtonRight then
			return BAR.I18N("ui.scouter.save_layout_default_hint", { default = "Save this window arrangement as the default for this resolution." })
		end
	end
	if overOpacitySlider(x, y) then
		return "Background opacity. At 0%, the toolbar stays visible."
	end

	if toggleHit(x, y, boldY, 1) then return "Switch between regular and bold Scouter fonts" end
	if overAdjust(x, y) then return "Spectator UI adjustments" end
	if rowLayout.showSpectators then
		if rowLayout.hidden then return "Scouter spectator list" end
		local player = rowLayout.spectatorAt(x, y)
		return player and (player.name .. " — OS " .. player.skill .. "\nClick to follow their camera. Alt-click: picture-in-picture; Ctrl-click: ignore.")
			or "Connected spectators. Scroll to browse; click Specs to return to player lists."
	end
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
				elseif hit.action == "info" then
					if S.openPanelInfo("core") then adjusting = false; layout() end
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
	elseif adjusting and math.abs(y - (rowLayout.toolbarBottom - 173 * toolbarScale)) <= 9 * toolbarScale and x >= left + 8 * toolbarScale and x <= left + 138 * toolbarScale then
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
		rowLayout.paintDirty = true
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
	elseif adjusting and math.abs(y - (rowLayout.toolbarBottom - 173 * toolbarScale)) <= 9 * toolbarScale and x >= rowLayout.layoutButtonLeft and x <= rowLayout.resetButtonRight then
		S.resetResolutionLayout()
	elseif adjusting and math.abs(y - (rowLayout.toolbarBottom - 197 * toolbarScale)) <= 9 * toolbarScale and x >= rowLayout.saveButtonLeft and x <= rowLayout.layoutButtonRight then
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
	if rowLayout.overSpecs(x, y) then rowLayout.toggleSpectators(); return true end
	if rowLayout.showSpectators and not rowLayout.hidden and not overAdjust(x, y)
		and S.pressContentScrollbar(rowLayout.spectators, x, y) then return true end
	if not rowLayout.showSpectators and not rowLayout.hidden and not overAdjust(x, y) and overHorizontalBar(x, y) then
		local bar = rowLayout.scroll
		bar.grab = x >= bar.thumbLeft and x <= bar.thumbLeft + bar.thumbWidth and x - bar.thumbLeft or bar.thumbWidth / 2
		dragHorizontalBar(x); layout(); return true
	end

	if not rowLayout.showSpectators and not rowLayout.hidden and not overAdjust(x, y) and rowLayout.pager and S.pressContentScrollbar(rowLayout.pager, x, y) then
		page = rowLayout.pager.offset + 1; layout(); return true
	end
	if not rowLayout.hidden and not overAdjust(x, y) and S.cornerDirection(x, y, left, bottom, right, scale) then
		local key = vertical and "vertical" or "horizontal"
		shell.beginResize(rosterWindow, x, y, windowHeights[key] or (top - bottom) / scale, scale)
		anchorX, anchorY = rosterWindow.x, rosterWindow.y
		return true
	end

	if rowLayout.showSpectators and not rowLayout.hidden and not overAdjust(x, y) then
		local player = rowLayout.spectatorAt(x, y)
		if player then S.selectPlayer(player.id); return true end
	end

	local music = not vertical and headerSlots.music
	if music and WG.music and (not WG.music.GetShowGui or WG.music.GetShowGui())
		and x >= music[2] and x <= music[4] and y >= music[3] and y <= music[1] then return false end
	if not rowLayout.showSpectators and not rowLayout.hidden and not overAdjust(x, y) and inPlayerArea(x) and Spring.GetSpectatingState() and WG.advplayerlist_api and WG.advplayerlist_api.SelectPlayer then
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
	if rowLayout.showSpectators and S.dragContentScrollbar(rowLayout.spectators, x, y, true) then return
	elseif rowLayout.scroll.grab then dragHorizontalBar(x); layout()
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
	S.dragContentScrollbar(rowLayout.spectators, 0, 0, false)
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
	if rowLayout.showSpectators then
		local specs = rowLayout.spectators
		specs.offset = math.max(0, math.min(specs.maximum or 0, specs.offset + (up and -1 or 1)))
		return true
	end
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


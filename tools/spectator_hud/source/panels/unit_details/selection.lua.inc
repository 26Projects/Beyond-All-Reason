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


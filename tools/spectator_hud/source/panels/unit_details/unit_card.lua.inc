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


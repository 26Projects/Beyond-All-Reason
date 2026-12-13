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


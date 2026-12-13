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

local font, font2, lockPlayerID, prevLockPlayerID, toggleButton, toggleButton2, toggleButton3, scheduledSpecFullView, desiredLosmode
local RectRound, elementCorner, bgpadding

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

	-- Throttle position updates.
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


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
	WG.chat = nil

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

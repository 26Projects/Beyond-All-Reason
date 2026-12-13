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


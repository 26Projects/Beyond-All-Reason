function widget:UnitTaken(unitID, _, oldTeamID, newTeamID)
	local oldAllyTeamID = select(6, spGetTeamInfo(oldTeamID))
	local newAllyTeamID = select(6, spGetTeamInfo(newTeamID))

	local allyTeamShare = (oldAllyTeamID == __spectator_chat_myAllyTeamID and newAllyTeamID == __spectator_chat_myAllyTeamID)
	local selfShare = (oldTeamID == newTeamID) -- may happen if took other player

	local _, _, _, captureProgress, _ = Spring.GetUnitHealth(unitID)
	local captured = (captureProgress == 1)
	if (not mySpec and not allyTeamShare) or selfShare or captured then
		return
	end

	-- units shared by the Share Unit command (luarules/gadgets/cmd_share_unit.lua) aren't announced
	-- when used as part of a factory rally. Otherwise, it would spam the chat.
	if Spring.GetUnitRulesParam(unitID, "isRallyShare") then
		return
	end

	if not __spectator_chat_lastUnitShare then
		__spectator_chat_lastUnitShare = {}
	end

	-- I think it's possible for multiple teams to share in the same frame?
	local key = oldTeamID .. "to" .. newTeamID

	if not __spectator_chat_lastUnitShare[key] then
		__spectator_chat_lastUnitShare[key] = {
			oldTeamID = oldTeamID,
			newTeamID = newTeamID,
			unitIDs = {},
			frame = spGetGameFrame(),
		}
	end
	__spectator_chat_lastUnitShare[key].unitIDs[#__spectator_chat_lastUnitShare[key].unitIDs + 1] = unitID
	__spectator_chat_lastUnitShare[key].frame = spGetGameFrame()
end

local uiSec = 0
function widget:GameFrame(gameFrame)
	addLastUnitShareMessage(gameFrame)
end

-- After game over the engine stops watching the connection, and chat sent over a closed one just vanishes.
-- The server sends each player's info every 2 seconds, also while paused: silence means it is gone.
function state.watchServerLink(dt)
	local traffic = Spring.GetPlayerTraffic(Spring.GetMyPlayerID())
	if traffic ~= state.serverTraffic then
		state.serverTraffic, state.serverSilence = traffic, 0
	else
		state.serverSilence = state.serverSilence + dt
	end
	local gone = traffic > 0 and state.serverSilence > 6
	if gone ~= state.serverGone then
		state.serverGone = gone
		__spectator_chat_updateTextInputDlist = true
	end
end

function widget:Update(dt)
	state.pruneScouterHistory()
	if gameOver and not Spring.IsReplay() then
		state.watchServerLink(dt)
	end

	-- The key's release can go to a text owner or RmlUi instead of reaching this widget.
	if state.mapDrawActive and not state.isMapDrawKeyPressed() then
		state.stopMapDraw()
	end

	if inputMode == "label" and state.mapmarkTriggerDown then
		if state.areMapmarkTriggerKeysPressed() == false then
			state.finishMapmarkTriggerWait()
		end
	elseif inputMode == "label" and state.mapmarkTextInputPending then
		state.mapmarkTextInputPending = false
		inputText = ""
		__spectator_chat_inputTextPosition = 0
		inputSelectionStart = nil
		if state.mapmarkHistoryDraftIndex ~= nil then
			inputHistory[state.mapmarkHistoryDraftIndex] = ""
		end
		Spring.SDLStartTextInput()
		__spectator_chat_updateTextInputDlist = true
	end

	cursorBlinkTimer = cursorBlinkTimer + dt
	if cursorBlinkTimer > cursorBlinkDuration then
		cursorBlinkTimer = 0
	end

	uiSec = uiSec + dt
	if uiSec > 1 then
		uiSec = 0

		-- the top bar can change its bottom after the chat placed itself under it (a top bar laid
		-- out later, or one taking over from another): follow it
		local area = WG.topbar and WG.topbar.GetPosition and WG.topbar.GetPosition()
		local moved = area and (not __spectator_chat_topbarArea or area[1] ~= __spectator_chat_topbarArea[1] or area[2] ~= __spectator_chat_topbarArea[2])
		if moved and widget.ViewResize then
			widget:ViewResize(vsx, vsy)
		end

		-- restore pregame reconnection messages
		--if prevOrgLines and Spring.GetGameRulesParam("GameID") then
		--	if prevGameID == Spring.GetGameRulesParam("GameID") then
		--		orgLines = prevOrgLines
		--	end
		--	prevOrgLines = nil
		--	prevGameID = nil
		--
		--	chatLines = {}
		--	consoleLines = {}
		--	for orgLineID, params in ipairs(orgLines) do
		--		processAddConsoleLine(params[1], params[2], orgLineID)
		--	end
		--	setCurrentChatLine(#chatLines)
		--end

		-- detect team colors changes
		local changedPlayers = {}
		local teams = Spring.GetTeamList()
		for i = 1, #teams do
			local r, g, b = spGetTeamColor(teams[i])
			if teamColorKeys[teams[i]] ~= r .. "_" .. g .. "_" .. b then
				teamColorKeys[teams[i]] = r .. "_" .. g .. "_" .. b
				for _, playerID in ipairs(Spring.GetPlayerList(teams[i])) do
					local name = spGetPlayerInfo(playerID, false)
					name = (
						(WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)
					) or name
					changedPlayers[name] = true
				end
			end
		end
		if WG.ignoredAccounts then
			-- unhide chats from players that used to be ignored
			for accountID_or_name, _ in pairs(ignoredAccounts) do
				if not WG.ignoredAccounts[accountID_or_name] then
					for i = 1, #chatLines do
						if chatLines[i].playerName == accountID_or_name then
							chatLines[i].ignore = nil
							state.uiDirty = true
						end
					end
				end
			end
			-- hide chats from players that are now ignored
			for accountID_or_name, _ in pairs(WG.ignoredAccounts) do
				if not ignoredAccounts[accountID_or_name] then
					for i = 1, #chatLines do
						if chatLines[i].playerName == accountID_or_name and not chatLines[i].shareToMe then
							chatLines[i].ignore = true
							state.uiDirty = true
						end
					end
				end
			end
			ignoredAccounts = table.copy(WG.ignoredAccounts)
		end

		-- add settings option commands
		if not __spectator_chat_addedOptionsList and WG.options and WG.options.getOptionsList then
			local optionsList = WG.options.getOptionsList()
			if optionsList and #optionsList > 0 then
				__spectator_chat_addedOptionsList = true
				for i, option in ipairs(optionsList) do
					autocompleteCommands[#autocompleteCommands + 1] = "option " .. option
				end
			end
		end
	end

	local x, y, _ = spGetMouseState()

	if __spectator_chat_topbarArea then
		scrollingPosY = floor(
			__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
		) / vsy
	end

	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
	if WG.topbar and WG.topbar.showingQuit() then
		historyMode = false
		setCurrentChatLine(#chatLines)
	elseif math_isInRect(x, y, activationArea[1], activationArea[2], activationArea[3], activationArea[4]) then
		local alt, ctrl, meta, shift = Spring.GetModKeyState()
		local _, actCmdID, _, _ = spGetActiveCommand()
		if showHistoryWhenCtrlShift and ctrl and shift and not actCmdID then
			if
				math_isInRect(
					x,
					y,
					__spectator_chat_consoleActivationArea[1],
					__spectator_chat_consoleActivationArea[2],
					__spectator_chat_consoleActivationArea[3],
					__spectator_chat_consoleActivationArea[4]
				)
			then
				historyMode = "console"
			else
				historyMode = "chat"
			end
			maxLinesScroll = maxLinesScrollFull
		end
	elseif
		historyMode
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[2]
		)
	then
		-- do nothing
	else
		if not showHistoryWhenChatInput or not showTextInput then
			historyMode = false
			setCurrentChatLine(#chatLines)
		end
	end
end


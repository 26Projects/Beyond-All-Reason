local function runAutocompleteSet(wordsSet, searchStr, multi, lower)
	autocompleteWords = {}
	local charCount = slen(searchStr)
	for i, word in ipairs(wordsSet) do
		if
			slen(word) > charCount
			and (
				searchStr == ssub(word, 1, charCount)
				or (lower and searchStr:lower() == ssub(word:lower(), 1, charCount))
			)
		then
			autocompleteWords[#autocompleteWords + 1] = word
			if not autocompleteText then
				autocompleteText = ssub(word, charCount + 1)
				if not multi then
					return true
				end
			end
		end
	end
	return autocompleteText ~= nil
end

local loadedAutocompleteCommands = false
__spectator_chat_autocomplete = function(text, fresh)
	if inputMode == "label" then
		autocompleteText = nil
		state.autocompleteInfoText = nil
		state.autocompleteDisplayPrefix = nil
		autocompleteWords = {}
		return
	end

	if not loadedAutocompleteCommands then
		loadedAutocompleteCommands = true
	end
	refreshWidgetAutocompleteCommands()

	autocompleteText = nil
	state.autocompleteInfoText = nil
	state.autocompleteDisplayPrefix = nil
	if fresh then
		autocompleteWords = {}
	end
	if text == "" then
		return
	end
	local letters = ""
	local isCmd = ssub(text, 1, 1) == "/"
	local trailingSpace = ssub(text, -1) == " "
	local rawWords = {}
	local words = {}
	for word in (ssub(text, isCmd and 2 or 1)):gmatch("%S+") do
		rawWords[#rawWords + 1] = word
		words[#words + 1] = word
		letters = word
	end
	if isCmd and rawWords[1] == "set" and ((trailingSpace and #rawWords >= 2) or #rawWords > 2) then
		autocompleteWords = {}
		prevAutocompleteLetters = nil
	end
	if isCmd then
		if rawWords[1] == "luarules" and not state.gadgetAutocompleteRequestSent then
			local hasGadgetActions = false
			for _ in pairs(autocompleteCommandSources.synced) do
				hasGadgetActions = true
				break
			end
			if not hasGadgetActions then
				for _ in pairs(autocompleteCommandSources.unsynced) do
					hasGadgetActions = true
					break
				end
			end
			if not hasGadgetActions then
				state.gadgetAutocompleteRequestSent = true
				requestGadgetAutocompleteCommands()
			end
		end
	end
	local givecatLetters = getGivecatAutocompletePrefix(text)
	-- if there are still suggestions then try to continue before starting fresh with a new word
	if ssub(inputText, #text) == " " then
		letters = letters .. " "
		if autocompleteWords[1] then
			prevAutocompleteLetters = letters
		end
	else
		if prevAutocompleteLetters and autocompleteWords[1] then
			letters = prevAutocompleteLetters .. letters
			if isCmd then
				words = { [1] = letters }
			end
		else
			prevAutocompleteLetters = nil
		end
	end

	-- find autocompleteWords
	local usedCachedAutocompleteSet = false
	if givecatLetters ~= nil then
		state.autocompleteDisplayPrefix = givecatLetters
		runAutocompleteSet(autocompleteGivecatFilters, givecatLetters, allowMultiAutocomplete, true)
		if not autocompleteWords[1] and rawWords[1] == "luarules" and rawWords[2] == "givecat" and #rawWords == 3 then
			runAutocompleteSet(autocompleteUnitCodename, givecatLetters, allowMultiAutocomplete, true)
		end
	elseif autocompleteWords[2] then
		state.autocompleteDisplayPrefix = letters
		usedCachedAutocompleteSet = runAutocompleteSet(autocompleteWords, letters, allowMultiAutocomplete, true)
	else
		usedCachedAutocompleteSet = false
	end

	if not usedCachedAutocompleteSet and givecatLetters == nil then
		if #letters >= 2 then
			state.autocompleteDisplayPrefix = letters
			runAutocompleteSet(autocompletePlayernames, letters)
		end
		if not autocompleteWords[1] then
			local commandNode
			local commandAutocompleteSet
			if isCmd then
				local cmdTree = autocompleteGivecatFilters.cmdTree
				local typedFromLuarulesNode = rawWords[1] == "luarules" and rawWords[2] ~= nil
				if type(cmdTree) == "table" then
					if typedFromLuarulesNode then
						local luarulesNode = cmdTree.luarules
						if type(luarulesNode) == "table" then
							commandNode = luarulesNode[rawWords[2]]
						end
					elseif rawWords[1] then
						commandNode = cmdTree[rawWords[1]]
					end
				end
				if
					rawWords[1] == "set"
					and ((trailingSpace and #rawWords == 1) or (not trailingSpace and #rawWords == 2))
				then
					commandAutocompleteSet = autocompleteGivecatFilters.configParams
				end

				if type(commandNode) == "table" or commandAutocompleteSet then
					local paramNode = commandNode
					local paramStart = typedFromLuarulesNode and 3 or 2
					if not commandAutocompleteSet then
						local paramEnd = trailingSpace and #rawWords or (#rawWords - 1)
						for i = paramStart, paramEnd do
							if type(paramNode) ~= "table" then
								break
							end
							local token = rawWords[i]
							if not token or token == "" then
								break
							end
							local nextNode = paramNode[token]
							if nextNode == nil and ssub(token, 1, 2) == "no" and #token > 2 then
								nextNode = paramNode[ssub(token, 3)]
							end
							if nextNode == nil then
								break
							end
							paramNode = nextNode
						end
					end

					if not commandAutocompleteSet and rawWords[1] ~= "set" and type(paramNode) == "table" then
						local children = {}
						for key, value in pairs(paramNode) do
							if key ~= "_description" and (type(value) == "string" or type(value) == "table") then
								children[#children + 1] = key
							end
						end
						if #children > 0 then
							table.sort(children)
							commandAutocompleteSet = children
						end
					end
					local paramLetters = trailingSpace and "" or letters
					if commandAutocompleteSet and (trailingSpace or paramLetters ~= "") then
						state.autocompleteDisplayPrefix = paramLetters
						runAutocompleteSet(commandAutocompleteSet, paramLetters, allowMultiAutocomplete, true)
					end
				end
			end

			if isCmd then
				if
					not autocompleteWords[1]
					and words[1] == "luarules"
					and (#words == 1 or (#words == 2 and not trailingSpace))
				then
					local luarulesSearch = trailingSpace and "luarules " or "luarules"
					if #words == 2 and not trailingSpace then
						luarulesSearch = "luarules " .. words[2]
					end
					state.autocompleteDisplayPrefix = luarulesSearch
					runAutocompleteSet(autocompleteCommands, luarulesSearch, allowMultiAutocomplete)
				elseif not autocompleteWords[1] and #words <= 1 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteCommands, letters, allowMultiAutocomplete)
				elseif
					not autocompleteWords[1]
					and (
						rawWords[1] == "give"
						or (rawWords[1] == "luarules" and autocompleteGivecatFilters.unitCodenameCommands[rawWords[2]])
					)
				then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteUnitCodename, letters, allowMultiAutocomplete)
				end
			else
				if ssub(letters, 1, 1) == ":" and #letters >= 2 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(emojiAutocompleteAliases, letters, allowMultiAutocomplete)
				elseif #letters >= 2 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteUnitNames, letters, allowMultiAutocomplete, true)
				end
			end
		end
	end

	-- if prev autocomplete words didn't result in suggestions, redo it freshly
	if prevAutocompleteLetters and not autocompleteWords[1] and ssub(inputText, #text) ~= " " then
		prevAutocompleteLetters = nil
		__spectator_chat_autocomplete(text, true)
	elseif isCmd and not autocompleteWords[2] then
		local commandName
		local hasExactTypedCommand = false
		local typedFromLuarules = false
		if rawWords[1] then
			if rawWords[1] == "luarules" and rawWords[2] then
				commandName = rawWords[2]
				typedFromLuarules = true
				local exactLuarules = "luarules " .. commandName
				for i = 1, #autocompleteCommands do
					if autocompleteCommands[i] == exactLuarules then
						hasExactTypedCommand = true
						break
					end
				end
			else
				commandName = rawWords[1]
				for i = 1, #autocompleteCommands do
					if autocompleteCommands[i] == commandName then
						hasExactTypedCommand = true
						break
					end
				end
			end
		end

		if not hasExactTypedCommand and autocompleteWords[1] then
			if ssub(autocompleteWords[1], 1, 9) == "luarules " then
				commandName = ssub(autocompleteWords[1], 10)
				typedFromLuarules = true
			else
				commandName = autocompleteWords[1]:match("^(%S+)")
			end
		end

		if commandName then
			local cmdTree = autocompleteGivecatFilters.cmdTree
			local node
			if type(cmdTree) == "table" then
				if typedFromLuarules then
					local luarulesNode = cmdTree.luarules
					if type(luarulesNode) == "table" then
						node = luarulesNode[commandName]
					end
				else
					node = cmdTree[commandName]
				end
			end
			if type(node) == "string" then
				state.autocompleteInfoText = node
			elseif type(node) == "table" then
				if type(node._description) == "string" then
					state.autocompleteInfoText = node._description
				end
				local paramStart = typedFromLuarules and 3 or 2
				for i = paramStart, #rawWords do
					local token = rawWords[i]
					if not token or token == "" then
						break
					end
					local nextNode = node[token]
					if nextNode == nil and commandName == "set" then
						for key, value in pairs(node) do
							if type(key) == "string" and key:lower() == token:lower() then
								nextNode = value
								break
							end
						end
					end
					if nextNode == nil and ssub(token, 1, 2) == "no" and #token > 2 then
						nextNode = node[ssub(token, 3)]
					end
					if nextNode == nil then
						break
					end
					if type(nextNode) == "string" then
						state.autocompleteInfoText = nextNode
						break
					elseif type(nextNode) == "table" then
						if type(nextNode._description) == "string" then
							state.autocompleteInfoText = nextNode._description
						end
						node = nextNode
					else
						break
					end
				end
			end

			if not state.autocompleteInfoText then
				local isGadgetChatAction = autocompleteCommandSources.synced[commandName]
					or autocompleteCommandSources.unsynced[commandName]
				if typedFromLuarules and isGadgetChatAction then
					local rulesDescriptionKey = "cmd.luarules." .. commandName .. "._description"
					local rulesDescriptionValue = BAR.I18N(rulesDescriptionKey)
					if type(rulesDescriptionValue) == "string" and rulesDescriptionValue ~= rulesDescriptionKey then
						state.autocompleteInfoText = rulesDescriptionValue
					else
						local rulesKey = "cmd.luarules." .. commandName
						local rulesValue = BAR.I18N(rulesKey)
						if type(rulesValue) == "string" and rulesValue ~= rulesKey then
							state.autocompleteInfoText = rulesValue
						end
					end
				else
					local cmdDescriptionKey = "cmd." .. commandName .. "._description"
					local cmdDescriptionValue = BAR.I18N(cmdDescriptionKey)
					if type(cmdDescriptionValue) == "string" and cmdDescriptionValue ~= cmdDescriptionKey then
						state.autocompleteInfoText = cmdDescriptionValue
					else
						local cmdKey = "cmd." .. commandName
						local cmdValue = BAR.I18N(cmdKey)
						if type(cmdValue) == "string" and cmdValue ~= cmdKey then
							state.autocompleteInfoText = cmdValue
						end
					end
				end
			end
		end
	end
end

function state.insertInputTextAtCursor(text)
	if not text or text == "" then
		return
	end
	if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
		local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
		local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
		inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
		__spectator_chat_inputTextPosition = selStart
		inputSelectionStart = nil
	end
	local replaceCharCount = __spectator_chat_inputTextInsertActive and 1 or 0
	if __spectator_chat_inputTextInsertActive then
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
			.. text
			.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1 + replaceCharCount)
	else
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition) .. text .. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
	end
	__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(text)
	if string.len(inputText) > maxTextInputChars then
		inputText = string.sub(inputText, 1, maxTextInputChars)
		if __spectator_chat_inputTextPosition > maxTextInputChars then
			__spectator_chat_inputTextPosition = maxTextInputChars
		end
	end
	inputHistory[#inputHistory] = inputText
	cursorBlinkTimer = 0
	__spectator_chat_autocomplete(inputText)
	__spectator_chat_updateTextInputDlist = true
	if WG.limitidlefps and WG.limitidlefps.update then
		WG.limitidlefps.update()
	end
end

function widget:TextInput(char) -- if it isn't working: chobby probably hijacked it
	if handleTextInput and not __spectator_chat_chobbyInterface and not Spring.IsGUIHidden() and showTextInput then
		if
			inputMode == "label"
			and (state.mapmarkTriggerDown or state.mapmarkTextInputPending or state.mapmarkAwaitingFreshKeyPress)
		then
			return true
		end
		state.insertInputTextAtCursor(char)
		return true
	end
end

function widget:cycleInputMode(reverse)
	local inputModeOrder = mySpec and { "", "s:" } or { "", "s:", "a:" }
	local modeIndex = table.getKeyOf(inputModeOrder, inputMode) or 1
	local direction = reverse and -1 or 1

	inputMode = inputModeOrder[(modeIndex - 1 + direction) % #inputModeOrder + 1]

	__spectator_chat_updateTextInputDlist = true
end

function widget:KeyRelease(key, mods, label, unicode, scanCode)
	-- Since we grab the keyboard, we need to specify a KeyRelease to make sure other release actions can be triggered
	if
		inputMode == "label"
		and state.mapmarkTriggerDown
		and (
			not state.mapmarkTriggerIdentityCaptured
			or key == state.mapmarkTriggerKey
			or (scanCode and scanCode == state.mapmarkTriggerScanCode)
		)
	then
		state.finishMapmarkTriggerWait()
		return true
	end
	if state.mapDrawActive and (key == state.mapDrawKey or (scanCode and scanCode == state.mapDrawScanCode)) then
		state.stopMapDraw()
		return true
	end
	return false
end

function widget:KeyPress(key, mods, isRepeat, label, unicode, scanCode, actions)
	if Spring.IsGUIHidden() or not handleTextInput then
		return
	end
	if
		inputMode == "label"
		and state.mapmarkAwaitingFreshKeyPress
		and not state.mapmarkTriggerDown
		and not state.mapmarkTextInputPending
		and not isRepeat
	then
		state.mapmarkAwaitingFreshKeyPress = false
	end

	local alt, ctrl, _, shift = Spring.GetModKeyState()

	if key == 13 or key == 271 then -- RETURN / keypad enter
		if showTextInput then
			if inputMode == "label" then
				local badWord = findBadWords(inputText)
				if badWord ~= nil and inputText ~= lastMessage then
					alertBadWords(badWord)
					lastMessage = inputText
					inputText = ""
				end
				if state.mapmarkWorldX and state.mapmarkWorldY and state.mapmarkWorldZ then
					Spring.MarkerAddPoint(
						state.mapmarkWorldX,
						state.mapmarkWorldY,
						state.mapmarkWorldZ,
						inputText,
						false
					)
				end
				cancelChatInput()
			elseif ctrl or alt or shift then
				-- switch mode
				if ctrl then
					inputMode = ""
				elseif alt and not mySpec then
					inputMode = (inputMode == "a:" and "" or "a:")
				else
					inputMode = (inputMode == "s:" and "" or "s:")
				end
			else
				-- send chat/cmd
				if inputText ~= "" then
					local executedInput = inputText
					if ssub(inputText, 1, 1) == "/" then
						local command = ssub(inputText, 2)
						if command == "lr" then
							command = "luaui reload"
						elseif command:lower():find("^take%f[%W]") then
							command = "luarules take2" .. ssub(command, 5)
						else
							local configKey, commandSuffix = command:match("^[sS][eE][tT]%s+(%S+)(.*)$")
							if configKey then
								for _, configParam in ipairs(autocompleteGivecatFilters.configParams) do
									if configParam:lower() == configKey:lower() then
										command = "set " .. configParam .. commandSuffix
										break
									end
								end
							end
						end
						commitInputHistory(executedInput)
						cancelChatInput()
						Spring.SendCommands(command)
					else
						local badWord = findBadWords(inputText)
						if badWord ~= nil and inputText ~= lastMessage then
							alertBadWords(badWord)
						else
							if inputMode == "a:" then
								Spring.SendAllyChat(inputText)
							elseif inputMode == "s:" then
								Spring.SendSpectatorChat(inputText)
							else
								Spring.SendPublicChat(inputText)
							end
							if state.serverGone then
								addChatLine(
									Spring.GetGameFrame(),
									LineTypes.System,
									"Connection",
									"\255\255\000\000" .. BAR.I18N("ui.chat.noConnection.prefix"),
									BAR.I18N("ui.chat.noConnection.message")
								)
							end
						end
						lastMessage = inputText
						commitInputHistory(executedInput)
						cancelChatInput()
					end
				else
					ensureInputHistoryDraft()
					cancelChatInput()
				end
			end
		else
			cancelChatInput()
			showTextInput = true
			if showHistoryWhenChatInput then
				historyMode = "chat"
				maxLinesScroll = maxLinesScrollChatInput
			end
			if not widget._handler:OwnText() then showTextInput = false; return false end; state.scouterOwnsText = true -- non handler = true: widget._handler:OwnText()
			ensureInputHistoryDraft()
			if ctrl then
				inputMode = ""
			elseif alt then
				inputMode = mySpec and "s:" or "a:"
			elseif shift then
				inputMode = "s:"
			elseif inputMode == nil then
				-- First time opening chat - default to allies/spectators
				inputMode = mySpec and "s:" or "a:"
			end
			-- again just to be safe, had report locking could still happen
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end

		__spectator_chat_updateTextInputDlist = true
		return true
	end

	-- history view: PGUP/PGDN page through it, HOME/END jump to its oldest/newest line
	-- (while typing HOME/END move the text cursor, so there it takes CTRL + HOME/END)
	if historyMode then
		local page = key == 280 or key == 281
		if page or ((key == 278 or key == 279) and (ctrl or not showTextInput)) then
			state.scrollHistory(key == 280 or key == 278, page and maxLinesScroll or math.huge)
			return true
		end
	end

	if not showTextInput then
		return false
	end

	if ctrl and key == 118 then -- CTRL + V
		-- Delete selection if any
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
			__spectator_chat_inputTextPosition = selStart
			inputSelectionStart = nil
		end
		local clipboardText = Spring.GetClipboard()
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
			.. clipboardText
			.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
		__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(clipboardText)
		if string.len(inputText) > maxTextInputChars then
			inputText = string.sub(inputText, 1, maxTextInputChars)
			if __spectator_chat_inputTextPosition > maxTextInputChars then
				__spectator_chat_inputTextPosition = maxTextInputChars
			end
		end
		inputHistory[#inputHistory] = inputText
		cursorBlinkTimer = 0
		__spectator_chat_autocomplete(inputText, true)
	elseif ctrl and key == 99 then -- CTRL + C
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selectedText = utf8.sub(inputText, selStart + 1, selEnd)
			Spring.SetClipboard(selectedText)
		end
	elseif ctrl and key == 120 then -- CTRL + X
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selectedText = utf8.sub(inputText, selStart + 1, selEnd)
			Spring.SetClipboard(selectedText)
			inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
			__spectator_chat_inputTextPosition = selStart
			inputSelectionStart = nil
			inputHistory[#inputHistory] = inputText
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		end
	elseif ctrl and key == 97 then -- CTRL + A
		inputSelectionStart = 0
		__spectator_chat_inputTextPosition = utf8.len(inputText)
		cursorBlinkTimer = 0
	elseif ctrl and key == 276 then -- CTRL + LEFT (word jump)
		if shift then
			if not inputSelectionStart then
				inputSelectionStart = __spectator_chat_inputTextPosition
			end
		else
			inputSelectionStart = nil
		end
		-- Move to previous word boundary
		local pos = __spectator_chat_inputTextPosition
		-- Skip any spaces before current position
		while pos > 0 and utf8.sub(inputText, pos, pos):match("%s") do
			pos = pos - 1
		end
		-- Skip the word
		while pos > 0 and not utf8.sub(inputText, pos, pos):match("%s") do
			pos = pos - 1
		end
		__spectator_chat_inputTextPosition = pos
		cursorBlinkTimer = 0
	elseif ctrl and key == 275 then -- CTRL + RIGHT (word jump)
		if shift then
			if not inputSelectionStart then
				inputSelectionStart = __spectator_chat_inputTextPosition
			end
		else
			inputSelectionStart = nil
		end
		-- Move to next word boundary
		local textLen = utf8.len(inputText)
		local pos = __spectator_chat_inputTextPosition
		-- Skip the current word
		while pos < textLen and not utf8.sub(inputText, pos + 1, pos + 1):match("%s") do
			pos = pos + 1
		end
		-- Skip any spaces after the word
		while pos < textLen and utf8.sub(inputText, pos + 1, pos + 1):match("%s") do
			pos = pos + 1
		end
		__spectator_chat_inputTextPosition = pos
		cursorBlinkTimer = 0
	elseif not alt and not ctrl then
		if key == 27 then -- ESC
			cancelChatInput()
		elseif key == 8 then -- BACKSPACE
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				-- Delete selection
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
				__spectator_chat_inputTextPosition = selStart
				inputSelectionStart = nil
				inputHistory[#inputHistory] = inputText
				prevAutocompleteLetters = nil
			elseif __spectator_chat_inputTextPosition > 0 then
				local deleteLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, true)
				if deleteLen > 0 then
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition - deleteLen)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
					__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - deleteLen
				else
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition - 1)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
					__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - 1
				end
				inputHistory[#inputHistory] = inputText
				prevAutocompleteLetters = nil
			end
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 127 then -- DELETE
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				-- Delete selection
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
				__spectator_chat_inputTextPosition = selStart
				inputSelectionStart = nil
				inputHistory[#inputHistory] = inputText
			elseif __spectator_chat_inputTextPosition < utf8.len(inputText) then
				local deleteLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, false)
				if deleteLen > 0 then
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + deleteLen + 1)
				else
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition) .. utf8.sub(inputText, __spectator_chat_inputTextPosition + 2)
				end
				inputHistory[#inputHistory] = inputText
			end
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 277 then -- INSERT
			__spectator_chat_inputTextInsertActive = not __spectator_chat_inputTextInsertActive
		elseif key == 276 then -- LEFT
			if shift then
				-- Start or extend selection
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				-- Clear selection
				inputSelectionStart = nil
			end
			local jumpLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, true)
			if jumpLen > 0 then
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - jumpLen
			else
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - 1
			end
			if __spectator_chat_inputTextPosition < 0 then
				__spectator_chat_inputTextPosition = 0
			end
			cursorBlinkTimer = 0
		elseif key == 275 then -- RIGHT
			if shift then
				-- Start or extend selection
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				-- Clear selection
				inputSelectionStart = nil
			end
			local jumpLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, false)
			if jumpLen > 0 then
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + jumpLen
			else
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + 1
			end
			if __spectator_chat_inputTextPosition > utf8.len(inputText) then
				__spectator_chat_inputTextPosition = utf8.len(inputText)
			end
			cursorBlinkTimer = 0
		elseif key == 278 or key == 280 then -- HOME / PGUP
			if shift then
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				inputSelectionStart = nil
			end
			__spectator_chat_inputTextPosition = 0
			cursorBlinkTimer = 0
		elseif key == 279 or key == 281 then -- END / PGDN
			if shift then
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				inputSelectionStart = nil
			end
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
		elseif key == 273 and inputMode ~= "label" then -- UP
			inputSelectionStart = nil
			__spectator_chat_inputHistoryCurrent = __spectator_chat_inputHistoryCurrent - 1
			if __spectator_chat_inputHistoryCurrent < 1 then
				__spectator_chat_inputHistoryCurrent = 1
			end
			if inputHistory[__spectator_chat_inputHistoryCurrent] then
				inputText = inputHistory[__spectator_chat_inputHistoryCurrent]
			end
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
			prevAutocompleteLetters = nil
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 274 and inputMode ~= "label" then -- DOWN
			inputSelectionStart = nil
			__spectator_chat_inputHistoryCurrent = __spectator_chat_inputHistoryCurrent + 1
			if __spectator_chat_inputHistoryCurrent >= #inputHistory then
				__spectator_chat_inputHistoryCurrent = #inputHistory
			end
			inputText = inputHistory[__spectator_chat_inputHistoryCurrent]
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
			prevAutocompleteLetters = nil
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 9 and inputMode ~= "label" then -- TAB
			inputSelectionStart = nil
			if inputText == "" and not isRepeat then
				self:cycleInputMode(shift)
			elseif autocompleteText and autocompleteWords[1] then
				inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
					.. autocompleteText
					.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(autocompleteText)
				inputHistory[#inputHistory] = inputText
				autocompleteText = nil
				autocompleteWords = {}
			end
		else
			-- regular chars/keys handled in widget:TextInput
		end
	end

	__spectator_chat_updateTextInputDlist = true
	return true
end

function widget:MousePress(x, y, button)
	if state.mapDrawActive then
		local worldX, worldY, worldZ = state.getMapmarkWorldPosition(x, y)
		if worldX and worldY and worldZ then
			local now = clock()
			if button == 1 then
				if now - state.mapDrawLastLeftClickTime < 0.3 then
					local triggerKey = state.mapDrawKey
					local triggerScanCode = state.mapDrawScanCode
					state.stopMapDraw()
					state.startMapmarkInput(worldX, worldY, worldZ, triggerKey, triggerScanCode, true)
					return true
				end
				state.mapDrawLastLeftClickTime = now
				state.mapDrawLastX = worldX
				state.mapDrawLastZ = worldZ
				state.mapDrawLastTime = now
			elseif button == 2 then
				Spring.MarkerAddPoint(worldX, worldY, worldZ, "", false)
			elseif button == 3 then
				Spring.MarkerErasePosition(worldX, worldY, worldZ)
				state.mapDrawLastTime = now
			end
		end
		return true
	end

	if button ~= 1 or not handleTextInput or not showTextInput or Spring.IsGUIHidden() then
		return false
	end
	if state.hasActiveCommand() then
		return false
	end
	state.emojiPickerPressFromButton = false

	if
		state.emojiPickerOpen
		and state.emojiPickerRect
		and math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)
	then
		local localX = x - state.emojiPickerRect[1] - state.emojiPickerPadding
		local localY = state.emojiPickerRect[4] - y - state.emojiPickerPadding
		local stride = state.emojiPickerItemSize + state.emojiPickerPadding
		local col = math.floor(localX / stride)
		local row = math.floor(localY / stride)
		if
			col >= 0
			and col < state.emojiPickerColumns
			and row >= 0
			and (localX % stride) < state.emojiPickerItemSize
			and (localY % stride) < state.emojiPickerItemSize
		then
			local index = (row * state.emojiPickerColumns) + col + 1
			local alias = emojiAutocompleteAliases[index]
			if alias then
				state.insertInputTextAtCursor(alias)
				state.closeEmojiPicker()
				return true
			end
		end
	end

	if
		inputButton
		and state.emojiButtonRect
		and math_isInRect(
			x,
			y,
			state.emojiButtonRect[1],
			state.emojiButtonRect[2],
			state.emojiButtonRect[3],
			state.emojiButtonRect[4]
		)
	then
		state.emojiPickerOpenBeforePress = state.emojiPickerOpen
		state.emojiPickerOpen = true
		state.emojiPickerPressFromButton = true
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	if state.emojiPickerOpen then
		state.closeEmojiPicker()
		__spectator_chat_updateTextInputDlist = true
	end

	if
		inputMode ~= "label"
		and inputButton
		and state.inputButtonRect
		and math_isInRect(
			x,
			y,
			state.inputButtonRect[1],
			state.inputButtonRect[2],
			state.inputButtonRect[3],
			state.inputButtonRect[4]
		)
	then
		self:cycleInputMode()
		return true
	end

	return false
end

function widget:MouseMove(x, y, dx, dy, button)
	if not state.mapDrawActive or (button ~= 1 and button ~= 3) then
		return
	end

	local now = clock()
	if now - state.mapDrawLastTime >= 0.05 then
		local worldX, worldY, worldZ = state.getMapmarkWorldPosition(x, y)
		if worldX and worldY and worldZ then
			if button == 1 and state.mapDrawLastX and state.mapDrawLastZ then
				local lastY = Spring.GetGroundHeight(state.mapDrawLastX, state.mapDrawLastZ) + 5
				Spring.MarkerAddLine(worldX, worldY, worldZ, state.mapDrawLastX, lastY, state.mapDrawLastZ, false)
				state.mapDrawLastX = worldX
				state.mapDrawLastZ = worldZ
			elseif button == 3 then
				Spring.MarkerErasePosition(worldX, worldY, worldZ)
			end
			state.mapDrawLastTime = now
		end
	end
	return true
end

function widget:MouseRelease(x, y, button)
	if state.mapDrawActive and (button == 1 or button == 2 or button == 3) then
		state.mapDrawLastX = nil
		state.mapDrawLastZ = nil
		return true
	end

	if button ~= 1 or not handleTextInput or not showTextInput or Spring.IsGUIHidden() then
		return false
	end

	if not state.emojiPickerPressFromButton then
		return false
	end

	state.emojiPickerPressFromButton = false

	local hoveredEmojiIndex = state.getEmojiPickerHoverRect(x, y)
	if hoveredEmojiIndex then
		local alias = emojiAutocompleteAliases[hoveredEmojiIndex]
		if alias then
			state.insertInputTextAtCursor(alias)
		end
		state.closeEmojiPicker()
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	local releasedOnEmojiButton = inputButton
		and state.emojiButtonRect
		and math_isInRect(
			x,
			y,
			state.emojiButtonRect[1],
			state.emojiButtonRect[2],
			state.emojiButtonRect[3],
			state.emojiButtonRect[4]
		)
	local releasedInsidePicker = state.emojiPickerRect
		and math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)

	if releasedOnEmojiButton and not state.emojiPickerOpenBeforePress then
		state.emojiPickerOpenBeforePress = false
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	if releasedInsidePicker then
		state.emojiPickerOpenBeforePress = false
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	state.closeEmojiPicker()
	__spectator_chat_updateTextInputDlist = true
	return true
end

-- scrolls the history view by scrollAmount lines (math.huge: to its oldest/newest line)
function state.scrollHistory(up, scrollAmount)
	if historyMode == "chat" then
		local scrollCount = 0
		local i = currentChatLine
		while i > 0 and i <= #chatLines do
			i = i + (up and -1 or 1)
			if chatLines[i] and not chatLines[i].ignore then
				currentChatLine = i
				scrollCount = scrollCount + 1
				if scrollCount == scrollAmount then
					break
				end
			end
		end
		if currentChatLine < maxLinesScroll then
			currentChatLine = maxLinesScroll
		end
	else
		if up then
			currentConsoleLine = currentConsoleLine - scrollAmount
			if currentConsoleLine < maxLinesScroll then
				currentConsoleLine = maxLinesScroll
				if currentConsoleLine > #consoleLines then
					currentConsoleLine = #consoleLines
				end
			end
		else
			currentConsoleLine = currentConsoleLine + scrollAmount
			if currentConsoleLine > #consoleLines then
				currentConsoleLine = #consoleLines
			end
			currentChatLine = currentChatLine + scrollAmount
			if currentChatLine > #chatLines then
				currentChatLine = #chatLines
			end
		end
	end
end

function widget:MouseWheel(up, value)
	if historyMode and not Spring.IsGUIHidden() then
		local alt, ctrl, meta, shift = Spring.GetModKeyState()
		state.scrollHistory(up, shift and maxLinesScroll or (ctrl and 3 or 1))
		return true
	else
		return false
	end
end

function widget:WorldTooltip(ttType, data1, data2, data3)
	local x, y, _ = spGetMouseState()
	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
	if
		#chatLines > 0
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[4]
		)
	then
		return i18nStrings.scroll
	end
end

function widget:MapDrawCmd(playerID, cmdType, x, y, z, a, b, c)
	-- an ignored player's point is dropped and prints no "added point" line to pair with
	if cmdType == "point" and not (WG.ignoreList and WG.ignoreList.isPlayerIgnored(playerID)) then
		__spectator_chat_lastMapmarkCoords = { x, y, z }
	end
end

function widget:AddConsoleLine(lines, priority)
	if priority and priority == L_DEPRECATED and not isDevSingle then
		return
	end
	lines = lines:match("^%[f=[0-9]+%] (.*)$") or lines
	for line in lines:gmatch("[^\n]+") do
		processAddConsoleLine(spGetGameFrame(), line)
	end
end

-- the spectator chat filter changed (the options, /hidespecchat): the lines already there follow

function widget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, 18) == "LobbyOverlayActive" then
		__spectator_chat_chobbyInterface = (msg:sub(1, 19) == "LobbyOverlayActive1")
		if not __spectator_chat_chobbyInterface and not state.mapmarkTriggerDown and not state.mapmarkTextInputPending then
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end
	elseif sfind(msg, "gui_chat:chataction:", 1, true) == 1 then
		-- Every client's handler broadcasts the same list, so only our own copy is used.
		if playerID ~= Spring.GetMyPlayerID() then
			return
		end
		local source, mode, cmd = ssub(msg, 21):match("^([^:]+):([^:]+):?(.*)$")
		if source and mode then
			if mode == "snapshot" then
				state.applyAutocompleteCommandSnapshot(source, cmd or "")
			elseif mode == "clear" then
				clearAutocompleteSource(source)
			elseif mode == "add" and cmd ~= "" then
				addAutocompleteCommand(source, cmd)
			elseif mode == "remove" and cmd ~= "" then
				removeAutocompleteCommand(source, cmd)
			end
		end
	end
end

drawChatInputCursor = function()
	if __spectator_chat_textCursorRect then
		local a = 1 - (cursorBlinkTimer * (1 / cursorBlinkDuration)) + 0.15
		glColor(0.7, 0.7, 0.7, a)
		gl.Rect(__spectator_chat_textCursorRect[1], __spectator_chat_textCursorRect[2], __spectator_chat_textCursorRect[3], __spectator_chat_textCursorRect[4])
		glColor(1, 1, 1, 1)
	end
end

drawChatInput = function()
	if showTextInput then
		if __spectator_chat_topbarArea then
			scrollingPosY = floor(
				__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
			) / vsy
		end
		local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
		local inputFontSize = floor(state.scouterWindow.fontSize * state.scouterWindow.scale)
		local inputHeight = floor(inputFontSize * 2.3)
		local leftOffset = floor(lineHeight * 0.7)
		local distance = (historyMode and inputHeight + __spectator_chat_elementMargin + __spectator_chat_elementMargin or __spectator_chat_elementMargin)
		local isLabel = inputMode == "label"
		local isCmd = not isLabel and ssub(inputText, 1, 1) == "/"
		local usedFont = isCmd and __spectator_chat_font3 or font
		local inputBottom = activationArea[2] + chatlogHeightDiff - distance - inputHeight
		local inputTop = activationArea[2] + chatlogHeightDiff - distance
		local noConnection = state.serverGone and not isLabel and not isCmd
		local modeText = i18nStrings.everyone
		if isLabel then
			modeText = i18nStrings.label
		elseif isCmd then
			modeText = i18nStrings.cmd
		elseif noConnection then
			modeText = i18nStrings.noConnection
		elseif inputMode == "a:" then
			modeText = i18nStrings.allies
		elseif inputMode == "s:" then
			modeText = i18nStrings.spectators
		end
		local modeTextPosX = floor(activationArea[1] + __spectator_chat_elementPadding + __spectator_chat_elementPadding + leftOffset)
		local baseTextPosX =
			floor(modeTextPosX + (usedFont:GetTextWidth(modeText) * inputFontSize) + leftOffset + inputFontSize)
		local showEmojiButton = not isCmd and not isLabel
		local emojiButtonSize = (inputTop - __spectator_chat_elementPadding) - (inputBottom + __spectator_chat_elementPadding)
		local emojiButtonSpacing = floor(__spectator_chat_elementPadding * 1.4)
		local buttonReserve = showEmojiButton and (emojiButtonSize + emojiButtonSpacing + __spectator_chat_elementPadding) or 0
		local x2 = activationArea[3]
		__spectator_chat_updateTextInputDlist = false
		__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
		__spectator_chat_textInputDlist = glCreateList(function()
			local modeTextPosX = floor(activationArea[1] + __spectator_chat_elementPadding + __spectator_chat_elementPadding + leftOffset)
			local baseTextPosX =
				floor(modeTextPosX + (usedFont:GetTextWidth(modeText) * inputFontSize) + leftOffset + inputFontSize)
			local textPosX = baseTextPosX
			local emojiButtonY1 = inputBottom + __spectator_chat_elementPadding
			local emojiButtonY2 = inputTop - __spectator_chat_elementPadding
			local textCursorWidth = 1 + mathFloor(inputFontSize / 14)
			if __spectator_chat_inputTextInsertActive then
				textCursorWidth = mathFloor(textCursorWidth * 5)
			end

			-- background
			local r, g, b, a
			local inputAlpha = state.scouterWindow.opacity
			if showEmojiButton then
				state.emojiButtonRect =
					{ x2 - __spectator_chat_elementPadding - emojiButtonSize, emojiButtonY1, x2 - __spectator_chat_elementPadding, emojiButtonY2 }
			else
				state.emojiButtonRect = nil
				state.emojiPickerOpen = false
				state.emojiPickerRect = nil
			end
			local textCursorPos = floor(
				state.getInputTextWidth(utf8.sub(inputText, 1, __spectator_chat_inputTextPosition), inputFontSize, usedFont, isCmd)
			)
			__spectator_chat_UiElement(activationArea[1], inputBottom, x2, inputTop, nil, nil, nil, nil, nil, nil, nil, nil, inputAlpha)

			-- button background
			state.inputButtonRect = {
				activationArea[1] + __spectator_chat_elementPadding,
				inputBottom + __spectator_chat_elementPadding,
				baseTextPosX - inputFontSize,
				inputTop - __spectator_chat_elementPadding,
			}
			if isCmd then
				r, g, b = 0, 0, 0
			elseif noConnection then
				r, g, b = 0.16, 0, 0
			elseif inputMode == "a:" then
				r, g, b = 0, 0.1, 0
			elseif inputMode == "s:" then
				r, g, b = 0.1, 0.094, 0
			else
				r, g, b = 0, 0, 0
			end
			glColor(r, g, b, 0.3)
			__spectator_chat_RectRound(
				state.inputButtonRect[1],
				state.inputButtonRect[2],
				state.inputButtonRect[3],
				state.inputButtonRect[4],
				__spectator_chat_elementCorner * 0.6,
				1,
				0,
				0,
				1
			)
			glColor(1, 1, 1, 0.033)
			gl.Rect(
				state.inputButtonRect[3] - 1,
				state.inputButtonRect[2],
				state.inputButtonRect[3],
				state.inputButtonRect[4]
			)

			if showEmojiButton then
				state.drawEmojiPickerButton(state.emojiButtonRect, emojiButtonSize)
			end

			-- button text
			usedFont:Begin(true)
			usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
			if isCmd then
				r, g, b = 0.65, 0.65, 0.65
			elseif noConnection then
				r, g, b = 0.9, 0.4, 0.4
			elseif inputMode == "a:" then
				r, g, b = 0.55, 0.72, 0.55
			elseif inputMode == "s:" then
				r, g, b = 0.73, 0.73, 0.54
			else
				r, g, b = 0.7, 0.7, 0.7
			end
			usedFont:SetTextColor(r, g, b, 1)
			usedFont:Print(
				modeText,
				modeTextPosX,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
				inputFontSize,
				"o"
			)

			-- colon
			if not isCmd then
				if noConnection then
					r, g, b = 0.8, 0.36, 0.36
				elseif inputMode == "a:" then
					r, g, b = 0.53, 0.66, 0.53
				elseif inputMode == "s:" then
					r, g, b = 0.66, 0.66, 0.5
				else
					r, g, b = 0.55, 0.55, 0.55
				end
				usedFont:SetTextColor(r, g, b, 1)
				usedFont:Print(
					":",
					state.inputButtonRect[3] - 0.5,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"co"
				)
			end

			-- Keep the caret visible inside the fixed-width input field.
            local clipLeft = textPosX
            local clipRight = x2 - buttonReserve - __spectator_chat_elementPadding
            textPosX = textPosX - math.max(0, textCursorPos - math.max(1, clipRight - clipLeft - textCursorWidth - 2))
            usedFont:End()
            gl.Scissor(mathFloor(clipLeft), mathFloor(inputBottom), math.max(1, mathFloor(clipRight - clipLeft)), math.ceil(inputHeight))
            usedFont:Begin(true)
            -- text selection highlight
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selStartPos =
					floor(state.getInputTextWidth(utf8.sub(inputText, 1, selStart), inputFontSize, usedFont, isCmd))
				local selEndPos =
					floor(state.getInputTextWidth(utf8.sub(inputText, 1, selEnd), inputFontSize, usedFont, isCmd))
				glColor(0.55, 0.55, 0.55, 0.5)
				gl.Rect(
					textPosX + selStartPos,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) - (inputFontSize * 0.6),
					textPosX + selEndPos,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) + (inputFontSize * 0.64)
				)
				glColor(1, 1, 1, 1)
			end

			-- text cursor
			__spectator_chat_textCursorRect = {
				textPosX + textCursorPos,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) - (inputFontSize * 0.6),
				textPosX + textCursorPos + textCursorWidth,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) + (inputFontSize * 0.64),
			}
			--a = 1 - (cursorBlinkTimer * (1 / cursorBlinkDuration)) + 0.15
			--glColor(0.7,0.7,0.7,a)
			--gl.Rect(textPosX + textCursorPos, activationArea[2]+chatlogHeightDiff-distance-(inputHeight*0.5)-(inputFontSize*0.6), textPosX + textCursorPos + textCursorWidth, activationArea[2]+chatlogHeightDiff-distance-(inputHeight*0.5)+(inputFontSize*0.64))
			--glColor(1,1,1,1)

			-- text message
			if isCmd then
				r, g, b = 0.85, 0.85, 0.85
			elseif noConnection then
				r, g, b = 0.6, 0.6, 0.6
			elseif inputMode == "a:" then
				r, g, b = 0.2, 1, 0.2
			elseif inputMode == "s:" then
				r, g, b = 1, 1, 0.2
			else
				r, g, b = 0.95, 0.95, 0.95
			end
			usedFont:End()
			if isCmd then
				usedFont:Begin(true)
				usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
				usedFont:SetTextColor(r, g, b, 1)
				usedFont:Print(
					inputText,
					textPosX,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"o"
				)
				usedFont:End()
			else
				local inputColorPrefix = ColorString and ColorString(r, g, b) or ""
				ChatEmoji.DrawRichText(
					usedFont,
					inputColorPrefix .. inputText,
					textPosX,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"o",
					{ 0.22, 0.22, 0.22, 1 }
				)
			end
			usedFont:Begin(true)
			usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
			if autocompleteText and autocompleteWords[1] then
				usedFont:SetTextColor(r, g, b, 0.35)
				usedFont:Print(
					autocompleteText,
					textPosX + floor(state.getInputTextWidth(inputText, inputFontSize, usedFont, isCmd)),
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					""
				)
			end

			gl.Scissor(false)
			state.drawEmojiPickerGrid(inputAlpha, inputFontSize)

			-- autocomplete multi-suggestions
			if autocompleteText and autocompleteWords[2] then
				--local letters = ''
				--local isCmd = ssub(inputText, 1, 1) == '/'
				--local textWordCount = 0
				--for word in (ssub(inputText, isCmd and 2 or 1)):gmatch("%S+") do
				--	textWordCount = textWordCount + 1
				--	letters = word
				--end

				local letters = state.autocompleteDisplayPrefix
				if not letters then
					letters = getGivecatAutocompletePrefix(inputText)
				end
				if letters == nil then
					letters = ""
					for word in (isCmd and ssub(inputText, 2) or inputText):gmatch("%S+") do
						letters = word
					end
					if ssub(inputText, #inputText) == " " then
						letters = letters .. " "
					elseif prevAutocompleteLetters then
						letters = prevAutocompleteLetters .. letters
					end
				end
				local letterCount = #letters
				local scale = 0.8
				local autocLineHeight = floor(inputFontSize * scale * 1.3)
				local lettersWidth = floor(usedFont:GetTextWidth(letters) * inputFontSize * scale)
				local xPos = floor(textPosX + textCursorPos - lettersWidth)
				local yPos = activationArea[2] + chatlogHeightDiff - distance - inputHeight
				local height = (
					autocLineHeight * mathMin(allowMultiAutocompleteMax, #autocompleteWords - 1) + leftOffset
				) + (#autocompleteWords > allowMultiAutocompleteMax + 1 and autocLineHeight or 0)
				local suggestionRight = x2 - __spectator_chat_elementMargin
				local dx, dy = S.minimapPopupOffset(xPos - leftOffset, yPos - height, suggestionRight, yPos, vsx, vsy)
				if dx then
					xPos, yPos, suggestionRight = xPos + dx, yPos + dy, suggestionRight + dx
					glColor(0, 0, 0, inputAlpha)
					__spectator_chat_RectRound(xPos - leftOffset, yPos - height, suggestionRight, yPos, __spectator_chat_elementCorner * 0.6, 0, 0, 1, 1)
					local addHeight = floor((inputFontSize * scale) * 1.35) - autocLineHeight
					for i, word in ipairs(autocompleteWords) do
						if i > 1 then
							addHeight = addHeight + autocLineHeight
							usedFont:SetTextColor(r, g, b, 0.8)
							usedFont:Print(letters, xPos, yPos - addHeight, inputFontSize * scale, "")
							usedFont:SetTextColor(r, g, b, 0.35)
							if i <= allowMultiAutocompleteMax + 1 then
								usedFont:Print(
									ssub(word, letterCount + 1),
									xPos + lettersWidth,
									yPos - addHeight,
									inputFontSize * scale,
									""
								)
							else
								local text = ""
								for i = 1, #word do
									text = text .. "."
								end
								usedFont:Print(text, xPos + lettersWidth, yPos - addHeight, inputFontSize * scale, "")
								break
							end
						end
					end
				end
			end

			if state.autocompleteInfoText then
				local infoTop = activationArea[2] + chatlogHeightDiff - distance - inputHeight
				local infoHeight = floor(inputFontSize * 1.6)
				local infoBottom = infoTop - infoHeight
				local infoLeft = activationArea[1] + (__spectator_chat_elementPadding * 10)
				local infoTextX = infoLeft + leftOffset
				local infoTextWidth = floor(usedFont:GetTextWidth(state.autocompleteInfoText) * (inputFontSize * 0.92))
				local infoRight = infoTextX + infoTextWidth + leftOffset
				local dx, dy = S.minimapPopupOffset(infoLeft, infoBottom, infoRight, infoTop, vsx, vsy)
				if dx then
					infoLeft, infoRight, infoTextX = infoLeft + dx, infoRight + dx, infoTextX + dx
					infoBottom, infoTop = infoBottom + dy, infoTop + dy
					glColor(0, 0, 0, inputAlpha * 0.9)
					__spectator_chat_RectRound(infoLeft, infoBottom, infoRight, infoTop, __spectator_chat_elementCorner * 0.45, 0, 1, 1, 1)
					usedFont:SetTextColor(r, g, b, 0.62)
					usedFont:Print(
						state.autocompleteInfoText,
						infoTextX,
						infoBottom + floor(infoHeight * 0.34),
						inputFontSize * 0.92,
						"o"
					)
				end
			end

			usedFont:End()
		end)
	end
end

function widget:FontsChanged()
	__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
	__spectator_chat_updateTextInputDlist = true
	state.uiDirty = true
end

-- Commands (area reclaim, build placement, ...) use the mouse and CTRL themselves,
-- so the chat box must not grab the cursor or clicks while one is active.
function state.hasActiveCommand()
	local _, activeCmdID = spGetActiveCommand()
	return activeCmdID ~= nil
end

drawTextInput = function()
	if handleTextInput then
		if showTextInput and (__spectator_chat_updateTextInputDlist or state.inputMinimapRevision ~= S.minimap.revision) then
			state.inputMinimapRevision = S.minimap.revision
			drawChatInput()
		end
		if showTextInput and __spectator_chat_textInputDlist then
			glCallList(__spectator_chat_textInputDlist)
			drawChatInputCursor()
			-- button hover
			local x, y, _ = spGetMouseState()
			if state.hasActiveCommand() then
				return
			end
			local hoveredEmojiIndex, hoverLeft, hoverBottom, hoverRight, hoverTop = state.getEmojiPickerHoverRect(x, y)
			if hoveredEmojiIndex then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.14)
				__spectator_chat_RectRound(hoverLeft, hoverBottom, hoverRight, hoverTop, __spectator_chat_elementCorner * 0.35, 1, 1, 1, 1)
			end
			if
				state.emojiButtonRect
				and math_isInRect(
					x,
					y,
					state.emojiButtonRect[1],
					state.emojiButtonRect[2],
					state.emojiButtonRect[3],
					state.emojiButtonRect[4]
				)
			then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.075)
				__spectator_chat_RectRound(
					state.emojiButtonRect[1],
					state.emojiButtonRect[2],
					state.emojiButtonRect[3],
					state.emojiButtonRect[4],
					__spectator_chat_elementCorner * 0.6,
					1,
					1,
					1,
					1
				)
			end
			if
				inputMode ~= "label"
				and state.inputButtonRect
				and state.inputButtonRect[1]
				and math_isInRect(
					x,
					y,
					state.inputButtonRect[1],
					state.inputButtonRect[2],
					state.inputButtonRect[3],
					state.inputButtonRect[4]
				)
			then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.075)
				__spectator_chat_RectRound(
					state.inputButtonRect[1],
					state.inputButtonRect[2],
					state.inputButtonRect[3],
					state.inputButtonRect[4],
					__spectator_chat_elementCorner * 0.6,
					1,
					0,
					0,
					1
				)
			end
		elseif __spectator_chat_textInputDlist then
			__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
		end
	end
end


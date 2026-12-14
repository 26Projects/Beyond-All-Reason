function S.restoreStockChatDisplay(display)
	local chat = WG.chat
	if not (display and chat and chat.setHide) then return false end
	chat.setHide(display.hidden)
	if display.inputHistory ~= nil and chat.setChatInputHistory then chat.setChatInputHistory(display.inputHistory) end
	return true
end

S.factories.chat = function(widget)
local ChatEmoji
local state = {}
local font, backend, legacyHistory
local chatAPI, stockDisplay
local inputArea = {}
local inputLayout = { area = inputArea }
local host = { PlacePopup = S.minimapPopupOffset }

state.scouterWindow = {
	x = 0.3, y = 0.85, width = 440, height = 180, fontSize = 10, bold = true, opacity = 0.8,
	offset = 0, followLatest = true, rows = {}, console = false, showTimestamps = true, nameMode = "Full",
}

function host.OpenInput()
	if S.hiddenWindows.chat then return false end
	local window = state.scouterWindow
	window.hidden = false
	local draft = window.pendingDraft
	window.pendingDraft = nil
	return true, draft
end

local function attachStockChat(chat)
	if not (chat.addChatProcessor and chat.removeChatProcessor and chat.getHide and chat.setHide) then return end
	local history = {}
	local processor = "Scouter_Spectator"
	stockDisplay = stockDisplay or { hidden = chat.getHide() }
	if chat.setChatInputHistory and stockDisplay.inputHistory == nil and chat.getChatInputHistory then
		stockDisplay.inputHistory = chat.getChatInputHistory()
	end
	chat.setHide(true)
	if stockDisplay.inputHistory ~= nil then chat.setChatInputHistory(false) end
	chat.addChatProcessor(processor, function(frame, _, name, coloredName, message, _, ignored)
		if message and message ~= "" and not ignored then
			history[#history + 1] = { gameFrame = frame, playerName = name, playerNameText = coloredName ~= "" and coloredName or nil, text = message }
			if #history > 200 then table.remove(history, 1) end
			state.uiDirty = true
		end
		return message
	end)
	local function noop() end
	local anchor, proxy = {}, {}
	local anchorLeft, anchorTop, anchorWidth, anchorHeight
	proxy.GetPosition = function() return anchor end
	local function dockInput(window, width, height)
		if not (chat.getFontsize and chat.setFontsize and chat.getMaxLines and chat.getMaxConsoleLines) then return end
		local scale = Spring.GetConfigFloat("ui_scale", 1)
		local font = chat.getFontsize()
		local size = 21 * math.max(1, math.min(1.2, 1 + (1 - height / 1200) * 0.5)) * height * 0.00075 * scale * font
		local lineHeight = math.floor(size * 1.36)
		local inputHeight = math.floor(math.floor(size * 1.03) * 2.3)
		local margin, padding = WG.FlowUI.elementMargin or 0, WG.FlowUI.elementPadding or 0
		local background = padding + math.floor(lineHeight * 0.5)
		local left = math.floor(math.min(window.left, width * 0.74 - 8, math.max(0, width - 280 * scale)))
		local top = math.floor(window.visibleBottom)
		if top < inputHeight then top = math.min(height, math.ceil(window.top + inputHeight)) end
		local dx, dy = S.minimapPopupOffset(left, top - inputHeight, math.max(left + 1, window.right), top, width, height)
		if dx then left, top = left + dx, top + dy end
		-- Stock Chat derives the editor position from its top-bar anchor during ViewResize.
		local y = top + 2 * margin + background + math.ceil(background * 1.5)
			+ chat.getMaxConsoleLines() * math.floor(size * 0.85 * 1.36) + chat.getMaxLines() * lineHeight
		if left ~= anchorLeft or y ~= anchorTop or width ~= anchorWidth or height ~= anchorHeight then
			anchor[1], anchor[2], anchor[3], anchor[4] = left, y, window.right, y
			local topbar = WG.topbar
			WG.topbar = proxy
			local ok, message = pcall(chat.setFontsize, font)
			WG.topbar = topbar
			if not ok then
				Spring.Echo("Scouter Chat editor placement: " .. tostring(message))
			end
			anchorLeft, anchorTop, anchorWidth, anchorHeight = left, y, width, height
		end
		if chat.isInputActive and chat.isInputActive() then return top - inputHeight end
	end
	return {
		stock = true,
		GetHistory = function() return history end,
		GetInputState = function() return false, false, false, 0 end,
		DockInput = dockInput,
		UpdateInput = noop, DrawInput = noop, MouseMove = noop, MouseRelease = noop,
		SetHost = function()
			chat.removeChatProcessor(processor)
			if WG.chat == chat then S.restoreStockChatDisplay(stockDisplay) end
			stockDisplay = nil
		end,
	}
end

local function connectBackend()
	local chat = WG.chat
	if chat == chatAPI then return end
	if backend and (backend.stock or (chatAPI and WG.chat == chatAPI)) then backend.SetHost(nil) end
	chatAPI = chat
	backend = chat and (chat.ExternalWindow or attachStockChat(chat))
	if backend then
		ChatEmoji = ChatEmoji or require("luaui/Include/chat_emoji")
		if not backend.stock then
			if S.restoreStockChatDisplay(stockDisplay) then stockDisplay = nil end
			backend.SetHost(host)
		end
		if legacyHistory and backend.ImportHistory then
			backend.ImportHistory(legacyHistory)
			legacyHistory = nil
		end
		state.scouterWindow.source, state.scouterWindow.console = nil, false
		state.uiDirty = true
	end
end

widget.Initialize = connectBackend
function widget:Update()
	connectBackend()
	if backend and S.hiddenWindows.chat and backend.GetInputState() then
		state.scouterWindow.pendingDraft = backend.SuspendInput()
	end
end

function widget:Shutdown()
	if backend and (backend.stock or WG.chat == chatAPI) then backend.SetHost(nil) end
	backend, chatAPI = nil, nil
end

local chatShell = S.windowShell
local chatHeader = { title = "Chat", titleDrop = 17 }
local chatFade = { left = 66, width = 80, drop = 13 }
local chatButtonColor = { 0.2, 0.23, 0.25, 0.9 }

function state.scouterUiText(value, x, y, size, options)
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(value, x, y, size, options)
	font:End()
	font:SetTextColor(1, 1, 1, 1)
end

function state.scouterName(item)
	local name = item.playerNameText or item.playerName or ""
	if name == "" then return end
	local mode = state.scouterWindow.nameMode
	if mode == "Color" then
		return ChatEmoji.GetLeadingColorPrefix(item.playerFormerTeamSquare or name) .. "■"
	elseif mode == "Short" then
		name = ChatEmoji.GetLeadingColorPrefix(name) .. utf8.sub((name:gsub("\255...", "")), 1, 10)
	end
	if item.playerNameTag then name = name .. " " .. item.playerNameTag end
	if item.channelTag then name = name .. " " .. item.channelTag end
	return name .. ": "
end

function state.scouterLayout(hitTestOnly)
	if not backend then return false end
	local window = state.scouterWindow
	local width, height = Spring.GetViewGeometry()
	window.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 460, height / 210)
	window.widthPixels = math.min(width, math.max(320 * window.scale, window.width * window.scale))
	window.heightPixels = math.min(height, math.max(100 * window.scale, window.height * window.scale))
	local size = S.manualFontSizes.chat or S.scaledFontSize(window.widthPixels / window.scale, window.heightPixels / window.scale, 440, 180, 10)
	if window.fontSize ~= size then
		window.fontSize, state.uiDirty, state.inputDirty = size, true, true
	end
	window.toolbarScale = S.toolbarScale(window.scale, size, 10, window.widthPixels, 320)
	window.headerHeight = 24 * window.toolbarScale
	local visibleHeight = window.hidden and window.headerHeight or window.heightPixels
	local avoidanceHeight = window.adjusting and 100 * window.toolbarScale or 0
	if not chatShell.place(window, width, height, window.widthPixels, window.heightPixels, visibleHeight, avoidanceHeight) then return false end
	window.bottom = window.top - window.heightPixels
	if window.lastLeft ~= window.left or window.lastTop ~= window.top or window.lastWidth ~= window.widthPixels or window.lastHeight ~= window.heightPixels then
		state.inputDirty = true
		if window.lastWidth ~= window.widthPixels then state.uiDirty = true end
		window.lastLeft, window.lastTop, window.lastWidth, window.lastHeight = window.left, window.top, window.widthPixels, window.heightPixels
	end
	window.controlsTop, window.controlsBottom = window.header, window.header - 76 * window.toolbarScale
	chatShell.adjustBounds(window, chatFade)
	window.visibleBottom = window.hidden and window.header or window.bottom
	if window.adjusting then window.visibleBottom = math.min(window.visibleBottom, window.controlsBottom) end

	if hitTestOnly then return true end
	local face = window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	local selectedFont = WG.fonts.getFont(face, 1, 0.2, 2)
	if font ~= selectedFont then font = selectedFont; state.uiDirty = true; state.inputDirty = true end
	local showInput, _, _, margin = backend.GetInputState()
	local inputSize = math.floor(window.fontSize * window.scale)
	local inputHeight = math.floor(inputSize * 2.3)
	window.inputReserve = showInput and inputHeight + 8 * window.scale or 0
	inputArea[1], inputArea[2] = window.left + 4 * window.scale, window.bottom + 4 * window.scale + inputHeight + margin
	inputArea[3], inputArea[4] = window.right - 4 * window.scale, window.top
	inputLayout.size, inputLayout.opacity, inputLayout.font = inputSize, window.opacity, font
	backend.UpdateInput(inputLayout, state.inputDirty or window.inputMinimapRevision ~= S.minimap.revision)
	window.inputMinimapRevision = S.minimap.revision
	state.inputDirty = false
	window.stockInputBottom = backend.stock and backend.DockInput(window, width, height) or nil

	window.textInset = window.showTimestamps
		and math.max(53, font:GetTextWidth("00:00") * (window.fontSize - 1) + 14) or 8
	window.lineHeight = window.fontSize + 4
	window.visibleRows = math.max(1, math.floor((window.heightPixels - window.headerHeight - 6 * window.scale - window.inputReserve) / (window.lineHeight * window.scale)))
	local source, dirty = backend.GetHistory(window.console)
	if dirty or state.uiDirty or window.source ~= source or window.count ~= #source or window.lastScale ~= window.scale then
		local messages = {}
		for _, item in ipairs(source) do
			if not item.ignore then
				local message = messages[#messages]
				if item.gameFrame or not message or message.id ~= item.orgLineID then
					message = { frame = item.gameFrame or 0, id = item.orgLineID, item = item,
						name = state.scouterName(item), text = "\255\235\235\235" .. item.text }
					messages[#messages + 1] = message
				else message.text = message.text .. " " .. item.text end
			end
		end
		local rows = {}
		for index = 1, #messages do
			local message = messages[index]
			local availableWidth = window.widthPixels - (window.textInset + 17) * window.scale
			local nameSize = window.nameMode == "Color" and window.fontSize or window.fontSize - 1
			local nameLines = message.name and ChatEmoji.WordWrapRichText({ message.name }, availableWidth, nameSize * window.scale, font) or {}
			for line = 1, #nameLines - 1 do
				rows[#rows + 1] = { text = "", name = nameLines[line], nameSize = nameSize, frame = line == 1 and message.frame, item = message.item, part = line }
			end
			local name = nameLines[#nameLines]
			local nameWidth = name and ChatEmoji.GetRichTextWidth(name .. " ", nameSize * window.scale, font) or 0
			local wrapped = ChatEmoji.WordWrapRichText({ message.text }, availableWidth, window.fontSize * window.scale, font, nameWidth)
			for line, text in ipairs(wrapped) do
				rows[#rows + 1] = { text = text, name = line == 1 and name, nameSize = nameSize, nameWidth = line == 1 and nameWidth or 0,
					frame = line == 1 and #nameLines <= 1 and message.frame, item = message.item, part = line + math.max(0, #nameLines - 1) }
			end
		end
		if not window.followLatest and window.source == source then
			local previousRow = window.rows[window.offset + 1]
			local anchor = previousRow and previousRow.item
			if anchor then
				window.offset = 0
				local part = previousRow.part
				for index, row in ipairs(rows) do
					if row.item == anchor then
						window.offset = index - 1
						if row.part == part then break end
					end
				end
			end
		end
		window.rows, window.source, window.count, window.lastScale = rows, source, #source, window.scale
		state.uiDirty = false
	end
	window.offset = math.max(0, math.min(window.offset, #window.rows - window.visibleRows))
	if window.followLatest then window.offset = math.max(0, #window.rows - window.visibleRows) end
	window.rowTop = window.controlsTop - 3 * window.scale - math.max(0, window.visibleRows - #window.rows) * window.lineHeight * window.scale
	local scroller = WG.FlowUI and WG.FlowUI.Scroller
	if scroller and scroller.new and not window.scroller then
		window.scroller = scroller.new(function()
			return #window.rows * window.lineHeight * window.scale, window.offset * window.lineHeight * window.scale,
				math.max(0, #window.rows - window.visibleRows)
		end)
	end
	if window.scroller then
		window.scroller:setRect(window.right - 13 * window.scale, window.bottom + window.inputReserve + 4 * window.scale,
			window.right - 6 * window.scale, window.controlsTop - window.scale)
	end
	return true
end

function state.scouterDrawAdjust()
	local window = state.scouterWindow
	local scale, draw = window.toolbarScale, WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	if draw and draw.Element then draw.Element(window.left, window.controlsBottom, window.right, window.controlsTop, 1, 1, 1, 1)
	else gl.Color(0.1, 0.12, 0.14, 1); gl.Rect(window.left, window.controlsBottom, window.right, window.controlsTop) end
	gl.Color(1, 1, 1, 1)
	if draw and draw.Button then
		draw.Button(window.left + 210 * scale, window.controlsTop - 73 * scale, window.left + 290 * scale, window.controlsTop - 53 * scale)
		draw.Button(window.left + 8 * scale, window.controlsTop - 73 * scale, window.left + 98 * scale, window.controlsTop - 53 * scale)
		draw.Button(window.left + 110 * scale, window.controlsTop - 73 * scale, window.left + 198 * scale, window.controlsTop - 53 * scale)
	end
	state.scouterUiText((window.showTimestamps and "\255\160\245\170" or "\255\170\170\170") .. "Time Stamps", window.left + 250 * scale, window.controlsTop - 67 * scale, 10 * scale, "oc")
	state.scouterUiText("Opacity", window.left + 8 * scale, window.controlsTop - 17 * scale, 9 * scale, "o")
	state.scouterUiText(window.bold and "Bold On" or "Bold Off", window.left + 154 * scale, window.controlsTop - 67 * scale, 10 * scale, "oc")
	state.scouterUiText("Names: " .. window.nameMode, window.left + 53 * scale, window.controlsTop - 67 * scale, 10 * scale, "oc")
	chatShell.drawSliders(window, "chat", window.controlsTop - 37 * scale, 4)
	gl.Color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if Spring.IsGUIHidden() then return false end
	if not state.scouterLayout(true) then return false end
	local window = state.scouterWindow
	if window.adjusting and x >= window.left and x <= window.right and y >= window.controlsBottom and y <= window.controlsTop then return true end
	return x >= window.left and x <= window.right and y >= (window.hidden and window.header or window.bottom) and y <= window.top
end

function widget:GetTooltip(x, y)
	if not self:IsAbove(x, y) then return "" end
	local window = state.scouterWindow
	if not window.hidden and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize chat" end
	if window.adjusting and y <= window.controlsTop and y >= window.controlsBottom then
		if y <= window.controlsTop - 53 * window.toolbarScale and x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
			return "Timestamps: " .. (window.showTimestamps and "On" or "Off") .. ". Click to toggle."
		end
		if y <= window.controlsTop - 53 * window.toolbarScale and x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then return "Switch between regular and bold chat fonts" end
		if y <= window.controlsTop - 53 * window.toolbarScale then return "Sender names: Full, Short (10 characters), or Color (colored square). Click to cycle." end
		if x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then return "Chat opacity: " .. math.floor(window.opacity * 100 + 0.5) .. "%" end
		return "Chat UI adjustments"
	end
	if y >= window.header then
		if x >= window.right - 134 * window.toolbarScale and x <= window.right - 86 * window.toolbarScale then return window.hidden and "Show chat" or "Hide chat" end
		if x >= window.right - 76 * window.toolbarScale and x <= window.right - 2 * window.toolbarScale then return window.adjusting and "Close UI adjustments" or "Adjust chat opacity and timestamps" end
		if not backend.stock and x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then return "Switch between chat messages and console output" end
		return "Drag to move chat"
	end
	return "Scroll for chat history"
end

function state.scouterPaintRows(window, usedFont, scale)
	for row = 1, window.visibleRows do
		local item = window.rows[window.offset + row]
		if item then
			local y = window.rowTop - (window.fontSize + (row - 1) * window.lineHeight) * scale
			if window.showTimestamps and item.frame then
				local seconds = math.floor(item.frame / Game.gameSpeed)
				state.scouterUiText(string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60),
					window.left + 8 * scale, y, (window.fontSize - 1) * scale, "o")
			end
		end
	end
	for row = 1, window.visibleRows do
		local item = window.rows[window.offset + row]
		if item then
			local y = window.rowTop - (window.fontSize + (row - 1) * window.lineHeight) * scale
			if item.name then
				ChatEmoji.DrawRichText(usedFont, item.name, window.left + window.textInset * scale,
					y, item.nameSize * scale, "o", { 0, 0, 0, 1 })
			end
			ChatEmoji.DrawRichText(usedFont, item.text, window.left + window.textInset * scale + (item.nameWidth or 0), y,
				window.fontSize * scale, "o", { 0, 0, 0, 1 })
		end
	end
end

function widget:DrawScreen()
	if not backend or Spring.IsGUIHidden() or select(3, backend.GetInputState()) then return end
	if not state.scouterLayout() then return end
	local window = state.scouterWindow
	S.recordWindow(self, window.left, math.min(window.visibleBottom, window.stockInputBottom or window.visibleBottom),
		window.right, window.top, window.visibleBottom)
	local toolbarScale = window.toolbarScale
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	chatShell.drawBackground(window, true)
	chatShell.drawButton(window, draw, true, chatButtonColor)
	if not backend.stock then chatShell.drawHeaderButton(window, draw, 220, 144, chatButtonColor) end
	chatShell.drawButton(window, draw, false, chatButtonColor)
	chatShell.drawHeading(window, chatHeader, font)
	if not backend.stock then
		state.scouterUiText(window.console and "Console" or "Messages", window.right - 182 * toolbarScale,
		window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
	end
	local scale = window.scale
	if not window.hidden then
	S.cachedPaint(self.paintCache, "chatRows", state.scouterPaintRows, window, font, scale,
		window.rows, window.visibleRows, window.offset, window.rowTop, window.left, window.fontSize,
		window.lineHeight, window.textInset, window.showTimestamps)
	if window.scroller then
		local x, y = Spring.GetMouseState()
		window.scroller:draw(window.scroller:isOverThumb(x, y))
	end
	gl.Color(0.7, 0.72, 0.75, 0.85)
	S.drawCornerGrips(window.left, window.bottom, window.right, scale)
	gl.Color(1, 1, 1, 1)
	backend.DrawInput()
	end
	state.uiDirty = false
	if window.adjusting then state.scouterDrawAdjust() end
	font:SetTextColor(1, 1, 1, 1)
end

function widget:MousePress(x, y, button)
	if not backend then return false end
	local showTextInput, mapDrawActive = backend.GetInputState()
	local window = state.scouterWindow
	local overWindow = self:IsAbove(x, y)
	if (overWindow or showTextInput or mapDrawActive) and not state.scouterLayout() then return false end
	local wasHidden = window.hidden
	if button == 1 and overWindow and y >= window.header and chatShell.pressHeader(window, x, y, 2, true) then
		window.fadeDragging = nil
		if not wasHidden and window.hidden and showTextInput then window.pendingDraft = backend.SuspendInput() end
		return true
	end
	if button == 1 and window.adjusting and overWindow and y >= window.controlsBottom and y <= window.controlsTop then
		if y <= window.controlsTop - 53 * window.toolbarScale then
			if x >= window.left + 8 * window.toolbarScale and x <= window.left + 98 * window.toolbarScale then
				window.nameMode = window.nameMode == "Full" and "Short" or window.nameMode == "Short" and "Color" or "Full"
				state.uiDirty = true; state.scouterLayout()
			elseif x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then
				window.bold = not window.bold
				state.uiDirty = true; state.scouterLayout()
			elseif x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
				window.showTimestamps = not window.showTimestamps
				state.uiDirty = true; state.scouterLayout()
			end
		elseif chatShell.pressOpacity(window, x, y, 8) then
			state.inputDirty = true
		end
		return true
	end
	if button == 1 and not window.hidden and overWindow and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
		chatShell.beginResize(window, x, y, window.heightPixels / window.scale)
		return true
	end
	-- Native input buttons, emoji picker and map-label interactions retain priority.
	if showTextInput or mapDrawActive then
		if backend.MousePress(x, y, button) then return true end
	end
	if not overWindow then return false end
	if button ~= 1 then return true end
	if y >= window.header then
		if not backend.stock and x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then
			window.console, window.source, window.offset, window.followLatest = not window.console, nil, 0, true
		else chatShell.pressHeader(window, x, y, 2) end
	elseif window.scroller and x >= window.scroller.px and x <= window.scroller.sx
		and y >= window.scroller.py and y <= window.scroller.sy then
		local offset = window.scroller:press(y)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	else
		local row = math.floor((window.rowTop - y) / (window.lineHeight * window.scale)) + 1
		local item = window.rows[window.offset + row]
		if item and item.item.coords then Spring.SetCameraTarget(unpack(item.item.coords)) end
		if item and item.item.selectUnits then Spring.SelectUnitArray(item.item.selectUnits) end
	end
	return true
end

function widget:MouseMove(x, y, ...)
	local window = state.scouterWindow
	if window.fadeDragging then
		chatShell.move(window, self, x, y)
		state.inputDirty = true
	elseif window.resize then
		chatShell.move(window, self, x, y, 320, 100, 440, 180, 10)
		state.scouterLayout()
	elseif window.dragX then
		chatShell.move(window, self, x, y)
	elseif window.scroller and window.scroller:isDragging() then
		local offset = window.scroller:drag(y, true)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	elseif backend then return backend.MouseMove(x, y, ...) end
end

function widget:MouseRelease(...)
	local window = state.scouterWindow
	chatShell.release(window)
	if window.scroller then window.scroller:drag(0, false) end
	if backend then return backend.MouseRelease(...) end
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) then return false end
	local window = state.scouterWindow
	if window.hidden or window.adjusting and y >= window.controlsBottom then return true end
	state.scouterLayout()
	window.offset = math.max(0, math.min(window.offset + (up and -1 or 1), #window.rows - window.visibleRows))
	window.followLatest = window.offset >= #window.rows - window.visibleRows
	return true
end

function widget:GetConfigData()
	local config = legacyHistory or {}
	config.stockDisplay = stockDisplay
	config.scouterWindow = { x = state.scouterWindow.x, y = state.scouterWindow.y,
		width = state.scouterWindow.width, height = state.scouterWindow.height,
		transparency = 1 - state.scouterWindow.opacity, showTimestamps = state.scouterWindow.showTimestamps, hideBody = state.scouterWindow.hidden,
		nameMode = state.scouterWindow.nameMode, bold = state.scouterWindow.bold }
	return config
end

function widget:SetConfigData(config)
	if not backend and type(config.stockDisplay) == "table" then stockDisplay = config.stockDisplay end
	if not backend and (config.orgLines or config.orgLinesPacked or config.inputHistory) then
		legacyHistory = {
			orgLines = config.orgLines, orgLinesPacked = config.orgLinesPacked, gameID = config.gameID,
			playernames = config.playernames, inputHistory = config.inputHistory,
		}
	end
	if type(config.scouterWindow) == "table" then
		state.scouterWindow.bold = config.scouterWindow.bold ~= false
		state.scouterWindow.x = tonumber(config.scouterWindow.x) or 0.3
		state.scouterWindow.y = tonumber(config.scouterWindow.y) or 0.85
		state.scouterWindow.width = tonumber(config.scouterWindow.width) or 440
		state.scouterWindow.height = tonumber(config.scouterWindow.height) or 180
		state.scouterWindow.opacity = 1 - math.max(0, math.min(1, tonumber(config.scouterWindow.transparency) or 0.2))
		state.scouterWindow.showTimestamps = config.scouterWindow.showTimestamps ~= false
		state.scouterWindow.hidden = config.scouterWindow.hideBody == true
		state.scouterWindow.nameMode = config.scouterWindow.nameMode == "Short" and "Short" or config.scouterWindow.nameMode == "Color" and "Color" or "Full"
		state.uiDirty = true
	end
end

return widget
end


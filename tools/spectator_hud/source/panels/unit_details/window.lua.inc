S.factories.info = function(widget)
local unitWindow = { hidden = false, fontSize = 11, bold = true, opacity = Spring.GetConfigFloat("ui_opacity", 0.7) }
local cardStyle = {}
local card = S.unitDetailsCard()
local infoAPI, previousInfo, selectionInfo
local shell = S.windowShell
local header = { titleDrop = 17, buttonDrop = 16 }
local fade = { left = 66, width = 80, drop = 14 }
local function layoutUnitWindow()
	local screenWidth, screenHeight = Spring.GetViewGeometry()
	unitWindow.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), screenWidth / 300, screenHeight / 140)
	unitWindow.fontSize = S.manualFontSizes.info or S.scaledFontSize(unitWindow.width, unitWindow.height, 320, 160, 11)
	unitWindow.minimumWidth = 260
	unitWindow.minimumHeight = math.max(80, math.ceil(unitWindow.fontSize * 4.62 + 16))
	local w = math.min(screenWidth, math.max(unitWindow.minimumWidth * unitWindow.scale,
		unitWindow.width and unitWindow.width * unitWindow.scale or math.floor(0.2125 * 1.78 * screenHeight * unitWindow.scale)))
	unitWindow.toolbarScale = S.toolbarScale(unitWindow.scale, unitWindow.fontSize, 11, w, 260)
	local h = math.min(screenHeight - 24 * unitWindow.toolbarScale, math.max(unitWindow.minimumHeight * unitWindow.scale,
		unitWindow.height and unitWindow.height * unitWindow.scale or math.floor(0.14 * screenHeight * unitWindow.scale)))
	cardStyle.width, cardStyle.height = w, h
	local x, y = unitWindow.x, unitWindow.y
	if not x then
		local player = WG.scouterPlayer and WG.scouterPlayer.GetPosition()
		local menu = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		x = math.max(0, (player and player[4] or menu and menu[3] or screenWidth) - w) / screenWidth
		y = ((player and player[3] or menu and menu[2] or screenHeight) - 4 * unitWindow.scale) / screenHeight
		if unitWindow.ready then unitWindow.x, unitWindow.y = x, y end
	end
	local headerHeight = 24 * unitWindow.toolbarScale
	local fullHeight = h + headerHeight
	local visibleHeight = unitWindow.hidden and headerHeight or fullHeight
	unitWindow.adjustScale = math.min(unitWindow.toolbarScale, w / 248)
	local adjustHeight = 74 * unitWindow.adjustScale
	local avoidanceHeight = unitWindow.adjusting and headerHeight + adjustHeight or 0
	if not shell.place(unitWindow, screenWidth, screenHeight, w, fullHeight, visibleHeight, avoidanceHeight, nil, x, y) then return end
	unitWindow.controlsTop = unitWindow.header
	unitWindow.controlsBottom = unitWindow.header - adjustHeight
	shell.adjustBounds(unitWindow, fade, unitWindow.adjustScale)
	unitWindow.fadeY = unitWindow.controlsTop - 13 * unitWindow.adjustScale

	return { unitWindow.top, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale }
end

function widget:Initialize()
	unitWindow.ready = true
	WG.scouterUnitWindow = { GetPosition = layoutUnitWindow, PreviewUnitDef = card.preview }
	previousInfo = WG.info
	infoAPI = {
		setCustomHover = card.setHover,
		clearCustomHover = function() card.setHover() end,
		displayUnitDefID = card.preview,
		clearDisplayUnitDefID = function() card.preview() end,
		getIsShowing = function() return not unitWindow.hidden and not S.hiddenWindows.info and card.visible() end,
	}
	WG.info = infoAPI
	if Spring.GetDrawSelectionInfo then selectionInfo = Spring.GetDrawSelectionInfo() end
	if Spring.SetDrawSelectionInfo then Spring.SetDrawSelectionInfo(false) end
	Spring.SendCommands("tooltip 0")
end

function widget:Update(dt)
	if not unitWindow.hidden and not S.hiddenWindows.info then card.update(dt) end
end

function widget:SelectionChanged()
	card.select(Spring.GetSelectedUnitsSorted())
end

local function overUnitAdjust(x, y)
	return unitWindow.adjusting and x >= unitWindow.left and x <= unitWindow.right
		and y >= unitWindow.controlsBottom and y <= unitWindow.controlsTop
end

local function drawUnitAdjust(label)
	local scale, draw = unitWindow.adjustScale, WG.FlowUI.Draw
	if unitWindow.adjusting then
		gl.Texture(false); gl.Color(1, 1, 1, 1)
		draw.Element(unitWindow.left, unitWindow.controlsBottom, unitWindow.right, unitWindow.controlsTop, 1, 1, 1, 1)
		label("Opacity", unitWindow.left + 8 * scale, unitWindow.fadeY - 4 * scale, shell.adjustTextSize() * scale / unitWindow.toolbarScale)
		shell.drawSliders(unitWindow, "info", unitWindow.controlsTop - 37 * scale, 4, scale)
		shell.drawBold(unitWindow, draw, function(value, x, y, size, align)
			label(value, x, y, shell.adjustTextSize() * scale / unitWindow.toolbarScale, align)
		end, 80, scale)
		shell.drawInfoButton(unitWindow, draw, function(value, x, y, size, align)
			label(value, x, y, shell.adjustTextSize() * scale / unitWindow.toolbarScale, align)
		end, scale)
	end
	gl.Color(1, 1, 1, 1)
end

local function drawFrame(headerOnly)
	local scale = unitWindow.toolbarScale
	local left, right = unitWindow.left, unitWindow.right
	local divider = unitWindow.controlsTop
	shell.drawBackground(unitWindow, false, headerOnly)
	if not headerOnly and unitWindow.opacity > 0 then
		gl.Color(0.65, 0.7, 0.76, 0.28 * unitWindow.opacity)
		gl.Rect(left + 8 * scale, divider, right - 8 * scale, divider + scale)
	end
	gl.Color(1, 1, 1, 1)
end

function header.drawTitle(labelFont, x, y, scale)
	local title = BAR.I18N("ui.scouter.unit_details", { default = "Unit details" })
	local selectedCount = card.selectionCount()
	if selectedCount > 0 then
		title = BAR.I18N("ui.info.selectedunits", { default = "Selected units" }) .. " (" .. selectedCount .. ")"
	end
	local titleWidth = (unitWindow.right - unitWindow.left) / scale - 140
	local size = math.min(S.headerTextSize(scale, 12), titleWidth / math.max(1, labelFont:GetTextWidth(title)))
	labelFont:Print(title, x, y, size * scale, "o")
end

function widget:DrawScreen()
	if not layoutUnitWindow() then return end
	S.recordWindow(self, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.top)
	local face = unitWindow.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	cardStyle.font = WG.fonts.getFont(face)
	cardStyle.fontSize = unitWindow.fontSize * unitWindow.scale
	cardStyle.left, cardStyle.bottom = unitWindow.left, unitWindow.header - cardStyle.height
	local showContent = not unitWindow.hidden and card.visible()
	drawFrame(not showContent)
	if showContent then card.draw(cardStyle) end
	local scale, draw = unitWindow.toolbarScale, WG.FlowUI.Draw
	shell.drawButton(unitWindow, draw, false)
	if not unitWindow.hidden then
		gl.Color(0.75, 0.77, 0.8, 1)
		S.drawCornerGrips(unitWindow.left, unitWindow.bottom, unitWindow.right, scale)
	end
	local labelFont = cardStyle.font
	local function label(value, x, y, size, options)
		gl.Color(1, 1, 1, 1); labelFont:Begin(); labelFont:SetTextColor(1, 1, 1, 1); labelFont:SetOutlineColor(0, 0, 0, 1)
		labelFont:Print(value, x, y, size * scale, options or "o"); labelFont:End(); labelFont:SetTextColor(1, 1, 1, 1)
	end
	shell.drawButton(unitWindow, draw, true)
	shell.drawHeading(unitWindow, header, labelFont)
	drawUnitAdjust(label)
end

function widget:IsAbove(x, y)
	if not layoutUnitWindow() then return false end
	if overUnitAdjust(x, y) then return true end
	if x < unitWindow.left or x > unitWindow.right or y < unitWindow.bottom or y > unitWindow.top then return false end
	return y >= unitWindow.header or card.visible()
		or S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) ~= nil
end

function widget:GetTooltip(x, y)
	if unitWindow.adjusting and shell.overInfoButton(unitWindow, x, y, unitWindow.adjustScale) then return "Open this panel's explanations and calculations." end
	if overUnitAdjust(x, y) then return "Adjust selected-unit opacity and bold" end
	if not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then return "Drag to resize selected-unit details" end
	if y >= unitWindow.header then
		if x >= unitWindow.right - 76 * unitWindow.toolbarScale and x <= unitWindow.right - 2 * unitWindow.toolbarScale then return "Open/close selected-unit UI adjustments" end
		if x >= unitWindow.right - 134 * unitWindow.toolbarScale and x <= unitWindow.right - 86 * unitWindow.toolbarScale then return unitWindow.hidden and "Show selected-unit details" or "Hide selected-unit details" end
		return "Drag to move selected-unit details"
	end
	local group = not unitWindow.hidden and y > unitWindow.bottom and card.groupAt(x, y)
	if group then
		local def = UnitDefs[group.id]
		return def.translatedHumanName or def.humanName or def.name
	end
	return "Selected-unit details"
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then
		return false
	end
	if overUnitAdjust(x, y) then
		if button == 1 and shell.pressInfoButton(unitWindow, "info", x, y, unitWindow.adjustScale) then return true end
		if button == 1 then
			if shell.overBold(unitWindow, x, y, 80, unitWindow.adjustScale) then
				unitWindow.bold = not unitWindow.bold
			else
				shell.pressOpacity(unitWindow, x, y, 8, unitWindow.adjustScale)
			end
		end
		unitWindow.headerPressed = true
		return true
	end
	if y >= unitWindow.header then
		unitWindow.headerPressed = true
		if button == 1 then shell.pressHeader(unitWindow, x, y, 2) end
		return true
	end
	if button == 1 and not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then
		unitWindow.headerPressed = true
		shell.beginResize(unitWindow, x, y, cardStyle.height / unitWindow.scale)
		return true
	end
	local group = button == 1 and not unitWindow.hidden and card.groupAt(x, y)
	if group then
		Spring.SelectUnitArray(group.units)
		return true
	end
	return false
end

function widget:MouseMove(x, y)
	if unitWindow.fadeDragging or unitWindow.resize then
		shell.move(unitWindow, self, x, y, unitWindow.minimumWidth, unitWindow.minimumHeight, 320, 160)
	elseif unitWindow.dragX then
		shell.move(unitWindow, self, x, y)
		layoutUnitWindow()
	end
end

function widget:MouseRelease()
	shell.release(unitWindow)
	if unitWindow.headerPressed then
		unitWindow.headerPressed = nil
		return true
	end
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	return not unitWindow.hidden and not overUnitAdjust(x, y) and self:IsAbove(x, y)
		and y < unitWindow.header and card.scroll(up)
end

function widget:GetConfigData()
	return { scouterWindow = { x = unitWindow.x, y = unitWindow.y, hidden = unitWindow.hidden,
		width = unitWindow.width, height = unitWindow.height, bold = unitWindow.bold, opacity = unitWindow.opacity } }
end

function widget:SetConfigData(config)
	local saved = config.scouterWindow
	if type(saved) == "table" then
		if type(saved.x) == "number" and type(saved.y) == "number" then unitWindow.x, unitWindow.y = saved.x, saved.y end
		unitWindow.hidden = saved.hidden == true
		unitWindow.width = tonumber(saved.width)
		unitWindow.height = tonumber(saved.height)
		unitWindow.bold = saved.bold ~= false
		unitWindow.opacity = math.max(0, math.min(1, tonumber(saved.opacity) or Spring.GetConfigFloat("ui_opacity", 0.7)))
		unitWindow.adjusting = false
	end
end

function widget:Shutdown()
	WG.scouterUnitWindow = nil
	if WG.info == infoAPI then WG.info = previousInfo end
	if selectionInfo ~= nil then Spring.SetDrawSelectionInfo(selectionInfo) end
	Spring.SendCommands("tooltip 1")
end

return widget
end


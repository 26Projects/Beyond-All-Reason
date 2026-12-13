local unitWindow = { hidden = false, fontSize = 11, bold = true, opacity = Spring.GetConfigFloat("ui_opacity", 0.7) }
local windowAPI = unitWindowAPI or {}
local shell = S.windowShell
local header = { titleDrop = 17, buttonDrop = 16 }
local fade = { left = 66, width = 80, drop = 14 }
local nativeInfo = { initialize = widget.Initialize, press = widget.MousePress,
	release = widget.MouseRelease, get = widget.GetConfigData, set = widget.SetConfigData, shutdown = widget.Shutdown, resize = widget.ViewResize }

windowAPI.applySize = function()
	local screenWidth, screenHeight = Spring.GetViewGeometry()
	unitWindow.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), screenWidth / 300, screenHeight / 140)
	unitWindow.fontSize = S.manualFontSizes.info or S.scaledFontSize(unitWindow.width, unitWindow.height, 320, 160, 11)
	unitWindow.minimumWidth = 260
	unitWindow.minimumHeight = math.max(80, math.ceil(unitWindow.fontSize * 4.62 + 16))
	local w = (unitWindow.width or width * vsx / unitWindow.scale) * unitWindow.scale
	local h = (unitWindow.height or height * vsy / unitWindow.scale) * unitWindow.scale
	w = math.min(screenWidth, math.max(unitWindow.minimumWidth * unitWindow.scale, w))
	unitWindow.toolbarScale = S.toolbarScale(unitWindow.scale, unitWindow.fontSize, 11, w, 260)
	width = w / vsx
	height = math.min(screenHeight - 24 * unitWindow.toolbarScale, math.max(unitWindow.minimumHeight * unitWindow.scale, h)) / vsy
end

windowAPI.fontSize = function() return unitWindow.fontSize * unitWindow.scale end
windowAPI.applyFonts = function()
	local face = unitWindow.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	font, loadedFontSize = WG.fonts.getFont(face)
	font2 = font
end

local function refreshUnitCard(self)
	nativeInfo.resize(self)
end

local function layoutUnitWindow()
	local screenWidth, screenHeight = Spring.GetViewGeometry()
	windowAPI.applySize()
	local w, h = width * vsx, height * vsy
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
	local adjustHeight = 52 * unitWindow.adjustScale
	local avoidanceHeight = unitWindow.adjusting and headerHeight + adjustHeight or 0
	if not shell.place(unitWindow, screenWidth, screenHeight, w, fullHeight, visibleHeight, avoidanceHeight, nil, x, y) then return end
	unitWindow.controlsTop = unitWindow.header
	unitWindow.controlsBottom = unitWindow.header - adjustHeight
	shell.adjustBounds(unitWindow, fade, unitWindow.adjustScale)

	return { unitWindow.top, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale }
end

function widget:Initialize()
	nativeInfo.initialize(self)
	unitWindow.ready = true
	WG.scouterUnitWindow = { GetPosition = layoutUnitWindow }
end

function widget:UpdateSpectatorDock()
	if not layoutUnitWindow() then return end
	local x, y = unitWindow.left, unitWindow.controlsTop - height * vsy
	local changed = backgroundRect[1] ~= x or backgroundRect[2] ~= y
		or backgroundRect[3] ~= x + width * vsx or backgroundRect[4] ~= y + height * vsy
	if changed then
		backgroundRect = { x, y, x + width * vsx, y + height * vsy }
		__spectator_info_doUpdate, __spectator_info_updateTex = true, true
	end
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
		if draw.Button then
			draw.Button(unitWindow.left + 162 * scale, unitWindow.controlsTop - 25 * scale, unitWindow.left + 242 * scale, unitWindow.controlsTop - 3 * scale)
		end
		S.drawFontSlider("info", unitWindow.left, unitWindow.controlsBottom + 12 * scale, scale, unitWindow.fontSize)
		label("Opacity", unitWindow.left + 8 * scale, unitWindow.controlsTop - 18 * scale, 10 * scale / unitWindow.toolbarScale)
		label(unitWindow.bold and "Bold On" or "Bold Off", unitWindow.left + 202 * scale, unitWindow.controlsTop - 18 * scale, 10 * scale / unitWindow.toolbarScale, "oc")
		shell.drawOpacity(unitWindow, scale, 4)
	end
	gl.Color(1, 1, 1, 1)
end

function windowAPI.drawFrame(headerOnly)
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
	if displayMode == "selection" and SelectedUnitsCount > 0 then
		title = BAR.I18N("ui.info.selectedunits", { default = "Selected units" }) .. " (" .. SelectedUnitsCount .. ")"
	end
	local titleWidth = (unitWindow.right - unitWindow.left) / scale - 140
	local size = math.min(S.headerTextSize(scale, 12), titleWidth / math.max(1, labelFont:GetTextWidth(title)))
	labelFont:Print(title, x, y, size * scale, "o")
end

function widget:DrawScreen()
	if not layoutUnitWindow() then return end
	S.recordWindow(self, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.top)
	if unitWindow.hidden or not self:DrawUnitContent() then windowAPI.drawFrame(true) end
	local scale, draw = unitWindow.toolbarScale, WG.FlowUI.Draw
	shell.drawButton(unitWindow, draw, false)
	if not unitWindow.hidden then
		gl.Color(0.75, 0.77, 0.8, 1)
		S.drawCornerGrips(unitWindow.left, unitWindow.bottom, unitWindow.right, scale)
	end
	local labelFont = font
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
	return overUnitAdjust(x, y) or (x >= unitWindow.left and x <= unitWindow.right and y <= unitWindow.top
		and y >= unitWindow.bottom)
end

function widget:GetTooltip(x, y)
	if overUnitAdjust(x, y) then return "Adjust selected-unit opacity and bold" end
	if not unitWindow.hidden and S.cornerDirection(x, y, unitWindow.left, unitWindow.bottom, unitWindow.right, unitWindow.scale) then return "Drag to resize selected-unit details" end
	if y >= unitWindow.header then
		if x >= unitWindow.right - 76 * unitWindow.toolbarScale and x <= unitWindow.right - 2 * unitWindow.toolbarScale then return "Open/close selected-unit UI adjustments" end
		if x >= unitWindow.right - 134 * unitWindow.toolbarScale and x <= unitWindow.right - 86 * unitWindow.toolbarScale then return unitWindow.hidden and "Show selected-unit details" or "Hide selected-unit details" end
		return "Drag to move selected-unit details"
	end
	return "Selected-unit details"
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then
		return false
	end
	if overUnitAdjust(x, y) then
		if button == 1 then
			if x >= unitWindow.left + 162 * unitWindow.adjustScale and x <= unitWindow.left + 242 * unitWindow.adjustScale then
				unitWindow.bold = not unitWindow.bold; refreshUnitCard(self)
			elseif shell.pressOpacity(unitWindow, x, y, nil, unitWindow.adjustScale) then
				refreshUnitCard(self)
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
		shell.beginResize(unitWindow, x, y, height * vsy / unitWindow.scale)
		return true
	end
	return nativeInfo.press(self, x, y, button)
end

function widget:MouseMove(x, y)
	if unitWindow.fadeDragging or unitWindow.resize then
		shell.move(unitWindow, self, x, y, unitWindow.minimumWidth, unitWindow.minimumHeight, 320, 160)
		refreshUnitCard(self)
	elseif unitWindow.dragX then
		shell.move(unitWindow, self, x, y)
		layoutUnitWindow()
	end
end

function widget:MouseRelease(x, y, button)
	shell.release(unitWindow)
	if unitWindow.headerPressed then
		unitWindow.headerPressed = nil
		return true
	end
	return nativeInfo.release(self, x, y, button)
end

function widget:GetConfigData()
	local config = nativeInfo.get(self)
	config.scouterWindow = { x = unitWindow.x, y = unitWindow.y, hidden = unitWindow.hidden,
		width = unitWindow.width, height = unitWindow.height, bold = unitWindow.bold, opacity = unitWindow.opacity }
	return config
end

function widget:SetConfigData(config)
	nativeInfo.set(self, config)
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
	return nativeInfo.shutdown(self)
end

return widget
end


local musicWindow = {}
local musicShell = S.windowShell
local nativeMusic = { initialize = widget.Initialize, press = widget.MousePress,
	move = widget.MouseMove, release = widget.MouseRelease, get = widget.GetConfigData, set = widget.SetConfigData,
	shutdown = widget.Shutdown }

updatePosition = function()
	local width, height = Spring.GetViewGeometry()
	local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
	if not musicWindow.x then
		local area = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		musicWindow.width = area and (area[3] - area[1]) / scale or 240
		musicWindow.x = (area and area[1] or width - musicWindow.width * scale) / width
		musicWindow.y = ((area and area[2] or height) - 4 * scale) / height
	end
	local w = math.min(width, math.max(210, musicWindow.width) * scale)
	local h = math.min(height, (musicWindow.height or 26) * scale)
	local size = S.scaledFontSize(w / scale, h / scale, 280, 26, 11)
	scale = math.min(scale * size / 11, w / 210, h / 22)
	musicWindow.scale, musicWindow.toolbarScale = scale, scale
	if not musicShell.place(musicWindow, width, height, w, h, h, 0) then return false end
	local changed = left ~= musicWindow.left or right ~= musicWindow.right or top ~= musicWindow.top
		or bottom ~= musicWindow.bottom or widgetScale ~= scale
	left, right, top, bottom, widgetScale = musicWindow.left, musicWindow.right, musicWindow.top, musicWindow.bottom, scale
	if changed then updateDrawing = true end
	return true
end

local function musicPosition()
	if not updatePosition() then return end
	return { top, left, bottom, right, widgetScale }
end

function widget:Initialize()
	WG.scouterMusicWindow = { GetPosition = musicPosition }
	nativeMusic.initialize(self)
end

function widget:IsAbove(x, y)
	if not updatePosition() then return false end
	return showGUI and x >= left and x <= right and y >= bottom and y <= top
end

function widget:GetTooltip(x, y)
	if S.cornerDirection(x, y, left, bottom, right, widgetScale) then return "Drag to resize music" end
	return x <= left + 12 * widgetScale and "Drag to move music" or "Hover for audio controls. Right-drag to move music."
end

function widget:DrawScreen()
	if not updatePosition() then return end
	if not showGUI then return end
	drawMusicToolbar()
	S.recordWindow(self, left, bottom, right, top, bottom)
	S.drawCornerGrips(left, bottom, right, widgetScale)
	gl.Texture(false); gl.Color(0.65, 0.67, 0.7, 0.8)
	for i = 1, 3 do
		gl.Rect(left + 3 * widgetScale, (bottom + top) / 2 + (i * 3 - 6) * widgetScale,
			left + 9 * widgetScale, (bottom + top) / 2 + (i * 3 - 5) * widgetScale)
		
	end
	gl.Color(1, 1, 1, 1)
end

function widget:MousePress(x, y, button)
	if not self:IsAbove(x, y) then return false end
	if button == 1 and S.cornerDirection(x, y, left, bottom, right, widgetScale) then
		local width = Spring.GetViewGeometry()
		local baseScale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
		musicShell.beginResize(musicWindow, x, y, (top - bottom) / baseScale, baseScale)
		return true
	end
	if updateDrawing then layoutMusicControls(); updateDrawing = false end
	if button == 3 or (button == 1 and (x <= left + 12 * widgetScale or x >= buttons.volume[3] + 4 * widgetScale)) then
		musicShell.beginDrag(musicWindow, x, y)
		return true
	end
	return nativeMusic.press(self, x, y, button)
end

function widget:MouseMove(x, y)
	if musicWindow.resize or musicWindow.dragX then
		local resizing = musicWindow.resize ~= nil
		musicShell.move(musicWindow, self, x, y, 210, 22, 280, 26)
		updatePosition()
		if resizing then return true end
	else
		return nativeMusic.move(self, x, y)
	end
end

function widget:MouseRelease(x, y, button)
	if musicWindow.resize or musicWindow.dragX then
		musicShell.release(musicWindow)
		return true
	end
	return nativeMusic.release(self, x, y, button)
end

function widget:GetConfigData()
	local config = nativeMusic.get(self)
	config.scouterWindow = { x = musicWindow.x, y = musicWindow.y, width = musicWindow.width, height = musicWindow.height }
	return config
end

function widget:SetConfigData(config)
	nativeMusic.set(self, config)
	local saved = config.scouterWindow
	if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
		musicWindow.x, musicWindow.y, musicWindow.width = saved.x, saved.y, math.max(210, tonumber(saved.width) or 240)
		musicWindow.height = math.max(22, tonumber(saved.height) or 26)
	end
end

function widget:Shutdown()
	WG.scouterMusicWindow = nil
	return nativeMusic.shutdown(self)
end

return widget
end


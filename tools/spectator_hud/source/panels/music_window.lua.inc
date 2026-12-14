S.factories.music = function(widget)
local musicWindow = {}
local musicShell = S.windowShell
local backend
local buttons, trackText = {}, {}
local left, bottom, right, top, widgetScale, vsy
local font, UiSlider, UiSliderKnob, draggingSlider, mouseover
local currentTrackDisplayName, trackScrollStarted, trackRevision = "", 0, nil
local playing, playedTime, totalTime, volume, maxMusicVolume
local showGUI, updateDrawing = true, true
local widgetHeight = 22
local function texture(name) return ":l:LuaUI/Images/music/" .. name .. ".png" end
local playTex, pauseTex, nextTex, musicTex, volumeTex = texture("play"), texture("pause"), texture("next"), texture("music"), texture("volume")
local mathFloor, mathCeil, mathMax, mathMin = math.floor, math.ceil, math.max, math.min
local glColor, glTexture, glTexRect = gl.Color, gl.Texture, gl.TexRect

local function connectBackend()
	local music = WG.music
	if music == backend then return end
	if backend then backend.SetExternalToolbar(false) end
	backend, draggingSlider = nil, nil
	if music and music.SetExternalToolbar and music.GetPlaybackState and music.TogglePlayback
		and music.NextTrack and music.GetFaderPosition and music.SetFaderPosition then
		backend = music
		backend.SetExternalToolbar(true)
		updateDrawing = true
	end
end

local function drawContent()
	local padding2 = mathFloor(2.5 * widgetScale)
	local button = "playpause"

	if not mouseover and not draggingSlider and playing and volume > 0 and playedTime < totalTime then
		glColor(0.8, 0.8, 0.8, 0.9)
		glTexture(musicTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)
		glTexture(false)

	else
		glColor(0.88, 0.88, 0.88, 0.9)
		if playing then
			glTexture(pauseTex)
		else
			glTexture(playTex)
		end
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)

		button = "next"
		glColor(0.88, 0.88, 0.88, 0.9)
		glTexture(nextTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)

		local sliderWidth = mathFloor((4.5 * widgetScale) + 0.5)
		local lineHeight = mathFloor((1.65 * widgetScale) + 0.5)

		local button = "musicvolumeicon"
		local sliderY = mathFloor(buttons[button][2] + (buttons[button][4] - buttons[button][2]) / 2)
		glColor(0.8, 0.8, 0.8, 0.9)
		glTexture(musicTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)
		glTexture(false)

		button = "musicvolume"
		UiSlider(buttons[button][1], sliderY - lineHeight, buttons[button][3], sliderY + lineHeight)
		UiSliderKnob(buttons[button][5] - (sliderWidth / 2), sliderY, sliderWidth)

		button = "volumeicon"
		glColor(0.8, 0.8, 0.8, 0.9)
		glTexture(volumeTex)
		glTexRect(
			buttons[button][1] + padding2,
			buttons[button][2] + padding2,
			buttons[button][3] - padding2,
			buttons[button][4] - padding2
		)
		glTexture(false)

		button = "volume"
		UiSlider(buttons[button][1], sliderY - lineHeight, buttons[button][3], sliderY + lineHeight)
		UiSliderKnob(buttons[button][5] - (sliderWidth / 2), sliderY, sliderWidth)
	end
end

local function paintTrackName(name, trackFont, x, y, size)
	trackFont:Begin()
	trackFont:SetTextColor(1, 1, 1, 1)
	trackFont:SetOutlineColor(0.15, 0.15, 0.15, 0.8)
	trackFont:Print(name, x, y, size, "no")
	trackFont:End()
	trackFont:SetTextColor(1, 1, 1, 1)
end

local function drawScrollingTrackName()
	if mouseover or draggingSlider or not playing or volume <= 0 or playedTime >= totalTime then return end
	local textsize = 11 * widgetScale * math.clamp(1 + ((1 - (vsy / 1200)) * 0.4), 1, 1.15)
	local x = buttons.playpause[3] + mathCeil(mathFloor(2.5 * widgetScale) * 1.1)
	local edge = right - 14 * widgetScale
	if trackText.font ~= font or trackText.name ~= currentTrackDisplayName then
		trackText.font, trackText.name = font, currentTrackDisplayName
		trackText.width = font:GetTextWidth(currentTrackDisplayName)
		trackText.label = "\255\225\225\225" .. currentTrackDisplayName
	end
	local overflow = mathMax(0, trackText.width * textsize - (edge - x))
	local offset = 0
	if overflow > 0 then
		local duration = overflow / (25 * widgetScale)
		local phase = (os.clock() - trackScrollStarted) % (duration * 2 + 3)
		if phase > duration + 3 then offset = overflow - (phase - duration - 3) * 25 * widgetScale
		elseif phase > duration + 1.5 then offset = overflow
		elseif phase > 1.5 then offset = (phase - 1.5) * 25 * widgetScale end
	end
	glColor(1, 1, 1, 1)
	gl.Scissor(mathFloor(x), mathFloor(bottom), mathMax(0, mathFloor(edge - x)), mathFloor(top - bottom))
	local y = (top + bottom) / 2 - textsize * 0.35
	if offset == 0 or offset == overflow then
		S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, offset == 0 and "trackStart" or "trackEnd",
			paintTrackName, trackText.label, font, x - offset, y, textsize)
	else
		paintTrackName(trackText.label, font, x - offset, y, textsize)
	end
	gl.Scissor(false)
end

local function layoutMusicControls()
	local padding = mathFloor(1.5 * widgetScale) -- button background margin
	local centerY = (top + bottom) / 2
	local buttonBottom, buttonTop = centerY - 11 * widgetScale + padding, centerY + 11 * widgetScale - padding

	buttons.playpause = {
		left + 12 * widgetScale + padding + padding,
		buttonBottom,
		left + (widgetHeight + 12) * widgetScale,
		buttonTop,
	}
	buttons.next = {
		buttons.playpause[3] + padding,
		buttonBottom,
		buttons.playpause[3] + ((widgetHeight * widgetScale) - padding),
		buttonTop,
	}

	buttons.musicvolumeicon = {
		buttons.next[3] + padding + padding,
		buttonBottom,
		buttons.next[3] + (widgetHeight * widgetScale),
		buttonTop,
	}

	local sliderKnobWidth = mathFloor((4.5 * widgetScale) + 0.5)
	local maxRight = right - 14 * widgetScale - (sliderKnobWidth / 2)
	local fixedWidth = padding * 4 + (widgetHeight * widgetScale)
	local volumeWidth = mathMax(
		mathMin(mathFloor((maxRight - buttons.musicvolumeicon[3] - fixedWidth) / 2), mathFloor(50 * widgetScale)),
		mathFloor(30 * widgetScale)
	)

	buttons.musicvolume = {
		buttons.musicvolumeicon[3] + padding,
		buttonBottom,
		buttons.musicvolumeicon[3] + padding + volumeWidth,
		buttonTop,
	}
	buttons.musicvolume[5] = mathMax(
		buttons.musicvolume[1] + (sliderKnobWidth / 2),
		mathMin(
			buttons.musicvolume[3] - (sliderKnobWidth / 2),
			buttons.musicvolume[1]
				+ (buttons.musicvolume[3] - buttons.musicvolume[1]) * (backend.GetFaderPosition(maxMusicVolume / 99))
		)
	)

	buttons.volumeicon = {
		buttons.musicvolume[3] + padding * 3,
		buttonBottom,
		buttons.musicvolume[3] + (widgetHeight * widgetScale),
		buttonTop,
	}
	buttons.volume = {
		buttons.volumeicon[3] + padding,
		buttonBottom,
		buttons.volumeicon[3] + padding + volumeWidth,
		buttonTop,
	}
	buttons.volume[5] = mathMax(
		buttons.volume[1] + (sliderKnobWidth / 2),
		mathMin(
			buttons.volume[3] - (sliderKnobWidth / 2),
			buttons.volume[1] + (buttons.volume[3] - buttons.volume[1]) * (backend.GetFaderPosition(volume / 80))
		)
	)

end

local function stockMusic()
	local music = WG.music
	if music and not music.SetExternalToolbar then return music end
end

local function updatePosition()
	local width, height = Spring.GetViewGeometry()
	vsy = height
	local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
	if not musicWindow.x then
		local area = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
		musicWindow.width = area and (area[3] - area[1]) / scale or 240
		musicWindow.x = (area and area[1] or width - musicWindow.width * scale) / width
		musicWindow.y = ((area and area[2] or height) - 4 * scale) / height
	end
	local w = math.min(width, math.max(210, musicWindow.width) * scale)
	local h = math.min(height, (musicWindow.height or 26) * scale)
	if stockMusic() then
		-- Leave a strip below the native toolbar for the resize grips.
		scale = math.min(h / (widgetHeight + 6), w / 230)
		h = mathCeil(widgetHeight * scale) + mathCeil(6 * scale)
	else
		local size = S.scaledFontSize(w / scale, h / scale, 280, 26, 11)
		scale = math.min(scale * size / 11, w / 210, h / 22)
	end
	musicWindow.scale, musicWindow.toolbarScale = scale, scale
	if not musicShell.place(musicWindow, width, height, w, h, h, 0) then return false end
	local changed = left ~= musicWindow.left or right ~= musicWindow.right or top ~= musicWindow.top
		or bottom ~= musicWindow.bottom or widgetScale ~= scale
	left, right, top, bottom, widgetScale = musicWindow.left, musicWindow.right, musicWindow.top, musicWindow.bottom, scale
	if changed then updateDrawing = true end
	return true
end

local function musicPosition()
	if not backend or not showGUI or not backend.GetShowGui() or not updatePosition() then return end
	return { top, left, bottom, right, widgetScale }
end

function widget:GetStockDock()
	if not stockMusic() then return end
	local dock = musicWindow.stockDock
	if not updatePosition() then return dock end
	local dockBottom = bottom + mathCeil(6 * widgetScale)
	local dockLeft = left + (right - left) * 0.06
	if not dock or dock[1] ~= dockBottom or dock[2] ~= dockLeft or dock[4] ~= right or dock[5] ~= widgetScale then
		dock = { dockBottom, dockLeft, dockBottom, right, widgetScale }
		musicWindow.stockDock = dock
	end
	return dock
end

function widget:Initialize()
	WG.scouterMusicWindow = { GetPosition = musicPosition }
	connectBackend()
end

function widget:Update()
	connectBackend()
end

local function overMusic(x, y)
	local music = backend or stockMusic()
	if not music or not showGUI or not music.GetShowGui or not music.GetShowGui() or not updatePosition() then return false end
	return x >= left and x <= right and y >= bottom and y <= top
end

function widget:IsAbove(x, y)
	if not overMusic(x, y) then return false end
	if backend then return true end
	local dock = self:GetStockDock()
	return x < dock[2] or (y < dock[1] and S.cornerDirection(x, y, left, bottom, right, widgetScale) ~= nil)
end

function widget:GetTooltip(x, y)
	if S.cornerDirection(x, y, left, bottom, right, widgetScale) then return "Drag to resize music" end
	return x <= left + 12 * widgetScale and "Drag to move music" or "Hover for audio controls. Right-drag to move music."
end

local function paintBackground(element, x1, y1, x2, y2)
	element(x1, y1, x2, y2, 1, 0, 0, 1, 1, 1, 0, 1)
end

local function drawWindowGrips(self)
	S.recordWindow(self, left, bottom, right, top, bottom)
	S.drawCornerGrips(left, bottom, right, widgetScale)
	gl.Texture(false); gl.Color(0.65, 0.67, 0.7, 0.8)
	for i = 1, 3 do
		gl.Rect(left + 3 * widgetScale, (bottom + top) / 2 + (i * 3 - 6) * widgetScale,
			left + 9 * widgetScale, (bottom + top) / 2 + (i * 3 - 5) * widgetScale)
	end
	gl.Color(1, 1, 1, 1)
end

function widget:DrawScreen()
	if not backend then
		local music = stockMusic()
		if showGUI and music and music.GetShowGui and music.GetShowGui() then
			local dock = self:GetStockDock()
			if dock then
				gl.Texture(false)
				gl.Color(0.15, 0.16, 0.17, 0.9)
				gl.Rect(left, bottom, dock[2], top)
				gl.Rect(dock[2], bottom, right, dock[1])
				drawWindowGrips(self)
			end
		end
		return
	end
	if not backend or not showGUI or not backend.GetShowGui() or not updatePosition() then return end
	font = WG.fonts.getFont()
	local draw = WG.FlowUI.Draw
	UiSlider, UiSliderKnob = draw.Slider, draw.SliderKnob
	local name, active, elapsed, duration, master, music, revision = backend.GetPlaybackState()
	if name ~= currentTrackDisplayName or revision ~= trackRevision then
		currentTrackDisplayName, trackScrollStarted, trackRevision = name, os.clock(), revision
	end
	if master ~= volume or music ~= maxMusicVolume then updateDrawing = true end
	playing, playedTime, totalTime, volume, maxMusicVolume = active, elapsed, duration, master, music
	if updateDrawing then layoutMusicControls(); updateDrawing = false end
	local mouseX, mouseY = Spring.GetMouseState()
	mouseover = not (WG.topbar and WG.topbar.showingQuit and WG.topbar.showingQuit())
		and mouseX >= left and mouseX <= right and mouseY >= bottom and mouseY <= top
	local flow = WG.FlowUI
	S.cachedPaint(self.paintCache, "musicBackground", paintBackground, draw.Element, left, bottom, right, top,
		flow.vsx, flow.vsy, flow.scale, flow.elementPadding, flow.elementCorner, flow.tileSize, flow.tileOpacity, flow.opacity)
	if mouseover and totalTime > 0 then
		local progress = math.max(0, math.min(1, playedTime / totalTime))
		glColor(1, 1, 1, 0.12)
		gl.Rect(left + 2 * widgetScale, bottom + 2 * widgetScale,
			left + (right - left - 4 * widgetScale) * progress + 2 * widgetScale, bottom + 4 * widgetScale)
	end
	local playingTrack = playing and volume > 0 and playedTime < totalTime
	S.cachedPaint(self.paintCache, "musicControls", drawContent, buttons.playpause, buttons.musicvolume[5], buttons.volume[5],
		playing, playingTrack, mouseover, draggingSlider, UiSlider, UiSliderKnob)
	drawScrollingTrackName()
	drawWindowGrips(self)
end

local function overButton(rect, x, y, margin)
	return x >= rect[1] - margin and x <= rect[3] + margin and y >= rect[2] and y <= rect[4]
end

local function moveFader(x)
	local rect = buttons[draggingSlider]
	backend.SetFaderPosition(draggingSlider, math.max(0, math.min(1, (x - rect[1]) / (rect[3] - rect[1]))))
end

function widget:MousePress(x, y, button)
	if not overMusic(x, y) then return false end
	local dock = not backend and self:GetStockDock()
	if button == 1 and (not dock or y < dock[1]) and S.cornerDirection(x, y, left, bottom, right, widgetScale) then
		local width = Spring.GetViewGeometry()
		local baseScale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 240)
		musicShell.beginResize(musicWindow, x, y, (top - bottom) / baseScale, baseScale)
		return true
	end
	if not backend then
		if button == 3 or (button == 1 and x < dock[2]) then
			musicShell.beginDrag(musicWindow, x, y)
			return true
		end
		return false
	end
	if not buttons.playpause then return false end
	if button == 3 or (button == 1 and (x <= left + 12 * widgetScale or x >= buttons.volume[3] + 4 * widgetScale)) then
		musicShell.beginDrag(musicWindow, x, y)
		return true
	end
	if button ~= 1 then return false end
	local margin = 3.3 * widgetScale
	if overButton(buttons.musicvolume, x, y, margin) then
		draggingSlider = "musicvolume"
	elseif overButton(buttons.volume, x, y, margin) then
		draggingSlider = "volume"
	elseif overButton(buttons.playpause, x, y, 0) then
		backend.TogglePlayback()
	elseif overButton(buttons.next, x, y, 0) then
		backend.NextTrack()
	end
	if draggingSlider then moveFader(x) end
	return true
end

function widget:MouseMove(x, y)
	if musicWindow.resize or musicWindow.dragX then
		local resizing = musicWindow.resize ~= nil
		musicShell.move(musicWindow, self, x, y, 210, 22, 280, 26)
		updatePosition()
		if resizing then return true end
	elseif draggingSlider and backend then
		moveFader(x)
		return true
	end
end

function widget:MouseRelease(x, y, button)
	if musicWindow.resize or musicWindow.dragX then
		musicShell.release(musicWindow)
		return true
	end
	draggingSlider = nil
end

function widget:GetConfigData()
	local config = { showGUI = showGUI }
	config.scouterWindow = { x = musicWindow.x, y = musicWindow.y, width = musicWindow.width, height = musicWindow.height }
	return config
end

function widget:SetConfigData(config)
	showGUI = config.showGUI ~= false
	local saved = config.scouterWindow
	if type(saved) == "table" and type(saved.x) == "number" and type(saved.y) == "number" then
		musicWindow.x, musicWindow.y, musicWindow.width = saved.x, saved.y, math.max(210, tonumber(saved.width) or 240)
		musicWindow.height = math.max(22, tonumber(saved.height) or 26)
	end
end

function widget:Shutdown()
	WG.scouterMusicWindow = nil
	if backend then backend.SetExternalToolbar(false) end
	backend = nil
end

return widget
end


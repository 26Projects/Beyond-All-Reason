S.factories.camera = function(widget)
local backend, legacySettings
local viewButton, cameraButton, tvButton
local playerView, tracking, tvLabel

local function connectBackend()
	local playerTV = WG.playertv
	if playerTV == backend then return end
	if backend then backend.SetExternalToolbar(false) end
	backend = nil
	if not playerTV or not playerTV.SetExternalToolbar or not playerTV.GetToolbarState
		or not playerTV.TogglePlayerView or not playerTV.TogglePlayerCamera or not playerTV.TogglePlayerTV then return end
	backend = playerTV
	backend.SetExternalToolbar(true)
	if legacySettings and backend.RestoreToolbarSettings then
		backend.RestoreToolbarSettings(legacySettings)
		legacySettings = nil
	end
end

local function paintCameraButton(button, buttonFont, l, b, r, t, label, active, ready, scale, maxSize)
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	button(l, b, r, t)
	if active or ready then
		gl.Color(active and 0.62 or 0.06, active and 0.09 or 0.48, 0.10, 0.75)
		gl.Rect(l + scale, b + scale, r - scale, t - scale)
	end
	local size = math.min(maxSize, (r - l - 4 * scale) / math.max(1, buttonFont:GetTextWidth(label)))
	gl.Color(1, 1, 1, 1)
	buttonFont:Begin()
	buttonFont:SetTextColor(1, 1, 1, 1)
	buttonFont:SetOutlineColor(0, 0, 0, 1)
	buttonFont:Print(label, (l + r) / 2, (t + b) / 2 - size * 0.33, size, "oc")
	buttonFont:End()
end

local function toolbarCameraButton(key, bounds, label, active, ready, scale)
	local l, b, r, t = unpack(bounds)
	local flow = WG.FlowUI
	S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, key, paintCameraButton,
		flow.Draw.Button, WG.fonts.getFont(), l, b, r, t, label, active, ready, scale, S.headerTextSize(scale, 10) * scale,
		flow.vsx, flow.vsy, flow.scale, flow.buttonPadding, flow.elementCorner, flow.opacity)
end

local function layoutButtons()
	viewButton, cameraButton, tvButton = nil, nil, nil
	if not backend then return end
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot("camera")
	if not slot then return end
	local spectator, view, showTV, showCamera, active, label = backend.GetToolbarState()
	if not spectator then return end
	playerView, tracking, tvLabel = view, active, label
	local top, left, bottom, right, scale = unpack(slot)
	if showTV then
		tvButton = { right - 56 * scale, bottom, right, top }
		right = right - 60 * scale
	end
	if showCamera then
		cameraButton = { right - 94 * scale, bottom, right, top }
		right = right - 98 * scale
	end
	viewButton = { math.max(left, right - 86 * scale), bottom, right, top }
	return scale
end

local function overButton(button, x, y)
	return button and x >= button[1] and x <= button[3] and y >= button[2] and y <= button[4]
end

function widget:Initialize()
	connectBackend()
end

function widget:Update()
	connectBackend()
end

function widget:DrawScreen()
	local scale = layoutButtons()
	if not scale then return end
	toolbarCameraButton("playerView", viewButton, BAR.I18N(playerView and "ui.playerTV.globalView" or "ui.playerTV.playerView"),
		playerView, false, scale)
	if cameraButton then
		toolbarCameraButton("playerCamera", cameraButton, BAR.I18N("ui.playerTV.playerCamera"), false, false, scale)
	end
	if tvButton then
		toolbarCameraButton("playerTV", tvButton, BAR.I18N(tvLabel), tracking, not tracking, scale)
	end
end

function widget:IsAbove(x, y)
	layoutButtons()
	return overButton(viewButton, x, y) or overButton(cameraButton, x, y) or overButton(tvButton, x, y)
end

function widget:MousePress(x, y, button)
	layoutButtons()
	local toggle
	if overButton(tvButton, x, y) then toggle = backend.TogglePlayerTV
	elseif overButton(viewButton, x, y) then toggle = backend.TogglePlayerView
	elseif overButton(cameraButton, x, y) then toggle = backend.TogglePlayerCamera end
	if not toggle then return false end
	if button == 1 then toggle() end
	return true
end

function widget:SetConfigData(config)
	if not config.usesNativePlayerTV then legacySettings = config end
end

function widget:GetConfigData()
	return legacySettings or { usesNativePlayerTV = true }
end

function widget:Shutdown()
	if backend then backend.SetExternalToolbar(false) end
	backend = nil
end

return widget
end


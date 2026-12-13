S.windowControls = {
	{ "events", "events", "Scouter Events" }, { "teamArmy", "team_armies", "Team Armies" },
	{ "player", "player_details", "Player Details" }, { "info", "unit_details", "Unit Details" },
	{ "chat", "chat_window", "Chat" }, { "music", "music_window", "Music" },
	{ "clock", "game_clock", "Game Clock" }, { "totals", "unit_totals", "Unit Totals" },
	{ "indicators", "wind_commanders", "Wind and Commanders" }, { "camera", "player_camera", "Player Camera" },
	{ "clear", "clear_markers", "Clear Map Markers" }, { "rejoin", "catchup", "Catch-up Progress" },
	{ "vote", "vote_window", "Votes and Team Resign" },
}
S.drawOrder = { "core", "music", "clear", "info", "chat", "player", "teamArmy", "rejoin", "events", "vote", "replay" }
S.mouseOrder = { "replay", "vote", "events", "teamArmy", "player", "chat", "indicators", "info", "camera", "clear", "music", "core" }
if Spring.IsReplay() then
	S.windowControls[#S.windowControls + 1] = { "replay", "replay_controls", "Replay Controls" }
end
S.wheelOrder = { "events", "teamArmy", "player", "chat", "core" }
function S.visibleChild(key)
	local child = S.children[key]
	if child and not child.disabled and (key == "core" or not S.hiddenWindows[key]) and (not S.headerComponents[key] or S.headerVisible(key)) then return child end
end

local toolbarReadouts = { "clock", "totals", "indicators" }

function S.drawToolbarReadouts(collapsed)
	if not collapsed then
		for _, key in ipairs(toolbarReadouts) do
			local child = S.visibleChild(key)
			if child then child:DrawScreen() end
		end
	end
	local camera = S.visibleChild("camera")
	if camera then camera:DrawScreen() end
end

function S.forward(name, ...)
	if S.phase ~= "active" then return end
	for _, key in ipairs(S.componentOrder) do
		local child = S.children[key]
		if child and not child.disabled and child[name] then child[name](child, ...) end
	end
end

function S.inPosition(position, x, y)
	return position and x >= position[2] and x <= position[4] and y >= position[3] and y <= position[1]
end

function S.headerVisible(key)
	local hud = WG.spectatorHUD
	if not hud then return false end
	local section = key == "clock" and "gameinfo" or key == "totals" and "unittotals" or key == "clear" and "clearmapmarks" or key
	return hud.GetHeaderSlot and hud.GetHeaderSlot(section) ~= nil
end

function widget:Initialize()
	S.phase = "idle"
end

function widget:Shutdown()
	S.stopComponents()
end

local function profilePanel(key)
	local panel = S.profile.panels[key]
	if not panel then
		panel = { draw = 0, draws = 0, hit = 0, hits = 0, rebuilds = 0 }
		S.profile.panels[key] = panel
	end
	return panel
end

local function finishProfile()
	local profile = S.profile
	local elapsed = math.max(0.001, Spring.DiffTimers(Spring.GetTimer(), profile.start))
	Spring.Echo(string.format("[Scouter profile] %.1fs, frame %d to %d, %.1f FPS average",
		elapsed, profile.frame, Spring.GetGameFrame(), profile.draws / elapsed))
	for _, key in ipairs(S.componentOrder) do
		local panel = profile.panels[key]
		if panel then
			Spring.Echo(string.format("[Scouter profile] %s draw %.2f ms/s (%d), hit %.2f ms/s (%d), cache rebuilds %d",
				key, panel.draw * 1000 / elapsed, panel.draws, panel.hit * 1000 / elapsed, panel.hits, panel.rebuilds))
		end
	end
	S.profile = nil
end

function widget:Update(dt)
	if S.reloadRequested then
		S.reloadRequested = nil
		S.phase = "reloading"
		Spring.SendCommands("luaui reload")
		return
	end
	if S.phase == "reloading" then return end
	if S.profile and Spring.DiffTimers(Spring.GetTimer(), S.profile.start) >= 10 then finishProfile() end
	S.tickTakeover()
	if S.reloadRequested then return end
	if S.phase == "active" then S.updateResolution(dt) end
	S.applySelection()
	S.forward("Update", dt)
end

function widget:DrawScreen()
	if Spring.IsGUIHidden() then return end
	if S.phase == "active" and not S.minimapSampled then
		S.readMinimap()
		S.minimapSampled = not S.minimap.maximized
	end
	S.drawEpoch = S.drawEpoch + 1
	if S.minimap.maximized then return end
	if S.profile then S.profile.draws = S.profile.draws + 1 end
	if S.phase == "active" then
		for _, key in ipairs(S.drawOrder) do
			local child = S.visibleChild(key)
			if child and child.DrawScreen then
				child.paintCache = child.paintCache or {}
				S.paintOwner, S.paintIndex = child, 1
				if S.profile then
					local panel, start = profilePanel(key), Spring.GetTimer()
					S.profilePanel = panel
					child:DrawScreen()
					S.profilePanel = nil
					panel.draw, panel.draws = panel.draw + Spring.DiffTimers(Spring.GetTimer(), start), panel.draws + 1
				else
					child:DrawScreen()
				end
				S.paintOwner = nil
			end
		end
	end
	S.drawControl()
end

local function isAbovePanel(child, key, x, y, useDrawnBounds)
	local bounds = useDrawnBounds and child.snapBounds
	if bounds and bounds.hitBottom and bounds.epoch == S.drawEpoch
		and (x < bounds.left or x > bounds.right or y < bounds.hitBottom or y > bounds.top) then return false end
	if not S.profile then return child:IsAbove(x, y) end
	local panel, start = profilePanel(key), Spring.GetTimer()
	local hit = child:IsAbove(x, y)
	panel.hit, panel.hits = panel.hit + Spring.DiffTimers(Spring.GetTimer(), start), panel.hits + 1
	return hit
end

function S.windowAt(x, y, useDrawnBounds)
	if S.phase ~= "active" then return end
	for _, key in ipairs(S.mouseOrder) do
		local child = S.visibleChild(key)
		if child and child.IsAbove and isAbovePanel(child, key, x, y, useDrawnBounds) then return child, key end
		if child and key == "camera" and WG.playertv and S.inPosition(WG.playertv.GetPosition(), x, y) then return child end
	end
end

function widget:IsAbove(x, y)
	if S.overMinimap(x, y) then return false end
	return S.overControl(x, y) or S.windowAt(x, y, true) ~= nil
end

function widget:GetTooltip(x, y)
	if S.overMinimap(x, y) then return "" end
	if S.overControl(x, y) then return BAR.I18N("ui.scouter.menu_hint", { default = "Enable Scouter or restore the original BAR interface." }) end
	local child, key = S.windowAt(x, y)
	if key and S.overFontSlider(key, x, y) then
		return BAR.I18N("ui.scouter.font_slider_hint", { default = "Drag to set the font size. Right-click to restore automatic scaling." })
	end
	return child and child.GetTooltip and child:GetTooltip(x, y) or ""
end

function widget:MousePress(x, y, button)
	if S.overMinimap(x, y) then return false end
	if button == 1 and S.overControl(x, y) then S.controlPressed = true; return true end
	if S.phase ~= "active" then return false end
	for _, key in ipairs(S.mouseOrder) do
		local child = S.visibleChild(key)
		if child and (button == 1 or button == 3) and S.overFontSlider(key, x, y) then
			if button == 3 then
				S.setManualFontSize(key, nil)
			else
				local slider = S.fontSliders[key]
				S.fontSliderDrag = { key = key, left = slider.left, right = slider.right }
				S.dragFontSlider(x)
			end
			return true
		end
		if child and child.MousePress and child:MousePress(x, y, button) then
			S.mouseOwner = child
			return true
		end
	end
	return false
end

function widget:MouseMove(...)
	if S.fontSliderDrag then S.dragFontSlider(...); return true end
	if S.mouseOwner and S.mouseOwner.MouseMove then
		return S.mouseOwner:MouseMove(...)
	end
end

function widget:MouseRelease(x, y, button)
	if S.fontSliderDrag then S.fontSliderDrag = nil; return true end
	if S.controlPressed then
		S.controlPressed = nil
		if button == 1 and S.overControl(x, y) then S.requestToggle() end
		return
	end
	local owner = S.mouseOwner
	S.mouseOwner = nil
	if owner and owner.MouseRelease then return owner:MouseRelease(x, y, button) end
end

function widget:MouseWheel(up, ...)
	if S.overMinimap(Spring.GetMouseState()) then return false end
	if S.phase ~= "active" then return false end
	for _, key in ipairs(S.wheelOrder) do
		local child = S.visibleChild(key)
		if child and child.MouseWheel and child:MouseWheel(up, ...) then return true end
	end
	return false
end

for _, name in ipairs({ "KeyPress", "KeyRelease", "TextInput" }) do
	widget[name] = function(_, ...)
		local chat = S.phase == "active" and S.visibleChild("chat")
		if chat and chat[name] then return chat[name](chat, ...) end
		return false
	end
end

function widget:TextCommand(command)
	if command == "scouterprofile" and S.phase == "active" then
		S.profile = { start = Spring.GetTimer(), frame = Spring.GetGameFrame(), panels = {}, draws = 0 }
		Spring.Echo("[Scouter profile] Sampling for 10 seconds")
		return true
	end
	if command == "scouter" or command == "spectatorhud" then
		S.requestToggle()
		return true
	end
end

function widget:GetConfigData()
	local config = S.children.core and S.children.core:GetConfigData() or S.preferences
	for key, child in pairs(S.children) do
		if key ~= "core" and child.GetConfigData then S.saved[key] = child:GetConfigData() end
	end
	S.saveResolutionLayout()
	config.standalone = { version = 3, components = S.saved, hiddenWindows = S.hiddenWindows, largeFonts = S.fontMultiplier > 1,
		layoutResolution = S.layoutResolution, resolutionLayouts = S.resolutionLayouts, customDefaultLayouts = S.customDefaultLayouts,
		manualFontSizes = S.manualFontSizes }
	for _, key in ipairs({ "widgetScale", "widgetConfig", "metricsEnabled", "oneTimeEcostatsEnableDone" }) do
		config[key] = S.legacy[key]
	end
	return config
end

function widget:SetConfigData(config)
	if type(config) ~= "table" then return end
	S.legacy = config
	if config.vertical ~= nil or config.standalone then
		S.preferences, S.hasCoreLayout = config, true
	end
	local saved = config.standalone
	if type(saved) == "table" then
		S.saved = type(saved.components) == "table" and saved.components or {}
		S.layoutResolution = type(saved.layoutResolution) == "string" and saved.layoutResolution or nil
		S.resolutionLayouts = type(saved.resolutionLayouts) == "table" and saved.resolutionLayouts or {}
		S.customDefaultLayouts = type(saved.customDefaultLayouts) == "table" and saved.customDefaultLayouts or {}
		local activeLayout = S.layoutResolution and S.resolutionLayouts[S.layoutResolution]
		local activeFonts = type(activeLayout) == "table" and activeLayout.fontSizes
		S.manualFontSizes = S.readLayoutFontSizes(activeFonts or saved.manualFontSizes)
		local hidden = type(activeLayout) == "table" and activeLayout.hiddenWindows or saved.hiddenWindows
		S.hiddenWindows = type(hidden) == "table" and S.layoutCopy(hidden) or {}
		local largeFonts = saved.largeFonts == true
		if type(activeLayout) == "table" and type(activeLayout.largeFonts) == "boolean" then largeFonts = activeLayout.largeFonts end
		S.fontMultiplier = largeFonts and 1.25 or 1
		if (tonumber(saved.version) or 0) < 3 then
			S.preferences.bold = true
			for _, key in ipairs({ "player", "teamArmy" }) do
				if type(S.saved[key]) == "table" then S.saved[key].bold = true end
			end
			for _, key in ipairs({ "info", "chat" }) do
				local component = S.saved[key]
				if type(component) == "table" and type(component.scouterWindow) == "table" then
					component.scouterWindow.bold = true
				end
			end
		end
	end
end

function widget:ViewResize(...)
	S.minimapSampled = false
	return S.forward("ViewResize", ...)
end

for _, name in ipairs({ "LanguageChanged", "PlayerChanged", "TeamDied", "GameFrame", "GameStart", "GameOver", "GameProgress",
	"SettingChanged", "SelectionChanged", "UnitCreated", "UnitDestroyed", "UnitDamaged", "UnitFinished", "UnitGiven", "UnitTaken",
	"UnitFromFactory", "UnitEnteredLos", "UnitLeftLos", "MapDrawCmd", "AddConsoleLine", "RecvLuaMsg", "PlayerAdded", "FontsChanged", "ApmEvent" }) do
	widget[name] = function(_, ...) return S.forward(name, ...) end
end

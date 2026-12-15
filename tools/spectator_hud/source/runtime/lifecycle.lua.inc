function S.activeNativeWidgets()
	local files = widgetHandler:GetActiveWidgetFiles()
	assert(type(files) == "table", "Spectator HUD requires BAR's active-widget inventory API")
	local result = {}
	for _, file in ipairs(files) do
		local basename = file:lower():gsub("\\", "/"):match("([^/]+)%.lua$")
		local name = S.nativeWidgets[basename]
		if name then result[name] = true end
	end
	return result
end

function S.componentHandler(component)
	return setmetatable({
		RemoveWidget = function() component.disabled = true end,
		RemoveCallIn = function(_, name) component[name] = nil end,
		UpdateCallIn = function() end,
		RegisterGlobal = function(_, name, callback) return widgetHandler:RegisterGlobal(name, callback) end,
		DeregisterGlobal = function(_, name) return widgetHandler:DeregisterGlobal(name) end,
		AddAction = function(_, ...) return widgetHandler:AddAction(...) end,
		RemoveAction = function(_, ...) return widgetHandler:RemoveAction(...) end,
	}, { __index = function(_, key)
		local value = widgetHandler[key]
		if type(value) == "function" then return function(_, ...) return value(widgetHandler, ...) end end
		return value
	end })
end

function S.selectPlayer(playerID)
	if not Spring.GetSpectatingState() then return false end
	local name, _, spectator, teamID, _, _, _, _, _, _, options = Spring.GetPlayerInfo(playerID)
	if not name then return false end
	local alt, ctrl = Spring.GetModKeyState()
	if ctrl then
		Spring.SendCommands("toggleignore " .. ((options and options.accountid) or name))
		return true
	elseif alt then
		for offset = 1, 5 do
			local index = ((S.lastPip or 0) + offset - 1) % 5 + 1
			local pip = WG["pip" .. index]
			if pip and pip.TrackPlayer and pip.TrackPlayer(playerID) then S.lastPip = index; break end
		end
		return true
	end
	if spectator then
		S.selection, S.lastPlayer = nil, nil
		if WG.lockcamera and WG.lockcamera.SetPlayerID then WG.lockcamera.SetPlayerID(playerID) end
		return true
	end
	local now = os.clock()
	if S.lastPlayer == playerID and now - S.lastClick < 0.4 then
		S.selection = nil
		if WG.lockcamera and WG.lockcamera.SetPlayerID then WG.lockcamera.SetPlayerID(playerID) end
		S.lastPlayer = nil
	else
		S.selection = { player = playerID, team = teamID, time = now }
		S.lastPlayer = playerID
	end
	S.lastClick = now
	return true
end

function S.applySelection()
	local selection = S.selection
	if not selection or os.clock() - selection.time <= 0.4 then return end
	S.selection = nil
	local _, _, spectator, teamID = Spring.GetPlayerInfo(selection.player)
	if spectator or teamID ~= selection.team then return end
	local mode = Spring.GetMapDrawMode()
	Spring.SendCommands("specteam " .. teamID)
	if mode == "los" and Spring.GetMapDrawMode() ~= "los" then Spring.SendCommands("togglelos") end
	if WG.lockcamera and WG.lockcamera.GetPlayerID and WG.lockcamera.GetPlayerID() then
		WG.lockcamera.SetPlayerID(selection.player)
	end
end

function S.startComponents()
	local width, height = Spring.GetViewGeometry()
	local preset = S.defaultLayout(width, height)
	local uiScale = math.max(0.4, Spring.GetConfigFloat("ui_scale", 1))
	local resolution = S.resolutionKey(width, height)
	local changedResolution = S.layoutResolution and S.layoutResolution ~= resolution
	local needsDefaults = not S.hasCoreLayout
	local snapshot = S.resolutionLayouts[resolution] or S.customDefaultLayouts[resolution]
	if changedResolution then S.saveResolutionLayout() end
	if changedResolution or needsDefaults then
		snapshot = S.resolveLayout(preset, width, height, uiScale, snapshot)
		S.restoreLayoutFonts(snapshot)
		local hidden = type(snapshot) == "table" and snapshot.hiddenWindows
		S.hiddenWindows = type(hidden) == "table" and S.layoutCopy(hidden) or {}
	end
	if not S.hasCoreLayout then
		S.preferences = S.defaultPanelConfig(preset, "core", width, height, uiScale)
		S.hasCoreLayout = true
	end
	S.preferences.visible = true
	S.playerAPI = {
		SelectPlayer = S.selectPlayer,
		GetSelectedTeam = function() return S.selection and S.selection.team or Spring.GetLocalTeamID() end,
		GetPosition = function()
			local music = S.children.music
			local stockDock = music and music.GetStockDock and music:GetStockDock()
			if stockDock then return stockDock end
			local hud = WG.spectatorHUD
			local position = hud and hud.GetPosition and hud.GetPosition() or { 0, 0, 0, 0, 1 }
			return { position[1], position[2], position[1], position[4], position[5] }
		end,
	}
	WG.advplayerlist_api = S.playerAPI
	S.ownedAPIs = { advplayerlist_api = S.playerAPI }
	for _, key in ipairs(S.componentOrder) do
		local component = {}
		component._handler = S.componentHandler(component)
		S.children[key] = component
		S.factories[key](component)
		if component.SetConfigData then
			local config = key == "core" and S.preferences or S.saved[key] or S.defaultPanelConfig(preset, key, width, height, uiScale)
			if (changedResolution or needsDefaults) and type(snapshot) == "table" and (config or snapshot[key]) then
				config = S.applyLayoutGeometry(key, config or {}, snapshot, preset, width, height, uiScale, true)
			end
			if config then component:SetConfigData(config) end
		end
		component.initialized = true
		if component.Initialize then component:Initialize() end
		local apiName = S.componentAPIs[key]
		if apiName then S.ownedAPIs[apiName] = WG[apiName] end
	end
	S.layoutResolution, S.pendingResolution = resolution, nil
	S.phase = "active"
	local selected = Spring.GetSelectedUnits and Spring.GetSelectedUnits() or {}
	if S.children.info.SelectionChanged then S.children.info:SelectionChanged(selected) end
end

function S.stopComponents()
	S.mouseOwner, S.selection, S.lastPlayer = nil, nil, nil
	for index = #S.componentOrder, 1, -1 do
		local key = S.componentOrder[index]
		local component = S.children[key]
		if component then
			if component.GetConfigData then
				local ok, config = pcall(component.GetConfigData, component)
				if ok then if key == "core" then S.preferences = config else S.saved[key] = config end end
			end
			if component.initialized and component.Shutdown then
				local ok, message = pcall(component.Shutdown, component)
				if not ok then Spring.Echo("Spectator HUD cleanup: " .. tostring(message)) end
			end
			S.deletePaintCache(component.paintCache)
			S.children[key] = nil
			if S.clearGlobals[key] then S.clearGlobals[key]() end
		end
	end
	if WG.advplayerlist_api == S.playerAPI then WG.advplayerlist_api = nil end
	for key, api in pairs(S.ownedAPIs or {}) do if WG[key] == api then WG[key] = nil end end
	S.ownedAPIs = nil
	S.playerAPI = nil
	S.phase = "idle"
end

function S.wantsTakeover()
	return Spring.GetSpectatingState() and Spring.GetConfigInt(S.enabledKey, 1) == 1
end

function S.requestToggle()
	if S.reloadRequested or S.phase == "reloading" then return end
	Spring.SetConfigInt(S.enabledKey, Spring.GetConfigInt(S.enabledKey, 1) == 1 and 0 or 1)
	S.reloadRequested = true
end

function S.tickTakeover()
	if not S.wantsTakeover() then
		if S.phase == "active" then
			S.reloadRequested = true
		elseif S.saved.chat and S.restoreStockChatDisplay(S.saved.chat.stockDisplay) then
			S.saved.chat.stockDisplay = nil
		end
		return
	end
	if S.phase == "idle" then
		local active = S.activeNativeWidgets()
		if next(active) then
			S.reloadRequested = true
			return
		end
		S.startComponents()
	end
end


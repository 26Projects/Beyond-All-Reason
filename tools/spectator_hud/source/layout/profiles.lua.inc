S.legacy = {}
S.resolutionLayouts, S.customDefaultLayouts = {}, {}
S.layoutFields = {
	core = { "x", "y", "windowWidths", "windowHeights" },
	events = { "x", "y", "width", "height" },
	teamArmy = { "x", "y", "width", "height", "orientationSizes", "layoutVersion" },
	player = { "x", "y", "width", "height", "orientationSizes", "placementVersion" },
	chat = { "x", "y", "width", "height" },
	info = { "x", "y", "width", "height" },
	music = { "x", "y", "width", "height" },
	vote = { "x", "y" },
	replay = { "x", "y" },
	help = { "x", "y", "width", "height" },
}

function S.layoutCopy(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, entry in pairs(value) do copy[key] = S.layoutCopy(entry) end
	return copy
end

function S.resolutionKey(width, height)
	return width .. "x" .. height
end

function S.builtInLayout(preset, width, height, uiScale)
	local source = S.builtInLayouts[S.resolutionKey(preset.width, preset.height)]
	if not source then return end
	local snapshot = S.layoutCopy(source.layout)
	local horizontal = width / source.width * source.uiScale / uiScale
	local vertical = height / source.height * source.uiScale / uiScale
	local function resizePanel(panel, baselineHeight)
		if panel.width then panel.width = panel.width * horizontal end
		if panel.height then panel.height = baselineHeight + (panel.height - baselineHeight) * vertical end
	end
	for key in pairs(S.layoutFields) do
		local panel = snapshot[key]
		if panel then
			local baselineHeight = key == "teamArmy" and 92 or 0
			resizePanel(panel, baselineHeight)
			for _, size in pairs(panel.orientationSizes or {}) do resizePanel(size, baselineHeight) end
			for mode, size in pairs(panel.windowWidths or {}) do panel.windowWidths[mode] = size * horizontal end
			for mode, size in pairs(panel.windowHeights or {}) do panel.windowHeights[mode] = size * vertical end
		end
	end
	return snapshot
end

function S.resolveLayout(preset, width, height, uiScale, snapshot)
	local defaults = S.builtInLayout(preset, width, height, uiScale)
	if not snapshot then return defaults end
	if not defaults then return snapshot end
	local resolved = S.layoutCopy(snapshot)
	for key in pairs(S.layoutFields) do
		if type(resolved[key]) ~= "table" then resolved[key] = defaults[key] end
	end
	return resolved
end

function S.layoutContainer(key, config)
	if key == "chat" or key == "info" or key == "music" then return config.scouterWindow end
	return config
end

function S.readLayoutFontSizes(sizes)
	local fonts = {}
	for key, value in pairs(type(sizes) == "table" and sizes or {}) do
		if type(value) == "number" and value >= 10 and value <= 24 then fonts[key] = math.floor(value + 0.5) end
	end
	return fonts
end

S.layoutCollapseFields = {
	core = "hidden",
	events = "hidden",
	teamArmy = "hidden",
	player = "hidden",
	info = "hidden",
	chat = "hideBody",
	replay = "hidden",
}

S.layoutDisplayOptions = {
	core = { "showResources", "showValues", "showFocus", "playerIdentityOptions", "rosterNameModes", "bold", "scaleMultiplier" },
	chat = { "showTimestamps", "nameMode", "bold" },
	player = { "showLabs", "showUnits", "nameMode", "bold" },
	teamArmy = { "showLabels", "showMetrics", "bold", "comparePlayers", "barVisibility" },
	info = { "bold" },
	events = { "bold" },
	replay = { "bold" }, help = { "bold" },
}
S.layoutNativeDisplayOptions = {
	info = { "showBuilderBuildlist", "displayMapPosition", "alwaysShow" },
	music = { "showGUI" },
}

S.layoutOpacityFields = {
	core = "transparency",
	chat = "transparency",
	events = "opacity",
	teamArmy = "opacity",
	player = "opacity",
	info = "opacity",
	replay = "opacity", help = "opacity",
}

function S.captureResolutionLayout()
	local snapshot = {
		fontSizes = S.readLayoutFontSizes(S.manualFontSizes),
		largeFonts = (S.fontMultiplier or 1) > 1,
		hiddenWindows = S.layoutCopy(S.hiddenWindows),
	}
	for key, fields in pairs(S.layoutFields) do
		local child = S.children[key]
		local config = child and child:GetConfigData() or (key == "core" and S.preferences or S.saved[key])
		local source = config and S.layoutContainer(key, config)
		if source then
			local geometry = {}
			for _, field in ipairs(fields) do geometry[field] = S.layoutCopy(source[field]) end
			if key == "core" or key == "teamArmy" or key == "player" then geometry.vertical = source.vertical end
			local displayOptions = S.layoutDisplayOptions[key]
			if displayOptions then
				for _, field in ipairs(displayOptions) do geometry[field] = S.layoutCopy(source[field]) end
			end
			local nativeOptions = S.layoutNativeDisplayOptions[key]
			if nativeOptions then
				geometry.nativeDisplay = {}
				for _, field in ipairs(nativeOptions) do geometry.nativeDisplay[field] = S.layoutCopy(config[field]) end
			end
			local collapseField = S.layoutCollapseFields[key]
			if collapseField then geometry[collapseField] = source[collapseField] == true end
			local opacityField = S.layoutOpacityFields[key]
			if opacityField then geometry[opacityField] = source[opacityField] end
			snapshot[key] = geometry
		end
	end
	return snapshot
end

function S.saveResolutionLayout()
	if S.layoutResolution then S.resolutionLayouts[S.layoutResolution] = S.captureResolutionLayout() end
end

function S.saveDefaultLayout()
	local width, height = Spring.GetViewGeometry()
	if width < 1 or height < 1 then return end
	local resolution = S.resolutionKey(width, height)
	S.customDefaultLayouts[resolution] = S.captureResolutionLayout()
	S.layoutDefaultSavedUntil = os.clock() + 2
end

function S.applyLayoutGeometry(key, config, snapshot, preset, width, height, uiScale, restoreVisibility)
	local fields = S.layoutFields[key]
	if not fields then return config end
	local geometry = type(snapshot) == "table" and snapshot[key]
	local savedGeometry = type(geometry) == "table" and geometry
	if not savedGeometry then
		local defaults = S.defaultPanelConfig(preset, key, width, height, uiScale)
		if not defaults then return config end
		geometry = S.layoutContainer(key, defaults)
		if key == "player" and config.vertical == false and defaults.vertical then
			geometry.width = math.max(600, geometry.width)
			geometry.x = math.max(0, 1 - geometry.width * uiScale / width - 0.02)
		elseif key == "teamArmy" and config.vertical then
			geometry.width = math.max(360, geometry.width * 0.5)
		end
	end
	local target = S.layoutContainer(key, config)
	if not target then
		target = {}
		config.scouterWindow = target
	end
	for _, field in ipairs(fields) do target[field] = S.layoutCopy(geometry[field]) end
	if (key == "events" or key == "replay") and geometry.bold == nil then target.bold = true end
	local collapseField = S.layoutCollapseFields[key]
	if restoreVisibility and collapseField then target[collapseField] = geometry[collapseField] == true end
	if savedGeometry then
		local opacityField = S.layoutOpacityFields[key]
		if opacityField and type(geometry[opacityField]) == "number" then target[opacityField] = geometry[opacityField] end
		if type(geometry.vertical) == "boolean" then target.vertical = geometry.vertical end
		local displayOptions = S.layoutDisplayOptions[key]
		if displayOptions then
			for _, field in ipairs(displayOptions) do
				if geometry[field] ~= nil then target[field] = S.layoutCopy(geometry[field]) end
			end
		end
		local nativeOptions = S.layoutNativeDisplayOptions[key]
		if nativeOptions and type(geometry.nativeDisplay) == "table" then
			for _, field in ipairs(nativeOptions) do
				if geometry.nativeDisplay[field] ~= nil then config[field] = S.layoutCopy(geometry.nativeDisplay[field]) end
			end
		end
	end
	return config
end

function S.updateResolution(dt)
	local width, height = Spring.GetViewGeometry()
	if width < 1 or height < 1 then return end
	local resolution = S.resolutionKey(width, height)
	if resolution == S.layoutResolution then
		S.pendingResolution = nil
		return
	end
	if S.pendingResolution ~= resolution then
		S.pendingResolution, S.resolutionDelay = resolution, 0.15
		return
	end
	S.resolutionDelay = S.resolutionDelay - dt
	if S.resolutionDelay > 0 then return end

	S.saveResolutionLayout()
	S.applyResolutionLayout(width, height, S.resolutionLayouts[resolution] or S.customDefaultLayouts[resolution], true, true)
end

function S.restoreLayoutFonts(snapshot)
	S.manualFontSizes = S.readLayoutFontSizes(type(snapshot) == "table" and snapshot.fontSizes)
	if type(snapshot) == "table" and type(snapshot.largeFonts) == "boolean" then
		S.fontMultiplier = snapshot.largeFonts and 1.25 or 1
	end
end

function S.applyResolutionLayout(width, height, snapshot, restoreFonts, restoreVisibility)
	local preset = S.defaultLayout(width, height)
	local uiScale = math.max(0.4, Spring.GetConfigFloat("ui_scale", 1))
	local saved = snapshot
	snapshot = S.resolveLayout(preset, width, height, uiScale, snapshot)
	if not saved and snapshot then restoreFonts, restoreVisibility = true, true end
	if restoreFonts then S.restoreLayoutFonts(snapshot) end
	if restoreVisibility then
		local hidden = type(snapshot) == "table" and snapshot.hiddenWindows
		S.hiddenWindows = type(hidden) == "table" and S.layoutCopy(hidden) or {}
	end
	for _, key in ipairs(S.componentOrder) do
		local child = S.children[key]
		if S.layoutFields[key] and child and child.GetConfigData and child.SetConfigData then
			child:SetConfigData(S.applyLayoutGeometry(key, child:GetConfigData(), snapshot, preset, width, height, uiScale, restoreVisibility))
		end
	end
	local info = S.children.info
	if info and info.ViewResize then info:ViewResize() end
	S.layoutResolution, S.pendingResolution = S.resolutionKey(width, height), nil
end

function S.resetResolutionLayout()
	local width, height = Spring.GetViewGeometry()
	if width < 1 or height < 1 then return end
	local resolution = S.resolutionKey(width, height)
	if S.layoutResolution ~= resolution then S.saveResolutionLayout() end
	S.resolutionLayouts[resolution] = nil
	local snapshot = S.customDefaultLayouts[resolution]
	S.applyResolutionLayout(width, height, snapshot,
		type(snapshot) == "table" and type(snapshot.fontSizes) == "table",
		type(snapshot) == "table" and type(snapshot.hiddenWindows) == "table")
end


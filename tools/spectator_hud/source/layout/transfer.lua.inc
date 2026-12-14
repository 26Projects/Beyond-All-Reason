S.layoutFile = "LuaUI/Config/scouter-layouts.json"
S.layoutFileLimit = 256 * 1024

function S.layoutNumber(value, lower, upper)
	if type(value) == "number" and value >= lower and value <= upper then return value end
end

function S.cleanLayoutSnapshot(source)
	if type(source) ~= "table" or type(source.core) ~= "table" then return end
	local result = {
		fontSizes = {},
		hiddenWindows = {},
		largeFonts = source.largeFonts == true,
	}
	local fonts = S.readLayoutFontSizes(source.fontSizes)
	for key in pairs(S.layoutOpacityFields) do result.fontSizes[key] = fonts[key] end
	for _, entry in ipairs(S.windowControls) do
		local key = entry[1]
		if type(source.hiddenWindows) == "table" and source.hiddenWindows[key] == true then result.hiddenWindows[key] = true end
	end
	if type(source.hiddenWindows) == "table" and source.hiddenWindows.replay == true then result.hiddenWindows.replay = true end
	for key, fields in pairs(S.layoutFields) do
		local input = source[key]
		if type(input) == "table" then
			local panel = {}
			for _, field in ipairs(fields) do
				local value = input[field]
				if field == "x" or field == "y" then
					panel[field] = S.layoutNumber(value, 0, 1)
				elseif field == "windowWidths" or field == "windowHeights" or field == "orientationSizes" then
					if type(value) == "table" then
						panel[field] = {}
						for _, mode in ipairs({ "vertical", "horizontal" }) do
							local saved = value[mode]
							if field == "orientationSizes" then
								if type(saved) == "table" then
									local width = S.layoutNumber(saved.width, 1, 32768)
									local height = S.layoutNumber(saved.height, 1, 32768)
									if width and height then panel[field][mode] = { width = width, height = height } end
								end
							else
								panel[field][mode] = S.layoutNumber(saved, 1, 32768)
							end
						end
					end
				else
					panel[field] = S.layoutNumber(value, 1, 32768)
				end
			end
			local collapse = S.layoutCollapseFields[key]
			if collapse and type(input[collapse]) == "boolean" then panel[collapse] = input[collapse] end
			local opacity = S.layoutOpacityFields[key]
			if opacity then panel[opacity] = S.layoutNumber(input[opacity], 0, 1) end
			if type(input.vertical) == "boolean" then panel.vertical = input.vertical end
			for _, field in ipairs(S.layoutDisplayOptions[key] or {}) do
				local value = input[field]
				if field == "rosterNameModes" or field == "playerIdentityOptions" then
					if type(value) == "table" then
						panel[field] = {}
						for _, mode in ipairs({ "vertical", "horizontal" }) do
							local saved = value[mode]
							if field == "rosterNameModes" then
								if saved == "Full" or saved == "Short" or saved == "Color" then panel[field][mode] = saved end
							elseif type(saved) == "table" then
								panel[field][mode] = {}
								for _, icon in ipairs({ "ping", "flag", "rank", "skill" }) do
									if type(saved[icon]) == "boolean" then panel[field][mode][icon] = saved[icon] end
								end
							end
						end
					end
				elseif field == "barVisibility" and type(value) == "table" then
					panel[field] = {}
					for key, enabled in pairs(value) do
						if type(key) == "string" and #key <= 32 and type(enabled) == "boolean" then panel[field][key] = enabled end
					end
				elseif field == "nameMode" then
					if value == "Full" or value == "Short" or value == "Color" then panel[field] = value end
				elseif field == "scaleMultiplier" then
					panel[field] = S.layoutNumber(value, 0.75, 1.5)
				elseif type(value) == "boolean" then
					panel[field] = value
				end
			end
			if type(input.nativeDisplay) == "table" and S.layoutNativeDisplayOptions[key] then
				panel.nativeDisplay = {}
				for _, field in ipairs(S.layoutNativeDisplayOptions[key]) do
					local value = input.nativeDisplay[field]
					if type(value) == "boolean" then panel.nativeDisplay[field] = value end
				end
			end
			result[key] = panel
		end
	end
	if not result.core.x or not result.core.y then return end
	return result
end

function S.cleanLayoutProfiles(profiles)
	local cleaned = {}
	if type(profiles) == "table" then
		for key, snapshot in pairs(profiles) do
			if type(key) == "string" then
				local w, h = key:match("^([1-9]%d*)x([1-9]%d*)$")
				if S.layoutNumber(tonumber(w), 1, 32768) and S.layoutNumber(tonumber(h), 1, 32768) then
					cleaned[key] = S.cleanLayoutSnapshot(snapshot)
				end
			end
		end
	end
	return cleaned
end

function S.layoutFeedback(key, fallback)
	Spring.Echo(BAR.I18N("ui.scouter." .. key, { default = fallback }) .. " " .. S.layoutFile)
end

function S.exportLayouts()
	S.saveResolutionLayout()
	local ok, encoded = pcall(Json.encode, {
		version = 1,
		layouts = S.cleanLayoutProfiles(S.resolutionLayouts),
		defaults = S.cleanLayoutProfiles(S.customDefaultLayouts),
	})
	if not ok or type(encoded) ~= "string" or #encoded > S.layoutFileLimit then
		S.layoutFeedback("layout_export_error", "Could not export Scouter layouts.")
		return
	end
	local file = io.open(S.layoutFile, "wb")
	if file then
		local wrote = file:write(encoded)
		local closed = file:close()
		if wrote and closed then
			S.layoutFeedback("layout_exported", "Exported Scouter layouts to")
			return
		end
	end
	S.layoutFeedback("layout_export_error", "Could not export Scouter layouts.")
end

function S.importLayouts()
	local file = io.open(S.layoutFile, "rb")
	if not file then
		S.layoutFeedback("layout_import_error", "Could not import Scouter layouts from")
		return
	end
	local encoded = file:read(S.layoutFileLimit + 1) or ""
	file:close()
	local ok, decoded
	if #encoded <= S.layoutFileLimit then ok, decoded = pcall(Json.decode, encoded) end
	if not ok or type(decoded) ~= "table" or decoded.version ~= 1 then
		S.layoutFeedback("layout_import_error", "Could not import Scouter layouts from")
		return
	end
	local layouts, defaults = S.cleanLayoutProfiles(decoded.layouts), S.cleanLayoutProfiles(decoded.defaults)
	if not next(layouts) and not next(defaults) then
		S.layoutFeedback("layout_import_error", "Could not import Scouter layouts from")
		return
	end
	for resolution, snapshot in pairs(layouts) do S.resolutionLayouts[resolution] = snapshot end
	for resolution, snapshot in pairs(defaults) do S.customDefaultLayouts[resolution] = snapshot end
	local width, height = Spring.GetViewGeometry()
	local resolution = S.resolutionKey(width, height)
	local current = layouts[resolution] or defaults[resolution]
	if current then S.applyResolutionLayout(width, height, current, true, true) end
	S.layoutFeedback("layout_imported", "Imported Scouter layouts from")
end


S.factories.events = function(widget)
	local window = { x = 0.015, y = 0.72, width = 300, height = 220, offset = 0, lines = {}, opacity = 0.8 }
	local font, fontSize
	local function wrapMessage(message, maxWidth)
		local lines, line = {}, ""
		local measure = font and function(s) return font:GetTextWidth(s) end or gl.GetTextWidth
		for word in message:gsub("\255...", ""):gmatch("%S+") do
			local joined = line == "" and word or line .. " " .. word
			if measure(joined) * (fontSize - 1) <= maxWidth then
				line = joined
			else
				if line ~= "" then lines[#lines + 1], line = line, "" end
				for character in word:gmatch("[\1-\127\194-\244][\128-\191]*") do
					if line ~= "" and measure(line .. character) * (fontSize - 1) > maxWidth then
						lines[#lines + 1], line = line, ""
					end
					line = line .. character
				end
			end
		end
		if line ~= "" then lines[#lines + 1] = line end
		return lines
	end

	local function timestamp(frame)
		local seconds = math.floor(frame / Game.gameSpeed)
		return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	end

	local powerColors = {
		geo = { 0.38, 0.94, 0.77, 1 },
		fusion = { 0.47, 0.77, 1, 1 },
		afus = { 1, 0.58, 0.85, 1 },
	}

	local function eventColor(event)
		local powerColor = event.kind == "power_milestone" and powerColors[event.milestone]
		if powerColor then font:SetTextColor(unpack(powerColor))
		elseif event.kind == "commander_died" then font:SetTextColor(0.95, 0.45, 0.40, 1)
		elseif event.kind == "commander_selfd" then font:SetTextColor(1, 0.65, 0.25, 1)
		elseif event.kind == "commander_resurrected" then font:SetTextColor(0.9, 0.5, 1, 1)
		elseif event.kind == "started" or event.kind == "construction" then font:SetTextColor(0.35, 0.95, 0.45, 1)
		else font:SetTextColor(0.96, 0.85, 0.4, 1) end
	end


	local function headerMetrics(width, height)
		local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 260, height / 120)
		local w, h = math.min(width, window.width * scale), math.min(height, window.height * scale)
		local size = S.manualFontSizes.events or S.scaledFontSize(window.width, window.height, 300, 220, 11)
		return scale, w, h, size, S.toolbarScale(scale, size, 11, w, 260)
	end

	function widget:GetHeaderTextScale()
		local _, _, _, _, toolbarScale = headerMetrics(Spring.GetViewGeometry())
		return toolbarScale
	end

	local function rebuildLines()
		local history = S.children.core:GetEventHistory()
		local scale = window.scale
		if window.wrapFont ~= font or window.wrapSize ~= fontSize then
			window.titleWidth = math.max(46, font:GetTextWidth("00:00") * (fontSize - 1) + 14)
		end
		local titleWidth = window.titleWidth
		local textWidth = (window.right - window.left) / scale - titleWidth - 20
		if window.history ~= history or window.count ~= #history or window.wrapWidth ~= textWidth
			or window.wrapSize ~= fontSize or window.wrapFont ~= font then
			local anchor = window.offset > 0 and window.history == history and window.lines[window.offset + 1]
			local lines, offset = {}, 0
			for index = #history, 1, -1 do
				local event = history[index]
				for part, text in ipairs(wrapMessage(event.message, textWidth)) do
					lines[#lines + 1] = { event = event, part = part, text = text }
					if anchor and anchor.event == event and anchor.part == part then offset = #lines - 1 end
				end
			end
			window.lines, window.offset = lines, offset
			window.history, window.count, window.wrapWidth, window.wrapSize, window.wrapFont = history, #history, textWidth, fontSize, font
		end
		window.rows = math.max(0, math.floor((window.contentTop - window.bottom - 8 * scale) / ((fontSize + 3) * scale)))
		window.offset = math.max(0, math.min(window.offset, #window.lines - window.rows))
		S.setContentScrollbar(window, false, window.left, window.bottom, window.right, window.contentTop - 3 * scale,
			scale, window.rows, math.max(0, #window.lines - window.rows))
	end

	function window.paintRows(font, scale)
		font:Begin()
		font:SetOutlineColor(0, 0, 0, 1)
		for row = 1, window.rows do
			local line = window.lines[window.offset + row]
			if not line then break end
			local y = window.contentTop - (row * (fontSize + 3) + 3) * scale
			if line.part == 1 or row == 1 then
				font:SetTextColor(0.78, 0.82, 0.86, 1)
				font:Print(timestamp(line.event.frame), window.left + 7 * scale, y, (fontSize - 1) * scale, "o")
			end
			eventColor(line.event)
			font:Print(line.text, window.left + window.titleWidth * scale, y, (fontSize - 1) * scale, "o")
		end
		font:End()
	end

	S.attachWindowShell(widget, window, {
		key = "events", titleKey = "events", title = "Scouter Events",
		titleDrop = 17, adjustEdge = 2, adjustHeight = 74, fontSliderDrop = 37, opacityLabelDrop = 17,
		bodyBehindHeader = true, adjustBackground = true, collapseToHeader = true,
		scrollbar = true, offset = S.eventWindowOffset,
		fade = { left = 66, width = 80, drop = 13, knobHeight = 4 },
		resize = { minWidth = 260, minHeight = 120, width = 300, height = 220 },
		measure = function(width, height)
			local scale, w, h, size, toolbarScale = headerMetrics(width, height)
			fontSize = size
			return scale, w, h, toolbarScale, size
		end,
		getFont = function()
			font = WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
			return font
		end,
		drawContent = function(self)
			rebuildLines()
			S.cachedPaint(self.paintCache, "eventRows", window.paintRows, font, window.scale, window.lines,
				window.rows, window.offset, window.left, window.contentTop, window.titleWidth, fontSize)
		end,
	})

	function widget:MouseWheel(up)
		local x, y = Spring.GetMouseState()
		if window.hidden or not self:IsAbove(x, y) or not font then return false end
		rebuildLines()
		window.offset = math.max(0, math.min(window.offset + (up and -1 or 1), #window.lines - window.rows))
		return true
	end
end


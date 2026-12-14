S.factories.replay = function(widget)
	local window = { x = 0.50, y = 0.75, opacity = 0.7 }
	widget.disabled = not Spring.IsReplay()
	local speeds = { 0.5, 1, 2, 3, 4, 6, 8, 10, 15, 20 }
	local labels, commands = {}, {}
	for index, speed in ipairs(speeds) do
		labels[index], commands[index] = speed .. "×", "setspeed " .. speed
	end

	local function label(key, fallback)
		return BAR.I18N("ui.scouter." .. key, { default = fallback })
	end

	local function speedPosition(index)
		local scale = window.scale
		return window.left + (8 + ((index - 1) % 5) * 65) * scale,
			window.contentTop - (29 + math.floor((index - 1) / 5) * 27) * scale
	end

	function window.paintPresets(button, left, right, body, scale)
		gl.Color(1, 1, 1, 1)
		for index = 1, #speeds do
			local x, y = speedPosition(index)
			button(x, y, x + 59 * scale, y + 23 * scale)
		end
		button(left + 8 * scale, body - 85 * scale, right - 8 * scale, body - 61 * scale)
	end

	local function drawLabels(font)
		local scale = window.scale
		local size = (S.manualFontSizes.replay or 12) * scale
		local wantedSpeed, _, paused = Spring.GetGameSpeed()
		for index, speed in ipairs(speeds) do
			local x, y = speedPosition(index)
			if speed == wantedSpeed then font:SetTextColor(0.5, 1, 0.5, 1)
			else font:SetTextColor(1, 1, 1, 1) end
			local width = math.max(1, font:GetTextWidth(labels[index]))
			font:Print(labels[index], x + 29.5 * scale, y + 7 * scale, math.min(size, 53 * scale / width), "oc")
		end
		font:SetTextColor(1, 1, 1, 1)
		local playback = Spring.GetGameFrame() <= 1 and label("replay_skip", "Skip")
			or (paused and label("replay_resume", "Resume") or label("replay_pause", "Pause"))
		local width = math.max(1, font:GetTextWidth(playback))
		font:Print(playback, window.left + 170 * scale, window.contentTop - 78 * scale, math.min(size, 306 * scale / width), "oc")
	end

	local function pressContent(x, y)
		local scale = window.scale
		for index, command in ipairs(commands) do
			local left, bottom = speedPosition(index)
			if x >= left and x <= left + 59 * scale and y >= bottom and y <= bottom + 23 * scale then
				Spring.SendCommands(command)
				return true
			end
		end
		if x >= window.left + 8 * scale and x <= window.right - 8 * scale
			and y >= window.contentTop - 85 * scale and y <= window.contentTop - 61 * scale then
			local _, _, paused = Spring.GetGameSpeed()
			Spring.SendCommands(Spring.GetGameFrame() <= 1 and "skip 1" or (paused and "pause 0" or "pause 1"))
		end
	end

	S.attachWindowShell(widget, window, {
		key = "replay", titleKey = "replay_controls", title = "Replay Controls",
		titleDrop = 16, titleWidth = 190, fitButtons = true,
		adjustEdge = 0, adjustHeight = 74, fontSliderDrop = 37, opacityLabelDrop = 17, resetPosition = true,
		fade = { left = 66, width = 80, drop = 13, knobHeight = 4, hitHeight = 8 },
		measure = function(width, height)
			local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 340, height / 190)
			local toolbarScale = S.toolbarScale(scale, 12, 12, 340 * scale, 260)
			local contentHeight = (window.hidden and 0 or 92 * scale) + (window.adjusting and 74 * toolbarScale or 0)
			return scale, 340 * scale, 24 * toolbarScale + contentHeight, toolbarScale, 12
		end,
		getFont = function()
			return WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf")
		end,
		drawControls = function(draw)
			local flow = WG.FlowUI
			S.cachedPaint(widget.paintCache, "replayPresets", window.paintPresets, draw.Button,
				window.left, window.right, window.contentTop, window.scale,
				flow.vsx, flow.vsy, flow.buttonPadding, flow.elementCorner, flow.opacity)
		end,
		drawLabels = drawLabels,
		pressContent = pressContent,
	})
end


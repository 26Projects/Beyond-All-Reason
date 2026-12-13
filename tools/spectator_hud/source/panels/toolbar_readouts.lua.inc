local function toolbarReadout(section, text)
	if not text then return end
	local slot = WG.spectatorHUD.GetHeaderSlot(section)
	if not slot then return end
	local font = WG.fonts.getFont("fonts/exo2/Exo2-Bold.ttf")
	S.cachedPaint(S.paintOwner and S.paintOwner.paintCache, section, S.paintToolbarReadout, text, font, unpack(slot))
end

function S.paintToolbarReadout(text, font, top, left, bottom, right, scale)
	local size = math.min(11 * scale, (right - left - 8 * scale) / math.max(1, font:GetTextWidth(text)))
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(text, left + 4 * scale, (top + bottom) / 2 - size * 0.35, size, "o")
	font:End()
end

S.factories.clock = function(widget)
	local elapsed, speedElapsed = 1, 0
	local frameStart, speed = Spring.GetGameFrame(), 1
	local text

	function widget:Initialize()
		WG.displayinfo = { GetPosition = function()
			return WG.spectatorHUD.GetHeaderSlot("gameinfo") or WG.spectatorHUD.GetPosition()
		end }
		Spring.SendCommands("fps 0")
		Spring.SendCommands("clock 0")
		Spring.SendCommands("speed 0")
	end

	function widget:Update(dt)
		elapsed, speedElapsed = elapsed + dt, speedElapsed + dt
		local frame = Spring.GetGameFrame()
		if speedElapsed >= 0.2 then
			speed = (frame - frameStart) / (speedElapsed * Game.gameSpeed)
			frameStart, speedElapsed = frame, 0
		end
		if elapsed >= 1 then
			elapsed = 0
			local seconds = math.floor(frame / Game.gameSpeed)
			text = string.format("%d:%02d   x%.2f   fps %d   %s",
				math.floor(seconds / 60), seconds % 60, speed, math.floor(Spring.GetFPS()), os.date("%H:%M"))
		end
	end

	function widget:DrawScreen()
		toolbarReadout("gameinfo", text)
	end

	function widget:Shutdown()
		WG.displayinfo = nil
	end
end

S.factories.totals = function(widget)
	local elapsed = 1
	local teams, text

	function widget:Initialize()
		teams = Spring.GetTeamList()
		WG.unittotals = { GetPosition = function()
			return WG.spectatorHUD.GetHeaderSlot("unittotals") or WG.spectatorHUD.GetPosition()
		end }
	end

	function widget:Update(dt)
		elapsed = elapsed + dt
		if elapsed < 1 then return end
		elapsed = 0
		local total = 0
		for _, team in ipairs(teams) do total = total + (Spring.GetTeamUnitCount(team) or 0) end
		local maxUnits, currentUnits = Spring.GetTeamMaxUnits(Spring.GetLocalTeamID())
		text = BAR.I18N("ui.unitTotals.totals", {
			titleColor = "\255\210\210\210", textColor = "\255\245\245\245",
			units = currentUnits or 0, maxUnits = maxUnits or 0, totalUnits = total,
		})
	end

	function widget:DrawScreen()
		toolbarReadout("unittotals", text)
	end

	function widget:Shutdown()
		WG.unittotals = nil
	end
end


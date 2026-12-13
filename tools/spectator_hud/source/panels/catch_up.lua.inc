S.factories.rejoin = function(widget)
	local backend

	local function placeProgress(viewWidth, viewHeight, width, height, uiScale)
		local panel = WG.scouterTeamArmy and WG.scouterTeamArmy.GetPosition()
		local center = math.floor(viewWidth * 0.5)
		local halfWidth = math.floor(width * 0.5)
		local drawnHeight = 2 * math.floor(height * 0.5)
		local gap = 30
		local defaultTop = math.max(drawnHeight, viewHeight - 8 * uiScale)
		local function tryPlacement(top)
			if top < drawnHeight or top > viewHeight then return end
			local left, bottom, right, placedTop = S.windowShell.avoidMinimap(center - halfWidth, top - drawnHeight,
				center + halfWidth, top, viewWidth, viewHeight)
			if left and (not panel or placedTop <= panel[3] or bottom >= panel[1] or right <= panel[2]
				or (panel[4] and left >= panel[4])) then
				return left, bottom, right, placedTop
			end
		end
		local left, bottom, right, placedTop
		if panel then
			left, bottom, right, placedTop = tryPlacement(panel[3] - gap)
			if not left then left, bottom, right, placedTop = tryPlacement(panel[1] + gap + drawnHeight) end
		end
		if not left then left, bottom, right, placedTop = tryPlacement(defaultTop) end
		if not left then return end
		S.recordWindow(widget, left, bottom, right, placedTop)
		return left, bottom, right, placedTop
	end

	local function connectBackend()
		local rejoin = WG.rejoin
		if rejoin == backend then return end
		backend = nil
		if rejoin and rejoin.SetPlacementProvider and rejoin.DrawAtExternalPlacement then
			backend = rejoin
			backend.SetPlacementProvider(placeProgress)
		end
	end

	widget.Initialize = connectBackend
	widget.Update = connectBackend

	function widget:DrawScreen()
		if backend then backend.DrawAtExternalPlacement() end
	end

	function widget:Shutdown()
		if backend and WG.rejoin == backend then backend.SetPlacementProvider(nil) end
		backend = nil
	end

	return widget
end


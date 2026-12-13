S.factories.rejoin = function(widget)
	local backend

	local function placeProgress(viewWidth, viewHeight, width, height, uiScale)
		local panel = WG.scouterTeamArmy and WG.scouterTeamArmy.GetPosition()
		local defaultTop = viewHeight - 8 * uiScale
		local top = panel and panel[3] - 30 or defaultTop
		if top < height or top > viewHeight then top = defaultTop end
		local center = math.floor(viewWidth * 0.5)
		local halfWidth, halfHeight = math.floor(width * 0.5), math.floor(height * 0.5)
		local left, bottom, right, placedTop = S.windowShell.avoidMinimap(center - halfWidth, top - 2 * halfHeight,
			center + halfWidth, top, viewWidth, viewHeight)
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


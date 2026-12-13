S.factories.vote = function(widget)
	local shell, window = S.windowShell, {}
	local backend, minimapRevision

	local function placeVote(left, bottom, right, top, viewWidth, viewHeight)
		local width, height = right - left, top - bottom
		left = math.max(0, math.min(viewWidth - width, window.x and window.x * viewWidth or left))
		top = math.max(height, math.min(viewHeight, window.y and window.y * viewHeight or top))
		minimapRevision = S.minimap.revision
		return shell.avoidMinimap(left, top - height, left + width, top, viewWidth, viewHeight,
			nil, nil, window.allowMinimapOverlap)
	end

	local function getPosition()
		if not backend then return end
		if minimapRevision ~= S.minimap.revision then
			minimapRevision = S.minimap.revision
			backend.RefreshPlacement()
		end
		return backend.GetPosition()
	end

	local function connectBackend()
		local votes = WG.voteInterface
		if votes == backend then return end
		backend = nil
		if votes and votes.SetPlacementProvider and votes.GetPosition and votes.RefreshPlacement
			and votes.DrawAtExternalPlacement and votes.IsButton and votes.PressButton then
			backend = votes
			backend.SetPlacementProvider(placeVote)
		end
	end

	function widget:Initialize()
		WG.scouterVote = { GetPosition = getPosition }
		connectBackend()
	end

	widget.Update = connectBackend

	function widget:DrawScreen()
		local area = getPosition()
		if not area then return end
		S.recordWindow(self, unpack(area))
		backend.DrawAtExternalPlacement()
	end

	function widget:IsAbove(x, y)
		local area = getPosition()
		return area and x >= area[1] and x <= area[3] and y >= area[2] and y <= area[4]
	end

	function widget:MousePress(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return false end
		if backend.IsButton(x, y) then return backend.PressButton(x, y, button) end
		local area = backend.GetPosition()
		window.left, window.top = area[1], area[4]
		shell.beginDrag(window, x, y)
		return true
	end

	function widget:MouseMove(x, y)
		if window.dragX and getPosition() then
			local width, height = Spring.GetViewGeometry()
			window.x, window.y = shell.moveDrag(window, self, x, y, width, height)
			backend.RefreshPlacement()
		end
	end

	function widget:MouseRelease()
		shell.release(window)
	end

	function widget:GetConfigData()
		return { x = window.x, y = window.y }
	end

	function widget:SetConfigData(data)
		window.x, window.y = tonumber(data.x), tonumber(data.y)
		if backend then backend.RefreshPlacement() end
	end

	function widget:Shutdown()
		if backend and WG.voteInterface == backend then backend.SetPlacementProvider(nil) end
		backend = nil
		WG.scouterVote = nil
	end

	return widget
end


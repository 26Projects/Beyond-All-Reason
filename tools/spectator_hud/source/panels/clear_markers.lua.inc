S.factories.clear = function(widget)
	local backend

	local function getSlot()
		local hud = WG.spectatorHUD
		if hud and not S.hiddenWindows.clear then return hud.GetHeaderSlot("clearmapmarks") end
	end

	local function connectBackend()
		local clear = WG.clearmapmarks
		if clear == backend then return end
		backend = nil
		if clear and clear.SetToolbarPositionProvider and clear.DrawToolbarButton
			and clear.PressToolbarButton and clear.ReleaseToolbarButton then
			backend = clear
			backend.SetToolbarPositionProvider(getSlot)
		end
	end

	widget.Initialize = connectBackend
	widget.Update = connectBackend

	function widget:DrawScreen()
		if backend then backend.DrawToolbarButton() end
	end

	function widget:MousePress(x, y, button)
		if backend then return backend.PressToolbarButton(x, y, button) end
	end

	function widget:MouseRelease(x, y, button)
		if backend then backend.ReleaseToolbarButton(x, y, button) end
	end

	function widget:Shutdown()
		if backend and WG.clearmapmarks == backend then backend.SetToolbarPositionProvider(nil) end
		backend = nil
	end

	return widget
end


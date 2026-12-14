S.factories.clear = function(widget)
	local state = { continuous = false }

	local function slot()
		local hud = WG.spectatorHUD
		if hud and not S.hiddenWindows.clear then return hud.GetHeaderSlot("clearmapmarks") end
	end

	local function paint(left, bottom, right, top, continuous)
		gl.Texture(false)
		if continuous then gl.Color(0.20, 0.43, 0.18, 1)
		else gl.Color(0.14, 0.15, 0.17, 1) end
		gl.Rect(left, bottom, right, top)
		gl.Color(1, 1, 1, 1)
		gl.Texture(":n:LuaUI/Images/mapmarksfx/eraser.dds")
		gl.TexRect(left + 2, bottom + 2, right - 2, top - 2)
		gl.Texture(false)
	end

	function widget:Initialize()
		WG.clearmapmarks = state
	end

	function widget:DrawScreen()
		local area = slot()
		if area then S.cachedPaint(self.paintCache, "eraser", paint, area[2], area[3], area[4], area[1], state.continuous) end
	end

	function widget:IsAbove(x, y)
		local area = slot()
		return area and x >= area[2] and x <= area[4] and y >= area[3] and y <= area[1]
	end

	function widget:GetTooltip()
		return BAR.I18N("ui.clearMapmarks.tooltip") .. "\n" .. BAR.I18N("ui.clearMapmarks.tooltipctrl")
	end

	function widget:MousePress(x, y, button)
		return button == 1 and self:IsAbove(x, y)
	end

	function widget:MouseRelease(x, y, button)
		if button ~= 1 or not self:IsAbove(x, y) then return end
		Spring.SendCommands({ "clearmapmarks" })
		if Script.LuaUI("ClearMapMarks") then Script.LuaUI.ClearMapMarks() end
		local _, ctrl = Spring.GetModKeyState()
		if ctrl then state.continuous = not state.continuous end
	end

	function widget:Shutdown()
		if WG.clearmapmarks == state then WG.clearmapmarks = nil end
	end

	return widget
end


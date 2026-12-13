function S.controlRect()
	local width, height = Spring.GetViewGeometry()
	local area = WG.topbar and WG.topbar.GetButtonsPosition and WG.topbar.GetButtonsPosition()
	local scale = area and area[5] or Spring.GetConfigFloat("ui_scale", 1)
	scale = math.max(0.5, math.min(scale, width / 40, height / 30))
	local infoHeight = area and area[4] - area[2] or 0
	local buttonHeight = math.min(height, infoHeight > 0 and infoHeight or 28.6 * scale)
	local size, gap = math.min(width, buttonHeight), 3 * scale
	local top = area and area[4] or height - gap
	local right = area and area[1] - gap or width - gap
	if right < size then right, top = width - gap, (area and area[2] or top) - gap end
	top = math.max(buttonHeight, math.min(height, top))
	local left, bottom = math.max(0, right - size), top - buttonHeight
	local dx, dy = S.minimapOffset(left, bottom, right, top, width, height)
	if not dx then return end
	return left + dx, bottom + dy, right + dx, top + dy
end

function S.overControl(x, y)
	if not Spring.GetSpectatingState() or Spring.IsGUIHidden() then return false end
	local left, bottom, right, top = S.controlRect()
	return left and x >= left and x <= right and y >= bottom and y <= top
end

function S.drawControl()
	if not Spring.GetSpectatingState() then return end
	local l, b, r, t = S.controlRect()
	if not l then return end
	local w, h = r - l, t - b
	local enabled = Spring.GetConfigInt(S.enabledKey, 1) == 1
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(0.12, 0.14, 0.16, 0.95)
	if draw and draw.Button then draw.Button(l, b, r, t) else gl.Rect(l, b, r, t) end
	local function box(x1, y1, x2, y2, red, green, blue)
		gl.Color(red, green, blue, 1)
		gl.Rect(l + x1 * w, b + y1 * h, l + x2 * w, b + y2 * h)
	end
	box(0.54, 0.12, 0.87, 0.91, 0.08, 0.09, 0.1)
	box(0.59, 0.19, 0.84, 0.85, 0.76, 0.79, 0.79)
	box(0.74, 0.31, 0.79, 0.72, 0.24, 0.27, 0.28)
	box(0.42, 0.29, 0.66, 0.65, 0.55, 0.59, 0.6)
	box(0.07, 0.25, 0.54, 0.75, 0.12, 0.12, 0.13)
	box(0.11, 0.3, 0.51, 0.71, enabled and 0.18 or 0.98, enabled and 0.85 or 0.19, 0.22)
	box(0.15, 0.63, 0.47, 0.67, enabled and 0.65 or 1, enabled and 1 or 0.61, enabled and 0.7 or 0.51)
	box(0.18, 0.38, 0.3, 0.42, 1, 0.78, 0.26)
	box(0.34, 0.49, 0.46, 0.53, 1, 0.78, 0.26)
	gl.Color(1, 1, 1, 1)
end


S.metricIconPaths = {
	metalIncome = "metal", energyIncome = "energy",
	armyValue = "weapon", buildPower = "builder", damageDealt = "weaponexplo",
}

function S.drawMetricIcon(metric, x1, y1, x2, y2)
	local paths = S.metricIconPaths
	local w, h = x2 - x1, y2 - y1
	if metric.key == "metalProduced" then
		gl.Texture(false)
		for row = 0, 2 do
			local y = y1 + (0.13 + row * 0.24) * h
			local inset = (0.09 + row * 0.065) * w
			gl.Color(0.22, 0.27, 0.32, 1)
			gl.Rect(x1 + inset, y, x2 - inset, y + 0.19 * h)
			gl.Color(0.72, 0.81, 0.87, 1)
			gl.Rect(x1 + inset + 0.05 * w, y + 0.06 * h, x2 - inset - 0.05 * w, y + 0.15 * h)
		end
	elseif metric.key == "energyProduced" then
		gl.Texture(false)
		gl.Color(0.93, 0.70, 0.24, 1)
		gl.Rect(x1 + 0.40 * w, y1 + 0.78 * h, x1 + 0.60 * w, y1 + 0.92 * h)
		gl.Rect(x1 + 0.25 * w, y1 + 0.10 * h, x1 + 0.75 * w, y1 + 0.81 * h)
		gl.Color(0.20, 0.15, 0.08, 1)
		gl.Rect(x1 + 0.32 * w, y1 + 0.17 * h, x1 + 0.68 * w, y1 + 0.74 * h)
		gl.Color(1, 0.82, 0.32, 1)
		for charge = 0, 2 do
			local y = y1 + (0.22 + charge * 0.17) * h
			gl.Rect(x1 + 0.37 * w, y, x1 + 0.63 * w, y + 0.11 * h)
		end
	elseif metric.key == "mapControl" then
		gl.Texture(false)
		gl.Color(0.18, 0.21, 0.24, 1)
		gl.Rect(x1, y1, x2, y2)
		for row = 0, 2 do
			for column = 0, 2 do
				if row + column < 2 then gl.Color(0.65, 0.84, 0.67, 1)
				elseif row == 2 and column == 2 then gl.Color(0.9, 0.68, 0.54, 1)
				else gl.Color(0.45, 0.49, 0.51, 1) end
				gl.Rect(x1 + column * w / 3 + w / 20, y1 + row * h / 3 + h / 20,
					x1 + (column + 1) * w / 3 - w / 20, y1 + (row + 1) * h / 3 - h / 20)
			end
		end
	else
		gl.Color(1, 1, 1, 1)
		local icon = paths[metric.key]
		if not icon and metric.key ~= "armyLosses" then return end
		gl.Texture(icon and (":lc:LuaUI/Images/groupicons/" .. icon .. ".png") or ":l:LuaUI/Images/skull.dds")
		gl.TexRect(x1, y1, x2, y2)
		gl.Texture(false)
		local badge = ({ metalIncome = "^", energyIncome = "^", damageDealt = "+" })[metric.key]
		if badge then
			gl.Color(0.09, 0.12, 0.15, 1)
			gl.Rect(x1 + w * 0.48, y1, x2, y1 + h * 0.58)
			gl.Color(1, 0.95, 0.76, 1)
			gl.Text(badge, x1 + w * 0.75, y1 + h * 0.08, h * 0.5, "oc")
		end
	end
	gl.Color(1, 1, 1, 1)
end


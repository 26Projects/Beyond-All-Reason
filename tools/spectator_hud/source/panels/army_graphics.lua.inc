local armyStyles = {
	Land = { color = { 0.5, 0.8, 0.35, 1 }, icon = "icons/vehicle.png" },
	Sea = { color = { 0.25, 0.65, 1, 1 }, icon = "icons/ship.png" },
	Air = { color = { 1, 0.7, 0.3, 1 }, icon = "icons/air.png" },
}

function S.drawArmyGraphic(data, left, top, chartRight, font, fontSize, scale, labelColor)
	local function number(value)
		return value >= 1000 and string.format("%.1fk", value / 1000) or string.format("%.0f", value)
	end
	local function label(value, x, y, size, options, neutral)
		gl.Color(1, 1, 1, 1)
		font:Begin()
		if neutral or not labelColor then
			font:SetTextColor(1, 1, 1, 1)
		else
			font:SetTextColor(unpack(labelColor))
		end
		font:SetOutlineColor(0, 0, 0, 1)
		font:Print(value, x, y, size * scale, options or "o"); font:End(); font:SetTextColor(1, 1, 1, 1)
	end
	local chartWidth = chartRight - left
	local fontPadding = math.max(0, fontSize - 11)
	local barTop = top - (22 + fontPadding) * scale
	local barBottom = barTop - (fontSize + 3) * scale
	gl.Texture(false); gl.Color(0.03, 0.04, 0.05, 0.9); gl.Rect(left, barBottom, chartRight, barTop)
	local cursor, tooltip = left, { "Army makeup by value (metal + energy/60). Includes construction progress." }
	for index, domain in ipairs(S.playerModel.armyDomains) do
		local group, style = data.army[domain], armyStyles[domain]
		local cellWidth = chartWidth / 3
		local iconSize = math.min((fontSize + 3) * scale, cellWidth * 0.24)
		local domainSize = math.min(fontSize - 1, (cellWidth - iconSize - 6 * scale) / (font:GetTextWidth(domain) * scale))
		local groupWidth = iconSize + 4 * scale + font:GetTextWidth(domain) * domainSize * scale
		local x = left + (index - 0.5) * cellWidth - groupWidth / 2
		local labelY = top - (13 + fontPadding) * scale
		gl.Color(unpack(style.color)); gl.Texture(style.icon)
		gl.TexRect(x, labelY - 2 * scale, x + iconSize, labelY - 2 * scale + iconSize); gl.Texture(false)
		label(domain, x + iconSize + 4 * scale, labelY, domainSize)
		label(string.format("%.0f%%", group.share * 100), left + (index - 0.5) * cellWidth, barBottom - (fontSize + 3) * scale, fontSize - 1, "oc", true)
		local edge = cursor + chartWidth * group.share
		if edge > cursor then
			gl.Color(unpack(style.color)); gl.Rect(cursor, barBottom + scale, edge, barTop - scale)
			gl.Color(1, 1, 1, 0.25); gl.Rect(cursor, barTop - 2 * scale, edge, barTop - scale)
		end
		cursor = edge
		tooltip[#tooltip + 1] = domain .. ": " .. group.count .. " units, " .. number(group.value) .. " value, " .. string.format("%.1f%%", group.share * 100)
	end
	if data.armyValue == 0 then label("No army observed", left + chartWidth / 2, barBottom + 3 * scale, fontSize - 1, "oc") end
	tooltip[#tooltip + 1] = "Land includes hovers and amphibious units; Sea includes ships and submarines. Excludes commanders, builders and static defenses."
	return table.concat(tooltip, "\n")
end

local neutralArmyColor = { 0.45, 0.45, 0.45 }

do
local low, high = { 0, 0, 0, 1 }, { 0, 0, 0, 1 }
function S.drawArmyBadge(scale, x1, y1, x2, y2, r, g, b)
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Color(0.025, 0.025, 0.025, 1)
	if draw and draw.RectRound then
		draw.RectRound(x1, y1, x2, y2, 2 * scale, 1, 1, 1, 1)
		low[1], low[2], low[3] = r * 0.45, g * 0.45, b * 0.45
		high[1], high[2], high[3] = r * 0.85, g * 0.85, b * 0.85
		draw.RectRound(x1 + scale, y1 + scale, x2 - scale, y2 - scale, scale, 1, 1, 1, 1,
			low, high)
	else
		gl.Rect(x1, y1, x2, y2)
		gl.Color(r * 0.6, g * 0.6, b * 0.6, 1)
		gl.Rect(x1 + scale, y1 + scale, x2 - scale, y2 - scale)
		gl.Color(r * 0.85, g * 0.85, b * 0.85, 1)
		gl.Rect(x1 + scale, y2 - 2 * scale, x2 - scale, y2 - scale)
	end
end
end

function S.drawArmyComparison(domain, a, b, left, right, y, font, fontSize, scale, colors, label, teamLabels, labelWidth, showLabels, skipTooltip)
	local function compact(value)
		if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
		return value >= 1000 and string.format("%.1fk", value / 1000) or string.format("%.0f", value)
	end
	local x1 = left + labelWidth
	local share, lead = S.bars.balance(a.value, b.value)
	local split = x1 + (right - x1) * share
	gl.Texture(false); gl.Color(0.025, 0.025, 0.025, 1)
	gl.Rect(x1 - scale, y - 4 * scale, right + scale, y + fontSize * scale)
	gl.Color(0.14, 0.15, 0.16, 1); gl.Rect(x1, y - 3 * scale, right, y + (fontSize - 1) * scale)
	for index = 1, 2 do
		local start, finish = index == 1 and x1 or split, index == 1 and split or right
		local color = (index == 1 and a.value or b.value) > 0 and colors[index] or neutralArmyColor
		gl.Color(color[1] * 0.4, color[2] * 0.4, color[3] * 0.4, 1)
		gl.Rect(start, y - 3 * scale, finish, y + (fontSize - 1) * scale)
		gl.Color(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, 1)
		gl.Rect(start, y + scale, finish, y + (fontSize - 5) * scale)
	end
	local aText, bText = compact(a.value), compact(b.value)
	local endWidth = math.max(42, font:GetTextWidth(aText) * (fontSize - 1) + 8, font:GetTextWidth(bText) * (fontSize - 1) + 8) * scale
	S.drawArmyBadge(scale, x1, y - 4 * scale, x1 + endWidth, y + fontSize * scale, unpack(colors[1]))
	S.drawArmyBadge(scale, right - endWidth, y - 4 * scale, right, y + fontSize * scale, unpack(colors[2]))
	local center = math.max(x1 + endWidth + 22 * scale, math.min(right - endWidth - 22 * scale, split))
	local leadColor = a.value == b.value and neutralArmyColor or colors[a.value > b.value and 1 or 2]
	S.drawArmyBadge(scale, center - 20 * scale, y - 4 * scale, center + 20 * scale, y + fontSize * scale, unpack(leadColor))
	gl.Color(1, 1, 1, 1); gl.Texture(armyStyles[domain].icon)
	gl.TexRect(left, y - 4 * scale, left + 18 * scale, y + 14 * scale); gl.Texture(false)
	if showLabels then label(domain, left + 22 * scale, y, fontSize - 1) end
	label(aText, x1 + 4 * scale, y, fontSize - 1)
	label(bText, right - 4 * scale, y, fontSize - 1, "or")
	label(lead, center, y, fontSize - 2, "oc")
	if skipTooltip then return end
	return domain .. " army\n" .. (teamLabels and teamLabels[1] or "Team 1") .. ": " .. a.count .. " units, " .. aText .. " value\n" .. (teamLabels and teamLabels[2] or "Team 2") .. ": " .. b.count .. " units, " .. bText
		.. " value\nCenter: percentage lead. Values include construction progress."
end

function S.drawArmyStacked(domain, sides, left, right, y, font, fontSize, scale, colors, label, labelWidth, showLabels, skipTooltip)
	local x1, total = left + labelWidth, 0
	for _, side in ipairs(sides) do total = total + side.army[domain].value end
	gl.Texture(false); gl.Color(0.025, 0.025, 0.025, 1)
	gl.Rect(x1 - scale, y - 4 * scale, right + scale, y + fontSize * scale)
	gl.Color(0.14, 0.15, 0.16, 1); gl.Rect(x1, y - 3 * scale, right, y + (fontSize - 1) * scale)
	local cursor, tooltip = x1, not skipTooltip and { domain .. " army: all teams" }
	for _, side in ipairs(sides) do
		local army, color = side.army[domain], colors[side.teamID]
		local share = total > 0 and army.value / total or 0
		local edge = cursor + (right - x1) * share
		if edge > cursor then
			gl.Color(color[1] * 0.4, color[2] * 0.4, color[3] * 0.4, 1)
			gl.Rect(cursor, y - 3 * scale, edge, y + (fontSize - 1) * scale)
			gl.Color(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7, 1)
			gl.Rect(cursor, y + scale, edge, y + (fontSize - 5) * scale)
			local text = "T" .. (side.ally + 1) .. " " .. string.format("%.0f%%", share * 100)
			if font:GetTextWidth(text) * (fontSize - 2) * scale > edge - cursor - 4 * scale then text = "T" .. (side.ally + 1) end
			if font:GetTextWidth(text) * (fontSize - 2) * scale <= edge - cursor - 4 * scale then
				label(text, (cursor + edge) / 2, y, fontSize - 2, "oc")
			end
		end
		cursor = edge
		if tooltip then
			tooltip[#tooltip + 1] = "Team " .. (side.ally + 1) .. ": " .. army.count .. " units, "
				.. string.format("%.0f", army.value) .. " value, " .. string.format("%.1f%%", share * 100)
		end
	end
	gl.Color(1, 1, 1, 1); gl.Texture(armyStyles[domain].icon)
	gl.TexRect(left, y - 4 * scale, left + 18 * scale, y + 14 * scale); gl.Texture(false)
	if showLabels then label(domain, left + 22 * scale, y, fontSize - 1) end
	if total == 0 then label("No army observed", (x1 + right) / 2, y, fontSize - 1, "oc") end
	return tooltip and table.concat(tooltip, "\n")
end


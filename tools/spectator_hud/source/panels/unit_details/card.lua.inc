function S.unitDetailsCard()
	local card = { count = 0, groups = {}, offset = 0 }
	local elapsed = 0.12
	local preview, customHover, hoverUnit, details, grid

	local function number(value)
		if value >= 1000000 then return string.format("%.1fm", value / 1000000) end
		if value >= 10000 then return string.format("%.1fk", value / 1000) end
		return string.format("%.0f", value)
	end

	local function stat(key, value)
		return BAR.I18N("ui.info." .. key) .. "  " .. value
	end

	function card.select(counts)
		local count, metal, energy, power = 0, 0, 0, 0
		local groups = {}
		for id, units in pairs(counts or {}) do
			local def = UnitDefs[id]
			if def and #units > 0 then
				count = count + #units
				metal = metal + #units * (def.metalCost or 0)
				energy = energy + #units * (def.energyCost or 0)
				power = power + #units * (def.buildSpeed or 0)
				groups[#groups + 1] = { id = id, units = units, count = tostring(#units) }
			end
		end
		table.sort(groups, function(a, b)
			if #a.units ~= #b.units then return #a.units > #b.units end
			return a.id < b.id
		end)
		card.count, card.groups, card.offset, preview, grid = count, groups, 0, nil, nil
		details, elapsed = nil, 0.12
		card.summary = stat("metal", number(metal)) .. "     " .. stat("energy", number(energy))
			.. (power > 0 and ("     " .. stat("buildpower", number(power))) or "")
	end

	function card.preview(id)
		preview, details, elapsed = UnitDefs[id] and id or nil, nil, 0.12
	end

	function card.setHover(kind, unit)
		customHover = kind == "unit" and unit or nil
	end

	function card.selectionCount()
		return preview and 0 or card.count
	end

	function card.update(dt)
		if not preview and card.count > 1 then return end
		elapsed = elapsed + dt
		if elapsed < 0.12 then return end
		elapsed = 0
		hoverUnit = customHover
		if not preview and not hoverUnit and card.count == 0 then
			local x, y, _, _, _, offScreen = Spring.GetMouseState()
			if not offScreen and not S.overMinimap(x, y) and not S.windowAt(x, y, true) then
				local kind, unit = Spring.TraceScreenRay(x, y)
				if kind == "unit" then hoverUnit = unit end
			end
		end
		local group = card.groups[1]
		local unit = not preview and (card.count == 1 and group.units[1] or hoverUnit) or nil
		local id = preview or (unit and Spring.GetUnitDefID(unit))
		local def = UnitDefs[id]
		if not def then details = nil; return end
		local health, maxHealth, _, _, progress
		if unit then health, maxHealth, _, _, progress = Spring.GetUnitHealth(unit) end
		local rows = {
			stat("health", health and maxHealth and number(health) .. " / " .. number(maxHealth) or number(def.health or 0)),
			stat("metal", number(def.metalCost or 0)) .. "     " .. stat("energy", number(def.energyCost or 0)),
		}
		local traits = {}
		for _, item in ipairs({ { "weaponrange", def.maxWeaponRange }, { "speed", def.speed },
			{ "buildpower", def.buildSpeed }, { "los", def.sightDistance } }) do
			if item[2] and item[2] > 0 then traits[#traits + 1] = stat(item[1], number(item[2])) end
		end
		for index = 1, #traits, 2 do
			rows[#rows + 1] = table.concat(traits, "     ", index, math.min(index + 1, #traits))
		end
		if progress and progress < 1 then
			rows[#rows + 1] = BAR.I18N("ui.scouter.unit_build_progress", { default = "Build progress" }) .. "  " .. number(progress * 100) .. "%"
		end
		details = { id = id, name = def.translatedHumanName or def.humanName or def.name, rows = rows }
	end

	local function portrait(id, left, top, size)
		gl.Color(1, 1, 1, 1)
		gl.Texture("#" .. id)
		gl.TexRect(left, top - size, left + size, top)
		gl.Texture(false)
	end

	function card.visible()
		return details ~= nil or card.count > 1
	end

	function card.draw(style)
		grid = nil
		local font, size = style.font, style.fontSize
		local left, top = style.left + 8, style.bottom + style.height - 8
		local width = style.width - 16
		font:SetTextColor(1, 1, 1, 1)
		font:SetOutlineColor(0, 0, 0, 1)
		local function printLine(value, x, y, fontSize, maxWidth, options)
			font:Print(value, x, y, math.min(fontSize, maxWidth / math.max(1, font:GetTextWidth(value))), options or "o")
		end
		if not preview and card.count > 1 then
			local pitch = math.max(27, size * 3)
			local columns = math.max(1, math.floor(width / pitch))
			local rows = math.max(1, math.floor((style.height - size * 1.8 - 16) / pitch))
			grid = { left = left, top = top - size * 1.8, pitch = pitch, columns = columns, rows = rows }
			grid.maxOffset = math.max(0, math.ceil(#card.groups / columns) - rows)
			card.offset = math.min(card.offset, grid.maxOffset)
			local first = card.offset * columns + 1
			local last = math.min(#card.groups, first + rows * columns - 1)
			for index = first, last do
				local slot = index - first
				local x = left + slot % columns * pitch
				local y = grid.top - math.floor(slot / columns) * pitch
				portrait(card.groups[index].id, x, y, pitch - 3)
			end
			font:Begin()
			printLine(card.summary, left, top - size, size, width)
			for index = first, last do
				local slot = index - first
				local x = left + slot % columns * pitch
				local y = grid.top - math.floor(slot / columns) * pitch
				printLine(card.groups[index].count, x + pitch - 5, y - pitch + 6, size, pitch - 6, "or")
			end
			font:End()
		elseif details then
			local iconSize = math.min(width * 0.27, style.height - 16, size * 4)
			portrait(details.id, left, top, iconSize)
			local textLeft = left + iconSize + 8
			local lineHeight = math.min(size * 1.32, (style.height - 16) / (#details.rows + 1))
			font:Begin()
			printLine(details.name, textLeft, top - lineHeight * 0.82, size * 1.1, width - iconSize - 8)
			for index, row in ipairs(details.rows) do
				printLine(row, textLeft, top - lineHeight * (index + 0.82), size, width - iconSize - 8)
			end
			font:End()
		end
	end

	function card.groupAt(x, y)
		if not grid then return end
		local column = math.floor((x - grid.left) / grid.pitch)
		local row = math.floor((grid.top - y) / grid.pitch)
		if column >= 0 and column < grid.columns and row >= 0 and row < grid.rows then
			return card.groups[(card.offset + row) * grid.columns + column + 1]
		end
	end

	function card.scroll(up)
		if not grid or grid.maxOffset == 0 then return false end
		card.offset = math.max(0, math.min(grid.maxOffset, card.offset + (up and -1 or 1)))
		return true
	end

	return card
end


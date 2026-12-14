S.factories.indicators = function(widget)
local commanderDefs, rect = {}, {}
local allied, enemy, wind, rotation, elapsed, viewedAlly = 0, 0, 0, 0, 1, nil
local tidalText

local function layout()
	local hud = WG.spectatorHUD
	local slot = hud and hud.GetHeaderSlot and hud.GetHeaderSlot("indicators")
	if not slot then return end
	rect[1], rect[2], rect[3], rect[4], rect[5] = slot[2], slot[3], slot[4], slot[1], slot[5]
	rect.commanderLeft, rect.tidalLeft = slot.commanderLeft or slot[2] + 70 * slot[5], slot.tidalLeft
	return rect
end

function widget:Initialize()
	S.tidalOutput = S.mapTidalOutput(Spring, BAR.Lava and BAR.Lava.isLavaMap)
	tidalText = S.tidalOutput and tostring(S.tidalOutput)
	for id, definition in pairs(UnitDefs) do
		local params = definition.customParams or {}
		if params.iscommander or params.isscavcommander then commanderDefs[#commanderDefs + 1] = id end
	end
	WG.scouterIndicators = { GetPosition = layout }
end

function widget:Update(dt)
	wind = select(4, Spring.GetWind()) or 0
	rotation = (rotation + dt * wind * 4) % 360
	elapsed = elapsed + dt
	local getAlly = Spring.GetLocalAllyTeamID or Spring.GetMyAllyTeamID
	local ally = getAlly()
	if elapsed < 1 and viewedAlly == ally then return end
	elapsed, viewedAlly, allied, enemy = 0, ally, 0, 0
	for _, team in ipairs(Spring.GetTeamList()) do
		if team ~= Spring.GetGaiaTeamID() then
			local _, _, _, _, _, teamAlly = Spring.GetTeamInfo(team, false)
			for _, definition in ipairs(commanderDefs) do
				local count = Spring.GetTeamUnitDefCount(team, definition) or 0
				if teamAlly == ally then allied = allied + count else enemy = enemy + count end
			end
		end
	end
end

function widget:IsAbove(x, y)
	local area = layout()
	return area and y >= area[2] and y <= area[4]
		and ((x >= area[1] and x <= area[1] + 66 * area[5]) or (x >= (area.tidalLeft or area.commanderLeft) and x <= area[3]))
end

function widget:MousePress(x, y)
	return self:IsAbove(x, y)
end

function widget:GetTooltip(x, y)
	local area = layout()
	if not area or not self:IsAbove(x, y) then return "" end
	if x < area[1] + 66 * area[5] then
		return string.format("Wind: %.1f\nMinimum: %.1f   Maximum: %.1f", wind, Game.windMin or 0, Game.windMax or 0)
	end
	if area.tidalLeft and x < area.commanderLeft then
		return BAR.I18N("ui.topbar.tidalspeedTooltip", { default = "Tidal (water) speed on this map (always constant)" })
	end
	return "Commanders\nGreen: " .. allied .. " on the viewed team\nRed: " .. enemy .. " on opposing teams"
end

function widget:DrawScreen()
	local area = layout()
	if not area then return end
	local x, b, r, t, scale = unpack(area)
	local mid = (b + t) / 2
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	gl.PushMatrix()
	gl.Translate(x + 13 * scale, mid, 0)
	gl.Rotate(rotation, 0, 0, 1)
	gl.Texture(":n:LuaUI/Images/wind-blades.png")
	gl.TexRect(-11 * scale, -11 * scale, 11 * scale, 11 * scale)
	gl.PopMatrix()
	if area.tidalLeft then
		gl.Texture(":n:LuaUI/Images/tidal-waves.png")
		gl.TexRect(area.tidalLeft, mid - 7 * scale, area.tidalLeft + 14 * scale, mid + 7 * scale)
	end
	gl.Texture(":n:Icons/corcom.png")
	gl.TexRect(area.commanderLeft + 2 * scale, mid - 9 * scale, area.commanderLeft + 20 * scale, mid + 9 * scale)
	gl.Texture(false)
	local font = WG.fonts.getFont(2, 1, 0.2, 2)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(string.format("%.1f", wind), x + 40 * scale, mid - 4 * scale, 14 * scale, "oc")
	font:Print(tostring(Game.windMin or 0), x + 64 * scale, t - 9 * scale, 9 * scale, "or")
	font:Print(tostring(Game.windMax or 0), x + 64 * scale, b + 3 * scale, 9 * scale, "or")
	if area.tidalLeft then
		font:Print(tidalText, area.tidalLeft + 27 * scale, mid - 4 * scale, 13 * scale, "oc")
	end
	font:Print("\255\90\255\90" .. allied, area.commanderLeft + 24 * scale, mid + scale, 10 * scale, "o")
	font:Print("\255\255\100\100" .. enemy, area.commanderLeft + 24 * scale, b + 2 * scale, 10 * scale, "o")
	font:End()
	font:SetTextColor(1, 1, 1, 1)
	gl.Color(1, 1, 1, 1)
end

end


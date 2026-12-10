describe("Cow Farmer", function()
	it("preserves the model and widget behavior across a fixture match", function()
		local model = dofile("luaui/Include/award_tracker_model.lua")
		local function team(combat, economy, all, used, produced, players)
			return { combat = combat, economy = economy, all = all, used = used, produced = produced, players = players or 1 }
		end
		local definitions = {
			[1] = { speed = 1, energyMake = 0, extractsMetal = 0, windGenerator = 0, tidalGenerator = 0,
				weapons = { {} }, energyCost = 0, metalCost = 1000, customParams = {} },
			[2] = { speed = 0, energyMake = 0, extractsMetal = 1, windGenerator = 0, tidalGenerator = 0,
				weapons = { {} }, energyCost = 0, metalCost = 500, customParams = {} },
			[3] = { speed = 0, energyMake = 0, extractsMetal = 0, windGenerator = 0, tidalGenerator = 0,
				weapons = {}, energyCost = 0, metalCost = 50, customParams = {} },
		}
		local classified = model.classify(definitions)
		assert(classified[1].category == "combat" and classified[1].cost == 60000)
		assert(classified[2].category == "economy", "armed extractors count as economy")
		assert(classified[3].category == nil, "storage and unarmed non-economy units count only toward all kills")
		local teams = { [1] = team(20000, 0, 20000, 10000, 10000), [2] = team(10000, 0, 10000, 10000, 10000) }
		local first = model.snapshot(teams)
		assert(first[1].ranks.combat == 1 and first[2].ranks.combat == 2)
		assert(first[1].trends.combat == 0 and first[1].ranks.economy == 1 and first[2].ranks.economy == 1)
		assert(math.abs(first[1].scores.efficiency - 2 * (20000 / 30001 - 10000 / 20001)) < 1e-10)
		teams[2].combat, teams[2].all = 15000, 15000
		local second = model.snapshot(teams, first)
		assert(second[1].trends.combat == -1 and second[2].trends.combat == 1, "closing gap")
		teams[2].combat, teams[2].all = 25000, 25000
		local third = model.snapshot(teams, second)
		assert(third[2].ranks.combat == 1 and third[2].trends.combat == 1, "overtake")
		assert(third[1].ranks.combat == 2 and third[1].trends.combat == -1)
		teams[2].players = 2
		local coop = model.snapshot(teams)
		assert(coop[2].scores.combat == 12500 and coop[2].ranks.combat == 2)
		teams[2].used = nil
		assert(model.snapshot(teams)[1].ranks.efficiency == nil, "missing stats must not fabricate an efficiency rank")
		assert(model.snapshot({ [1] = team(0, 0, 0, 1, 1) })[1].ranks.efficiency == nil, "award threshold")
		local cowTeams = { [1] = team(40000, 20000, 60000, 10000, 1000),
			[2] = team(10000, 5000, 15000, 10000, 10000) }
		local cowSnapshot = model.snapshot(cowTeams)
		assert(cowSnapshot[1].ranks.combat == 1 and cowSnapshot[1].ranks.economy == 1 and cowSnapshot[1].ranks.efficiency == 1)
		cowTeams[2].economy = 20000
		assert(model.snapshot(cowTeams)[1].ranks.economy == 1 and model.snapshot(cowTeams)[2].ranks.economy == 1, "ties retain shared rank 1")
		assert(not model.snapshot(cowTeams)[1].leaders.economy and not model.snapshot(cowTeams)[2].leaders.economy,
			"tied ranks do not qualify for leader cows once data is available")
		cowTeams[2].economy = 30000
		assert(model.snapshot(cowTeams, cowSnapshot)[1].ranks.economy == 2, "next update removes rank 1 after losing a category")
		cowTeams[2].economy, cowTeams[2].used = 5000, nil
		assert(model.snapshot(cowTeams)[1].ranks.efficiency == nil, "unavailable efficiency has no rank")
		local zero = model.snapshot({ [1] = team(0, 0, 0, 1, 1), [2] = team(0, 0, 0, 1, 1) })
		assert(not zero[1].leaders.combat and not zero[2].leaders.economy, "zero scores do not qualify as category leaders")

		local frame, spectator, fullView, ally = 0, true, true, 0
		local resigned = {}
		local missing = {}
		local killedReads, historyReads = {}, {}
		local names = { "Atlas", "Beacon", "Cinder", "Delta", "Ember", "Flint", "Glacier", "Harbor" }
		local function noOp() end
		local colors, shapes, strings, vertices = {}, {}, {}, {}
		local currentColor = { 1, 1, 1, 1 }
		local activeTexture, lastTexture
		local textureDraws = 0
		local texturedRects = {}
		local env = setmetatable({ widget = {}, WG = {}, Game = { gameID = "test", gameSpeed = 30 }, UnitDefs = definitions,
			VFS = { RAW_FIRST = 1, Include = function() return model end },
			GL = { TRIANGLE_FAN = 6, TRIANGLES = 4 },
			Spring = {
				GetGameFrame = function() return frame end,
				GetSpectatingState = function() return spectator, fullView end,
				GetMyAllyTeamID = function() return ally end,
				GetGaiaTeamID = function() return 99 end,
				GetTeamList = function()
					return missing[7] and { 0, 1, 2, 3, 4, 5, 6, 99 } or { 0, 1, 2, 3, 4, 5, 6, 7, 99 }
				end,
				GetTeamInfo = function(id) return id, id, false, false, "", math.floor(id / 4) end,
				GetPlayerList = function(id) return { id } end,
				GetPlayerInfo = function(id)
					if missing[id] then return end
					return names[id + 1], true, resigned[id] or false
				end,
				AreTeamsAllied = function(a, b) return math.floor(a / 4) == math.floor(b / 4) end,
				GetTeamStatsHistory = function(id, start)
					historyReads[id] = true
					if missing[id] then return end
					if not start then return 1 end
					return { { energyUsed = 0, metalUsed = 1000 + id * 200,
						energyProduced = 0, metalProduced = 1200 + id * 200 } }
				end,
				GetViewGeometry = function() return 1280, 720 end,
				GetConfigFloat = function() return 1 end,
				IsGUIHidden = function() return false end,
				GetTeamColor = function(id) return (id % 3) / 3 + 0.2, 0.7, 0.8, 1 end,
			},
			gl = {
				Texture = function(value) activeTexture = value end,
				TexRect = function(x1, y1, x2, y2)
					assert(activeTexture == ":l:LuaRules/Images/cow.png", "uses the existing Golden Cow award asset")
					lastTexture = activeTexture
					textureDraws = textureDraws + 1
					texturedRects[#texturedRects + 1] = { x1, y1, x2, y2, color = currentColor }
				end,
				Color = function(r, g, b, a)
					assert(type(r) == "number" and type(g) == "number" and type(b) == "number",
						"gl.Color requires separate numeric channels, not a table")
					currentColor = { r, g, b, a or 1 }
				end,
				GetTextWidth = function(value) return #value * 0.55 end,
				Text = function(value, x, y, size, options)
					strings[#strings + 1] = { value = tostring(value), x = x, y = y, size = size, options = options, color = currentColor }
				end,
				Rect = function(x1, y1, x2, y2)
					shapes[#shapes + 1] = { rect = { x1, y1, x2, y2 }, color = currentColor }
				end,
				Vertex = function(x, y) vertices[#vertices + 1] = { x, y } end,
				BeginEnd = function(mode, fn)
					vertices = {}; fn()
					shapes[#shapes + 1] = { vertices = vertices, mode = mode, color = currentColor }
				end,
			},
		}, { __index = _G })
		local chunk = assert(loadfile("luaui/Widgets/gui_award_tracker.lua"))
		setfenv(chunk, env)()
		local widget = env.widget
		widget:Initialize()
		assert(widget:GetConfigData().teams[7], "all eight humans included")
		widget:DrawScreen()
		assert(textureDraws == 25, "all eight players get three loading cows plus the header toggle before the first update")
		for _, rect in ipairs(texturedRects) do assert(rect.color[1] == 1, "loading cows do not pulse") end
		widget:PlayerChanged()
		widget:PlayerChanged()
		textureDraws, texturedRects = 0, {}
		widget:DrawScreen()
		assert(textureDraws == 25, "startup roster changes must retain all loading cows until the first timed update")
		for _, rect in ipairs(texturedRects) do assert(rect.color[1] == 1, "startup roster changes must not start a cow pulse") end
		textureDraws, texturedRects, shapes, strings = 0, {}, {}, {}
		for id = 0, 7 do
			local enemy = id < 4 and 4 or 0
			for i = 1, 8 - id do widget:UnitDestroyedByTeam(100 + i, 1, enemy, id) end
			for i = 1, id + 1 do widget:UnitDestroyedByTeam(200 + i, 2, enemy, id) end
		end
		local before = widget:GetConfigData().teams[0].all
		widget:UnitDestroyedByTeam(500, 1, 1, 0)
		widget:UnitDestroyedByTeam(501, 1, 4, nil)
		assert(widget:GetConfigData().teams[0].all == before, "friendly and unattributed kills excluded")
		historyReads = {}; frame = 149; widget:GameFrame(frame)
		assert(next(historyReads) == nil, "no resampling before 5 seconds")
		frame = 150; widget:GameFrame(frame)
		assert(historyReads[0] and historyReads[7], "5-second spectator refresh")
		widget:UnitDestroyedByTeam(600, 1, 4, 1)
		widget:UnitDestroyedByTeam(601, 1, 4, 1)
		for i = 1, 9 do widget:UnitDestroyedByTeam(800 + i, 2, 4, 0) end
		for i = 1, 2 do widget:UnitDestroyedByTeam(820 + i, 1, 4, 0) end
		frame = 300; widget:GameFrame(frame)
		widget:DrawScreen()
		local circles = 0
		for _, shape in ipairs(shapes) do if shape.mode == 6 then circles = circles + 1 end end
		assert(circles == 42 and textureDraws == 4, "three category leaders get cow icons plus the header toggle; other ranks remain circles")
		local goldenCircles = 0
		for _, shape in ipairs(shapes) do
			if shape.mode == 6 and shape.color[1] == 0.96 and shape.color[2] == 0.85 and shape.color[3] == 0.30 then
				goldenCircles = goldenCircles + 1
			end
		end
		assert(goldenCircles == 0, "yellow category circles are removed")
		local firstCow = texturedRects[2]
		assert(firstCow.color[1] < 1, "triple-category leaders pulse the actual cow texture")
		local whiteRects = 0
		for _, shape in ipairs(shapes) do
			local c = shape.color
			if shape.rect and c[1] == 1 and c[2] == 1 and c[3] == 1 then whiteRects = whiteRects + 1 end
		end
		assert(whiteRects == 4, "only the four alternating row backgrounds remain; cows have no white boxes, bands or stars")
		local initialShapes, initialStrings = shapes, strings
		widget:Update(0.5)
		shapes, strings, texturedRects = {}, {}, {}; widget:DrawScreen()
		assert(texturedRects[2].color[1] > firstCow.color[1] and texturedRects[2][3] - texturedRects[2][1] > firstCow[3] - firstCow[1],
			"cow brightness and size pulse over time")
		shapes, strings = initialShapes, initialStrings
		widget:UnitDestroyedByTeam(830, 1, 4, 1)
		widget:UnitDestroyedByTeam(831, 1, 4, 1)
		frame = 450; widget:GameFrame(frame); widget:Update(0.5)
		shapes, strings, texturedRects = {}, {}, {}; widget:DrawScreen()
		for _, rect in ipairs(texturedRects) do assert(rect.color[1] == 1, "losing a category stops the cow pulse at the next update") end
		local found = {}
		for _, item in ipairs(strings) do found[item.value] = true end
		assert(found.Atlas and found.Harbor and found.Combat and found.Eco and found.Eff)
		assert(widget:GetInfo().name == "Cow Farmer" and found["Cow Farmer"], "widget and header use the requested name")

		local sourceFile = assert(io.open("luaui/Widgets/gui_advplayerslist.lua", "rb"))
		local playerMenuSource = sourceFile:read("*a"); sourceFile:close()
		local rowSource = assert(playerMenuSource:match("(WG%.advplayerlist_api%.GetVisiblePlayerRows = function%(%).-)%s*WG%.advplayerlist_api%.GetAbsoluteResbars"))
		local menuOrder, menuOffsets = { -1, 2, 0, -2, 7, 1, 256, 99 }, { 0, 17, 34, 51, 68, 85, 102, 119 }
		local menuPlayers = { [0] = { team = 0 }, [1] = { team = 1 }, [2] = { team = 2 }, [7] = { team = 7 },
			[256] = { team = 3 }, [99] = { team = 99, spec = true } }
		local menuEnv = setmetatable({ WG = { advplayerlist_api = {} }, visiblePlayerRows = {},
			drawList = menuOrder, drawListOffset = menuOffsets, player = menuPlayers,
			widgetPosY = 130, widgetHeight = 300, widgetScale = 1, playerScale = 1,
			specOffset = 256, deadPlayerHeightReduction = 8, playerOffset = 17 }, { __index = _G })
		local rowChunk = assert(loadstring(rowSource)); setfenv(rowChunk, menuEnv)()
		local menuRows = menuEnv.WG.advplayerlist_api.GetVisiblePlayerRows()
		assert(#menuRows == 5 and menuRows[1].teamID == 2 and menuRows[2].teamID == 0, "actual menu order, labels/specs skipped")
		assert(menuRows[1].y == 421 and menuRows[5].y == 332 and menuRows[5].height == 9, "normal and shortened ghost rows align")
		menuEnv.widgetScale = 0.8
		assert(menuEnv.WG.advplayerlist_api.GetVisiblePlayerRows()[1].y == 362.8, "menu scaling is reflected in screen coordinates")
		menuEnv.widgetScale = 1
		local position = { 430, 1000, 300, 1280, 1 }
		env.WG.advplayerlist_api = { GetPosition = function() return position end,
			GetVisiblePlayerRows = menuEnv.WG.advplayerlist_api.GetVisiblePlayerRows }
		shapes, strings = {}, {}
		widget:DrawScreen()
		found = {}; circles = 0
		for _, item in ipairs(strings) do found[item.value] = true end
		for _, shape in ipairs(shapes) do if shape.mode == 6 then circles = circles + 1 end end
		assert(not found.Atlas and not found.Harbor and found["Cow Farmer"], "attached panel reuses existing names")
		assert(circles == 24, "visible leaders receive cows and other menu rows keep outlined rank circles")
		assert(shapes[1].rect[3] == position[2], "panel attaches flush to the left of the player menu")
		local sliderX1, sliderX2, sliderY = 861, 986, 314
		local function rankCenters()
			local centers = {}
			for _, shape in ipairs(shapes) do
				if shape.mode == 6 and shape.vertices[1][2] <= position[1] then centers[#centers + 1] = shape.vertices[1][2] end
			end
			return table.concat(centers, ",")
		end
		local closedCenters = rankCenters()
		assert(found["Adjust UI"] and not found.Transparency, "transparency controls start hidden behind Adjust UI")
		local closedSettings = widget:GetConfigData()
		assert(widget:MousePress(sliderX1, sliderY, 1)); widget:MouseRelease()
		assert(widget:GetConfigData().transparency == closedSettings.transparency, "hidden slider cannot change transparency")
		assert(widget:MousePress(940, 460, 1)); widget:MouseRelease()
		sliderY = position[1] + 53
		shapes, strings = {}, {}; widget:DrawScreen()
		local hasTransparency = false
		for _, item in ipairs(strings) do if item.value == "Transparency" then hasTransparency = true end end
		assert(hasTransparency and shapes[1].rect[3] == position[2], "Adjust UI opens transparency without moving the attached panel")
		assert(rankCenters() == closedCenters, "opening the top drawer preserves every rank row's exact center")
		assert(widget:IsAbove(sliderX1, sliderY), "top popout receives slider input above the header")
		assert(widget:MousePress(sliderX1, 314, 1)); widget:MouseRelease()
		assert(widget:GetConfigData().transparency == closedSettings.transparency, "old bottom slider area is inactive even with adjustments open")
		assert(widget:MousePress(sliderX1, sliderY, 1))
		assert(widget:GetConfigData().transparency == 0, "slider left is opaque")
		widget:MouseMove(sliderX2 + 100, sliderY)
		assert(widget:GetConfigData().transparency == 1, "drag clamps at fully transparent")
		widget:MouseRelease()
		shapes, strings = {}, {}; widget:DrawScreen()
		assert(shapes[1].color[4] == 0, "background becomes transparent")
		for _, item in ipairs(strings) do assert(item.color[4] == 1, "foreground stays readable") end
		local darkCircles, darkArrows = 0, 0
		for _, shape in ipairs(shapes) do
			if shape.color[1] == 0 and shape.color[2] == 0 and shape.color[3] == 0 and shape.color[4] == 1 then
				if shape.mode == 6 then darkCircles = darkCircles + 1 end
				if shape.mode == 4 or shape.rect then darkArrows = darkArrows + 1 end
			end
		end
		assert(darkCircles == 12 and darkArrows >= 15, "rank and momentum outlines survive full background transparency")
		for _, item in ipairs(strings) do
			if item.value == "Transparency" then assert(item.y > position[1] + 43, "slider label sits in the top popout") end
			if item.value == "Combat" then assert(item.size == 10 and item.color[1] == 0.95, "column labels are larger and brighter") end
			if tonumber(item.value) then
				assert(item.options == "c" and item.color[1] == 0.02, "rank digits use solid dark text without a thick outline")
			end
		end
		widget:SetConfigData({ transparency = 0.4 })
		assert(widget:GetConfigData().transparency == 0.4, "transparency restores independently of match state")
		widget:SetConfigData({ transparency = -1 })
		assert(widget:GetConfigData().transparency == 0, "saved transparency is clamped")
		widget:SetConfigData({ transparency = 0.25 })
		local originalVisibleRows = env.WG.advplayerlist_api.GetVisiblePlayerRows
		env.WG.advplayerlist_api.GetVisiblePlayerRows = function()
			return { { teamID = 0, y = 400, height = 6 }, { teamID = 1, y = 394, height = 6 },
				{ teamID = 2, y = 388, height = 6 } }
		end
		shapes, strings, texturedRects = {}, {}, {}; widget:DrawScreen()
		local fittedSymbols = 0
		local function assertFitsRow(y1, y2)
			local midpoint = (y1 + y2) / 2
			if midpoint >= 385 and midpoint <= 403 and y2 - y1 < 10 then
				local center = 400 - math.floor((400 - midpoint) / 6 + 0.5) * 6
				assert(y1 >= center - 3 and y2 <= center + 3, "symbols fit tightly packed player rows")
				fittedSymbols = fittedSymbols + 1
			end
		end
		for _, shape in ipairs(shapes) do
			if shape.rect then assertFitsRow(shape.rect[2], shape.rect[4])
			else
				local low, high = math.huge, -math.huge
				for _, vertex in ipairs(shape.vertices) do low, high = math.min(low, vertex[2]), math.max(high, vertex[2]) end
				assertFitsRow(low, high)
			end
		end
		for _, rect in ipairs(texturedRects) do assertFitsRow(rect[2], rect[4]) end
		assert(fittedSymbols >= 18, "rank circles, cows and arrows follow compressed rows together")
		for _, item in ipairs(strings) do assert(item.value ~= "Scale", "attached alignment has no independent scale slider") end
		assert(widget:MousePress(940, 460, 1)); widget:MouseRelease()
		strings = {}; widget:DrawScreen()
		for _, item in ipairs(strings) do assert(item.value ~= "Transparency", "Adjust UI closes its controls") end
		assert(widget:MousePress(940, 460, 1)); widget:MouseRelease()
		env.WG.advplayerlist_api.GetVisiblePlayerRows = originalVisibleRows
		local allyBackup = {}
		for index, teamID in ipairs({ 0, 2, 4, 6 }) do
			local teamData = widget:GetConfigData().teams[teamID]
			allyBackup[teamID], teamData.ally = teamData.ally, index - 1
		end
		env.WG.advplayerlist_api.GetVisiblePlayerRows = function()
			return { { teamID = 0, y = 420, height = 17 }, { teamID = 2, y = 390, height = 17 },
				{ teamID = 4, y = 360, height = 17 }, { teamID = 6, y = 330, height = 17 } }
		end
		shapes, strings = {}, {}; widget:DrawScreen()
		local separators = 0
		for _, shape in ipairs(shapes) do
			if shape.rect and shape.color[1] == 0.7 and shape.color[4] == 0.4 then
				separators = separators + 1
				assert(shape.rect[1] == 852 and shape.rect[3] == 995, "separator spans only Cow Farmer's attached columns")
				local expectedY = 435 - 30 * separators
				assert(shape.rect[2] == expectedY - 0.5 and shape.rect[4] == expectedY + 0.5,
					"separator aligns with the space between the player menu's alliance groups")
			end
		end
		assert(separators == 3, "four alliances have three Cow Farmer separators")
		for teamID, originalAlly in pairs(allyBackup) do widget:GetConfigData().teams[teamID].ally = originalAlly end
		env.WG.advplayerlist_api.GetVisiblePlayerRows = originalVisibleRows
		table.remove(menuOrder, 5); table.remove(menuOffsets, 5)
		assert(#menuEnv.WG.advplayerlist_api.GetVisiblePlayerRows() == 4, "collapsed menu rows disappear")
		table.insert(menuOrder, 5, 7); table.insert(menuOffsets, 5, 68)
		widget:DrawScreen()
		local settings = widget:GetConfigData()
		assert(widget:MousePress(910, 460, 1)); widget:MouseMove(700, 600); widget:MouseRelease()
		assert(widget:GetConfigData().x == settings.x and widget:GetConfigData().y == settings.y, "attached header cannot detach or move the menu")
		widget:TextCommand("cowfarmer"); assert(not widget:IsAbove(900, 400)); widget:TextCommand("cowfarmer")
		assert(widget:IsAbove(900, 400), "new toggle command works")
		assert(not widget:IsAbove(1001, 400), "attached controls leave player-menu input alone")
		assert(widget:MousePress(983, 461, 1)); widget:MouseRelease()
		assert(widget:GetConfigData().visible == false and widget:IsAbove(983, 461), "cow icon stays clickable beside the player menu after closing")
		assert(not widget:IsAbove(900, 400) and widget:GetTooltip(983, 461) == "Open Cow Farmer")
		local oldTextureDraws = textureDraws
		shapes, strings = {}, {}; widget:DrawScreen()
		assert(textureDraws == oldTextureDraws + 1 and lastTexture and activeTexture == false, "closed panel draws its toggle and releases the texture")
		assert(#strings == 0, "closed panel draws no standings or labels")
		assert(not widget:MousePress(983, 461, 3), "right click does not toggle")
		assert(widget:MousePress(983, 461, 1)); widget:MouseRelease()
		assert(widget:GetConfigData().visible and widget:GetTooltip(983, 461) == "Close Cow Farmer")
		local skinCalls, fontCalls = 0, 0
		env.WG.FlowUI = { Draw = {
			RectRound = function(x1, y1, x2, y2, corner, tl, tr, br, bl, lower, upper)
				assert(tr == 0 and br == 0, "attached right edge joins the menu")
				skinCalls = skinCalls + 1
				env.gl.Color(unpack(lower)); env.gl.Rect(x1, y1, x2, y2)
			end,
			Slider = noOp,
			SliderKnob = noOp,
		} }
		env.WG.fonts = { getFont = function(face, size, outlineSize, outlineStrength)
			assert(face == 2 and outlineSize == 0.25 and outlineStrength == 3, "bold font with stronger outline")
			return {
			Begin = noOp, End = noOp, SetOutlineColor = function(_, r, g, b, a) assert(r == 0 and g == 0 and b == 0 and a == 1) end,
			SetTextColor = function(_, ...) env.gl.Color(...) end,
			Print = function(_, ...) fontCalls = fontCalls + 1; env.gl.Text(...) end,
		} end }
		widget:DrawScreen()
		assert(skinCalls == 3 and fontCalls > 0, "BAR skin and shared font render the attached panel and top popout")
		local flowFile = assert(io.open("luaui/Widgets/gui_flowui.lua", "rb"))
		local flowSource = flowFile:read("*a"):gsub("\r\n", "\n"); flowFile:close()
		local elementStart = assert(flowSource:find("WG.FlowUI.Draw.Element = function(", 1, true))
		local elementEnd = assert(flowSource:find("\n--[[\n\tButton", elementStart, true))
		local tileCalls, elementCalls = 0, 0
		env.WG.FlowUI.scale, env.WG.FlowUI.vsx, env.WG.FlowUI.vsy = 1, 1280, 720
		env.WG.FlowUI.elementPadding, env.WG.FlowUI.elementCorner = 3, 3
		env.WG.FlowUI.tileOpacity, env.WG.FlowUI.tileSize = 0.014, 0.02
		env.WG.FlowUI.Draw.RectRound = noOp
		env.WG.FlowUI.Draw.RectRoundOutline = noOp
		env.WG.FlowUI.Draw.TexturedRectRound = function(...) tileCalls = tileCalls + 1 end
		local nativeEnv = setmetatable({ WG = env.WG, gl = env.gl, mathMin = math.min, mathFloor = math.floor }, { __index = _G })
		local nativeChunk = assert(loadstring(flowSource:sub(elementStart, elementEnd - 1)))
		setfenv(nativeChunk, nativeEnv)()
		local nativeElement = env.WG.FlowUI.Draw.Element
		env.WG.FlowUI.Draw.Element = function(...)
			local args = { ... }
			assert(args[6] == 0 and args[7] == 0 and args[10] == 0 and args[11] == 0,
				"native panel joins the player menu without a second right border")
			assert(args[13] == 0.75, "native panel receives saved transparency")
			elementCalls = elementCalls + 1
			nativeElement(...)
		end
		widget:DrawScreen()
		assert(elementCalls == 3 and tileCalls == 3, "actual BAR panel renderer supplies the shared background texture")
		widget:SetConfigData({ transparency = 1 })
		widget:DrawScreen()
		assert(elementCalls == 3, "fully transparent background skips the native texture and fixed-opacity gloss")
		widget:SetConfigData({ transparency = 0.25 })
		env.WG.FlowUI, env.WG.fonts = nil, nil
		shapes, strings = {}, {}
		widget:DrawScreen()

		local saved = widget:GetConfigData()
		widget:SetConfigData(saved); widget:Initialize()
		assert(widget:GetConfigData().teams[0].all == saved.teams[0].all, "reload retains this match's kills")
		resigned[7] = true
		widget:PlayerChanged()
		assert(widget:GetConfigData().teams[7].all == saved.teams[7].all, "resigned players retain their standings")
		local departedUsed, departedProduced = saved.teams[7].used, saved.teams[7].produced
		missing[7] = true
		widget:PlayerChanged()
		assert(widget:GetConfigData().teams[7].used == departedUsed
			and widget:GetConfigData().teams[7].produced == departedProduced, "missing engine history retains last known efficiency inputs")
		local retained = widget:GetConfigData()
		env.widget = {}; chunk(); widget = env.widget
		widget:SetConfigData(retained); widget:Initialize()
		assert(widget:GetConfigData().teams[7].all == retained.teams[7].all, "departed team survives a fresh widget reload")
		assert(widget:GetConfigData().teams[7].members[1].name == "Harbor", "last known departed-player name is retained")
		local parentMenu = env.WG.advplayerlist_api
		env.WG.advplayerlist_api = nil
		strings = {}; widget:DrawScreen()
		local departedVisible = false
		for _, item in ipairs(strings) do if item.value == "Harbor" then departedVisible = true end end
		assert(departedVisible, "standalone roster still renders a player missing from engine lists")
		env.WG.advplayerlist_api = parentMenu
		spectator, fullView = false, false
		historyReads = {}; widget:PlayerChanged()
		local playerData = widget:GetConfigData()
		assert(playerData.teams[0] and playerData.teams[3] and not playerData.teams[4], "player variant contains only allies")
		assert(not historyReads[4] and not historyReads[7], "player variant never queries enemy history")
		assert(playerData.teams[0].all == 0, "global observations do not leak into player variant")
		widget:UnitDestroyedByTeam(700, 1, 4, 0)
		assert(widget:GetConfigData().teams[0].all == 60000)
		spectator, fullView = true, true
		widget:PlayerChanged()
		assert(widget:GetConfigData().teams[0].all == 60000, "resigning into spectator mode preserves accumulated allied kills")
		spectator, fullView = false, false
		widget:PlayerChanged()
		widget:UnitDestroyedByTeam(702, 1, 4, 0)
		spectator, fullView = true, true
		widget:GameOver()
		assert(widget:GetConfigData().scope == "allies:0" and not widget:GetConfigData().teams[4], "endgame visibility changes preserve the original ranking scope")
		missing[0] = true
		widget:PlayerChanged()
		assert(widget:GetConfigData().teams[0].all == 60000, "departures after game over leave the final leaderboard intact")
		widget:UnitDestroyedByTeam(701, 1, 4, 0)
		assert(widget:GetConfigData().teams[0].all == 60000, "final estimate freezes")

	end)
end)

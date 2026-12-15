local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter roster drawing", function()
	it("reuses the display list until the visible values, font, or layout change", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local cache = assert(source:match("(function rowLayout%.rosterPaintValues.-)function rowLayout%.drawRosterOverlays"))
		local player = { name = "Player", army = 10, eco = 20, buildPower = 30, focus = "Observing" }
		local lists, painted, builds = {}, nil, 0
		local env = setmetatable({
			S = {},
			rowLayout = {
				display = { nameMode = "Full", focus = true },
				scroll = { offset = 0 },
				showValues = true,
				paintDirty = true,
				drawRoster = function()
					return { player.lastSeen and player.army or "?", player.focus }
				end,
			},
			state = { teams = { player } },
			rowPositions = { { teamID = 1, column = 1, offset = 0 } },
			groups = { { 1 } },
			columns = {},
			playerName = function(team)
				return team.name
			end,
			compact = tostring,
			Spring = {
				GetTeamColor = function()
					return 1, 0, 0, 1
				end,
			},
			gl = {
				CreateList = function(draw)
					builds = builds + 1
					lists[builds] = draw()
					return builds
				end,
				DeleteList = function(id)
					lists[id] = nil
				end,
				CallList = function(id)
					painted = lists[id]
				end,
			},
		}, { __index = _G })
		local chunk = loadstring and setfenv(assert(loadstring(cache)), env) or assert(load(cache, path, "t", env))
		chunk()
		local layout = env.rowLayout
		layout.drawCachedRoster()
		layout.drawCachedRoster()
		player.army = 30
		layout.paintDirty = true
		layout.drawCachedRoster()
		assert.equals(1, builds)
		assert.same({ "?", "Observing" }, painted)

		player.lastSeen, player.army, player.focus = 1, 52, "Arming"
		layout.paintDirty = true
		layout.drawCachedRoster()
		assert.equals(2, builds)
		assert.is_nil(lists[1])
		assert.same({ 52, "Arming" }, painted)

		layout.scroll.offset = 30
		layout.paintDirty = true
		layout.drawCachedRoster()
		assert.equals(3, builds)
		env.font = {}
		layout.paintDirty = true
		layout.drawCachedRoster()
		assert.equals(4, builds)

		layout.toolbarScale, layout.toolbarBottom = 1, 400
		env.adjusting, env.verticalY, env.boldY, env.left = true, 100, 200, 0
		env.overAdjust = function() return false end
		env.toggleHit = function(_, y, row, column) return y == row and column == 1 end
		local controls = assert(source:match("(local function handlePanelControls.-)function widget:MousePress"))
		local handle = setfenv(assert(loadstring(controls .. "\nreturn handlePanelControls")), env)()
		layout.drawRoster = function()
			return layout.showValues and { player.army, player.focus } or { "values hidden" }
		end
		handle(0, 178)
		assert.is_false(layout.showValues)
		assert.is_true(layout.paintDirty)
		layout.drawCachedRoster()
		assert.equals(5, builds)
		assert.same({ "values hidden" }, painted)
		handle(0, 178)
		layout.drawCachedRoster()
		assert.equals(6, builds)
		assert.same({ 52, "Arming" }, painted)
	end)
	it("switches to connected spectators, refreshes the list and keeps roster scrolling separate", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local players = {
			[1] = { "Zulu", true, true }, [2] = { "alpha", true, true },
			[3] = { "Player", true, false }, [4] = { "Gone", false, true },
		}
		local scans, draws = 0, {}
		local env = setmetatable({
			rowLayout = { toolbarScale = 1, height = 20, baseline = 57, headerBaseline = 38,
				spectators = { list = {}, offset = 0, paint = {} }, scroll = { offset = 50 }, pager = { offset = 3 } },
			top = 400, bottom = 100, left = 0, right = 500, scale = 1, fontSize = 11, controlsHeight = 0, page = 4,
			vertical = true, groups = { {}, {} },
			widget = { IsAbove = function() return true end }, WG = {}, S = {},
			Spring = {
				GetPlayerList = function()
					scans = scans + 1
					local ids = {}; for id in pairs(players) do ids[#ids + 1] = id end; return ids
				end,
				GetPlayerInfo = function(id, includeOptions) assert.is_true(includeOptions); return unpack(players[id], 1, 11) end,
				GetMouseState = function() return 20, 200 end,
			},
			overAdjust = function() return false end,
			color = function() end, measureText = function(value) return #value end,
			printText = function(value) draws[#draws + 1] = value end,
		}, { __index = _G })
		env.returnSkill = function(value) env.playerSkill = value end
		local function run(code) setfenv(assert(loadstring(code)), env)() end
		run(assert(source:match("(local function playerSkill.-)local function playerIdentity")) .. "\nreturnSkill(playerSkill)")
		run(assert(source:match("(function rowLayout.refreshSpectators.-)function widget:Initialize")))
		run(assert(source:match("(function S.setContentScrollbar.-)local function contentThumb")))
		run(assert(source:match("(function rowLayout.spectatorAt.-)function widget:DrawScreen")))
		run(assert(source:match("(function widget:MouseWheel%(up%).-)function widget:TextCommand")))
		local geometry = assert(source:match("(if rowLayout.showSpectators then%s+local specs = rowLayout.spectators%s+specs.visibleRows.-)%s+rowLayout.toolbarScale = toolbarFactor"))
		env.layout = function()
			env.listTop, env.rowLayout.hidden = 359, false
			run(geometry)
		end
		local layout = env.rowLayout
		layout.refreshSpectators()
		assert.equals(0, scans)
		assert.is_true(layout.overSpecs(336, 390))
		run(assert(source:match("(function widget:MousePress%(x, y, button%)%s+if button ~= 1 or not widget:IsAbove.-)function widget:MouseMove")))
		assert.is_false(layout.overSpecs(295, 390))
		assert.is_false(layout.overSpecs(390, 390))
		assert.is_true(env.widget:MousePress(336, 390, 1))
		assert.is_true(layout.showSpectators)
		assert.same({ { id = 2, name = "alpha", skill = "?", inferred = false }, { id = 1, name = "Zulu", skill = "?", inferred = false } }, layout.spectators.list)
		local previous = layout.spectators.list
		layout.refreshSpectators()
		assert.equals(previous, layout.spectators.list)
		layout.drawSpectators()
		assert.same({ "Spectators (2)", "alpha", "?", "Zulu", "?" }, draws)
		local selected
		env.S.pressContentScrollbar = function() return false end
		env.S.cornerDirection = function() return false end
		env.S.selectPlayer = function(id) selected = id end
		assert.is_true(env.widget:MousePress(20, 343, 1))
		assert.equals(2, selected)
		assert.equals("42", env.playerSkill({ skill = "42.1", skilluncertainty = "2" }))
		assert.equals("*42", env.playerSkill({ skill = "~42.1", skilluncertainty = "2" }))
		assert.equals("??", env.playerSkill({ skill = "42.1", skilluncertainty = "9" }))
		assert.equals("42", env.playerSkill({ skill = "(42.1)" }))
		players[1][2], players[3][3] = false, true
		layout.refreshSpectators()
		assert.same({ { id = 2, name = "alpha", skill = "?", inferred = false }, { id = 3, name = "Player", skill = "?", inferred = false } }, layout.spectators.list)
		for id = 5, 45 do players[id] = { "Spectator " .. id, true, true } end
		layout.refreshSpectators(); env.layout()
		assert.is_true(layout.spectators.maximum > 0)
		assert.is_false(layout.spectators.contentScrollbar.horizontal)
		assert.equals(488, layout.spectators.contentScrollbar.left)
		env.widget:MouseWheel(false)
		assert.equals(1, layout.spectators.offset)
		env.widget:MouseWheel(true)
		assert.equals(0, layout.spectators.offset)
		draws = {}; layout.drawSpectators()
		assert.equals(layout.spectators.visibleRows * 2 + 1, #draws)
		env.vertical = false; env.layout()
		assert.equals(2, layout.spectators.columns)
		assert.equals(math.ceil(#layout.spectators.list / 2), layout.spectators.columnRows)
		assert.is_false(layout.spectators.contentScrollbar.horizontal)
		draws = {}; layout.drawSpectators()
		assert.equals(layout.spectators.visibleRows * 4 + 1, #draws)
		assert.equals(layout.spectators.list[layout.spectators.columnRows + 1].name, draws[layout.spectators.visibleRows * 2 + 2])
		env.vertical = true; env.layout()
		assert.equals(1, layout.spectators.columns)
		draws = {}; layout.drawSpectators()
		assert.equals(layout.spectators.visibleRows * 2 + 1, #draws)
		assert.is_true(env.widget:MousePress(336, 390, 1))
		assert.is_false(layout.showSpectators)
		assert.equals(4, env.page)
		assert.equals(50, layout.scroll.offset)
		assert.equals(3, layout.pager.offset)
		layout.toggleSpectators()
		players[2][11] = { skill = "53.2", skilluncertainty = "2" }
		layout.refreshSpectators()
		assert.equals("53", layout.spectators.list[1].skill)
	end)
	it("follows spectator cameras on a single click without changing the viewed team", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a"); file:close()
		local now, followed = 1, nil
		local env = setmetatable({ S = { selection = { team = 9 } },
			Spring = { GetSpectatingState = function() return true end,
				GetPlayerInfo = function() return "Spectator", true, true, 9 end,
				GetModKeyState = function() return false, false end },
			WG = { lockcamera = { SetPlayerID = function(id) followed = id end } },
			os = { clock = function() return now end },
		}, { __index = _G })
		setfenv(assert(loadstring(assert(source:match("(function S.selectPlayer.-)function S.applySelection")))), env)()
		assert.is_true(env.S.selectPlayer(4))
		assert.is_nil(env.S.selection)
		assert.equals(4, followed)
		assert.is_nil(env.S.lastPlayer)
		now = 2
		assert.is_true(env.S.selectPlayer(9))
		assert.equals(9, followed)
		assert.is_nil(env.S.selection)
	end)
	it("marks only the currently followed spectator and clears the mark immediately", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a"); file:close()
		local watched, lines, icons = 0, {}, {}
		local env = setmetatable({
			rowLayout = { spectators = { nameBounds = {
				[0] = { left = 10, right = 80, y = 300 },
				[9] = { left = 220, right = 285, y = 280 },
			} } }, scale = 1, color = function() end,
			WG = { lockcamera = { GetPlayerID = function() return watched end } },
			gl = { Rect = function(...) lines[#lines + 1] = { ... } end,
				TexRect = function(...) icons[#icons + 1] = { ... } end, Texture = function() end },
		}, { __index = _G })
		setfenv(assert(loadstring(assert(source:match("(function rowLayout.drawSpectatorOverlay.-)function widget:DrawScreen")))), env)()
		env.rowLayout.drawSpectatorOverlay()
		assert.same({ 7, 297, 83, 298 }, lines[1])
		assert.same({ 84, 298, 96, 310 }, icons[1])
		watched = 9
		env.rowLayout.drawSpectatorOverlay()
		assert.same({ 217, 277, 288, 278 }, lines[2])
		watched = false
		env.rowLayout.drawSpectatorOverlay()
		watched = 3
		env.rowLayout.drawSpectatorOverlay()
		assert.equals(2, #lines)
		assert.equals(2, #icons)
	end)
end)

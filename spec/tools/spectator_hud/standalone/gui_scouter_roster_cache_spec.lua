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
end)

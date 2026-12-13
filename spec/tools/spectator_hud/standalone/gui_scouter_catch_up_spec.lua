local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Catching Up window", function()
	it("draws BAR catch-up progress onscreen and restores the native drawing path", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local factory = assert(source:match("(S%.factories%.rejoin = .-return widget%s+end)"))
		local frame, teamBottom, drawnBottom, draws, blurLists = 20, 2, nil, 0, 0
		local blockBelowTeam
		local function noop() end
		local native = {}
		local env = setmetatable({
			widget = native,
			S = {
				factories = {},
				minimap = { revision = 0 },
				minimapOffset = function(_, bottom)
					if blockBelowTeam and bottom < teamBottom then return end
					return 0, 0
				end,
				recordWindow = function(_, _, bottom)
					drawnBottom = bottom
				end,
			},
			Game = { gameSpeed = 30 },
			GL = {},
			BAR = { I18N = function() return "Catching up" end },
			Spring = {
				GetGameFrame = function() return frame end,
				GetConfigFloat = function(_, default) return default end,
				IsReplay = function() return false end,
				GetGameSpeed = function() return 1, 1, false end,
				IsGameOver = function() return false end,
			},
			WG = {
				guishader = {
					InsertDlist = function()
						blurLists = blurLists + 1
					end,
					RemoveDlist = noop,
				},
				scouterTeamArmy = { GetPosition = function() return { teamBottom + 98, 0, teamBottom, 1920 } end },
				FlowUI = { Draw = { RectRound = noop, TexturedRectRound = noop } },
				fonts = { getFont = function() return setmetatable({}, { __index = function() return noop end }) end },
			},
			gl = setmetatable({
				GetViewSizes = function() return 1920, 1080 end,
				CreateList = function() return 1 end,
				CallList = function()
					draws = draws + 1
				end,
			}, { __index = function() return noop end }),
		}, { __index = _G })
		local function loadWidget(code, filename)
			local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, filename, "t", env))
			chunk()
		end
		local nativePath = "luaui/Widgets/gui_rejoinprogress.lua"
		local nativeFile = assert(io.open(nativePath, "rb"))
		local nativeSource = nativeFile:read("*a")
		nativeFile:close()
		loadWidget(nativeSource, nativePath)
		loadWidget(shell .. factory, path)
		local scouter = {}
		env.S.factories.rejoin(scouter)
		native:Initialize()
		scouter:Initialize()

		native:GameProgress(1500)
		native:Update(1)
		assert.is_true(env.WG.rejoin.showingRejoining())
		native:DrawScreen()
		assert.equals(0, draws)
		scouter:DrawScreen()
		assert.equals(130, drawnBottom)
		assert.equals(1, draws)
		assert.equals(0, blurLists)

		teamBottom = 600
		scouter:DrawScreen()
		assert.equals(522, drawnBottom)
		blockBelowTeam = true
		scouter:DrawScreen()
		assert.equals(728, drawnBottom)
		blockBelowTeam = false

		scouter:Shutdown()
		native:DrawScreen()
		assert.equals(4, draws)
		assert.equals(1, blurLists)

		scouter:Initialize()
		frame = 1500
		native:Update(1)
		scouter:DrawScreen()
		assert.equals(4, draws)
		assert.is_false(env.WG.rejoin.showingRejoining())
	end)
end)

local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Catching Up window", function()
	it("stays onscreen when Team Armies is docked at the bottom", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local factory = assert(source:match("(S%.factories%.rejoin = .-return widget%s+end)"))
		local frame, teamBottom, drawnBottom = 20, 2, nil
		local function noop() end
		local env = setmetatable({
			S = {
				factories = {},
				minimap = { revision = 0 },
				minimapOffset = function()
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
				scouterTeamArmy = { GetPosition = function() return { 100, 0, teamBottom } end },
				FlowUI = { Draw = { RectRound = noop, TexturedRectRound = noop } },
				fonts = { getFont = function() return setmetatable({}, { __index = function() return noop end }) end },
			},
			gl = setmetatable({
				GetViewSizes = function() return 1920, 1080 end,
				CreateList = function() return 1 end,
			}, { __index = function() return noop end }),
		}, { __index = _G })
		local code = shell .. factory
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local widget = {}
		env.S.factories.rejoin(widget)
		widget:Initialize()

		widget:GameProgress(1500)
		widget:Update(1)
		widget:DrawScreen()
		assert.is_true(drawnBottom > 0)

		teamBottom = 800
		widget:ViewResize()
		widget:DrawScreen()
		assert.equals(722, drawnBottom)

		frame = 1500
		widget:Update(1)
		assert.is_false(env.WG.rejoin.showingRejoining())
	end)
end)

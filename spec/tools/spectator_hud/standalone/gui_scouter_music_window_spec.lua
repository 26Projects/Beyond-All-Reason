local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Music window", function()
	it("uses the shared shell for resizing and leaves playback and volume events with the toolbar", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(S%.drawEpoch = 0.-)S%.model ="))
		local music = assert(source:match("(local musicWindow = %b{}.-)return widget%s+end%s+S%.privateGlobals%.camera"))
		local function noop() end
		local presses, moves, releases, draws = 0, 0, 0, 0
		local widget = {
			Initialize = noop,
			SetConfigData = noop,
			GetConfigData = function() return {} end,
			MousePress = function() presses = presses + 1; return true end,
			MouseMove = function() moves = moves + 1 end,
			MouseRelease = function() releases = releases + 1 end,
		}
		local env = setmetatable({
			widget = widget,
			S = { drawOrder = {}, children = {} },
			WG = {},
			Spring = {
				GetViewGeometry = function() return 1920, 1080 end,
				GetConfigFloat = function(_, default) return default end,
			},
			gl = { Texture = noop, Color = noop, Rect = noop },
			showGUI = true,
			buttons = {},
			drawMusicToolbar = function() draws = draws + 1 end,
		}, { __index = _G })
		env.layoutMusicControls = function()
			env.buttons.volume = { env.left + 100, env.bottom, env.left + 180, env.top }
		end
		local code = shell .. music
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local place, placements = env.S.windowShell.place, 0
		env.S.windowShell.place = function(...)
			placements = placements + 1
			return place(...)
		end
		widget:SetConfigData({ scouterWindow = { x = 0.1, y = 0.9, width = 280, height = 26 } })
		widget:Initialize()
		widget:DrawScreen()
		local top, left, bottom, right = (unpack or table.unpack)(env.WG.scouterMusicWindow.GetPosition())
		assert.is_true(widget:MousePress(right - 3, bottom + 2, 1))
		assert.is_true(widget:MouseMove(right + 117, bottom - 22))
		assert.is_true(widget:MouseRelease(right + 117, bottom - 22, 1))
		local config = widget:GetConfigData().scouterWindow
		assert.equals(400, config.width)
		assert.equals(50, config.height)
		assert.equals(0, presses)

		local y = top - 10
		assert.is_true(widget:MousePress(left + 40, y, 1))
		widget:MouseRelease(left + 40, y, 1)
		assert.is_true(widget:MousePress(left + 130, y, 1))
		widget:MouseMove(left + 140, y)
		widget:MouseRelease(left + 140, y, 1)
		assert.equals(2, presses)
		assert.equals(1, moves)
		assert.equals(2, releases)
		assert.equals(1, draws)
		assert.is_true(placements > 0)
	end)
end)

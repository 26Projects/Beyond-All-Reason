local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Music window", function()
	it("delegates playback while keeping the track title and window controls", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(S%.drawEpoch = 0.-)S%.model ="))
		local music = assert(source:match("(S%.factories%.music = .-)S%.factories%.camera"))
		local function noop() end
		local mouseX, mouseY = 0, 0
		local hidden, printed, toggles, skips = false, nil, 0, 0
		local faders = {}
		local native = {
			SetExternalToolbar = function(value) hidden = value end,
			GetShowGui = function() return true end,
			GetPlaybackState = function() return "BAR Track", true, 10, 60, 80, 99 end,
			TogglePlayback = function() toggles = toggles + 1 end,
			NextTrack = function() skips = skips + 1 end,
			GetFaderPosition = function(value) return value end,
			SetFaderPosition = function(key, value) faders[key] = value end,
		}
		local font = {
			Begin = noop, End = noop, SetTextColor = noop, SetOutlineColor = noop,
			GetTextWidth = function() return 4 end,
			Print = function(_, value) printed = value:sub(5) end,
		}
		local env = setmetatable({
			S = { factories = {}, drawOrder = {}, children = {} },
			WG = {
				music = { GetShowGui = native.GetShowGui },
				fonts = { getFont = function() return font end },
				FlowUI = { Draw = { Element = noop, Slider = noop, SliderKnob = noop } },
			},
			Spring = {
				GetViewGeometry = function() return 1920, 1080 end,
				GetConfigFloat = function(_, default) return default end,
				GetMouseState = function() return mouseX, mouseY end,
			},
			gl = { Texture = noop, Color = noop, Rect = noop, Scissor = noop, TexRect = noop },
			math = setmetatable({ clamp = function(value, low, high) return math.max(low, math.min(high, value)) end }, { __index = math }),
		}, { __index = _G })
		local code = shell .. music
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local widget = {}
		env.S.factories.music(widget)
		widget:SetConfigData({ scouterWindow = { x = 0.1, y = 0.9, width = 280, height = 26 } })
		widget:Initialize()
		assert.is_nil(env.WG.scouterMusicWindow.GetPosition())

		env.WG.music = native
		widget:Update()
		assert.is_true(hidden)
		assert.is_nil(widget:GetStockDock())
		widget:DrawScreen()
		assert.equals("BAR Track", printed)
		local top, left, bottom, right = (unpack or table.unpack)(env.WG.scouterMusicWindow.GetPosition())
		local y = (top + bottom) / 2
		assert.is_true(widget:MousePress(left + 20, y, 1))
		widget:MouseRelease()
		assert.is_true(widget:MousePress(left + 44, y, 1))
		widget:MouseRelease()
		assert.equals(1, toggles)
		assert.equals(1, skips)
		assert.is_true(widget:MousePress(left + 92, y, 1))
		assert.is_true(widget:MouseMove(left + 107, y))
		widget:MouseRelease()
		assert.is_true(faders.musicvolume > 0 and faders.musicvolume < 1)
		assert.is_true(widget:MousePress(left + 167, y, 1))
		widget:MouseRelease()
		assert.is_true(faders.volume > 0 and faders.volume < 1)

		assert.is_true(widget:MousePress(right - 3, bottom + 2, 1))
		assert.is_true(widget:MouseMove(right + 117, bottom - 22))
		assert.is_true(widget:MouseRelease())
		local config = widget:GetConfigData().scouterWindow
		assert.equals(400, config.width)
		assert.equals(50, config.height)
		widget:Shutdown()
		assert.is_false(hidden)
		assert.is_nil(env.WG.scouterMusicWindow)

		env.WG.music = { GetShowGui = native.GetShowGui }
		widget:Initialize()
		widget:DrawScreen()
		local dock = assert(widget:GetStockDock())
		assert.equals(216, dock[2])
		assert.equals(dock[1], dock[3])
		assert.equals(dock, widget:GetStockDock())
		assert.is_false(widget:MousePress(dock[2] + 30, dock[1] + 10, 1))
		assert.is_true(widget:MousePress(dock[2] - 4, dock[1] + 10, 1))
		widget:MouseMove(dock[2] + 96, dock[1] + 30)
		assert.is_true(widget:MouseRelease())
		local moved = assert(widget:GetStockDock())
		assert.is_true(moved[2] > dock[2] and moved[1] > dock[1])
		assert.is_true(widget:MousePress(moved[4] - 2, moved[1] - 2, 1))
		assert.is_true(widget:MouseMove(moved[4] + 78, moved[1] - 17))
		assert.is_true(widget:MouseRelease())
		assert.is_true(widget:GetStockDock()[4] > moved[4])
		widget:Shutdown()
	end)
end)

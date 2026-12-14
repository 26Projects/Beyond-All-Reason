local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter replay controls", function()
	it("routes playback, keeps the dragged position, and stays unavailable outside replays", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local factory = assert(source:match("(S%.factories%.replay = .-)\r?\n\r?\nS%.factories%.vote"))
		local replay, paused, frame, lastCommand = true, false, 0, nil
		local env = setmetatable({
			S = {
				factories = {},
				minimapOffset = function()
					return 0, 0
				end,
				snapWindow = function(_, left, top, width, height)
					return left / width, top / height
				end,
			},
			Spring = {
				IsReplay = function()
					return replay
				end,
				GetViewGeometry = function()
					return 1000, 800
				end,
				GetConfigFloat = function()
					return 1
				end,
				GetGameFrame = function()
					return frame
				end,
				GetGameSpeed = function()
					return 1, 1, paused
				end,
				SendCommands = function(command)
					lastCommand = command
				end,
			},
		}, { __index = _G })
		local sizing = assert(source:match("(function S%.toolbarScale.-)function S%.limitPanelResize"))
		local code = sizing .. shell .. factory
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local widget = {}
		env.S.factories.replay(widget)
		assert.is_false(widget.disabled)
		assert.is_true(widget:MousePress(520, 555, 1))
		assert.equals("setspeed 0.5", lastCommand)
		assert.is_true(widget:MousePress(540, 505, 1))
		assert.equals("skip 1", lastCommand)
		frame = 10
		widget:MousePress(540, 505, 1)
		assert.equals("pause 1", lastCommand)
		paused = true
		widget:MousePress(540, 505, 1)
		assert.equals("pause 0", lastCommand)
		widget:MousePress(510, 590, 1)
		widget:MouseMove(610, 550)
		widget:MouseRelease()
		assert.equals(0.6, widget:GetConfigData().x)
		assert.equals(0.7, widget:GetConfigData().y)
		assert.is_false(widget:IsAbove(510, 550))
		assert.is_true(widget:MousePress(900, 550, 1))
		assert.is_true(widget:MousePress(780, 492, 1))
		assert.is_false(widget:GetConfigData().bold)

		replay = false
		env.S.factories.replay(widget)
		assert.is_true(widget.disabled)
	end)
end)

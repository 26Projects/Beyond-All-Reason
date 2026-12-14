local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Clear Map Markers button", function()
	it("draws in the Scouter toolbar and retains click and control-click clearing", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local function noop() end
		local outer, child = {}, {}
		local drawn, cleared, effectsCleared = 0, 0, 0
		local ctrl = false
		local env = setmetatable({
			widget = outer,
			S = {
				factories = {}, hiddenWindows = {}, phase = "active", forward = noop,
				cachedPaint = function(_, _, paint, ...) paint(...) end,
			},
			WG = { spectatorHUD = { GetHeaderSlot = function() return { 420, 100, 400, 122, 1 } end } },
			Spring = {
				GetModKeyState = function() return false, ctrl end,
				SendCommands = function(commands)
					assert.equals("clearmapmarks", commands[1])
					cleared = cleared + 1
				end,
			},
			Script = { LuaUI = setmetatable({
				ClearMapMarks = function() effectsCleared = effectsCleared + 1 end,
			}, { __call = function() return true end }) },
			gl = {
				Texture = noop, Color = noop, Rect = noop,
				TexRect = function(left, bottom, right, top)
					assert.same({ 102, 402, 120, 418 }, { left, bottom, right, top })
					drawn = drawn + 1
				end,
			},
		}, { __index = _G })
		local function run(code)
			local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
			chunk()
		end
		run(assert(source:match("(S%.factories%.clear = .-return widget%s+end)")))
		run(assert(source:match("(function widget:MapDrawCmd%(%.%.%.%).-)function widget:ViewResize")))
		env.S.factories.clear(child)
		child:Initialize()

		child:DrawScreen()
		assert.equals(1, drawn)
		assert.is_true(child:MousePress(110, 410, 1))
		assert.is_false(child:MousePress(990, 410, 1))
		child:MouseRelease(110, 410, 1)
		assert.equals(1, cleared)
		assert.equals(1, effectsCleared)
		assert.is_false(env.WG.clearmapmarks.continuous)

		ctrl = true
		child:MouseRelease(110, 410, 1)
		assert.is_true(env.WG.clearmapmarks.continuous)
		assert.is_true(outer:MapDrawCmd())
		env.S.phase = "idle"
		assert.is_false(outer:MapDrawCmd())
		child:MouseRelease(110, 410, 1)
		assert.is_false(env.WG.clearmapmarks.continuous)

		env.S.hiddenWindows.clear = true
		child:DrawScreen()
		child:MouseRelease(110, 410, 1)
		assert.equals(1, drawn)
		assert.equals(3, cleared)
		child:Shutdown()
		assert.is_nil(env.WG.clearmapmarks)
	end)
end)

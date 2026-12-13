local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Clear Map Markers button", function()
	it("delegates clearing and control-click to BAR at the Scouter toolbar position", function()
		local function read(filename)
			local file = assert(io.open(filename, "rb"))
			local text = file:read("*a")
			file:close()
			return text
		end
		local function noop() end
		local ctrl, drawn, cleared, effectsCleared = false, 0, 0, 0
		local tooltip, native, child = nil, {}, {}
		local env = setmetatable({
			widget = native,
			S = { factories = {}, hiddenWindows = {} },
			BAR = { I18N = function(key) return key end },
			WG = {
				FlowUI = { elementPadding = 4 },
				advplayerlist_api = { GetPosition = function() return { 120, 100, 90, 950, 1 } end },
				spectatorHUD = { GetHeaderSlot = function() return { 420, 100, 400, 122, 1 } end },
				tooltip = {
					AddTooltip = function(_, bounds) tooltip = bounds end,
					RemoveTooltip = function() tooltip = nil end,
				},
			},
			Spring = {
				Echo = noop,
				GetViewGeometry = function() return 1000, 800 end,
				GetMouseState = function() return 110, 410 end,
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
				Translate = noop, PushMatrix = noop, PopMatrix = noop, Color = noop, DeleteList = noop,
				CreateList = function() return 1 end,
				CallList = function() drawn = drawn + 1 end,
			},
			math = setmetatable({
				isInRect = function(x, y, left, bottom, right, top)
					return x >= left and x <= right and y >= bottom and y <= top
				end,
			}, { __index = math }),
		}, { __index = _G })
		local function run(code, filename)
			local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, filename, "t", env))
			chunk()
		end
		local nativePath = "luaui/Widgets/gui_clearmapmarks.lua"
		run(read(nativePath), nativePath)
		run(assert(read(path):match("(S%.factories%.clear = .-return widget%s+end)")), path)
		native:Initialize()
		env.S.factories.clear(child)
		child:Initialize()

		native:DrawScreen()
		assert.equals(0, drawn)
		child:DrawScreen()
		assert.equals(1, drawn)
		assert.equals(102, tooltip[1])
		assert.is_nil(native:MousePress(110, 410, 1))
		assert.is_true(child:MousePress(110, 410, 1))
		child:MouseRelease(110, 410, 1)
		assert.equals(1, cleared)
		assert.equals(1, effectsCleared)
		assert.is_false(env.WG.clearmapmarks.continuous)

		ctrl = true
		child:MouseRelease(110, 410, 1)
		assert.is_true(env.WG.clearmapmarks.continuous)
		assert.is_true(native:MapDrawCmd())
		child:MouseRelease(110, 410, 1)
		assert.is_false(env.WG.clearmapmarks.continuous)
		assert.is_nil(native:MapDrawCmd())

		env.S.hiddenWindows.clear = true
		native:Update(1)
		assert.is_nil(tooltip)
		child:MouseRelease(110, 410, 1)
		assert.equals(3, cleared)

		child:Shutdown()
		native:DrawScreen()
		assert.equals(2, drawn)
		assert.is_true(native:MousePress(990, 100, 1))
	end)
end)

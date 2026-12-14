describe("Scouter switched off", function()
	it("reuses the icon, skips panel work, and still toggles LuaUI", function()
		local function read(name)
			local file = assert(io.open("tools/spectator_hud/source/" .. name .. ".lua.inc"))
			local source = file:read("*a")
			file:close()
			return source
		end

		local geometry, builds, draws, minimapChecks, deletes = 0, 0, 0, 0, 0
		local enabled, reload, blocked = 0, false, false
		local function noop() end
		local env = setmetatable({
			widget = {},
			WG = {},
			S = {
				saved = {},
				drawEpoch = 0,
				minimapOffset = function() return 0, 0 end,
				overMinimap = function()
					minimapChecks = minimapChecks + 1
					return blocked
				end,
				stopComponents = noop,
			},
			Spring = {
				IsReplay = function() return false end,
				IsGUIHidden = function() return false end,
				GetSpectatingState = function() return true end,
				GetConfigFloat = function(_, default) return default end,
				GetConfigInt = function() return enabled end,
				SetConfigInt = function(_, value) enabled = value end,
				GetViewGeometry = function()
					geometry = geometry + 1
					return 1000, 800
				end,
				SendCommands = function(command)
					assert.equals("luaui reload", command)
					reload = true
				end,
			},
			gl = {
				Texture = noop, Color = noop, Rect = noop,
				CreateList = function(paint, ...)
					builds = builds + 1
					paint(...)
					return builds
				end,
				CallList = function() draws = draws + 1 end,
				DeleteList = function() deletes = deletes + 1 end,
			},
		}, { __index = _G })
		env.S.wantsTakeover = function() return enabled == 1 end
		local code = table.concat({
			assert(read("window"):match("(function S%.cachedPaint.-)function S%.paintPanelBackground")),
			read("runtime/toolbar"),
			assert(read("runtime/lifecycle"):match("(function S%.requestToggle.-function S%.tickTakeover.-)\nend")) .. "\nend",
			read("runtime/dispatch"),
		}, "\n")
		local chunk = loadstring and assert(loadstring(code)) or assert(load(code, "scouter idle", "t", env))
		if setfenv then setfenv(chunk, env) end
		chunk()

		local widget = env.widget
		widget:Initialize()
		widget:Update(0)
		for _ = 1, 20 do
			widget:DrawScreen()
			assert.is_false(widget:IsAbove(50, 50))
			widget:Update(0.01)
		end
		assert.equals(1, geometry)
		assert.equals(1, builds)
		assert.equals(20, draws)
		assert.equals(0, env.S.drawEpoch)
		assert.equals(0, minimapChecks)
		widget:Update(0.1)
		assert.equals(2, geometry)

		blocked = true
		assert.is_false(widget:MousePress(985, 785, 1))
		blocked = false
		assert.is_true(widget:MousePress(985, 785, 1))
		widget:MouseRelease(50, 50, 1)
		assert.equals(0, enabled)
		assert.is_true(widget:MousePress(985, 785, 1))
		widget:MouseRelease(985, 785, 1)
		assert.equals(1, enabled)
		widget:Update(0)
		assert.is_true(reload)
		widget:Shutdown()
		assert.equals(1, deletes)
	end)
end)

describe("Scouter refresh profiling", function()
	it("measures slow callback spacing only while profiling is active", function()
		local path = "tools/spectator_hud/source/runtime/dispatch.lua.inc"
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local code = assert(source:match("(local function profilePanel.-)function S%.headerVisible"))
		local now, timerReads = 0, 0
		local shared = { phase = "active", componentOrder = { "teamArmy" }, children = {} }
		shared.children.teamArmy = {
			Update = function(_, dt)
				now = now + dt
			end,
		}
		local env = setmetatable({
			S = shared,
			Spring = {
				GetTimer = function()
					timerReads = timerReads + 1
					return now
				end,
				DiffTimers = function(a, b)
					return a - b
				end,
			},
		}, { __index = _G })
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		shared.forward("Update", 0.004)
		assert.equals(0, timerReads)

		shared.profile = { start = 0, panels = {} }
		now = 1
		shared.forward("Update", 0.004)
		now = 3
		shared.forward("Update", 0.0005)
		now = 6
		shared.forward("Update", 0.008)
		local stats = shared.profile.panels.teamArmy.Update
		assert.equals(3, stats.calls)
		assert.equals(2, stats.slow)
		assert.equals(5, stats.last - stats.first)
		assert.is_true(math.abs(stats.peak - 0.008) < 0.00001)
	end)
end)

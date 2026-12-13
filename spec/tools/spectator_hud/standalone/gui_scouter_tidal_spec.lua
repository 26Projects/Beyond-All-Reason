local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter tidal readout", function()
	it("shows the map's tidal output only where tidal power is relevant", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local definition = assert(source:match("(function S%.mapTidalOutput.-\r?\nend)"))
		local env = setmetatable({ S = {} }, { __index = _G })
		local chunk = loadstring and setfenv(assert(loadstring(definition)), env) or assert(load(definition, path, "t", env))
		chunk()
		local depth, output, options = -30, 18, {}
		local api = {
			GetTidal = function()
				return output
			end,
			GetModOptions = function()
				return options
			end,
			GetGroundExtremes = function()
				return depth, 80, depth, 80
			end,
		}
		assert.equals(18, env.S.mapTidalOutput(api, false))
		assert.is_nil(env.S.mapTidalOutput(api, true))
		depth = -10
		assert.is_nil(env.S.mapTidalOutput(api, false))
		options.map_waterlevel = 10
		assert.equals(18, env.S.mapTidalOutput(api, false))
		options.debugcommands = "invertmap"
		assert.is_nil(env.S.mapTidalOutput(api, false))
		options.debugcommands = "invertmap wet"
		assert.equals(18, env.S.mapTidalOutput(api, false))
		output = 0
		assert.is_nil(env.S.mapTidalOutput(api, false))
	end)
end)

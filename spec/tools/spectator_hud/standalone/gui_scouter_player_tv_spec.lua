local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Player-TV toolbar", function()
	it("delegates the three camera controls and restores the native toolbar on shutdown", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local factory = assert(source:match("(S%.factories%.camera = .-return widget%s+end)"))
		local function noop() end
		local hidden, active, restored = false, false, nil
		local view, camera, tv = 0, 0, 0
		local labels = {}
		local env = setmetatable({
			S = {
				factories = {},
				headerTextSize = function(_, size) return size end,
				cachedPaint = function(_, _, _, _, _, _, _, _, _, label) labels[label] = true end,
			},
			WG = {
				playertv = {},
				spectatorHUD = { GetHeaderSlot = function() return { 420, 100, 400, 360, 1 } end },
				fonts = { getFont = noop },
				FlowUI = { Draw = { Button = noop } },
			},
			BAR = { I18N = function(key) return key end },
			unpack = unpack or table.unpack,
		}, { __index = _G })
		local chunk = loadstring and setfenv(assert(loadstring(factory)), env) or assert(load(factory, path, "t", env))
		chunk()
		local widget = {}
		env.S.factories.camera(widget)
		widget:SetConfigData({ playerChangeDelay = 25 })
		widget:Initialize()
		assert.is_false(widget:MousePress(330, 410, 1))
		env.WG.playertv = {
			SetExternalToolbar = function(value) hidden = value end,
			RestoreToolbarSettings = function(settings) restored = settings end,
			GetToolbarState = function()
				return true, active, true, not active, active, active and "cancel" or "tv"
			end,
			TogglePlayerView = function() view = view + 1 end,
			TogglePlayerCamera = function() camera = camera + 1 end,
			TogglePlayerTV = function()
				tv = tv + 1
				active = true
			end,
		}
		widget:Update()
		assert.is_true(hidden)
		assert.equals(25, restored.playerChangeDelay)
		widget:DrawScreen()
		assert.is_true(labels["ui.playerTV.playerView"] and labels["ui.playerTV.playerCamera"] and labels.tv)
		assert.is_true(widget:MousePress(160, 410, 1))
		assert.is_true(widget:MousePress(240, 410, 1))
		assert.is_true(widget:MousePress(330, 410, 3))
		assert.equals(0, tv)
		assert.is_true(widget:MousePress(330, 410, 1))
		assert.equals(1, view)
		assert.equals(1, camera)
		assert.equals(1, tv)
		labels = {}
		widget:DrawScreen()
		assert.is_true(labels.cancel and labels["ui.playerTV.globalView"])
		assert.is_nil(labels["ui.playerTV.playerCamera"])
		assert.is_true(widget:GetConfigData().usesNativePlayerTV)
		widget:Shutdown()
		assert.is_false(hidden)
	end)
end)

local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Unit Details", function()
	it("delegates card clicks and draws native hover and selection content through the window", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local window = assert(source:match("(S%.factories%.info = .-return widget%s+end)"))
		local function noop() end
		local presses, releases, contentDraws, labels = 0, 0, 0, {}
		local selected, attached = 0, false
		local font = {
			Begin = noop, End = noop, SetTextColor = noop, SetOutlineColor = noop,
			GetTextWidth = function(_, value) return #value / 2 end,
			Print = function(_, value) labels[value] = true end,
		}
		local env = setmetatable({
			S = {
				factories = {},
				manualFontSizes = {},
				scaledFontSize = function() return 11 end,
				toolbarScale = function() return 1 end,
				headerTextSize = function(_, size) return size end,
				minimapOffset = function() return 0, 0 end,
				cornerDirection = noop, recordWindow = noop, drawPanelBackground = noop, drawCornerGrips = noop,
			},
			Spring = {
				GetViewGeometry = function() return 1000, 800 end,
				GetConfigFloat = function(_, default) return default end,
			},
			WG = {
				FlowUI = { Draw = { Button = noop } },
				fonts = { getFont = function() return font, 11 end },
				info = { ExternalCard = {
					SetAttached = function(value) attached = value end,
					GetDisplaySettings = function() return {} end,
					SetDisplaySettings = noop,
					GetSelectionCount = function() return selected end,
					Draw = function(style)
						assert.equals(100, style.left)
						assert.equals(320, style.width)
						contentDraws = contentDraws + 1
						style.drawFrame(false)
						return true
					end,
					MousePress = function() presses = presses + 1; return true end,
					MouseRelease = function() releases = releases + 1; return true end,
				} },
			},
			BAR = { I18N = function(_, options) return options.default end },
			gl = { Color = noop, Rect = noop },
		}, { __index = _G })
		local code = shell .. window
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local widget = {}
		env.S.factories.info(widget)
		widget:Initialize()
		widget:SetConfigData({ scouterWindow = { x = 0.1, y = 0.8, width = 320, height = 160 } })
		widget:DrawScreen()
		assert.is_true(labels["Unit details"])
		selected = 3
		widget:DrawScreen()
		assert.is_true(labels["Selected units (3)"])
		assert.is_true(widget:MousePress(130, 550, 1))
		assert.is_true(widget:MouseRelease(130, 550, 1))
		assert.is_true(widget:MousePress(310, 630, 1))
		assert.is_true(widget:MouseRelease(310, 630, 1))
		widget:DrawScreen()
		assert.is_true(labels.Show)
		assert.equals(2, contentDraws)
		assert.equals(1, presses)
		assert.equals(1, releases)
		assert.is_true(attached)
		widget:Shutdown()
		assert.is_false(attached)
	end)
end)

local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Events", function()
	it("keeps the event list and its resize and opacity controls in the shared shell", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local factory = assert(source:match("(S%.factories%.events =.-)S%.factories%.replay"))
		local function noop() end
		local fontSize = 11
		local printed, slider, avoidanceBounds = {}, nil, nil
		local font = {
			GetTextWidth = function(_, value)
				return #value / 2
			end,
			Begin = noop,
			End = noop,
			SetTextColor = noop,
			SetOutlineColor = noop,
			Print = function(_, text)
				printed[text] = true
			end,
		}
		local env = setmetatable({
			S = {
				factories = {},
				manualFontSizes = {},
				children = { core = { GetEventHistory = function()
					return { { frame = 60, message = "Lab online", kind = "online" } }
				end } },
				scaledFontSize = function()
					return fontSize
				end,
				toolbarScale = function(scale)
					return scale
				end,
				headerTextSize = function(_, size)
					return size
				end,
				eventWindowOffset = function(left, bottom, right, top)
					avoidanceBounds = { left, bottom, right, top }
					return 0, 0
				end,
				recordWindow = noop,
				drawPanelBackground = noop,
				drawFontSlider = function(...)
					slider = { ... }
				end,
				setContentScrollbar = noop,
				drawContentScrollbar = noop,
				pressContentScrollbar = noop,
				dragContentScrollbar = noop,
				drawCornerGrips = noop,
				cornerDirection = function(x, y, _, bottom, right)
					return x > right - 10 and y < bottom + 10
				end,
				beginCornerResize = function()
					return {}
				end,
				cornerResize = function(_, _, _, minWidth, minHeight)
					return minWidth + 70, minHeight + 140
				end,
				cornerAnchor = function()
					return 0.015
				end,
				cachedPaint = function(_, _, painter, ...)
					painter(...)
				end,
			},
			Game = { gameSpeed = 30 },
			BAR = { I18N = function(_, options)
				return options.default
			end },
			WG = { FlowUI = { Draw = { Button = noop } }, fonts = { getFont = function()
				return font
			end } },
			gl = { Color = noop, Rect = noop },
			Spring = {
				GetViewGeometry = function()
					return 1000, 800
				end,
				GetConfigFloat = function()
					return 1
				end,
			},
		}, { __index = _G })
		local code = shell .. factory
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		local widget = {}
		env.S.factories.events(widget)
		widget:DrawScreen()
		assert.is_true(printed["00:02"] and printed["Lab online"])
		assert.same({ 15, 356, 315, 576 }, avoidanceBounds)
		assert.is_true(widget:MousePress(250, 565, 1))
		widget:DrawScreen()
		assert.same({ "events", 15, 515, 1, 11 }, slider)
		assert.is_true(widget:MousePress(121, 539, 1))
		assert.equals(0.5, widget:GetConfigData().opacity)
		widget:MouseRelease()
		assert.is_true(widget:MousePress(200, 491, 1))
		assert.is_false(widget:GetConfigData().bold)
		assert.is_true(widget:MousePress(310, 360, 1))
		widget:MouseMove(340, 320)
		widget:MouseRelease()
		assert.equals(330, widget:GetConfigData().width)
		assert.equals(260, widget:GetConfigData().height)
		widget:MousePress(235, 565, 1)
		printed = {}
		widget:DrawScreen()
		assert.is_true(printed.Show)
		assert.is_nil(printed["Lab online"])
	end)

	it("scrolls toward older events when the wheel or scrollbar moves down", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local window = { offset = 5, rows = 5, lines = {} }
		for index = 1, 20 do window.lines[index] = {} end
		local env = setmetatable({
			S = {}, window = window, font = {},
			widget = { IsAbove = function() return true end },
			Spring = { GetMouseState = function() return 4, 50 end },
			rebuildLines = function() end,
		}, { __index = _G })
		local scrollbar = assert(source:match("(function S%.setContentScrollbar.-)local MAX_PANEL_FONT_SIZE"))
		local events = assert(source:match("(S%.factories%.events =.-)S%.factories%.replay"))
		local wheel = assert(events:match("(function widget:MouseWheel%(up%).-\n\tend)\r?\nend"))
		setfenv(assert(loadstring(scrollbar .. wheel)), env)()
		assert.is_true(env.widget:MouseWheel(false))
		assert.equals(6, window.offset)
		assert.is_true(env.widget:MouseWheel(true))
		assert.equals(5, window.offset)
		env.S.setContentScrollbar(window, false, 0, 0, 20, 100, 1, 5, 15)
		window.contentScrollbar.grab = 1
		assert.is_true(env.S.dragContentScrollbar(window, 12, 25, true))
		assert.is_true(window.offset > 5)
		local draggedOffset = window.offset
		env.widget:MouseWheel(true)
		assert.equals(draggedOffset - 1, window.offset)
		window.offset = 0
		env.widget:MouseWheel(true)
		assert.equals(0, window.offset)
		window.offset = 15
		env.widget:MouseWheel(false)
		assert.equals(15, window.offset)
	end)
end)

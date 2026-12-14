local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Chat window", function()
	it("publishes the visible bounds that Events uses for overlap protection", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local helpers = assert(source:match("(S%.drawEpoch = 0.-)S%.model ="))
		local chat = assert(source:match("(function S%.restoreStockChatDisplay.-S%.factories%.chat = .-return widget%s+end)"))
		local function noop() end
		local printed, messages, opacityX = {}, {}, nil
		local font = {
			Begin = noop, End = noop, SetTextColor = noop, SetOutlineColor = noop,
			Print = function(_, value, x)
				printed[value] = true
				if value == "Opacity" then opacityX = x end
			end,
		}
		font.GetTextWidth = function(_, value)
			return #value
		end
		local widget = {}
		local host, sends, inputDraws = nil, 0, 0
		local lines = {}
		for index = 1, 30 do lines[index] = { text = "Message " .. index, gameFrame = index * 30 } end
		local mouseX, mouseY = 0, 0
		local api = {
			SetHost = function(value) host = value end,
			GetHistory = function() return lines end,
			GetInputState = function() return true, false, false, 4 end,
			UpdateInput = noop,
			DrawInput = function() inputDraws = inputDraws + 1 end,
			MousePress = function() sends = sends + 1; return true end,
			SuspendInput = function() return "draft" end,
		}
		local env = setmetatable({
			S = { factories = {} },
			BAR = { I18N = function(key, options) return options and options.default or key end },
			require = function()
				return {
					WordWrapRichText = function(values) return values end,
					GetRichTextWidth = function(value) return #value end,
					DrawRichText = function(_, value) messages[value:sub(5)] = true end,
				}
			end,
			Game = { gameSpeed = 30 },
			Spring = {
				GetViewGeometry = function() return 1000, 800 end,
				GetConfigFloat = function(_, default) return default end,
				IsGUIHidden = function() return false end,
				GetMouseState = function() return mouseX, mouseY end,
			},
			WG = {
				chat = { ExternalWindow = api },
				FlowUI = { Draw = { Button = noop, Element = noop } },
				fonts = { getFont = function() return font end },
			},
			gl = { Texture = noop, Color = noop, Rect = noop },
		}, { __index = _G })
		local code = helpers .. chat
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		env.S.factories.chat(widget)
		widget:Initialize()
		local shell = env.S.windowShell
		local place, placements = shell.place, 0
		shell.place = function(...)
			placements = placements + 1
			return place(...)
		end
		env.S.visibleChild = function(key)
			if key == "chat" then return widget end
		end
		widget:SetConfigData({ scouterWindow = { x = 0.1, y = 0.8, width = 440, height = 180 } })
		widget:DrawScreen()
		local bounds = widget.snapBounds
		local left, bottom, right, top = bounds.left, bounds.bottom, bounds.right, bounds.top
		local eventLeft, eventBottom, eventRight, eventTop = left + 10, bottom + 5, left + 270, bottom + 105
		local dx, dy = env.S.eventWindowOffset(eventLeft, eventBottom, eventRight, eventTop, 1000, 800)
		assert.is_true(
			eventRight + dx <= left or eventLeft + dx >= right or eventTop + dy <= bottom or eventBottom + dy >= top
		)

		local scale = 1
		assert.equals(1, inputDraws)
		assert.is_true(widget:MousePress(left + 70, bottom + 30, 1))
		assert.equals(1, sends)
		assert.is_true(printed["00:30"] and messages["Message 30"])
		mouseX, mouseY = left + 70, bottom + 30
		assert.is_true(widget:MouseWheel(true))
		printed, messages = {}, {}
		widget:DrawScreen()
		assert.is_true(printed["00:29"] and messages["Message 29"])
		assert.is_nil(messages["Message 30"])
		assert.is_true(widget:MousePress(right - 110 * scale, top - 10 * scale, 1))
		widget:DrawScreen()
		assert.is_true(widget:GetConfigData().scouterWindow.hideBody)
		assert.equals(top - 24 * scale, widget.snapBounds.bottom)
		dx, dy = env.S.eventWindowOffset(eventLeft, eventBottom, eventRight, eventTop, 1000, 800)
		assert.equals(0, dx)
		assert.equals(0, dy)
		assert.is_true(placements > 0)
		local opened, draft = host.OpenInput()
		assert.is_true(opened)
		assert.equals("draft", draft)
		assert.is_false(widget:GetConfigData().scouterWindow.hideBody)
		assert.is_true(widget:MousePress(right - 40 * scale, top - 10 * scale, 1))
		widget:DrawScreen()
		assert.equals(left + 8 * scale, opacityX)
		assert.is_true(widget:MousePress(left + 66 * scale, top - (24 + 13) * scale, 1))
		assert.equals(1, widget:GetConfigData().scouterWindow.transparency)
		widget:Shutdown()
		assert.is_nil(host)

		local processor, stockHidden, stockInputHistory = nil, false, true
		local stockAnchor, nativeLayouts = nil, 0
		local topbar = {}
		env.WG.topbar = topbar
		env.WG.chat = {
			getHide = function() return stockHidden end,
			setHide = function(value) stockHidden = value end,
			getChatInputHistory = function() return stockInputHistory end,
			setChatInputHistory = function(value) stockInputHistory = value end,
			addChatProcessor = function(_, callback) processor = callback end,
			removeChatProcessor = function() processor = nil end,
			getFontsize = function() return 1 end,
			setFontsize = function(size)
				assert.equals(1, size)
				nativeLayouts = nativeLayouts + 1
				local anchor = env.WG.topbar.GetPosition()
				stockAnchor = { anchor[1], anchor[2] }
			end,
			getMaxLines = function() return 5 end,
			getMaxConsoleLines = function() return 2 end,
			isInputActive = function() return true end,
		}
		widget:Initialize()
		assert.is_true(stockHidden)
		assert.is_false(stockInputHistory)
		assert.equals("Stock chat", processor(60, 1, "Player", "", "Stock chat"))
		processor(90, 1, "Player", "", "Ignored chat", nil, true)
		messages = {}
		widget:DrawScreen()
		assert.equals(topbar, env.WG.topbar)
		assert.equals(1, nativeLayouts)
		assert.equals(left, stockAnchor[1])
		assert.is_true(widget.snapBounds.bottom < widget.snapBounds.hitBottom)
		widget:DrawScreen()
		assert.equals(1, nativeLayouts)
		widget:SetConfigData({ scouterWindow = { x = 0.17, y = 0.76, width = 440, height = 180 } })
		widget:DrawScreen()
		assert.equals(2, nativeLayouts)
		assert.equals(170, stockAnchor[1])
		assert.is_true(messages["Stock chat"])
		assert.is_nil(messages["Ignored chat"])
		assert.equals(false, widget:GetConfigData().stockDisplay.hidden)
		widget:Shutdown()
		assert.is_false(stockHidden)
		assert.is_true(stockInputHistory)
		assert.is_nil(processor)
	end)
end)

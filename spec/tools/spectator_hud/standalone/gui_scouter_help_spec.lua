local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Info window", function()
	it("opens panel-specific help with wrapping, scrolling, folding, sizing and Close", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local function noop() end
		local printed, mouseX, mouseY, window = {}, 500, 500, nil
		local font = {
			Begin = noop, End = noop, SetTextColor = noop, SetOutlineColor = noop,
			GetTextWidth = function(_, text) return #text / 2 end,
			Print = function(_, text, x, y, size)
				printed[#printed + 1] = { text = text, x = x, y = y, size = size }
			end,
		}
		local env = setmetatable({
			S = { factories = {}, children = {}, drawOrder = { "help" } },
			Spring = {
				GetViewGeometry = function() return 1000, 800 end,
				GetConfigFloat = function(_, default) return default end,
				GetMouseState = function() return mouseX, mouseY end,
			},
			WG = { FlowUI = { Draw = { Button = noop, Element = noop } }, fonts = { getFont = function() return font end } },
			BAR = { I18N = function(_, options) return options.default end },
			gl = { Texture = noop, Color = noop, Rect = noop },
		}, { __index = _G })
		local helpers = assert(source:match("(S%.drawEpoch = 0.-)S%.model ="))
		local help = assert(source:match("(S%.helpTopics =.-)S%.nativeWidgets ="))
		setfenv(assert(loadstring(helpers .. help)), env)()
		env.S.minimapOffset = function() return 0, 0 end
		local setScrollbar = env.S.setContentScrollbar
		env.S.setContentScrollbar = function(owner, ...)
			window = owner
			return setScrollbar(owner, ...)
		end
		local widget = {}
		env.S.factories.help(widget)
		env.S.children.help = widget
		assert.is_true(widget.disabled)
		assert.is_false(widget:IsAbove(500, 500))
		local parent = { left = 0, controlsTop = 200, toolbarScale = 1, adjusting = true }
		assert.is_true(env.S.windowShell.pressInfoButton(parent, "teamArmy", 40, 139))
		assert.is_false(parent.adjusting)
		assert.is_false(widget.disabled)
		widget:DrawScreen()
		local function contains(text)
			for _, entry in ipairs(printed) do if entry.text:find(text, 1, true) then return entry end end
		end
		assert.is_true(contains("Info - Team Armies") ~= nil)
		assert.is_true(contains("Reading the comparison") ~= nil)
		assert.is_true(window.contentScrollbar.maximum > 0)
		assert.is_true(widget:MouseWheel(false))
		assert.equals(1, window.offset)
		assert.is_true(widget:MouseWheel(true))
		assert.equals(0, window.offset)
		local heading = assert(contains("[-] Reading the comparison"))
		widget:MousePress(heading.x + 10, heading.y + 4, 1)
		printed = {}; widget:DrawScreen()
		assert.is_true(contains("[+] Reading the comparison") ~= nil)

		for _, topic in ipairs({ "core", "player", "events", "chat", "info", "replay" }) do
			widget:Open(topic)
			printed = {}; widget:DrawScreen()
			assert.is_true(contains("Info - " .. env.S.helpTopics[topic].title) ~= nil)
		end
		widget:Open("teamArmy")
		env.S.manualFontSizes.help = 24
		widget:SetConfigData({ x = 0.27, y = 0.86, width = 320, height = 200 })
		printed = {}; widget:DrawScreen()
		for _, entry in ipairs(printed) do
			if entry.y < window.header then
				assert.is_true(entry.x + font:GetTextWidth(entry.text) * entry.size <= window.right - 15)
				assert.is_true(entry.y >= window.bottom)
			end
		end
		widget:MousePress(window.left + 20, window.top - 5, 1)
		widget:MouseMove(window.left + 60, window.top - 35)
		widget:MouseRelease()
		widget:DrawScreen()
		assert.is_true(widget:GetConfigData().x > 0.27)
		local width = widget:GetConfigData().width
		widget:MousePress(window.right - 2, window.bottom + 2, 1)
		widget:MouseMove(window.right + 30, window.bottom - 20)
		widget:MouseRelease()
		widget:DrawScreen()
		assert.is_true(widget:GetConfigData().width > width)
		local saved = widget:GetConfigData()
		widget:MousePress(window.right - 110 * window.toolbarScale, window.top - 10 * window.toolbarScale, 1)
		assert.is_true(widget.disabled)
		assert.is_false(widget:IsAbove(mouseX, mouseY))
		local restored = {}
		env.S.factories.help(restored)
		restored:SetConfigData(saved)
		assert.equals(saved.width, restored:GetConfigData().width)
		assert.is_true(restored.disabled)
	end)
end)

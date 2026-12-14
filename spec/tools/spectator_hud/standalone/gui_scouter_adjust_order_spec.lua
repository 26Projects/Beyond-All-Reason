local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Adjust UI ordering", function()
	it("places sliders before switches and buttons in the panel renderers", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local function noop() end
		for _, key in ipairs({ "player", "teamArmy", "info", "chat" }) do
			for _, scale in ipairs({ 0.5, 1, 1.5 }) do
				local buttons, switches, sliders = {}, {}, {}
				local window = {
					left = 10, right = 700, controlsTop = 500, controlsBottom = 250, header = 500,
					toolbarScale = scale, adjustScale = scale, scale = scale, adjusting = true,
					opacity = 0.5, fontSize = 12, bold = true, vertical = true, nameMode = "Full",
					fadeLeft = 10 + 66 * scale, fadeRight = 10 + 146 * scale, fadeY = 500 - 13 * scale,
				}
				if key == "player" then window.boldDrop, window.boldLeft, window.infoDrop, window.infoLeft = 109, 8, 109, 260 end
				if key == "teamArmy" then window.boldDrop, window.infoDrop = 85, 85 end
				if key == "chat" then window.infoDrop = 87 end
				local draw = {
					Element = noop,
					Button = function(left, bottom, right, top)
						buttons[#buttons + 1] = { left, bottom, right, top }
					end,
					Toggle = function(left, bottom, right, top)
						switches[#switches + 1] = { left, bottom, right, top }
					end,
				}
				local env = setmetatable({
					S = { windowShell = {}, drawFontSlider = function(_, _, y)
						sliders[#sliders + 1] = y
					end },
					WG = { FlowUI = { Draw = draw } },
					Spring = { GetMouseState = function() return 0, 0 end },
					BAR = { I18N = function(name, options) return options and options.default or name end },
					gl = { Texture = noop, Color = noop, Rect = noop },
					panel = window, window = window, unitWindow = window,
					state = { scouterWindow = window, scouterUiText = noop },
					text = noop, font = { GetTextWidth = function(_, value) return #value / 2 end },
					drawText = { flush = noop }, drawSideColor = noop,
					selectedPair = noop, teamName = function() return "Team" end,
					allTeams = function() return true end,
					comparisonBounds = function() return window.left, window.controlsTop, scale, scale end,
				}, { __index = _G })
				local function run(code)
					return setfenv(assert(loadstring(code)), env)()
				end
				run(assert(source:match("(S%.windowShell = %{%}.-)function S%.windowShell%.setOpacity")))
				env.shell, env.chatShell = env.S.windowShell, env.S.windowShell
				if key == "player" then
					local factory = assert(source:match("(S%.factories%.player =.-)S%.factories%.events"))
					run(assert(factory:match("(local function drawAdjust%(%)%s.-)\nlocal function ")) .. "\nreturn drawAdjust")()
				elseif key == "teamArmy" then
					local factory = assert(source:match("(S%.factories%.teamArmy =.-)S%.factories%.player"))
					run(assert(factory:match("(local function drawAdjust%(label, font%).-)function widget:IsAbove")) .. "\nreturn drawAdjust")(noop, env.font)
				elseif key == "info" then
					run(assert(source:match("(local function drawUnitAdjust%(label%).-)local function drawFrame")) .. "\nreturn drawUnitAdjust")(noop)
				else
					run(assert(source:match("(function state%.scouterDrawAdjust%(%)%s.-)function widget:IsAbove")))
					env.state.scouterDrawAdjust()
				end
				assert.equals(1, #sliders)
				assert.equals(window.controlsTop - 37 * scale, sliders[1])
				assert.is_true(window.fadeY > sliders[1])
				assert.is_true(#buttons > 0)
				local firstButton = -math.huge
				for _, bounds in ipairs(buttons) do firstButton = math.max(firstButton, bounds[4]) end
				assert.is_true(sliders[1] - 8 * scale > firstButton)
				for _, bounds in ipairs(switches) do
					assert.is_true(sliders[1] - 8 * scale > bounds[4])
					assert.is_true(bounds[2] > firstButton)
				end
				for index, a in ipairs(buttons) do
					for other = index + 1, #buttons do
						local b = buttons[other]
						assert.is_false(a[1] < b[3] and a[3] > b[1] and a[2] < b[4] and a[4] > b[2])
					end
				end
			end
		end
	end)
end)

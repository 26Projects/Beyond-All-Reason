local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Team Armies drawing", function()
	it("batches bar labels and replays drawn bars until their appearance changes", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local component = assert(source:match("(local armyStyles = .-)S%.factories%.player"))
		local cache = assert(source:match("(function S%.cachedPaint.-)function S%.paintPanelBackground"))
		local function noop() end
		local function one()
			return 1
		end
		local printed, batches, measurements, rectangles = {}, 0, 0, 0
		local builds, calls = 0, 0
		local font = {
			Begin = function()
				batches = batches + 1
			end,
			End = noop,
			SetTextColor = noop,
			SetOutlineColor = noop,
			Print = function(_, value)
				printed[value] = true
			end,
			GetTextWidth = function(_, value)
				measurements = measurements + 1
				return #value / 2
			end,
		}
		local sides, bars = {}, {}
		local individualSamples = 0
		for index = 1, 3 do
			local army = { count = 1, value = index * 80 }
			sides[index] = { ally = index - 1, teamID = index, army = { Land = army, Air = army, Sea = army } }
			bars[index] = { id = index - 1, teamID = index, values = { metalIncome = index * 80 } }
		end
		local env = setmetatable({
			S = {
				factories = {},
				preferences = {},
				manualFontSizes = {},
				model = { definitions = noop },
				playerModel = { armyDomains = { "Land", "Sea", "Air" }, definitions = noop, teamArmies = function(_, _, players)
					if players then individualSamples = individualSamples + 1 end
					return sides
				end },
				bars = {
					definitions = noop,
					metrics = {
						{ key = "metalIncome", label = "M/s" }, { key = "energyIncome", label = "E/s" },
						{ key = "metalProduced", label = "MP" }, { key = "energyProduced", label = "EP" },
						{ key = "armyValue", label = "AV" }, { key = "buildPower", label = "BP" },
						{ key = "damageDealt", label = "Dmg" }, { key = "mapControl", label = "Map", percent = true },
					},
					collect = function()
						return bars
					end,
					balance = function()
						return 1 / 3, "100%"
					end,
				},
				toolbarScale = one,
				scaledFontSize = function()
					return 11
				end,
				headerTextSize = function(_, size)
					return size
				end,
				minimapOffset = function()
					return 0, 0
				end,
				recordWindow = noop,
				drawMetricIcon = noop,
				drawPanelBackground = noop,
				drawFontSlider = noop,
				drawContentScrollbar = noop,
				setContentScrollbar = noop,
				drawCornerGrips = noop,
			},
			BAR = { I18N = function(key, options)
				return options and options.default or key
			end },
			Game = { gameSpeed = 30, gameID = "test" },
			UnitDefs = {},
			Spring = {
				GetTeamInfo = function(id) return id, id end,
				GetPlayerInfo = function(id) return "Player " .. id end,
				GetConfigFloat = one,
				GetGameFrame = one,
				GetSpectatingState = function()
					return true, true
				end,
				GetViewGeometry = function()
					return 1600, 900
				end,
				GetMouseState = function()
					return 0, 0
				end,
				GetTeamColor = function(id)
					return id == 1 and 1 or 0, 0, id == 2 and 1 or 0
				end,
			},
			WG = { FlowUI = { Draw = { Button = noop, Element = noop } }, fonts = { getFont = function()
				return font
			end } },
			gl = { Texture = noop, Color = noop, TexRect = noop, Scissor = noop, Rect = function()
				rectangles = rectangles + 1
			end },
			unpack = unpack or table.unpack,
		}, { __index = _G })
		env.gl.CreateList = function(painter, ...)
			builds = builds + 1
			painter(...)
			return builds
		end
		env.gl.CallList = function()
			calls = calls + 1
		end
		env.gl.DeleteList = noop
		local code = cache .. shell .. component
		local chunk = loadstring and setfenv(assert(loadstring(code)), env)
			or assert(load(code, path, "t", env))
		chunk()
		local selectionBottom, popupTop
		local sideColors = {}
		local red, green, blue
		env.gl.Color = function(r, g, b) red, green, blue = r, g, b end
		env.gl.Rect = function(left, bottom, right, top)
			rectangles = rectangles + 1
			if right - left == 9 and top - bottom == 9 then
				sideColors[red .. ":" .. green .. ":" .. blue] = true
			end
		end
		env.WG.FlowUI.Draw.Button = function(left, bottom, right, top)
			if right - left == 216 then
				if top - bottom == 22 then selectionBottom = bottom end
				if top - bottom == 18 then popupTop = math.max(popupTop or top, top) end
			end
		end
		local widget = { paintCache = {} }
		env.S.factories.teamArmy(widget)
		widget:SetConfigData({ gameID = "test", viewMode = "comparison", vertical = false })
		widget:Initialize()
		widget:DrawScreen()
		assert.equals(2, batches)
		assert.is_true(printed["M/s"] and printed.Land and printed.Sea and printed.Air)
		assert.is_true(printed["80"] and printed["160"] and printed["100%"])
		assert.is_true(rectangles > 0)

		local firstMeasurements = measurements
		batches, printed = 0, {}
		widget:DrawScreen()
		assert.equals(1, batches)
		assert.equals(1, builds)
		assert.equals(2, calls)
		assert.equals(firstMeasurements, measurements)

		widget:SetConfigData({ gameID = "test", viewMode = "stacked", vertical = true, showLabels = false })
		batches, printed = 0, {}
		widget:DrawScreen()
		assert.equals(2, batches)
		assert.equals(2, builds)
		assert.is_nil(printed.Land)
		assert.is_nil(printed["Team comparison bars"])

		local top, left, _, right = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
		widget:MousePress(right - 39, top - 10, 1)
		widget:MousePress(left + 100, top - 326, 1)
		popupTop = nil
		widget:DrawScreen()
		assert.equals(selectionBottom, popupTop)
		assert.is_true(sideColors["1:0:0"] and sideColors["0:0:1"])
		widget:MousePress(left + 100, top - 363, 1)
		local config = widget:GetConfigData()
		assert.equals("comparison", config.viewMode)
		assert.equals(2, config.leftAlly)
		assert.equals(1, config.rightAlly)
		widget:MousePress(left + 110, top - 85, 1)
		assert.is_false(widget:GetConfigData().vertical)
		top, left = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
		widget:MousePress(left + 245, top - 302, 1)
		assert.is_true(widget:GetConfigData().comparePlayers)
		assert.equals(1, individualSamples)
		printed = {}
		widget:DrawScreen()
		assert.is_true(printed["\255\165\245\170Players"] and printed["Left: Player 1"] and printed["Right: Player 2"])
		widget:MousePress(left + 100, top - 326, 1)
		popupTop = nil
		widget:DrawScreen()
		assert.equals(selectionBottom, popupTop)
		widget:MousePress(left + 100, top - 363, 1)
		local playerConfig = widget:GetConfigData()
		assert.equals(2, playerConfig.leftPlayerTeam)
		assert.equals(config.leftAlly, playerConfig.leftAlly)
		widget:MousePress(left + 100, top - 302, 1)
		assert.is_false(widget:GetConfigData().comparePlayers)
		assert.equals(config.leftAlly, widget:GetConfigData().leftAlly)

		widget:MousePress(left + 330, top - 326, 1)
		popupTop = nil
		widget:DrawScreen()
		assert.equals(selectionBottom, popupTop)
		widget:MousePress(left + 330, top - 346, 1)
		assert.equals(0, widget:GetConfigData().rightAlly)
		local opened
		env.S.children = { help = { Open = function(_, topic) opened = topic end } }
		top, left = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
		assert.is_true(widget:MousePress(left + 40, top - 241, 1))
		assert.equals("teamArmy", opened)
		printed = {}; widget:DrawScreen()
		assert.is_nil(printed.Info)

		local keys = { "metalIncome", "energyIncome", "metalProduced", "energyProduced", "armyValue", "buildPower",
			"damageDealt", "armyLosses", "Land", "Air", "Sea", "mapControl" }
		local drawnMetrics = {}
		env.S.drawMetricIcon = function(metric) drawnMetrics[metric.key] = true end
		widget:SetConfigData({ gameID = "test", vertical = true, viewMode = "stacked", showLabels = true })
		widget:DrawScreen()
		local normalTop, _, normalBottom = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
		local normalHeight = normalTop - normalBottom
		local function openAdjust()
			local top, left, _, right = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
			assert.is_true(widget:MousePress(right - 39, top - 10, 1))
			widget:DrawScreen()
			return (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
		end
		for index, key in ipairs(keys) do
			local top, left = openAdjust()
			local x = left + 201 + ((index - 1) % 2) * 227
			local y = top - 109 - math.floor((index - 1) / 2) * 22
			assert.is_true(widget:MousePress(x, y, 1))
			assert.is_false(widget:GetConfigData().barVisibility[key])
			openAdjust()
			printed, drawnMetrics = {}, {}; widget:DrawScreen()
			if key == "Land" or key == "Air" or key == "Sea" then assert.is_nil(printed[key])
			else assert.is_nil(drawnMetrics[key]) end
			local shownTop, _, shownBottom = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
			assert.is_true(shownTop - shownBottom < normalHeight)
			top, left = openAdjust()
			assert.is_true(widget:MousePress(left + 201 + ((index - 1) % 2) * 227,
				top - 109 - math.floor((index - 1) / 2) * 22, 1))
			assert.is_true(widget:GetConfigData().barVisibility[key] ~= false)
			openAdjust()
		end

		local hidden = {}; for _, key in ipairs(keys) do hidden[key] = false end
		widget:SetConfigData({ gameID = "test", vertical = false, barVisibility = hidden })
		printed, drawnMetrics = {}, {}; widget:DrawScreen()
		assert.is_true(printed["No bars selected"])
		assert.is_nil(next(drawnMetrics))
		local saved = widget:GetConfigData()
		local restored = { paintCache = {} }
		env.S.factories.teamArmy(restored)
		restored:SetConfigData(saved)
		restored:Initialize()
		printed = {}; restored:DrawScreen()
		assert.is_true(printed["No bars selected"])
		for _, key in ipairs(keys) do assert.is_false(restored:GetConfigData().barVisibility[key]) end
		saved.showMetrics = false
		restored:SetConfigData(saved)
		assert.is_false(restored:GetConfigData().barVisibility.metalIncome)
		saved.showMetrics, saved.vertical, saved.gameID = true, true, "previous match"
		restored:SetConfigData(saved)
		printed = {}; restored:DrawScreen()
		assert.is_true(printed["No bars selected"])
	end)
	it("orders player pickers by team slot in opposite directions with uniform wheel scrolling", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a"); file:close()
		local sides = {}
		for id = 0, 15 do sides[#sides + 1] = { ally = id, teamID = id } end
		local env = setmetatable({ sides = sides, other = 7,
			window = { comparePlayers = true, teamMenu = "left", menuOffset = 0, teamMenuRows = 8 },
			Spring = { GetMouseState = function() return 1, 1 end },
			widget = { IsAbove = function() return true end },
			overTeamMenu = function() return true end,
		}, { __index = _G })
		local choices = assert(source:match("(	if window.choiceSides ~= sides.-)%s+local adjustHeight"))
		local function run(code) setfenv(assert(loadstring(code)), env)() end
		run(choices)
		assert.equals(0, env.window.teamChoices[1].teamID)
		assert.equals(15, env.window.teamChoices[15].teamID)
		for _, side in ipairs(env.window.teamChoices) do assert.is_true(side.teamID ~= 7) end
		env.window.teamMenu = "right"
		run(choices)
		assert.equals(15, env.window.teamChoices[1].teamID)
		assert.equals(0, env.window.teamChoices[15].teamID)
		run(assert(source:sub((assert(source:find("S.factories.teamArmy =", 1, true)))):match("(function widget:MouseWheel%(up%).-)function widget:GetConfigData")))
		for _, menu in ipairs({ "left", "right" }) do
			env.window.teamMenu = menu; run(choices)
			env.window.menuOffset = 0
			assert.is_true(env.widget:MouseWheel(false))
			assert.equals(1, env.window.menuOffset)
			assert.is_true(env.widget:MouseWheel(true))
			assert.equals(0, env.window.menuOffset)
		end
		assert.equals(0, sides[1].teamID)
		assert.equals(15, sides[16].teamID)
	end)
end)

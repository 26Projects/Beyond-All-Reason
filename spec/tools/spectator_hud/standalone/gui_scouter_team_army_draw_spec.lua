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
					metrics = { { key = "metalIncome", label = "M/s" } },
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
		widget:MousePress(left + 100, top - 168, 1)
		popupTop = nil
		widget:DrawScreen()
		assert.equals(selectionBottom, popupTop)
		assert.is_true(sideColors["1:0:0"] and sideColors["0:0:1"])
		widget:MousePress(left + 100, top - 205, 1)
		local config = widget:GetConfigData()
		assert.equals("comparison", config.viewMode)
		assert.equals(2, config.leftAlly)
		assert.equals(1, config.rightAlly)
		widget:MousePress(left + 110, top - 85, 1)
		assert.is_false(widget:GetConfigData().vertical)
		top, left = (unpack or table.unpack)(env.WG.scouterTeamArmy.GetPosition())
		widget:MousePress(left + 245, top - 144, 1)
		assert.is_true(widget:GetConfigData().comparePlayers)
		assert.equals(1, individualSamples)
		printed = {}
		widget:DrawScreen()
		assert.is_true(printed["\255\165\245\170Players"] and printed["Left: Player 1"] and printed["Right: Player 2"])
		widget:MousePress(left + 100, top - 168, 1)
		popupTop = nil
		widget:DrawScreen()
		assert.equals(selectionBottom, popupTop)
		widget:MousePress(left + 100, top - 205, 1)
		local playerConfig = widget:GetConfigData()
		assert.equals(2, playerConfig.leftPlayerTeam)
		assert.equals(config.leftAlly, playerConfig.leftAlly)
		widget:MousePress(left + 157, top - 144, 1)
		assert.is_false(widget:GetConfigData().comparePlayers)
		assert.equals(config.leftAlly, widget:GetConfigData().leftAlly)

		widget:MousePress(left + 330, top - 168, 1)
		popupTop = nil
		widget:DrawScreen()
		assert.equals(selectionBottom, popupTop)
		widget:MousePress(left + 330, top - 188, 1)
		assert.equals(0, widget:GetConfigData().rightAlly)
	end)
end)

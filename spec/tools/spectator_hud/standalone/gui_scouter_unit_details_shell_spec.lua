local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Unit Details", function()
	it("shows hover stats, summarizes selections, and routes group clicks through its own window", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local metadata = assert(source:match("^(.-)S%.drawEpoch = 0"))
		local shell = assert(source:match("(local function paintShellButton.-)S%.model ="))
		local card = assert(source:match("(function S%.unitDetailsCard%(%)%s*.-)S%.factories%.info = function"))
		local window = assert(source:match("(S%.factories%.info = .-return widget%s+end)"))
		local function noop() end
		local labels, textures = {}, {}
		local selected = {}
		local clicked
		local engineTooltip
		local toggle, blocked = 1, false
		local font = {
			Begin = noop, End = noop, SetTextColor = noop, SetOutlineColor = noop,
			GetTextWidth = function(_, value) return #value / 2 end,
			Print = function(_, value) labels[value] = true end,
		}
		local env = setmetatable({
			widget = {},
			UnitDefs = {
				[1] = { humanName = "Tank", metalCost = 200, energyCost = 1000, health = 500, maxWeaponRange = 300 },
				[2] = { humanName = "Builder", metalCost = 80, energyCost = 500, health = 100, buildSpeed = 50 },
			},
			Spring = {
				GetViewGeometry = function() return 1000, 800 end,
				GetConfigFloat = function(_, default) return default end,
				GetConfigInt = function() return toggle end,
				GetSpectatingState = function() return true end,
				IsReplay = function() return false end,
				GetSelectedUnitsSorted = function() return selected end,
				GetMouseState = function() return 600, 500 end,
				TraceScreenRay = function() return "unit", 101 end,
				GetUnitDefID = function() return 1 end,
				GetUnitHealth = function() return 360, 500, nil, nil, 0.5 end,
				SelectUnitArray = function(units) clicked = units end,
				SendCommands = function(command) engineTooltip = command end,
			},
			WG = {
				FlowUI = { Draw = { Button = noop } },
				fonts = { getFont = function() return font, 11 end },
			},
			BAR = { I18N = function(key, options) return options and options.default or key:match("[^.]+$") end },
			gl = { Color = noop, Rect = noop, TexRect = noop, Texture = function(tex) textures[tex] = true end },
		}, { __index = _G })
		local helpers = [[
			S.manualFontSizes = {}
			S.scaledFontSize = function() return 11 end
			S.toolbarScale = function() return 1 end
			S.headerTextSize = function(_, size) return size end
			S.minimapOffset = function() return 0, 0 end
			S.cornerDirection = function() end
			S.recordWindow = function() end
			S.drawPanelBackground = function() end
			S.drawCornerGrips = function() end
			S.overMinimap = function() return false end
		]]
		local code = metadata .. helpers .. shell .. card .. window .. "\nreturn S"
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		local state = chunk()
		state.hiddenWindows = {}
		state.windowAt = function() return blocked end
		local replaces = env.widget:GetInfo().replaces
		assert.equals("Info", replaces[#replaces])
		toggle = 0
		assert.equals(0, #env.widget:GetInfo().replaces)

		local widget = {}
		state.factories.info(widget)
		widget:SetConfigData({ scouterWindow = { x = 0.1, y = 0.8, width = 320, height = 160 } })
		widget:Initialize()
		assert.equals("tooltip 0", engineTooltip)
		widget:Update(0.2)
		widget:DrawScreen()
		assert.is_true(labels.Tank)
		assert.is_true(labels["health  360 / 500"])
		assert.is_true(labels["Build progress  50%"])
		assert.is_true(textures["#1"])

		blocked = true
		widget:Update(0.2)
		assert.is_false(env.WG.info.getIsShowing())

		selected = { [1] = { 101, 102 }, [2] = { 103 } }
		widget:SelectionChanged()
		widget:DrawScreen()
		assert.is_true(labels["Selected units (3)"])
		assert.is_true(labels["metal  480     energy  2500     buildpower  50"])
		assert.is_true(textures["#2"])
		assert.is_true(widget:MousePress(118, 578, 1))
		assert.same({ 101, 102 }, clicked)

		env.WG.scouterUnitWindow.PreviewUnitDef(2)
		widget:Update(0.2)
		widget:DrawScreen()
		assert.is_true(labels.Builder)
		assert.is_true(labels["health  100"])

		assert.is_true(widget:MousePress(310, 630, 1))
		assert.is_true(widget:MouseRelease())
		widget:DrawScreen()
		assert.is_true(labels.Show)
		widget:Shutdown()
		assert.is_nil(env.WG.info)
		assert.equals("tooltip 1", engineTooltip)
	end)
end)

local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter vote window", function()
	it("moves and snaps a native Team Resign vote while BAR owns its buttons", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local shell = assert(source:match("(S%.drawEpoch = 0.-)S%.model ="))
		local factory = assert(source:match("(S%.factories%.vote = .-return widget%s+end)"))
		local native, command, draws, blur = {}, nil, 0, 0
		local function noop() end
		local font = setmetatable({ GetTextWidth = function() return 10 end }, {
			__index = function() return noop end,
		})
		local env = setmetatable({
			widget = native,
			S = { factories = {}, children = {}, drawOrder = { "neighbor" } },
			LOG = {},
			BAR = { Utilities = { Color = { ToString = function() return "" end } }, I18N = function(key) return key end },
			Spring = {
				GetViewGeometry = function() return 1000, 900 end,
				GetMouseState = function() return 0, 0 end,
				GetConfigFloat = function(_, default) return default end,
				GetLocalPlayerID = function() return 1 end,
				GetPlayerInfo = function(id) return id == 1 and "Viewer" or "Ally", true, false, 0, 0 end,
				GetPlayerList = function() return { 1, 2 } end,
				GetTeamColor = function() return 1, 1, 1 end,
				IsReplay = function() return false end,
				SendCommands = function(value) command = value end,
			},
			WG = {
				fonts = { getFont = function() return font end },
				FlowUI = {
					Draw = { RectRound = noop, Element = noop, Button = noop },
					elementPadding = 2, elementMargin = 2, elementCorner = 2, clampedOpacity = 0.7,
				},
				guishader = {
					InsertDlist = function() blur = blur + 1 end,
					DeleteDlist = noop,
				},
			},
			gl = {
				CreateList = function(painter) painter(); return 1 end,
				CallList = function() draws = draws + 1 end,
				DeleteList = noop,
				Color = noop,
			},
			unpack = unpack or table.unpack,
			math = setmetatable({
				isInRect = function(x, y, left, bottom, right, top)
					return x >= left and x <= right and y >= bottom and y <= top
				end,
			}, { __index = math }),
		}, { __index = _G })
		local function run(code, filename)
			local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, filename, "t", env))
			chunk()
		end
		local nativePath = "luaui/Widgets/gui_vote_interface.lua"
		local nativeFile = assert(io.open(nativePath, "rb"))
		local nativeSource = nativeFile:read("*a")
		nativeFile:close()
		run(nativeSource, nativePath)
		run(shell .. factory, path)
		local scouter = {}
		env.S.factories.vote(scouter)
		native:Initialize()
		scouter:Initialize()
		env.S.minimap = { x = 0, y = 0, width = 300, height = 900, revision = 1 }

		native:AddConsoleLine('> [Host] * Ally called a vote for command "resign Ally TEAM" [!vote y, !vote n, !vote b]')
		local area = assert(env.WG.scouterVote.GetPosition())
		assert.is_true(area[1] > 300)
		assert.equals(0, blur)
		native:DrawScreen()
		assert.equals(0, draws)
		scouter:DrawScreen()
		assert.equals(1, draws)
		env.S.minimap.maximized, env.S.minimap.revision = true, 2
		assert.is_nil(env.WG.scouterVote.GetPosition())
		env.S.minimap.maximized, env.S.minimap.revision = false, 3
		area = assert(env.WG.scouterVote.GetPosition())

		local neighbor = {}
		env.S.children.neighbor = neighbor
		env.S.recordWindow(neighbor, 400, 600, 800, 800)
		assert.is_true(scouter:MousePress(area[1] + 10, area[4] - 3, 1))
		scouter:MouseMove(408, 697)
		scouter:MouseRelease()
		assert.equals(400, env.WG.scouterVote.GetPosition()[1])
		assert.equals(0.4, scouter:GetConfigData().x)
		assert.is_nil(command)

		area = env.WG.scouterVote.GetPosition()
		assert.is_true(scouter:MousePress(area[1] + 10, area[4] - 3, 1))
		scouter:MouseMove(60, 697)
		scouter:MouseRelease()
		area = env.WG.scouterVote.GetPosition()
		assert.equals(50, area[1])
		assert.is_true(scouter:MousePress(area[1] + 20, area[2] + 20, 1))
		assert.equals("say !vote y", command)

		native:AddConsoleLine('> [Host] * Ally called a vote for command "stop" [!vote y, !vote n, !vote b]')
		area = assert(env.WG.scouterVote.GetPosition())
		assert.is_true(scouter:MousePress(area[1] + (area[3] - area[1]) * 0.75, area[2] + 20, 1))
		assert.equals("say !vote n", command)

		native:AddConsoleLine('> [Host] * Ally called a vote for command "resign Ally TEAM" [!vote y, !vote n, !vote b]')
		area = assert(env.WG.scouterVote.GetPosition())
		assert.is_true(scouter:MousePress(area[3] - 12, area[4] - 10, 1))
		assert.equals("say !vote b", command)

		scouter:Shutdown()
		native:DrawScreen()
		assert.equals(2, draws)
		assert.equals(1, blur)
	end)
end)

describe("Scouter", function()
	it("preserves the model and widget behavior across a fixture match", function()
		local model = dofile("luaui/Include/scouter_model.lua")
		local teamBarModel = dofile("luaui/Include/scouter_team_bars.lua")
		local classes = { Tank = 0, KBot = 1, Hover = 2, Ship = 3 }
		local function definition(cost, group, extra)
			local def = { metalCost = cost, power = cost, energyCost = 0, speed = 50, canFly = false,
				customParams = { unitgroup = group }, weapons = {}, buildOptions = {}, buildSpeed = 0 }
			for key, value in pairs(extra or {}) do def[key] = value end
			return def
		end
		local unitDefs = {
			[1] = definition(1000, "weapon", { weapons = { {} }, moveDef = { smClass = 0 } }),
			[2] = definition(400, "energy", { speed = 0 }),
			[3] = definition(200, "builder", { isBuilder = true, buildSpeed = 100, moveDef = { smClass = 1 } }),
			[4] = definition(800, "builder", { isFactory = true, buildSpeed = 150, speed = 0, buildOptions = { 3 } }),
			[5] = definition(100, "weapon", { canFly = true, weapons = { {} } }),
			[6] = definition(2000, "buildert2", { isFactory = true, buildSpeed = 300, speed = 0,
				customParams = { unitgroup = "buildert2", techlevel = 2 }, buildOptions = { 5 } }),
			[7] = definition(3000, "builder", { isBuilder = true, buildSpeed = 300,
				customParams = { iscommander = true }, weapons = { {} } }),
			[8] = definition(500, "weapon", { speed = 0, weapons = { {} } }),
			[9] = definition(5000, "buildert3", { isFactory = true, buildSpeed = 600, speed = 0,
				customParams = { unitgroup = "buildert3", techlevel = 3 }, buildOptions = { 3 } }),
			[10] = definition(5000, "buildert3", { isFactory = true, buildSpeed = 600, speed = 0, minWaterDepth = 30,
				customParams = { unitgroup = "buildert3", techlevel = 3 }, buildOptions = { 3 } }),
		}
		local defs = model.definitions(unitDefs, classes)
		assert(defs[4].lab == "T1 Bots" and defs[6].lab == "T2 Air", "lab families derive from products and tier")
		assert(defs[9].lab == "T3 Gantry" and defs[10].lab == "T3 Amphib Gantry", "T3 gantry type derives from land/underwater placement")
		assert(defs[7].category == nil and defs[7].buildPower == 300, "commander adds BP, not army/eco investment")
		assert(defs[8].category == "defense" and defs[1].category == "army")
		local state = model.new(defs, 30)
		model.addTeam(state, 0, "Atlas", 0, 0)
		model.addTeam(state, 1, "Beacon", 1, 0)
		local function full(id) return id == 0 end
		local function bpScenario(defID, startProgress, endProgress, replacement)
			local scenario = model.new(defs, 30)
			model.addTeam(scenario, 0, "Builder", 0, 0)
			model.observe(scenario, 1, 3, 0, 1, 0, true)
			model.sample(scenario, 0, full)
			model.observe(scenario, 2, defID, 0, startProgress, 150, false)
			model.observe(scenario, 2, defID, 0, endProgress, 300, false)
			if replacement then model.remove(scenario, 1) end
			model.sample(scenario, 300, full)
			return scenario
		end
		local expanded = bpScenario(3, 0, 1)
		assert(expanded.teams[0].focus == "Expanding BP", "200 investment and completed BP growth qualify")
		assert(bpScenario(3, 0.25, 1).teams[0].focus == "Mixed", "a completed BP gain with only 150 investment does not qualify")
		assert(bpScenario(4, 0, 0.5).teams[0].focus == "Mixed", "large unfinished factory investment needs completed BP growth")
		assert(bpScenario(3, 0, 1, true).teams[0].focus == "Mixed", "replacement without net BP growth does not qualify")
		model.remove(expanded, 1)
		model.sample(expanded, 450, full)
		assert(expanded.teams[0].focus == "Mixed", "later BP losses offset completed gains within the analysis window")
		model.sample(expanded, 900, full)
		assert(expanded.teams[0].focus == "Quiet", "expired BP spending and growth leave the 20-second window")
		model.observe(state, 10, 1, 0, 1, 0, true)
		model.observe(state, 11, 7, 0, 1, 0, true)
		model.observe(state, 12, 2, 0, 0.2, 0, true)
		assert(model.observe(state, 13, 4, 0, 0, 0, false) == nil, "unfinished labs do not announce online")
		assert(model.observe(state, 14, 4, 0, 0, 0, false) == nil, "no duplicate lab type alert")
		model.observe(state, 20, 1, 1, 1, 0, true)
		model.sample(state, 0, full)
		assert(state.teams[0].army == 1000 and state.teams[0].eco == 80 and state.teams[0].buildPower == 300)
		assert(state.teams[0].investment == 0, "initial snapshot does not invent construction spending")
		model.observe(state, 12, 2, 0, 0.8, 300, false)
		model.sample(state, 300, full)
		assert(state.teams[0].focus == "Scaling" and math.abs(state.teams[0].investment - 240) < 1e-9)
		model.remove(state, 10)
		model.sample(state, 450, full)
		assert(state.teams[0].army == 0 and state.teams[0].focus == "Scaling", "combat losses do not become negative investment")
		model.sample(state, 899, full)
		assert(state.teams[0].focus == "Scaling", "construction remains in the window just before 20 seconds")
		model.sample(state, 900, full)
		assert(state.teams[0].focus == "Quiet", "construction leaves the window at exactly 20 seconds")
		model.hide(state, 20)
		model.sample(state, 1650, full)
		assert(state.teams[1].army == 1000 and state.teams[1].estimated and state.teams[1].focus == "Last seen")
		assert(state.teams[0].focus == "Quiet", "expired investment stays out of the analysis")
		model.observe(state, 20, 1, 1, 1, 1650, false)
		model.sample(state, 1650, full)
		assert(state.teams[1].investment == 0, "first rediscovery does not invent recent spending")
		model.observe(state, 30, 6, 0, 0, 1650, false)
		model.observe(state, 30, 6, 0, 0.5, 1800, false)
		model.sample(state, 1800, full)
		assert(state.teams[0].focus == "Teching" and state.teams[0].buildPower == 300)
		model.observe(state, 30, 6, 0, 1, 1950, false)
		model.sample(state, 1950, full)
		assert(state.teams[0].buildPower == 600, "unfinished labs do not contribute usable BP")
		model.observe(state, 20, 1, 0, 1, 1800, true)
		assert(state.teams[0].pending.army == nil, "transfers do not count as new army spending")
		assert(model.observe(state, 13, 4, 0, 1, 1950, false) == "T1 Bots", "first completed lab announces once")
		assert(model.observe(state, 14, 4, 0, 1, 1950, false) == nil, "subsequent completions of the same lab type are silent")

		local function spamScenario(options)
			options = options or {}
			local scenario = model.new(defs, 30)
			model.addTeam(scenario, 0, "Spammer", 0, 0)
			if options.advanced ~= false then model.observe(scenario, 99, 6, 0, options.partial and 0.9 or 1, 0, true) end
			for i = 1, options.labs or 3 do model.observe(scenario, i, options.t2Producer and 6 or 4, 0, 1, 0, true) end
			if options.rich then
				for i = 1, 16 do model.observe(scenario, 200 + i, 2, 0, 1, 0, true) end
			end
			for i = 1, options.count or 8 do
				model.observe(scenario, 100 + i, 1, 0, 0, 300, false)
				model.observe(scenario, 100 + i, 1, 0, 1, 600, false)
				model.produced(scenario, 100 + i, (i - 1) % (options.labs or 3) + 1, 600)
				model.produced(scenario, 100 + i, (i - 1) % (options.labs or 3) + 1, 600)
			end
			if options.ecoSpending then scenario.teams[0].pending.eco = options.ecoSpending end
			model.sample(scenario, 600, full)
			return scenario
		end
		local spam = spamScenario()
		assert(spam.teams[0].focus == "Spamming" and #spam.teams[0].production == 8, "rapid T1 output from three labs after T2, with deduplication")
		assert(spamScenario({ advanced = false }).teams[0].focus == "Army buildup", "ordinary early T1 production is not late-game spam")
		assert(spamScenario({ partial = true }).teams[0].focus == "Army buildup", "an unfinished advanced lab does not open the T2 gate")
		assert(spamScenario({ advanced = false, rich = true }).teams[0].focus == "Spamming", "high economy value can qualify without T2")
		assert(spamScenario({ labs = 2 }).teams[0].focus == "Spamming", "two producing T1 labs are sufficient")
		assert(spamScenario({ labs = 1 }).teams[0].focus == "Army buildup", "one producing lab is insufficient")
		assert(spamScenario({ count = 4 }).teams[0].focus == "Spamming", "four completions meet the adjusted 20-second production threshold")
		assert(spamScenario({ count = 3 }).teams[0].focus == "Army buildup", "occasional T1 output remains Army buildup")
		assert(spamScenario({ t2Producer = true }).teams[0].focus == "Army buildup", "output must come from T1 labs")
		assert(spamScenario({ ecoSpending = 6000 }).teams[0].focus == "Spamming", "majority T1 output can qualify alongside ongoing eco investment")
		assert(spamScenario({ ecoSpending = 8000 }).teams[0].focus == "Spamming", "50 percent T1 spending qualifies")
		assert(spamScenario({ ecoSpending = 8001 }).teams[0].focus ~= "Spamming", "less than half of spending in T1 remains another focus")
		local completionSpam = model.new(defs, 30)
		model.addTeam(completionSpam, 0, "Producer", 0, 0)
		model.observe(completionSpam, 99, 6, 0, 1, 0, true)
		for factory = 1, 2 do model.observe(completionSpam, factory, 4, 0, 1, 0, true) end
		for id = 101, 104 do
			model.observe(completionSpam, id, 1, 0, 0, 300, false)
			model.produced(completionSpam, id, id % 2 + 1, 300)
			assert(#completionSpam.teams[0].production == id - 101, "unfinished units do not count as output")
			model.observe(completionSpam, id, 1, 0, 1, 450, false)
			model.produced(completionSpam, id, nil, 450)
			model.produced(completionSpam, id, nil, 451)
			model.produced(completionSpam, id, id % 2 + 1, 500)
		end
		model.sample(completionSpam, 600, full)
		assert(completionSpam.teams[0].focus == "Spamming" and #completionSpam.teams[0].production == 4,
			"completion counts the remembered source once; repeat completion and later factory exit do not duplicate it")
		model.sample(completionSpam, 1050, full)
		assert(completionSpam.teams[0].focus ~= "Spamming", "the output window expires from completion, not delayed factory exit")
		model.observe(completionSpam, 110, 1, 0, 0, 1050, false)
		model.produced(completionSpam, 110, 1, 1050)
		model.addTeam(completionSpam, 1, "Receiver", 1, 1050)
		model.observe(completionSpam, 110, 1, 1, 1, 1051, true)
		model.produced(completionSpam, 110, nil, 1051)
		assert(#completionSpam.teams[1].production == 0, "transferring a unit clears the source-lab attribution")
		model.remove(spam, 99)
		model.sample(spam, 750, full)
		assert(spam.teams[0].focus == "Spamming", "a previously completed T2 lab remains qualifying after loss")
		model.sample(spam, 1199, full)
		assert(spam.teams[0].focus == "Spamming", "production remains qualifying just before 20 seconds")
		model.sample(spam, 1200, full)
		assert(spam.teams[0].focus == "Quiet", "spam label clears when rapid production leaves the rolling window")

		local frame, global, enemyLos = 0, true, true
		local mouseX, mouseY = 100, 500
		local standardUiScale = 1
		local calls, texts, shapes = {}, {}, {}
		local iconRects = {}
		local resourceRects = {}
		local currentColor = { 1, 1, 1, 1 }
		local currentTexture
		local live = {
			[1] = { def = 7, team = 0, progress = 1 }, [2] = { def = 2, team = 0, progress = 0.1 },
			[3] = { def = 4, team = 0, progress = 1 }, [4] = { def = 7, team = 1, progress = 1 },
			[5] = { def = 2, team = 1, progress = 1 },
		}
		local names = { "Atlas", "Beacon", "Cinder", "Delta", "Ember", "Flint", "Glacier", "Harbor" }
		local env = setmetatable({ widget = {}, WG = {}, Game = { gameID = "scouter-test", gameSpeed = 30, speedModClasses = classes, mapSizeX = 4096, mapSizeZ = 4096 },
			UnitDefs = unitDefs, VFS = { RAW_FIRST = 1, Include = function(path)
				return path:find("scouter_team_bars", 1, true) and teamBarModel or model
			end, FileExists = function(path)
				local file = io.open(path:lower(), "rb")
				if file then file:close(); return true end
				return false
			end },
			Spring = {
				GetGameFrame = function() return frame end,
				GetSpectatingState = function() return global, global end,
				GetMyAllyTeamID = function() return 0 end,
				GetTeamAllyTeamID = function(id) return id == 0 and 0 or 1 end,
				GetTeamList = function() return { 0, 1, 2, 3, 4, 5, 6, 7, 99 } end,
				GetTeamInfo = function(id) return id, id, false, false, "", id == 0 and 0 or 1 end,
				GetGaiaTeamID = function() return 99 end,
				GetTeamResources = function(id, resource)
					assert(global or id == 0, "player mode never queries enemy resource stores")
					return resource == "metal" and 250 or 1500, resource == "metal" and 1000 or 2000, 0, 100 * (id + 1)
				end,
				GetTeamResourceStats = function(id)
					assert(global, "team bars require full spectator vision")
					return 0, 1000 * (id + 1), 10 * (id + 1)
				end,
				GetTeamStatsHistory = function(id, first)
					assert(global)
					return first and { { damageDealt = 100 * (id + 1) } } or 1
				end,
				GetPlayerList = function(id) return { id } end,
				GetPlayerInfo = function(id) return names[id + 1], true, false end,
				GetAllUnits = function()
					local ids = {}; for id in pairs(live) do ids[#ids + 1] = id end; table.sort(ids); return ids
				end,
				GetUnitTeam = function(id) return live[id] and live[id].team end,
				GetUnitPosition = function(id) return live[id].team * 450, 0, 100 end,
				GetGroundHeight = function() return 0 end,
				GetUnitIsCloaked = function() return false end,
				GetUnitRulesParam = function(id, key)
					assert(global or live[id].team == 0 or enemyLos, "commander metadata follows LOS")
					return live[id][key]
				end,
				GetUnitSelfDTime = function(id)
					assert(global or live[id].team == 0, "enemy countdowns remain private")
					return live[id].selfDTime
				end,
				GetUnitLosState = function(id) return enemyLos and 1 or 2 end,
				GetUnitDefID = function(id)
					assert(global or live[id].team == 0 or enemyLos, "enemy definitions cannot be queried outside LOS")
					return live[id].def
				end,
				GetUnitHealth = function(id)
					calls[id] = (calls[id] or 0) + 1
					assert(global or live[id].team == 0 or enemyLos, "enemy health/progress cannot be queried outside LOS")
					return 100, 100, 0, 0, live[id].progress
				end,
				GetViewGeometry = function() return 1280, 720 end,
				GetConfigFloat = function() return standardUiScale end,
				GetTeamColor = function(id) return id % 2 == 0 and 0.4 or 0.9, 0.7, 0.8 end,
				IsGUIHidden = function() return false end,
				GetMouseState = function() return mouseX, mouseY end,
			},
			gl = {
				Texture = function(path) currentTexture = path end,
				TexRect = function(x1, y1, x2, y2)
					local target = type(currentTexture) == "string" and currentTexture:find("/resbar", 1, true) and resourceRects or iconRects
					target[#target + 1] = { x1, y1, x2, y2, texture = currentTexture, color = currentColor }
				end,
				Color = function(r, g, b, a)
					assert(type(r) == "number" and type(g) == "number" and type(b) == "number")
					currentColor = { r, g, b, a or 1 }
				end,
				Text = function(value, x, y, size, options)
					texts[#texts + 1] = { value = value, x = x, y = y, size = size, options = options, color = currentColor }
				end,
				GetTextWidth = function(value) return #value * 0.5 end,
				Rect = function(x1, y1, x2, y2) shapes[#shapes + 1] = { x1, y1, x2, y2, color = currentColor } end,
			},
		}, { __index = _G })
		local function loadWidget(config)
			env.widget = {}
			local chunk = assert(loadfile("luaui/Widgets/gui_scouter.lua")); setfenv(chunk, env)()
			if config then env.widget:SetConfigData(config) end
			env.widget:Initialize()
			return env.widget
		end
		local widget = loadWidget()
		widget:DrawScreen()
		for _, item in ipairs(texts) do assert(not item.value:find("Spotted"), "initial labs are seeded silently") end
		assert(widget:GetConfigData().labs[0]["T1 Bots"])
		live[6] = { def = 6, team = 0, progress = 0 }
		widget:UnitCreated(6)
		assert(widget:GetConfigData().labs[0]["T2 Air"], "lab type is recorded at construction start")
		texts = {}; widget:DrawScreen()
		local alert = false
		assert(#widget:GetConfigData().history == 1 and widget:GetConfigData().history[1].kind == "started", "advanced lab start is a separate event")
		widget:UnitCreated(6)
		assert(#widget:GetConfigData().history == 1, "advanced start message is not duplicated")
		local greenStart = false
		for _, item in ipairs(texts) do
			if item.value == "Atlas started T2 Air lab" and item.color[1] == 0.35 and item.color[2] == 0.95 then greenStart = true end
		end
		assert(greenStart, "advanced lab construction starts are green")
		live[2].progress = 0.8
		calls = {}; frame = 149; widget:GameFrame(frame); assert(next(calls) == nil, "five second cadence")
		frame = 150; widget:GameFrame(frame); assert(calls[2])
		live[2].progress = 1
		frame = 300; widget:GameFrame(frame)
		texts = {}; widget:DrawScreen()
		local scaling = false
		for _, item in ipairs(texts) do if item.value == "Scaling" then scaling = true end end
		assert(scaling, "widget displays inferred scaling")
		live[6].progress = 1; widget:UnitFinished(6)
		texts = {}; widget:DrawScreen()
		for _, item in ipairs(texts) do if item.value == "Atlas has come online with T2 Air" then alert = true end end
		assert(alert, "completed lab announces that the player has come online")
		widget:SetConfigData({ y = 0 })
		texts, shapes = {}, {}; widget:DrawScreen()
		local dockedBounds = shapes[1]
		for _, item in ipairs(texts) do
			assert(not item.value:match("^%d%d:%d%d  "), "lab messages have no separate popup output")
			assert(item.y >= dockedBounds[2] and item.y <= dockedBounds[4], "all message text stays within Scouter")
			assert(item.value ~= "Alerts on" and item.value ~= "Alerts off", "obsolete popup toggle is removed")
		end
		widget:SetConfigData({ y = 0.88 })
		global, enemyLos = false, false
		widget:PlayerChanged()
		live[7] = { def = 6, team = 1, progress = 1 }
		widget:UnitEnteredLos(7)
		assert(not widget:GetConfigData().labs[1]["T2 Air"], "hidden/radar-only labs cannot alert")
		enemyLos = true
		widget:UnitEnteredLos(7)
		texts = {}; widget:DrawScreen()
		alert = false
		for _, item in ipairs(texts) do if item.value == "Spotted Beacon's T2 Air lab" then alert = true end end
		assert(alert, "scouted existing lab reports spotted, not started")
		local config = widget:GetConfigData()
		widget = loadWidget(config)
		texts = {}; widget:UnitEnteredLos(7); widget:DrawScreen()
		assert(#widget:GetConfigData().history == #config.history, "reload retains history without repeating known first-lab events")
		enemyLos = false
		widget:UnitLeftLos(7)
		calls = {}; frame = 450; widget:GameFrame(frame)
		assert(not calls[7], "sampling never polls enemy progress outside LOS")
		texts = {}; widget:DrawScreen()
		local estimated = false
		for _, item in ipairs(texts) do if item.value:sub(1, 1) == "~" then estimated = true end end
		assert(estimated, "enemy values are marked estimates")
		widget:TextCommand("scouter"); assert(not widget:IsAbove(100, 500)); widget:TextCommand("scouter")

		-- Export the actual widget layout with fixture data for visual inspection.
		global, enemyLos = true, true; widget:PlayerChanged()
		for id = 0, 7 do
			live[100 + id] = { def = 1, team = id, progress = 0.1 }
			live[200 + id] = { def = 2, team = id, progress = 0.1 }
			live[300 + id] = { def = 3, team = id, progress = 1 }
		end
		frame = 600; widget:GameFrame(frame)
		for id = 0, 7 do
			live[100 + id].progress = id % 2 == 0 and 0.12 or 0.9
			live[200 + id].progress = id % 2 == 0 and 1 or 0.12
		end
		frame = 900; widget:GameFrame(frame)
		live[999] = { def = 4, team = 2, progress = 0 }
		widget:UnitCreated(999)
		texts, shapes = {}, {}; widget:DrawScreen()
		local sharedPanels, sharedText = 0, 0
		env.WG.FlowUI = { Draw = { Element = function() sharedPanels = sharedPanels + 1 end } }
		env.WG.fonts = { getFont = function() return {
			Begin = function() end, End = function() end, SetOutlineColor = function() end,
			SetTextColor = function(_, ...) env.gl.Color(...) end,
			GetTextWidth = function(_, value) return env.gl.GetTextWidth(value) end,
			Print = function(_, ...) sharedText = sharedText + 1 end,
		} end }
		widget:DrawScreen()
		assert(sharedPanels >= 3 and sharedText >= 40, "Scouter uses BAR's shared panel renderer and font")
		env.WG.FlowUI, env.WG.fonts = nil, nil
		local historyConfig = widget:GetConfigData()
		historyConfig.history = {}
		for i = 1, 8 do historyConfig.history[i] = { frame = (i - 1) * 30, team = 0, message = "Event " .. i } end
		historyConfig.alerts = false
		historyConfig.history[2], historyConfig.history[7] = historyConfig.history[7], historyConfig.history[2]
		widget = loadWidget(historyConfig)
		for i, event in ipairs(widget:GetConfigData().history) do assert(event.frame == (i - 1) * 30, "restored history sorts by numeric game time") end
		texts, shapes = {}, {}; widget:DrawScreen()
		local function contains(value)
			for _, item in ipairs(texts) do if item.value == value then return true end end
			return false
		end
		local function assertColumnAlignment()
			local headerX, headerY = {}, nil
			for _, item in ipairs(texts) do
				if item.value == "Army" or item.value == "Eco" or item.value == "BP" then
					assert(item.options == "or", "numeric headers are right aligned")
					headerX[item.x], headerY = true, item.y
				end
			end
			local numbers = 0
			for _, item in ipairs(texts) do
				if item.options == "or" and tonumber((item.value:gsub("[~km]", ""))) and item.y < headerY then
					assert(headerX[item.x], "numeric values and headers share their horizontal anchor")
					numbers = numbers + 1
				end
			end
			assert(numbers > 0)
		end
		assertColumnAlignment()
		for _, item in ipairs(texts) do
			assert(not item.value:find("Scroll here") and not item.value:find("First lab starts"), "history instruction/status messages are removed")
		end
		local flowFile = assert(io.open("luaui/Widgets/gui_flowui.lua", "rb"))
		local flowSource = flowFile:read("*a"):gsub("\r\n", "\n"); flowFile:close()
		local start = assert(flowSource:find("WG.FlowUI.Draw.ScrollerGeometry = function", 1, true))
		local finish = assert(flowSource:find("---Draws a toggle switch.", start, true))
		env.WG.FlowUI = { Draw = { RectRound = function(x1, y1, x2, y2, corner, tl, tr, br, bl, lower)
			env.gl.Color(unpack(lower)); env.gl.Rect(x1, y1, x2, y2)
		end } }
		local nativeEnv = setmetatable({ WG = env.WG, mathFloor = math.floor }, { __index = _G })
		local nativeChunk = assert(loadstring(flowSource:sub(start, finish - 1))); setfenv(nativeChunk, nativeEnv)()
		texts, shapes = {}, {}; widget:DrawScreen()
		local scrollBounds = shapes[1]
		local barX, barBottom, barTop = scrollBounds[1] + 11, scrollBounds[2] + 4, scrollBounds[2] + 70
		assert(widget:MousePress(barX, barBottom + 1, 1))
		texts = {}; widget:DrawScreen()
		assert(contains("Event 1") and not contains("Event 8"), "native left scrollbar track moves to older entries")
		widget:MouseMove(barX, barTop + 20); widget:MouseRelease()
		texts = {}; widget:DrawScreen()
		assert(contains("Event 8") and not contains("Event 1"), "dragging the native scrollbar to the top shows newest entries")
		env.WG.FlowUI = nil
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(contains("Event 8") and contains("00:07") and contains("Event 4") and not contains("Event 3"), "five-line history shows newest events with game-time timestamps")
		assert(not contains("Older") and not contains("Newer"), "history has no Older/Newer controls")
		local bounds = shapes[1]
		mouseX, mouseY = bounds[1] + 30, bounds[2] + 80
		assert(widget:MouseWheel(true))
		texts = {}; widget:DrawScreen()
		assert(contains("Event 7") and contains("Event 5") and not contains("Event 8"), "wheel over history scrolls older entries")
		live[1001] = { def = 6, team = 7, progress = 0 }
		widget:UnitCreated(1001)
		live[1001].progress = 1; widget:UnitFinished(1001)
		assert(#widget:GetConfigData().history == 10, "muting popups does not mute start and completion history")
		texts = {}; widget:DrawScreen()
		assert(contains("Event 7") and not contains("Event 8"), "incoming events do not move the history while reading older entries")
		for i = 1, 20 do widget:MouseWheel(true) end
		texts = {}; widget:DrawScreen()
		assert(contains("Event 1"), "scroll clamps at the oldest entry")
		for i = 1, 20 do assert(widget:MouseWheel(false)) end
		texts = {}; widget:DrawScreen()
		assert(contains("Harbor has come online with T2 Air"), "scrolling down returns to newest history")
		frame = frame + 600
		widget:GameFrame(frame)
		texts = {}; widget:DrawScreen()
		assert(contains("Harbor has come online with T2 Air"), "history remains after popup expiry")
		local persisted = widget:GetConfigData()
		widget = loadWidget(persisted)
		assert(#widget:GetConfigData().history == 10, "history survives a fresh LuaUI widget load")
		global = false; widget:PlayerChanged()
		assert(#widget:GetConfigData().history == 0, "viewing-scope changes do not leak privileged spectator history")
		texts, shapes = {}, {}; widget:DrawScreen()
		local closedBounds = shapes[1]
		assert(contains("Adjust UI") and not contains("Scale") and not contains("Transparency"), "sliders are hidden in the default view")
		assert(widget:MousePress(closedBounds[3] - 37, closedBounds[4] - 11, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		local baseBounds = shapes[1]
		assert(contains("Scale") and contains("Transparency"), "Adjust UI opens both sliders")
		assert(math.abs((baseBounds[4] - baseBounds[2]) - (closedBounds[4] - closedBounds[2]) - 116) < 1e-6,
			"opening the sliders adds only their height")
		assert(widget:MousePress(baseBounds[3] - 37, baseBounds[4] - 11, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(not contains("Scale") and math.abs(shapes[1][2] - closedBounds[2]) < 1e-6, "closing Adjust UI restores compact height")
		assert(widget:MousePress(closedBounds[3] - 37, closedBounds[4] - 11, 1)); widget:MouseRelease()
		local sliderLeft, sliderRight = baseBounds[1] + 94, baseBounds[3] - 50
		local sliderY = baseBounds[4] - 56
		assert(widget:MousePress(sliderLeft, sliderY, 1))
		widget:MouseMove(sliderRight + 100, sliderY)
		assert(widget:GetConfigData().scaleMultiplier == 1, "layout remains stable while dragging the scale slider")
		widget:MouseRelease()
		assert(widget:GetConfigData().scaleMultiplier == 1.5, "slider clamps to 150% on release")
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(math.abs(shapes[1][3] - shapes[1][1] - (baseBounds[3] - baseBounds[1]) * 1.5) < 1e-6, "custom multiplier scales the panel")
		assertColumnAlignment()
		local scaledConfig = widget:GetConfigData()
		widget = loadWidget(scaledConfig)
		assert(widget:GetConfigData().scaleMultiplier == 1.5, "independent scale survives reload")
		standardUiScale = 1.2
		shapes = {}; widget:DrawScreen()
		assert(math.abs(shapes[1][3] - shapes[1][1] - (baseBounds[3] - baseBounds[1]) * 1.8) < 1e-6, "custom scale multiplies the live standard UI scale")
		standardUiScale = 4
		shapes = {}; widget:DrawScreen()
		assert(shapes[1][1] >= 0 and shapes[1][2] >= 0 and shapes[1][3] <= 1280 and shapes[1][4] <= 720,
			"large combined scale stays within the viewport using player pagination")
		widget:SetConfigData({ scaleMultiplier = 0.1 })
		assert(widget:GetConfigData().scaleMultiplier == 0.75, "saved scale is bounded")
		standardUiScale = 1
		widget:SetConfigData({ scaleMultiplier = 1, transparency = 0.2 })
		names[3], names[4] = "ABCDEFGHIJKLMNO", "ééééééééééXYZ"
		widget:PlayerChanged()
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(contains("ABCDEFGHIJ...") and contains("éééééééééé..."), "long names retain ten complete characters before the ellipsis")
		assert(shapes[1][3] - shapes[1][1] >= 288 and shapes[1][3] - shapes[1][1] < 388, "vertical width closes the unused gap while fitting wider names")
		local compactBounds = shapes[1]
		assert(widget:MousePress(compactBounds[3] - 37, compactBounds[4] - 11, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		compactBounds = shapes[1]
		local transY = compactBounds[4] - 36
		local transLeft, transRight = compactBounds[1] + 94, compactBounds[3] - 50
		assert(widget:MousePress(transLeft, transY, 1))
		assert(widget:GetConfigData().transparency == 0)
		widget:MouseMove(transRight + 100, transY); widget:MouseRelease()
		assert(widget:GetConfigData().transparency == 1, "transparency slider above scale clamps to full transparency")
		texts, shapes = {}, {}; widget:DrawScreen()
		for _, shape in ipairs(shapes) do
			assert(shape.color[4] == 1 or (shape.color[1] == 0.7 and shape.color[4] == 0.4),
				"transparent background retains controls and team separator lines")
		end
		for _, item in ipairs(texts) do assert(item.color[4] == 1, "text and values remain fully visible") end
		local transparentConfig = widget:GetConfigData()
		widget = loadWidget(transparentConfig)
		assert(widget:GetConfigData().transparency == 1, "transparency survives reload")
		texts = {}; widget:DrawScreen()
		assert(not contains("Scale") and not contains("Transparency"), "reload starts compact while preserving adjustment values")
		widget:SetConfigData({ transparency = -1 })
		assert(widget:GetConfigData().transparency == 0, "saved transparency is bounded")
		enemyLos = true
		live[4000] = { def = 4, team = 5, progress = 0 }
		widget:UnitCreated(4000)
		live[4000].progress = 1; widget:UnitFinished(4000)
		local newestTime = widget:GetConfigData().history[#widget:GetConfigData().history].frame
		local originalFrame = frame
		frame = 10
		live[4001] = { def = 4, team = 6, progress = 0 }
		widget:UnitCreated(4001)
		live[4001].progress = 1; widget:UnitFinished(4001)
		local sortedHistory = widget:GetConfigData().history
		assert(sortedHistory[#sortedHistory].frame == newestTime, "a late-arriving older event does not become the newest entry")
		for i = 2, #sortedHistory do assert(sortedHistory[i - 1].frame <= sortedHistory[i].frame, "events remain ordered by timestamp") end
		frame = originalFrame
		live[6].progress = 1; widget:UnitFinished(6)
		live[2000], live[2001] = { def = 4, team = 0, progress = 1 }, { def = 4, team = 0, progress = 1 }
		local producingLabs = { 3, 2000, 2001 }
		for i = 1, 8 do
			live[3000 + i] = { def = 1, team = 0, progress = 0 }
			widget:UnitCreated(3000 + i, 1, 0, producingLabs[(i - 1) % 3 + 1])
			live[3000 + i].progress = 1
			widget:UnitFinished(3000 + i)
		end
		frame = frame + 300; widget:GameFrame(frame)
		texts = {}; widget:DrawScreen()
		assert(contains("Spamming"), "source-lab completion events drive the label without waiting for factory exit")
		assert(widget:GetConfigData().labs[0]["T2 Air"].completed, "completed advanced lab is saved for the gate")
		live[5000] = { def = 9, team = 0, progress = 0 }
		widget:UnitCreated(5000)
		local t3Event = widget:GetConfigData().history[#widget:GetConfigData().history]
		assert(t3Event.kind == "started" and t3Event.message == "Atlas started T3 Gantry", "T3 gantry start uses the correct name without lab suffix")
		live[5001] = { def = 10, team = 0, progress = 0 }
		widget:UnitCreated(5001)
		local amphibEvent = widget:GetConfigData().history[#widget:GetConfigData().history]
		assert(amphibEvent.kind == "started" and amphibEvent.message == "Atlas started T3 Amphib Gantry", "amphibious gantry announces separately")
		local legacyGantry = widget:GetConfigData()
		legacyGantry.labs[0]["T3 Bots"], legacyGantry.labs[0]["T3 Gantry"] = legacyGantry.labs[0]["T3 Gantry"], nil
		widget = loadWidget(legacyGantry)
		assert(widget:GetConfigData().labs[0]["T3 Gantry"] and not widget:GetConfigData().labs[0]["T3 Bots"], "saved T3 lab names migrate to canonical gantry names")
		widget:GameOver(); calls = {}; frame = frame + 150; widget:GameFrame(frame); assert(next(calls) == nil, "endgame sampling stops")

		widget = loadWidget({ scaleMultiplier = 1, transparency = 0.2 })
		texts, shapes = {}, {}; widget:DrawScreen()
		local verticalBounds = shapes[1]
		assert(widget:GetConfigData().vertical == true, "existing configs default to vertical")
		assert(widget:MousePress(verticalBounds[3] - 37, verticalBounds[4] - 11, 1)); widget:MouseRelease()
		local toggleCalls = {}
		env.WG.FlowUI = { Draw = {} }
		env.WG.FlowUI.Draw.Toggle = function(x1, y1, x2, y2, on)
			toggleCalls[#toggleCalls + 1] = on
		end
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(contains("Vertical") and toggleCalls[#toggleCalls - 2] == true, "drawer uses the BAR toggle renderer")
		assert(widget:MousePress(verticalBounds[1] + 110, verticalBounds[4] - 80, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		local horizontalBounds = shapes[1]
		local brightHeaders = 0
		for _, item in ipairs(texts) do
			if item.value == "Player" or item.value == "Army" or item.value == "Eco" or item.value == "BP" or item.value == "Focus" then
				assert(item.color[1] == 0.95 and item.color[2] == 0.95 and item.color[3] == 0.95 and item.color[4] == 1,
					"every horizontal team's headers reset the separator color and alpha")
				brightHeaders = brightHeaders + 1
			end
		end
		assert(brightHeaders >= 10, "both horizontal teams have bright column headers")
		assert(widget:GetConfigData().vertical == false and toggleCalls[#toggleCalls - 2] == false, "switch disables vertical mode")
		local playerPositions, historyTitles, historyPanel = {}, 0
		for _, item in ipairs(texts) do
			for _, name in ipairs(names) do
				if item.value == name then playerPositions[name] = item end
			end
			if item.value == "Lab history" then historyTitles = historyTitles + 1 end
		end
		assert(playerPositions.Atlas.y == playerPositions.Beacon.y and playerPositions.Beacon.x > playerPositions.Atlas.x,
			"opposing teams begin side by side")
		assert(playerPositions.Harbor and playerPositions.Harbor.y < playerPositions.Beacon.y,
			"unequal teams retain all players in their own columns")
		assertColumnAlignment()
		assert(historyTitles == 0, "history heading is removed")
		for _, shape in ipairs(shapes) do
			if math.abs(shape[2] - horizontalBounds[2] - 4) < 1e-6
				and math.abs(shape[1] - horizontalBounds[1] - 5) < 1e-6 then historyPanel = shape end
		end
		assert(historyPanel and math.abs(historyPanel[3] - historyPanel[1] - 278) < 1e-6
			and historyPanel[3] < playerPositions.Atlas.x, "history occupies the far-left column before either team")
		widget = loadWidget(widget:GetConfigData())
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(widget:GetConfigData().vertical == false and not contains("Vertical"), "layout survives reload with drawer closed")
		standardUiScale = 4
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(shapes[1][1] >= 0 and shapes[1][2] >= 0 and shapes[1][3] <= 1280 and shapes[1][4] <= 720,
			"horizontal layout fits the viewport at high UI scales")
		standardUiScale = 1
		texts, shapes = {}, {}; widget:DrawScreen()
		local horizontalClosed = shapes[1]
		assert(widget:MousePress(horizontalClosed[3] - 37, horizontalClosed[4] - 11, 1)); widget:MouseRelease()
		assert(widget:MousePress(horizontalClosed[1] + 110, horizontalClosed[4] - 80, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(widget:GetConfigData().vertical == true and math.abs(shapes[1][3] - shapes[1][1] - (verticalBounds[3] - verticalBounds[1])) < 1e-6,
			"switch restores the original stacked width")

		local wrappedMessage = string.rep("é", 55) .. " has come online with T2 Vehicle lab"
		global = true
		widget = loadWidget({ vertical = true, history = { { frame = 0, team = 0, message = wrappedMessage } },
			gameID = env.Game.gameID, perspective = "global", labs = {} })
		texts, shapes = {}, {}; widget:DrawScreen()
		local wrapBounds, fragments = shapes[1], {}
		for _, item in ipairs(texts) do
			if item.x == wrapBounds[1] + 66 and item.y < wrapBounds[2] + 88 then
				assert(env.gl.GetTextWidth(item.value) * item.size <= wrapBounds[3] - wrapBounds[1] - 80,
					"wrapped message lines fit the available width")
				assert(not item.value:find("...", 1, true), "message lines are never ellipsized")
				assert(not item.value:match("^[\128-\191]"), "wrapping preserves UTF-8 character boundaries")
				fragments[#fragments + 1] = item.value
			end
		end
		assert(#fragments > 1 and table.concat(fragments):gsub("%s", "") == wrappedMessage:gsub("%s", ""),
			"the complete message wraps, including a name wider than one line")
		assert(not contains("Lab history"), "messages use the former heading space")

		local overflowMessage = string.rep("long message ", 40) .. "ENDMARKER"
		widget = loadWidget({ vertical = true, history = { { frame = 0, team = 0, message = overflowMessage } },
			gameID = env.Game.gameID, perspective = "global", labs = {} })
		texts, shapes = {}, {}; widget:DrawScreen()
		mouseX, mouseY = shapes[1][1] + 30, shapes[1][2] + 40
		assert(not contains("ENDMARKER"), "long message initially shows its first lines")
		for i = 1, 40 do widget:MouseWheel(true) end
		texts = {}; widget:DrawScreen()
		local reachedEnd = false
		for _, item in ipairs(texts) do
			if item.value:find("ENDMARKER", 1, true) then reachedEnd = true end
			assert(item.y >= shapes[1][2] and item.y <= shapes[1][4], "wrapped text stays inside the panel")
		end
		assert(reachedEnd, "scrolling can reach the end of a message taller than the viewport")

		local originalTeamInfo = env.Spring.GetTeamInfo
		env.Spring.GetTeamInfo = function(id) return id, id, false, false, "", math.floor(id / 2) end
		names = { "Atlas", "Beacon", "Cinder", "Delta", "Ember", "Flint", "Glacier", "Harbor" }
		widget = loadWidget({ vertical = true })
		texts, shapes = {}, {}; widget:DrawScreen()
		local positions, separators = {}, 0
		for _, item in ipairs(texts) do positions[item.value] = item end
		for _, shape in ipairs(shapes) do
			if shape.color[1] == 0.7 and shape.color[4] == 0.4 then
				separators = separators + 1
				assert(shape[4] - shape[2] == 1, "vertical mode draws horizontal team separator lines")
			end
		end
		assert(separators == 3 and positions.Atlas.y - positions.Beacon.y == 20
			and positions.Beacon.y - positions.Cinder.y == 28, "four alliances keep compact player spacing with a gap at each boundary")
		widget:SetConfigData({ vertical = false })
		texts, shapes = {}, {}; widget:DrawScreen()
		positions, separators = {}, 0
		for _, item in ipairs(texts) do positions[item.value] = item end
		for _, shape in ipairs(shapes) do
			if shape.color[1] == 0.7 and shape.color[4] == 0.4 then
				separators = separators + 1
				assert(shape[3] - shape[1] <= 1 and shape[2] >= shapes[1][2] + 3 * positions.Atlas.size / 11,
					"horizontal dividers remain inside the panel beside message history")
			end
		end
		assert(separators == 4 and positions.Atlas.y == positions.Cinder.y and positions.Cinder.y == positions.Ember.y
			and positions.Glacier.x > positions.Ember.x, "four alliances retain aligned side-by-side tables")
		env.Spring.GetTeamInfo = originalTeamInfo
		global = true
		widget = loadWidget({ scaleMultiplier = 1, transparency = 0.2 })
		iconRects = {}
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(contains("Team 1") and contains("Team 2") and not contains("M/s") and not contains("AV") and #iconRects == 8,
			"full spectator view shows all eight team bars")
		local shownTooltip
		env.WG.tooltip = { ShowTooltip = function(name, text)
			assert(name == "scouter_team_bar")
			shownTooltip = text
		end }
		for index, rect in ipairs(iconRects) do
			mouseX, mouseY = (rect[1] + rect[3]) / 2, (rect[2] + rect[4]) / 2
			shownTooltip = nil
			widget:DrawScreen()
			assert(shownTooltip == teamBarModel.metrics[index].description, "each icon uses BAR's tooltip renderer for its metric")
			if index == #teamBarModel.metrics then break end
		end
		mouseX, mouseY, shownTooltip = 0, 0, nil
		widget:DrawScreen()
		assert(shownTooltip == nil, "moving away stops requesting the metric tooltip")
		env.WG.tooltip = nil
		local barBounds = shapes[1]
		assert(widget:MousePress(barBounds[3] - 37, barBounds[4] - 11, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		barBounds = shapes[1]
		assert(contains("Team bars") and not contains("More bars"), "one toggle controls all comparison bars")
		for _, item in ipairs(texts) do
			assert(item.y >= shapes[1][2] and item.y <= shapes[1][4], "expanded team bars and controls fit inside the panel")
		end
		barBounds = shapes[1]
		assert(widget:MousePress(barBounds[1] + 110, barBounds[4] - 102, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(not contains("Team 1") and not contains("Team 2") and not widget:GetConfigData().teamBarsEnabled, "team bar switch hides the whole comparison")
		widget = loadWidget(widget:GetConfigData())
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(not contains("Team 1") and not contains("More bars") and not widget:GetConfigData().teamBarsEnabled, "settings survive reload with drawer closed")
		widget:SetConfigData({ teamBarsEnabled = true })
		widget:SetConfigData({ teamBarsEnabled = true, vertical = false })
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		local playerHeaders = {}
		for _, item in ipairs(texts) do if item.value == "Player" then playerHeaders[#playerHeaders + 1] = item end end
		assert(#playerHeaders == 2 and #iconRects == 8, "horizontal view includes both player lists and all bars")
		for _, rect in ipairs(iconRects) do
			assert(rect[1] > playerHeaders[1].x + 250 and rect[3] < playerHeaders[2].x,
				"all metric icons occupy the center column between team lists")
			assert(rect[2] > shapes[1][2] + 4, "center bars remain inside the horizontal body")
		end
		assert(math.abs(playerHeaders[1].y - playerHeaders[2].y) < 1e-6, "team headers remain aligned beside the bars")
		assert(widget:GetTooltip((iconRects[8][1] + iconRects[8][3]) / 2, (iconRects[8][2] + iconRects[8][4]) / 2):find("map control"),
			"center-column tooltip hit testing follows the bars")
		local leftHistoryConfig = widget:GetConfigData()
		leftHistoryConfig.history = {}
		for i = 1, 20 do leftHistoryConfig.history[i] = { frame = i * 30, team = 0, message = "Atlas has come online with T1 Bots" } end
		widget = loadWidget(leftHistoryConfig)
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		assert(contains("00:20") and contains("Atlas has come online with T1 Bots"), "left history shows newest timestamped messages")
		for _, item in ipairs(texts) do
			if item.value == "Atlas has come online with T1 Bots" then
				assert(item.x + env.gl.GetTextWidth(item.value) * item.size < playerHeaders[1].x,
					"history text stays to the left of the first team's list")
			end
		end
		mouseX, mouseY = shapes[1][1] + 30, shapes[1][4] - 45
		assert(widget:MouseWheel(true))
		texts = {}; widget:DrawScreen()
		assert(contains("00:19") and not contains("00:20"), "scrolling inside the left column browses history")
		assert(widget:MouseWheel(false))
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		widget:SetConfigData({ teamBarsEnabled = true, vertical = true })
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		assert(iconRects[1][1] < shapes[1][1] + 30, "vertical view restores bars above the list")
		global = false; widget:PlayerChanged()
		texts, shapes = {}, {}; widget:DrawScreen()
		assert(not contains("Team 1") and not contains("Team 2"), "leaving full spectator vision clears privileged comparison bars immediately")
		global, enemyLos = true, true
		env.Game.envDamageTypes = { SelfD = -2, Kamikaze = -3, KilledByLua = -4 }
		widget = loadWidget({ vertical = true, teamBarsEnabled = false })
		local function lastCommanderEvent()
			local events = widget:GetConfigData().history
			return events[#events]
		end
		local function commander(id, team, params)
			live[id] = { def = 7, team = team, progress = 1 }
			for key, value in pairs(params or {}) do live[id][key] = value end
			widget:UnitCreated(id, 7, team)
		end
		commander(8000, 0)
		widget:UnitDestroyed(8000, 7, 0, 4, 7, 1, 10)
		assert(lastCommanderEvent().message == "Atlas's commander was destroyed" and lastCommanderEvent().kind == "commander_died")
		local deathCount = #widget:GetConfigData().history
		widget:UnitDestroyed(8000, 7, 0)
		assert(#widget:GetConfigData().history == deathCount, "duplicate death does not repeat an event")
		live[8000] = nil
		commander(8001, 0)
		widget:UnitDestroyed(8001, 7, 0, nil, nil, nil, -2)
		assert(lastCommanderEvent().kind == "commander_selfd" and lastCommanderEvent().message == "Atlas's commander self-destructed")
		live[8001] = nil
		commander(8002, 0, { selfDTime = 3 })
		widget:UnitDestroyed(8002, 7, 0, 4, 7, 1, 10)
		assert(lastCommanderEvent().kind == "commander_died", "being killed during countdown is a death, not self-destruct")
		live[8002] = nil
		commander(8003, 0, { selfDTime = 3 })
		widget:UnitDestroyed(8003, 7, 0, nil, nil, nil, -4)
		assert(lastCommanderEvent().kind == "commander_selfd", "Lua-triggered self-destruct follows BAR's countdown check")
		live[8003] = nil
		local beforeMuted = #widget:GetConfigData().history
		commander(8004, 0, { unit_evolved = 9000 })
		widget:UnitDestroyed(8004, 7, 0)
		live[8004] = nil
		commander(8005, 0, { muteDestructionNotification = 1 })
		widget:UnitDestroyed(8005, 7, 0)
		live[8005] = nil
		assert(#widget:GetConfigData().history == beforeMuted, "evolution and suppressed removals do not create deaths")
		commander(8006, 0, { resurrected = 1 })
		assert(lastCommanderEvent().message == "Atlas resurrected a commander" and lastCommanderEvent().kind == "commander_resurrected")
		local rezCount = #widget:GetConfigData().history
		widget:UnitFinished(8006); widget:UnitEnteredLos(8006)
		assert(#widget:GetConfigData().history == rezCount, "resurrection is recorded once per commander life")
		commander(8007, 0)
		local rezFrame = frame
		live[8007].resurrected = 1
		frame = frame + 150; widget:GameFrame(frame)
		assert(lastCommanderEvent().kind == "commander_resurrected" and lastCommanderEvent().frame == rezFrame,
			"a delayed resurrection marker retains the observed creation timestamp")
		local commanderSaved = widget:GetConfigData()
		widget = loadWidget(commanderSaved)
		assert(#widget:GetConfigData().history == #commanderSaved.history, "reload seeds existing resurrected commanders silently")
		global, enemyLos = false, false; widget:PlayerChanged()
		commander(8008, 1, { resurrected = 1 })
		widget:UnitDestroyed(8008, 7, 1, nil, nil, nil, -2)
		assert(#widget:GetConfigData().history == 0, "hidden enemy commander events never leak")
		enemyLos = true; widget:UnitEnteredLos(8008)
		assert(lastCommanderEvent().message == "Spotted Beacon's resurrected commander", "first sighting does not claim a new resurrection")
		widget:UnitDestroyed(8008, 7, 1, nil, nil, nil, -2)
		assert(lastCommanderEvent().kind == "commander_selfd", "visible enemy self-destruct uses the explicit cause without private countdown reads")
		live[8008] = nil
		local originalPlayerInfo = env.Spring.GetPlayerInfo
		env.Spring.GetPlayerInfo = function(id)
			local options = id == 0 and { skill = "~36.2", skilluncertainty = "2" }
				or id == 1 and { skill = "40", skilluncertainty = "8" }
				or id == 2 and { skill = "(24.8)" } or {}
			return names[id + 1], true, false, id, id == 0 and 0 or 1, 0, 0, id == 4 and "??" or "US", id == 4 and nil or 3, false, options
		end
		global = true
		widget = loadWidget({ vertical = false, teamBarsEnabled = false })
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		local flagCount, rankCount = 0, 0
		for _, rect in ipairs(iconRects) do
			if rect.texture == "LuaUI/Images/advplayerslist/flags/US.png" then flagCount = flagCount + 1 end
			if rect.texture == ":lc:LuaUI/Images/advplayerslist/ranks/4.png" then rankCount = rankCount + 1 end
		end
		assert(flagCount == 7 and rankCount == 8 and contains("*36") and contains("??") and contains("25"),
			"horizontal defaults use BAR flag/rank assets and OpenSkill privacy, uncertainty and inferred ratings")
		local identityScale
		for _, item in ipairs(texts) do if item.value == "Scouter" then identityScale = item.size / 12 end end
		local iconBounds = shapes[1]
		assert(widget:MousePress(iconBounds[3] - 37 * identityScale, iconBounds[4] - 11 * identityScale, 1)); widget:MouseRelease()
		texts, shapes = {}, {}; widget:DrawScreen()
		local iconToggle
		for _, item in ipairs(texts) do if item.value == "Detail Players" then iconToggle = item end end
		assert(iconToggle, "Adjust UI includes the player icons toggle")
		assert(widget:MousePress(shapes[1][1] + 110 * identityScale, iconToggle.y + 3 * identityScale, 1)); widget:MouseRelease()
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		assert(#iconRects == 0 and not widget:GetConfigData().playerIconsHorizontal, "toggle removes all identity icons and their reserved space")
		assert(shapes[1][3] - shapes[1][1] < iconBounds[3] - iconBounds[1], "disabling identities compacts the player tables")
		widget:SetConfigData({ vertical = true, playerIconsHorizontal = true, playerIconsVertical = false, teamBarsEnabled = false })
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		assert(#iconRects == 0, "vertical defaults remain compact without identity icons")
		for _, item in ipairs(texts) do if item.value == "Detail Players" then iconToggle = item end end
		identityScale = iconToggle.size / 10
		assert(widget:MousePress(shapes[1][1] + 110 * identityScale, iconToggle.y + 3 * identityScale, 1)); widget:MouseRelease()
		assert(widget:GetConfigData().playerIconsVertical and widget:GetConfigData().playerIconsHorizontal, "vertical toggle preserves the horizontal preference")
		widget = loadWidget(widget:GetConfigData())
		texts, shapes, iconRects = {}, {}, {}; widget:DrawScreen()
		assert(#iconRects > 0 and not contains("Detail Players"), "identity preferences survive reload with adjustments closed")
		env.Spring.GetPlayerInfo = originalPlayerInfo
		resourceRects, texts, shapes = {}, {}, {}; widget:DrawScreen()
		assert(#resourceRects == 32, "each fully visible player has metal/energy background and fill bars")
		local metalBackground, metalFill, energyBackground, energyFill = unpack(resourceRects, 1, 4)
		assert(math.abs((metalFill[3] - metalFill[1]) / (metalBackground[3] - metalBackground[1]) - 0.25) < 1e-6
			and math.abs((energyFill[3] - energyFill[1]) / (energyBackground[3] - energyBackground[1]) - 0.75) < 1e-6,
			"current stores fill bars relative to metal and energy capacity")
		assert(metalFill.color[3] == 1 and energyFill.color[3] == 0 and metalFill[2] > energyFill[2],
			"white metal sits above yellow energy like the player panel")
		local resourceTip
		env.WG.tooltip = { ShowTooltip = function(key, message) if key == "scouter_player_resources" then resourceTip = message end end }
		mouseX, mouseY = (metalBackground[1] + metalBackground[3]) / 2, (metalBackground[2] + metalBackground[4]) / 2
		widget:DrawScreen()
		assert(resourceTip and resourceTip:find("Metal: 250 / 1.0k", 1, true) and resourceTip:find("Energy: 1.5k / 2.0k", 1, true),
			"storage hover shows exact compact amounts and capacity")
		env.WG.tooltip = nil
		global = false; widget:PlayerChanged()
		resourceRects, texts, shapes = {}, {}, {}; widget:DrawScreen()
		local fills = 0
		for _, rect in ipairs(resourceRects) do if rect.texture == ":lc:LuaUI/Images/advplayerslist/resbar.png" then fills = fills + 1 end end
		assert(fills == 2, "player mode renders stores only for allied teams and clears privileged enemy stores")


	end)
end)

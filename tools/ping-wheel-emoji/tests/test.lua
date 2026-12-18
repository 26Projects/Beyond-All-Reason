-- Run from the package repository directory: lua tests/test.lua
local mouse, marks, actions, drawn, hidden, typing, rayKind, rayPos, hotkeys, alt, held, missing
local realEmoji
local textures, quads, frame, playerTeams, ignoredPlayers, spectator, projection
local camera, commandsSent, mapLines, cameraRight
local singleFilePath = arg and arg[1]
local cacheFiles, cacheWrites, decompressions = {}, 0, 0
local denyCacheWrites, brokenDecompressor = false, false
local compressedAssets, assetHashes, allowedCacheNames = {}, {}, {}
local cachePath
if singleFilePath then
	local manifest = dofile("dist/standalone-fixtures/manifest.lua")
	local cacheFile = assert(io.open("dist/standalone-fixtures/cache-path.txt", "rb"))
	cachePath = cacheFile:read("*a")
	cacheFile:close()
	for _, item in ipairs(manifest) do
		local packed = assert(io.open("dist/standalone-fixtures/" .. item.name .. ".zlib", "rb"))
		local compressed = packed:read("*a")
		packed:close()
		local file = assert(io.open("package/LuaUI/Images/emoji_wheel/" .. item.name, "rb"))
		local data = file:read("*a")
		file:close()
		compressedAssets[compressed], assetHashes[data], allowedCacheNames[item.name] = data, item.sha512, true
	end
end

local function loadSingleFile()
	local isolatedIo = {
		open = function(path, mode)
			assert(
				path:sub(1, #cachePath) == cachePath,
				"Single-file widget attempted access outside its permitted cache"
			)
			assert(allowedCacheNames[path:sub(#cachePath + 1)], "Unexpected cached filename")
			if mode == "rb" then
				local data = cacheFiles[path]
				if not data then
					return nil
				end
				return {
					read = function()
						return data
					end,
					close = function()
						return true
					end,
				}
			end
			assert(mode == "wb")
			if denyCacheWrites then
				return nil, "simulated read-only cache"
			end
			return {
				write = function(self, data)
					cacheWrites = cacheWrites + 1
					cacheFiles[path] = data
					return self
				end,
				close = function()
					return true
				end,
			}
		end,
	}
	local chunk = assert(loadfile(singleFilePath))
	setfenv(chunk, setmetatable({ io = isolatedIo }, { __index = _G }))
	chunk()
end
local function noop() end
local function reset()
	mouse, marks, actions, drawn = { 500, 400, false, false, false, false }, {}, {}, {}
	hidden, typing, missing = false, false, false
	textures, quads, frame, commandsSent, mapLines = {}, {}, 0, {}, {}
	cameraRight = { 1, 0, 0 }
	playerTeams, ignoredPlayers, spectator = { [1] = 1, [2] = 1, [3] = 2, [4] = false }, {}, false
	projection = { 500, 300, 0.5 }
	camera = { 100, 1820, 200 }
	rayKind, rayPos, hotkeys, alt, held = "ground", { 100, 20, 200 }, {}, true, true
	widget, WG, Game, GL =
		{}, { chat = {
			isInputActive = function()
				return typing
			end,
		} }, { mapSizeX = 1000, mapSizeZ = 1000 }, { TRIANGLE_STRIP = 5, LINES = 1 }
	gl = {
		Color = noop,
		Texture = function(path)
			if path then
				if singleFilePath and path:sub(1, #cachePath + 3) == ":n:" .. cachePath then
					path = ":n:LuaUI/Images/emoji_wheel/" .. path:sub(#cachePath + 4)
				end
				textures[#textures + 1] = path
			end
		end,
		TexRect = function(...)
			quads[#quads + 1] = { ... }
		end,
		Vertex = noop,
		Rect = noop,
		Text = function(text)
			drawn[#drawn + 1] = text
		end,
		BeginEnd = function(_, func, ...)
			func(...)
		end,
	}
	Spring = {
		GetViewGeometry = function()
			return 1000, 800
		end,
		GetMouseState = function()
			return unpack(mouse)
		end,
		GetModKeyState = function()
			return alt
		end,
		GetKeyState = function()
			return held
		end,
		IsGUIHidden = function()
			return hidden
		end,
		TraceScreenRay = function()
			return rayKind, rayPos
		end,
		GetActionHotKeys = function(name)
			return hotkeys[name] or {}
		end,
		GetTeamColor = function()
			return 0.3, 0.6, 0.9
		end,
		SendCommands = function(command)
			commandsSent[#commandsSent + 1] = command
		end,
		GetGameFrame = function()
			return frame
		end,
		GetMyTeamID = function()
			return 1
		end,
		GetPlayerInfo = function(id)
			return "Player " .. id, true, playerTeams[id] == false, playerTeams[id] or 0
		end,
		GetSpectatingState = function()
			return spectator
		end,
		AreTeamsAllied = function(a, b)
			return a == b
		end,
		WorldToScreenCoords = function()
			return unpack(projection)
		end,
		GetCameraVectors = function()
			return { right = cameraRight }
		end,
		GetGroundHeight = function()
			return 3
		end,
		MarkerAddLine = function(...)
			mapLines[#mapLines + 1] = { ... }
		end,
		GetCameraPosition = function()
			return unpack(camera)
		end,
		MarkerAddPoint = function(x, y, z, text, localOnly)
			marks[#marks + 1] = { x, y, z, text, localOnly }
			widget:MapDrawCmd(1, "point", x, y, z, text)
		end,
		Echo = noop,
	}
	WG.ignoreList = {
		isPlayerIgnored = function(id)
			return ignoredPlayers[id]
		end,
	}
	VFS = {
		FileExists = function()
			return not missing
		end,
		Include = function(path)
			if
				path == "LuaUI/Include/emoji_wheel_catalog.lua"
				or path == "LuaUI/Include/emoji_wheel_pings.lua"
				or path == "LuaUI/Include/emoji_wheel_traces.lua"
			then
				return dofile("package/" .. path)
			end
			return realEmoji
		end,
	}
	if singleFilePath then
		VFS.ZlibDecompress = function(data)
			if brokenDecompressor then
				error("simulated corrupt compressed asset")
			end
			decompressions = decompressions + 1
			return assert(compressedAssets[data], "Base64 decoder produced an unexpected zlib stream")
		end
		VFS.CalculateHash = function(data, kind)
			assert(kind == 1)
			return assetHashes[data] or "corrupt"
		end
		Spring.CreateDir = function(path)
			assert(path == cachePath)
			return true
		end
	end
	widgetHandler = {
		RemoveWidget = function()
			widget.removed = true
		end,
		actionHandler = {
			AddAction = function(_, _, name, func)
				actions[name] = func
			end,
			RemoveAction = function(_, _, name)
				actions[name] = nil
			end,
		},
	}
	-- Use the standalone helper shipped in the package.
	realEmoji = dofile("package/LuaUI/Include/emoji_wheel_images.lua")
	if singleFilePath then
		loadSingleFile()
	else
		dofile("package/LuaUI/Widgets/gui_emoji_wheel.lua")
	end
	widget:Initialize()
end
local function advance(seconds)
	for i = 1, math.ceil(seconds * 30) do
		widget:Update(1 / 30)
	end
end
local function openAt(page)
	assert(widget:KeyPress(101, { alt = true }, false))
	for i = 2, page or 1 do
		assert(widget:MouseWheel(false))
	end
end
local function clickSlot(slot, button)
	button = button or 1
	local angle = (slot - 1) * math.pi / 4
	local x, y = 500 + math.sin(angle) * 110, 400 + math.cos(angle) * 110
	assert(widget:MousePress(x, y, button))
	widget:MouseRelease(x, y, button)
end
local function plain(text)
	return (text:gsub("\255...", ""))
end
local passed = 0
local function test(name, fn)
	if
		singleFilePath
		and (name:find("additional non%-Unicode BAR icons") or name:find("missing packaged image helper", 1, true))
	then
		print("SKIP " .. name .. " (multi-file source-only behavior)")
		return
	end
	reset()
	fn()
	passed = passed + 1
	print("PASS " .. name)
end

test("curated catalog exactly matches all 36 requested emojis, with BAR art appended", function()
	local catalog = dofile("package/LuaUI/Include/emoji_wheel_catalog.lua")
	local expected = {
		"skull",
		"moai",
		"clown",
		"sob",
		"joy",
		"triumph",
		"hot_face",
		"billed_cap",
		"fire",
		"100",
		"eyes",
		"pray",
		"shushing",
		"exploding_head",
		"cool",
		"smirk",
		"flushed",
		"rofl",
		"raised_eyebrow",
		"thinking",
		"neutral_face",
		"grimacing",
		"dizzy_face",
		"poop",
		"peeking_face",
		"smiling_devil",
		"zany_face",
		"eye",
		"sweat_smile",
		"fist",
		"goat",
		"wastebasket",
		"gg",
		"popcorn",
		"pensive",
		"gorilla",
	}
	assert(#catalog.emojis == 39 and #catalog.bar == 9)
	assert(catalog.emojis[37].alias == "racing_car")
	assert(catalog.emojis[38].alias == "bone" and catalog.emojis[39].alias == "angry")
	assert(catalog.bar[9].alias == "bar_grunt")
	local seen = {}
	for i, alias in ipairs(expected) do
		local item = catalog.emojis[i]
		assert(item.alias == alias, "wrong image-list order at " .. i)
		assert(item.text:byte() >= 0xE0 and item.codepoint, "emoji needs a Unicode label")
		assert(not seen[item.text])
		seen[item.text] = true
	end
	assert(catalog.bar[1].alias == "golden_cow" and catalog.bar[4].alias == "golden_commander")
end)
test("all eight eight-slot pages draw and send 16 original pings plus 48 images in order", function()
	local pings = dofile("package/LuaUI/Include/emoji_wheel_pings.lua")
	local catalog = dofile("package/LuaUI/Include/emoji_wheel_catalog.lua")
	local expected = {}
	for _, list in ipairs({ pings.commands, pings.messages }) do
		for _, item in ipairs(list) do
			expected[#expected + 1] = item.name
		end
	end
	for _, list in ipairs({ catalog.emojis, catalog.bar }) do
		for _, item in ipairs(list) do
			expected[#expected + 1] = item.caption and (item.text .. " " .. item.caption) or item.text
		end
	end
	for p = 1, 8 do
		for slot = 1, math.min(8, #expected - (p - 1) * 8) do
			openAt(p)
			widget:DrawScreen()
			clickSlot(slot)
			local index = (p - 1) * 8 + slot
			assert(plain(marks[index][4]) == expected[index], "incorrect page or slot " .. index)
			advance(3)
		end
	end
	assert(#marks == 64)
end)
test("original command and message labels are preserved", function()
	local pings = dofile("package/LuaUI/Include/emoji_wheel_pings.lua")
	assert(#pings.commands == 8 and #pings.messages == 8)
	assert(pings.commands[1].name:find("Attack") and pings.commands[8].name == "Air")
	assert(pings.messages[1].name == "D-gun!" and pings.messages[7].name == "Getting pushed")
	assert(pings.messages[8].name:find("Nuking here"))
	openAt(1)
	widget:DrawScreen()
	assert(textures[1] == ":n:LuaUI/Images/emoji_wheel/ping_ring.dds", "original ring artwork should be used")
	assert(#quads == 1, "ping pages should use labels, not emoji slots")
end)
test("Alt+F plus left mouse opens commands and scrolls through messages to emojis before release", function()
	assert(widget:KeyPress(102, { alt = true }, false))
	assert(widget:MousePress(500, 400, 1))
	assert(widget:MouseWheel(false))
	assert(widget:MouseWheel(false))
	widget:MouseRelease(500, 510, 1)
	assert(marks[1][4] == "\240\159\146\128")
	widget:KeyRelease(102)
	assert(not widget:IsAbove())
end)
test("Alt+F plus right mouse preserves the original message wheel", function()
	assert(widget:KeyPress(102, { alt = true }, false))
	assert(widget:MousePress(500, 400, 3))
	widget:MouseRelease(500, 510, 3)
	assert(plain(marks[1][4]) == "D-gun!")
	widget:KeyRelease(102)
end)
test("mouse 4 and 5 open original wheels and Alt preserves build spacing", function()
	alt = false
	assert(widget:MousePress(500, 400, 4))
	widget:MouseRelease(500, 510, 4)
	assert(plain(marks[1][4]):find("Attack"))
	advance(3)
	assert(widget:MousePress(500, 400, 5))
	widget:MouseRelease(500, 510, 5)
	assert(plain(marks[2][4]) == "D-gun!")
	alt = true
	assert(widget:MousePress(500, 400, 4))
	assert(widget:MousePress(500, 400, 5))
	assert(commandsSent[1] == "buildspacing inc" and commandsSent[2] == "buildspacing dec")
end)
test("original pings keep colors and use native labels instead of image replacement", function()
	openAt(1)
	clickSlot(1)
	assert(marks[1][4]:byte() == 255 and marks[1][4]:sub(2, 4) == string.char(255, 127, 76))
	widget:DrawScreen()
	assert(#quads == 0, "normal ping labels should stay native")
end)
test("scroll and Tab wrap between original wheels and the final BAR page", function()
	openAt(1)
	widget:MouseWheel(true)
	clickSlot(1)
	assert(marks[1][4] == "Golden Fusion")
	advance(3)
	openAt(8)
	widget:KeyPress(9, {}, false)
	clickSlot(1)
	assert(plain(marks[2][4]):find("Attack"))
	advance(3)
	openAt(3)
	widget:KeyPress(9, { shift = true }, false)
	clickSlot(1)
	assert(plain(marks[3][4]) == "D-gun!")
end)
test("map target remains where the wheel opened while selecting another page", function()
	openAt(3)
	rayPos = { 900, 0, 900 }
	clickSlot(1)
	assert(marks[1][1] == 100 and marks[1][2] == 20 and marks[1][3] == 200 and marks[1][5] == false)
	assert(marks[1][4] == "\240\159\146\128")
end)
test("center, outside, right-click, Escape and held-key release cancel", function()
	openAt(3)
	assert(widget:MousePress(500, 400, 1))
	widget:MouseRelease(500, 400, 1)
	openAt(3)
	assert(widget:MousePress(900, 400, 1))
	widget:MouseRelease(900, 400, 1)
	openAt(3)
	assert(widget:MousePress(500, 510, 3))
	widget:MouseRelease(500, 510, 3)
	openAt(3)
	assert(widget:KeyPress(27, {}, false))
	openAt(3)
	widget:KeyRelease(101)
	assert(not widget:IsAbove() and #marks == 0)
end)
test("cooldown expires in real time while the game is paused", function()
	openAt(3)
	clickSlot(1)
	openAt(3)
	clickSlot(1)
	assert(#marks == 1)
	advance(3)
	openAt(3)
	clickSlot(1)
	assert(#marks == 2)
end)
test("sky, out-of-map positions, chat, hidden UI, focus loss and resize block or cancel", function()
	rayKind = "sky"
	assert(not widget:KeyPress(101, { alt = true }, false))
	rayKind, rayPos = "ground", { -1, 0, 200 }
	assert(not widget:KeyPress(101, { alt = true }, false))
	rayPos, typing = { 100, 20, 200 }, true
	assert(not widget:KeyPress(102, { alt = true }, false))
	typing = false
	openAt(3)
	hidden = true
	widget:Update(0)
	assert(not widget:IsAbove())
	hidden = false
	openAt(3)
	mouse[6] = true
	widget:Update(0)
	assert(not widget:IsAbove())
	mouse[6] = false
	openAt(3)
	alt = false
	widget:Update(0)
	assert(not widget:IsAbove())
	alt = true
	openAt(3)
	widget:ViewResize()
	assert(not widget:IsAbove())
end)
test("custom bindings replace defaults and unregister cleanly", function()
	hotkeys.emoji_wheel = { "Ctrl+Q" }
	hotkeys.ping_wheel_on = { "Ctrl+F" }
	assert(not widget:KeyPress(101, { alt = true }, false))
	assert(not widget:KeyPress(102, { alt = true }, false))
	assert(actions.emoji_wheel(nil, nil, nil, nil, false, false))
	actions.emoji_wheel(nil, nil, nil, nil, false, true)
	assert(not widget:IsAbove())
	assert(actions.ping_wheel_on(nil, nil, nil, nil, false, false))
	assert(widget:MousePress(500, 400, 3))
	widget:MouseRelease(500, 510, 3)
	assert(plain(marks[1][4]) == "D-gun!")
	actions.ping_wheel_on(nil, nil, nil, nil, false, true)
	assert(not widget:IsAbove())
	widget:Shutdown()
	assert(actions.emoji_wheel == nil and actions.ping_wheel_on == nil)
end)
test("all 48 artwork assets exist as valid PNG or DDS files", function()
	local catalog = dofile("package/LuaUI/Include/emoji_wheel_catalog.lua")
	for _, group in ipairs({ catalog.emojis, catalog.bar }) do
		for _, item in ipairs(group) do
			local path = item.texture and ("package/" .. item.texture:sub(4))
				or ("package/LuaUI/Images/emoji_wheel/" .. item.alias .. ".png")
			local file = assert(io.open(path, "rb"))
			local signature = file:read(8)
			file:close()
			assert(
				signature == "\137PNG\13\10\26\10" or signature:sub(1, 4) == "DDS ",
				item.alias .. " is not a PNG or DDS"
			)
		end
	end
end)
test("map artwork follows camera projection while the wheel is closed", function()
	openAt(3)
	clickSlot(1)
	widget:DrawScreen()
	assert(#quads == 1 and textures[1] == ":n:LuaUI/Images/emoji_wheel/skull.png")
	assert(quads[1][1] == 484 and quads[1][2] == 300 and quads[1][3] == 516 and quads[1][4] == 332)
	projection = { 250, 200, 0.5 }
	quads = {}
	widget:DrawScreen()
	assert(quads[1][1] == 234)
end)
test("gold awards match emoji size, aspect ratio and zoom settings", function()
	local labels = { "\240\159\146\128", "Golden Cow", "Golden Fusion", "Golden Bull", "Golden Commander" }
	local aspects = { 1, 250 / 211, 218 / 260, 266 / 197, 186 / 283 }
	for _, label in ipairs(labels) do
		assert(widget:MapDrawCmd(2, "point", 100, 20, 200, label))
	end
	local function check(expected)
		quads = {}
		widget:DrawScreen()
		assert(#quads == 5)
		for i, quad in ipairs(quads) do
			local width, height = quad[3] - quad[1], quad[4] - quad[2]
			assert(math.abs(math.max(width, height) - expected) < 0.0001)
			assert(math.abs(width / height - aspects[i]) < 0.0001)
		end
	end
	check(32)
	camera[2] = 3620
	check(16)
	widget:TextCommand("emojiwheel size 72")
	widget:TextCommand("emojiwheel shrink 0")
	check(64)
	widget:TextCommand("emojiwheel shrink 2")
	check(16)
	widget:TextCommand("emojiwheel minimum 12")
	camera[2] = 20020
	check(12)
end)
test("racing car precedes custom BAR artwork and unit portraits follow awards", function()
	openAt(7)
	widget:DrawScreen()
	assert(#quads == 8)
	assert(textures[5] == ":n:LuaUI/Images/emoji_wheel/racing_car.png")
	assert(textures[8] == ":n:LuaUI/Images/emoji_wheel/golden_cow.png")
	local cow = quads[8]
	assert(cow[5] == 45 / 325 and cow[6] == 261 / 325 and cow[7] == 295 / 325 and cow[8] == 50 / 325)
	widget:KeyRelease(101)
	textures, quads = {}, {}
	openAt(8)
	widget:DrawScreen()
	assert(#quads == 8)
	local expected = {
		"golden_fusion.png",
		"golden_bull.png",
		"golden_commander.png",
		"bar_solar.dds",
		"bar_wind.dds",
		"bar_afus.dds",
		"bar_blitz.dds",
		"bar_grunt.dds",
	}
	for i, file in ipairs(expected) do
		assert(textures[i] == ":n:LuaUI/Images/emoji_wheel/" .. file)
	end
end)
test("additional non-Unicode BAR icons can be appended without changing emoji pages", function()
	local include = VFS.Include
	VFS.Include = function(path)
		local data = include(path)
		if path == "LuaUI/Include/emoji_wheel_catalog.lua" then
			data.bar[#data.bar + 1] =
				{ alias = "bar_future", text = "BAR Future", texture = ":n:LuaUI/Images/emoji_wheel/golden_cow.png" }
		end
		return data
	end
	widget:Initialize()
	openAt(9)
	clickSlot(1)
	assert(marks[1][4] == "BAR Future")
	advance(3)
	openAt(9)
	clickSlot(2)
	assert(#marks == 1, "empty slots must not send")
	advance(3)
	openAt(3)
	clickSlot(1)
	assert(marks[2][4] == "\240\159\146\128")
end)
test("erase, clear and eraser lifetime remove map images and pause preserves them", function()
	assert(widget:MapDrawCmd(2, "point", 100, 20, 200, "\240\159\164\161"))
	assert(widget:MapDrawCmd(2, "point", 900, 20, 900, "\240\159\164\161"))
	widget:MapDrawCmd(1, "erase", 110, 0, 210, 100)
	widget:DrawScreen()
	assert(#quads == 1)
	quads = {}
	widget:ClearMapMarks()
	widget:DrawScreen()
	assert(#quads == 0)
	WG.autoeraser = {
		getEraseTime = function()
			return 10
		end,
	}
	widget:MapDrawCmd(2, "point", 100, 20, 200, "\240\159\164\161")
	widget:Update(100)
	widget:DrawScreen()
	assert(#quads == 1)
	quads = {}
	frame = 300
	widget:Update(0)
	widget:DrawScreen()
	assert(#quads == 0)
end)
test("visibility, ignored players, hidden UI and behind-camera projection are respected", function()
	ignoredPlayers[2] = true
	for _, id in ipairs({ 2, 3, 4 }) do
		widget:MapDrawCmd(id, "point", 100, 20, 200, "\240\159\164\161")
	end
	widget:DrawScreen()
	assert(#quads == 0)
	ignoredPlayers[2] = false
	widget:MapDrawCmd(2, "point", 100, 20, 200, "\240\159\164\161")
	hidden = true
	widget:DrawScreen()
	assert(#quads == 0)
	hidden = false
	projection[3] = 1.5
	widget:DrawScreen()
	assert(#quads == 0)
	projection[3] = 0.5
	WG.clearmapmarks = { continuous = true }
	widget:DrawScreen()
	assert(#quads == 0)
end)
test("settings persist, validate values, support sliders, reset and both entry points", function()
	widget:SetConfigData({ size = 48, shrink = 1.5, minimum = 10 })
	local saved = widget:GetConfigData()
	widget:TextCommand("emojiwheel reset")
	widget:SetConfigData(saved)
	assert(widget:GetConfigData().size == 48 and widget:GetConfigData().shrink == 1.5)
	widget:SetConfigData({ size = 999, shrink = -5, minimum = "bad" })
	assert(
		widget:GetConfigData().size == 96
			and widget:GetConfigData().shrink == 0
			and widget:GetConfigData().minimum == 10
	)
	widget:SetConfigData({ size = 0 / 0, shrink = math.huge })
	assert(widget:GetConfigData().size == 96)
	assert(widget:TextCommand("emojiwheel"))
	widget:DrawScreen()
	assert(#quads == 3)
	widget:MousePress(450, 519, 1)
	widget:MouseMove(702)
	widget:MouseRelease(702, 519, 1)
	assert(widget:GetConfigData().size == 96)
	widget:MousePress(450, 464, 1)
	widget:MouseRelease(450, 464, 1)
	assert(widget:GetConfigData().shrink == 0)
	widget:MousePress(320, 225, 1)
	widget:MouseRelease(320, 225, 1)
	assert(widget:GetConfigData().size == 36)
	widget:KeyPress(27, {}, false)
	assert(not widget:IsAbove())
	openAt(3)
	widget:KeyPress(115, {}, false)
	quads = {}
	widget:DrawScreen()
	assert(#quads == 3)
	widget:KeyPress(27, {}, false)
	assert(not widget:IsAbove())
end)
test("missing packaged image helper removes the widget cleanly", function()
	widget:Shutdown()
	missing = true
	widget:Initialize()
	assert(widget.removed)
end)

test("racing car and all five BAR units create matching image map markers", function()
	local labels =
		{ "\240\159\143\142\239\184\143", "BAR Solar Panel", "BAR Wind Turbine", "BAR AFUS", "BAR Blitz", "BAR Grunt" }
	for _, label in ipairs(labels) do
		assert(widget:MapDrawCmd(2, "point", 100, 20, 200, label))
	end
	widget:DrawScreen()
	assert(#quads == 6)
	assert(textures[1] == ":n:LuaUI/Images/emoji_wheel/racing_car.png")
	assert(textures[6] == ":n:LuaUI/Images/emoji_wheel/bar_grunt.dds")
end)

test("Ptaq's Ferrari caption appears in the wheel, transmitted marker and map artwork", function()
	openAt(7)
	mouse[1], mouse[2] = 500, 290
	widget:DrawScreen()
	local found = false
	for _, text in ipairs(drawn) do
		if text == "Ptaq's Ferrari" then
			found = true
		end
	end
	assert(found, "wheel must show the requested caption")
	clickSlot(5)
	assert(marks[1][4] == "\240\159\143\142\239\184\143 Ptaq's Ferrari")
	drawn, quads = {}, {}
	widget:DrawScreen()
	assert(#quads == 1)
	assert(drawn[1] == "Ptaq's Ferrari", "map image must have its caption")
	widget:ClearMapMarks()
	assert(widget:MapDrawCmd(2, "point", 100, 20, 200, "\240\159\143\142\239\184\143"))
end)

test("all nine BAR icons have bounded finite traced outlines", function()
	local traces = dofile("package/LuaUI/Include/emoji_wheel_traces.lua")
	local catalog = dofile("package/LuaUI/Include/emoji_wheel_catalog.lua")
	for _, item in ipairs(catalog.bar) do
		local strokes = assert(traces[item.alias])
		assert(#strokes >= 8 and #strokes <= 72)
		for _, stroke in ipairs(strokes) do
			assert(#stroke == 4)
			for _, value in ipairs(stroke) do
				assert(value == value and math.abs(value) <= 0.5)
			end
		end
	end
end)
test("custom icons transmit native map lines at a limited rate, independent of recipient widgets", function()
	openAt(7)
	clickSlot(8)
	assert(marks[1][4] == "Golden Cow")
	widget:Update(1)
	assert(#mapLines > 0 and #mapLines <= 4)
	advance(3)
	assert(#mapLines >= 8 and #mapLines <= 72)
	for _, line in ipairs(mapLines) do
		assert(line[7] == false, "strokes must be shared rather than local-only")
		assert(line[2] == 3 and line[5] == 3)
		for _, offset in ipairs({ 1, 4 }) do
			assert(line[offset] >= 0 and line[offset] <= Game.mapSizeX)
			assert(line[offset + 2] >= 0 and line[offset + 2] <= Game.mapSizeZ)
			assert(
				(line[offset] - 100) ^ 2 + (line[offset + 2] - 200) ^ 2 <= 100 ^ 2,
				"one erase must cover the entire icon"
			)
		end
	end
end)
test("native drawing projection follows camera heading and stays inside map bounds", function()
	cameraRight = { 0, 0, 1 }
	rayPos = { 1, 0, 1 }
	widget:TextCommand("emojiwheel size 96")
	openAt(8)
	clickSlot(8)
	advance(3)
	assert(#mapLines >= 8)
	for _, line in ipairs(mapLines) do
		for _, offset in ipairs({ 1, 4 }) do
			assert(line[offset] >= 0 and line[offset + 2] >= 0)
		end
	end
end)
test("clearing or erasing interrupts queued drawings, and received labels never duplicate them", function()
	openAt(7)
	clickSlot(8)
	widget:ClearMapMarks()
	advance(3)
	assert(#mapLines == 0)
	openAt(7)
	clickSlot(8)
	widget:MapDrawCmd(1, "erase", 100, 0, 200, 100)
	advance(3)
	assert(#mapLines == 0)
	assert(widget:MapDrawCmd(2, "point", 100, 0, 200, "Golden Cow"))
	advance(3)
	assert(#mapLines == 0)
end)
test("shared drawing toggle persists, works from settings, and leaves ordinary emojis unchanged", function()
	widget:TextCommand("emojiwheel drawings off")
	assert(widget:GetConfigData().drawings == false)
	openAt(7)
	clickSlot(8)
	advance(3)
	assert(#mapLines == 0)
	widget:SetConfigData({ drawings = true })
	assert(widget:GetConfigData().drawings)
	widget:TextCommand("emojiwheel")
	widget:MousePress(620, 580, 1)
	widget:MouseRelease(620, 580, 1)
	assert(not widget:GetConfigData().drawings)
	widget:KeyPress(27, {}, false)
	widget:SetConfigData({ drawings = true })
	openAt(7)
	clickSlot(6)
	advance(3)
	assert(marks[2][4] == "\240\159\166\180" and #mapLines == 0)
	openAt(7)
	clickSlot(7)
	assert(marks[3][4] == "\240\159\152\160")
end)

if singleFilePath then
	test("single-file release contains every image byte and does not rewrite a valid cache", function()
		local count = 0
		for path, data in pairs(cacheFiles) do
			count = count + 1
			assert(path:sub(1, #cachePath) == cachePath and assetHashes[data])
		end
		assert(count == 49)
		local oldWrites, oldDecompressions = cacheWrites, decompressions
		widget:Shutdown()
		widget:Initialize()
		assert(cacheWrites == oldWrites and decompressions == oldDecompressions)
	end)
	test("single-file release repairs a same-length corrupted cached image", function()
		local path, data = next(cacheFiles)
		cacheFiles[path] = string.char((data:byte(1) + 1) % 256) .. data:sub(2)
		local oldWrites = cacheWrites
		widget:Shutdown()
		widget:Initialize()
		assert(cacheWrites == oldWrites + 1 and cacheFiles[path] == data)
	end)
	test("single-file cache and decompression failures remove the widget cleanly", function()
		widget:Shutdown()
		cacheFiles = {}
		denyCacheWrites = true
		widget:Initialize()
		assert(widget.removed)
		denyCacheWrites = false
		widget.removed = false
		brokenDecompressor = true
		widget:Initialize()
		assert(widget.removed)
		brokenDecompressor = false
	end)
	test("single-file delivery includes licenses and has no external Lua includes", function()
		local file = assert(io.open(singleFilePath, "rb"))
		local text = file:read("*a")
		file:close()
		assert(text:find("CC%-BY%-SA%-4%.0") and text:find("GNU GENERAL PUBLIC LICENSE", 1, true))
		assert(text:find("icexuick", 1, true) and not text:find("VFS.Include(", 1, true))
	end)
end
print(passed .. " ping and emoji wheel tests passed")

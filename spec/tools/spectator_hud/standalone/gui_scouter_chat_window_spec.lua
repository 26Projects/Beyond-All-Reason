local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter Chat window", function()
	it("routes Return, typed text, and Escape to the bundled editor while Scouter is active", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local chat = {}
		local typed, owners, starts = "", 0, 0
		local env = setmetatable({
			widget = chat,
			S = { phase = "active", children = { chat = chat } },
			state = {
				insertInputTextAtCursor = function(text) typed = typed .. text end,
			},
			Spring = {
				IsGUIHidden = function() return false end,
				GetModKeyState = function() return false, false, false, false end,
				SDLStartTextInput = function() starts = starts + 1 end,
			},
			handleTextInput = true,
			mySpec = true,
			ensureInputHistoryDraft = function() end,
		}, { __index = _G })
		chat._handler = { OwnText = function() owners = owners + 1; return true end }
		env.cancelChatInput = function() env.showTextInput = false end
		local function run(code)
			local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
			chunk()
		end
		run(assert(source:match("(function widget:TextInput%(char%).-)function widget:cycleInputMode")))
		run("local widget = widget\n" .. assert(source:match(
			"(function widget:KeyRelease%(key, mods, label, unicode, scanCode%).-)function widget:MousePress%(x, y, button%)"
		)))
		env.widget = {}
		run(assert(source:match('(for _, name in ipairs%(%{ "KeyPress", "KeyRelease", "TextInput" %}%).-)function widget:MapDrawCmd')))
		assert.is_true(env.widget:KeyPress(13))
		assert.equals(1, owners)
		assert.equals(1, starts)
		assert.equals("s:", env.inputMode)
		assert.is_true(env.widget:TextInput("draft"))
		assert.equals("draft", typed)
		assert.is_true(env.widget:KeyPress(27))
		assert.is_false(env.showTextInput)

		env.S.phase = "idle"
		assert.is_false(env.widget:KeyPress(13))
		assert.is_false(env.widget:TextInput("ignored"))
		assert.equals("draft", typed)
	end)
	it("restores team-chat colors relative to the viewed alliance without changing other channels", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local green, peach, white, yellow = "\255\001\255\001", "\255\255\178\114", "\255\255\255\255", "\255\255\255\001"
		local viewedAlly = 0
		local env = setmetatable({ state = {}, teamChatColor = function(ally)
			return ally == viewedAlly and green or peach
		end }, { __index = _G })
		local code = assert(source:match("(function state.scouterMessageText%(item%).-)function state.scouterLayout"))
		setfenv(assert(loadstring(code)), env)()
		local text = env.state.scouterMessageText
		assert.equals(green .. "team message", text({ teamChatAllyTeamID = 0, text = "team message" }))
		assert.equals(peach .. "other alliance", text({ teamChatAllyTeamID = 1, text = "other alliance" }))
		viewedAlly = 1
		assert.equals(peach .. "team message", text({ teamChatAllyTeamID = 0, text = "team message" }))
		assert.equals(green .. "wrapped continuation", text({ teamChatAllyTeamID = 1, text = "wrapped continuation" }))
		assert.equals(white .. "all chat", text({ text = white .. "all chat" }))
		assert.equals(yellow .. "spectators", text({ text = yellow .. "spectators" }))
		assert.equals("uncolored", text({ text = "uncolored" }))
	end)
end)

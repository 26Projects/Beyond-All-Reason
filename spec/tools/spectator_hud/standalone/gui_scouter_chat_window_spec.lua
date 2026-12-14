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
end)

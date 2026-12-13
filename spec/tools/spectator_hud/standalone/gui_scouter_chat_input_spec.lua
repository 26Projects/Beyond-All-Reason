local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

describe("Scouter chat input", function()
	it("draws input, autocomplete and clickable emoji without registering blur", function()
		local file = assert(io.open(path, "rb"))
		local source = file:read("*a")
		file:close()
		local picker = assert(source:match("(function state%.closeEmojiPicker.-)function state%.getEmojiAliasDeleteLength"))
		local input = assert(source:match("(drawChatInput = function%(%).-)%s+function widget:FontsChanged"))
		local function noop() end
		local text, blurCalls, textures = {}, 0, 0
		local function blur()
			blurCalls = blurCalls + 1
		end
		local font = {
			Begin = noop, End = noop, SetTextColor = noop, SetOutlineColor = noop,
			GetTextWidth = function(_, value) return #value / 2 end,
			Print = function(_, value) text[value] = true end,
		}
		local env = setmetatable({
			state = {
				scouterWindow = { opacity = 0.7, fontSize = 12, scale = 1 },
				emojiPickerOpen = true, autocompleteDisplayPrefix = "al", autocompleteInfoText = "Player suggestion",
				getInputTextWidth = function(value, size) return #value * size / 2 end,
			},
			WG = { guishader = { InsertRect = blur, RemoveRect = blur, InsertDlist = blur, RemoveDlist = blur } },
			S = { minimapPopupOffset = function() return 0, 0 end },
			ChatEmoji = {
				GetTexcoordInset = function() return 0 end,
				GetImagePath = function(alias) return alias .. ".png" end,
				DrawRichText = function(_, value) text[value] = true end,
			},
			gl = {
				Rect = noop, Scissor = noop, Texture = noop,
				TexRect = function() textures = textures + 1 end,
			},
			glColor = noop, glDeleteList = noop,
			glCreateList = function(draw) draw(); return 1 end,
			utf8 = { sub = string.sub }, floor = math.floor, mathFloor = math.floor,
			mathMin = math.min, ssub = string.sub,
			math_isInRect = function(x, y, left, bottom, right, top)
				return x >= left and x <= right and y >= bottom and y <= top
			end,
			activationArea = { 100, 300, 600, 500 },
			vsx = 1000, vsy = 800, lineHeight = 16, font = font,
			showTextInput = true, inputText = "al", inputMode = "",
			i18nStrings = { everyone = "Everyone" },
			emojiAutocompleteAliases = { "wave" },
			autocompleteText = "pha", autocompleteWords = { "alpha", "alpine" },
			allowMultiAutocompleteMax = 5,
			__spectator_chat_inputTextPosition = 2,
			__spectator_chat_elementPadding = 4, __spectator_chat_elementMargin = 5,
			__spectator_chat_elementCorner = 4, __spectator_chat_RectRound = noop, __spectator_chat_UiElement = noop,
		}, { __index = _G })
		local code = picker .. "\n" .. input
		local chunk = loadstring and setfenv(assert(loadstring(code)), env) or assert(load(code, path, "t", env))
		chunk()
		env.drawChatInput()
		assert.is_true(text.al and text.pha and text.pine and text["Player suggestion"])
		assert.equals(1, textures)
		local state = env.state
		local x = state.emojiPickerRect[1] + state.emojiPickerPadding + 1
		local y = state.emojiPickerRect[4] - state.emojiPickerPadding - 1
		assert.equals(1, state.getEmojiPickerHoverRect(x, y))
		state.closeEmojiPicker()
		assert.is_nil(state.getEmojiPickerHoverRect(x, y))
		assert.equals(0, blurCalls)
	end)
end)

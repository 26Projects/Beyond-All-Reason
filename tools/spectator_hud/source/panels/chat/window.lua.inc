function S.restoreStockChatDisplay(display)
	local chat = WG.chat
	if not (display and chat and chat.setHide) then return false end
	chat.setHide(display.hidden)
	if display.inputHistory ~= nil and chat.setChatInputHistory then chat.setChatInputHistory(display.inputHistory) end
	return true
end

S.privateGlobals.chat = { "__spectator_chat_RectRound", "__spectator_chat_UiElement", "__spectator_chat_UiScroller", "__spectator_chat_UiSelectHighlight", "__spectator_chat_addedOptionsList", "__spectator_chat_autocomplete", "__spectator_chat_charSize", "__spectator_chat_chobbyInterface", "__spectator_chat_consoleActivationArea", "__spectator_chat_consoleLineMaxWidth", "__spectator_chat_consolePosY", "__spectator_chat_elementCorner", "__spectator_chat_elementMargin", "__spectator_chat_elementPadding", "__spectator_chat_font2", "__spectator_chat_font3", "__spectator_chat_hovering", "__spectator_chat_inputHistoryCurrent", "__spectator_chat_inputTextInsertActive", "__spectator_chat_inputTextPosition", "__spectator_chat_lastLineUnitShare", "__spectator_chat_lastMapmarkCoords", "__spectator_chat_lastUnitShare", "__spectator_chat_lineMaxWidth", "__spectator_chat_maxTimeWidth", "__spectator_chat_myAllyTeamID", "__spectator_chat_myTeamID", "__spectator_chat_textCursorRect", "__spectator_chat_textInputDlist", "__spectator_chat_topbarArea", "__spectator_chat_updateTextInputDlist", "__spectator_chat_widgetScale" }
S.clearGlobals.chat = function()
	__spectator_chat_RectRound = nil
	__spectator_chat_UiElement = nil
	__spectator_chat_UiScroller = nil
	__spectator_chat_UiSelectHighlight = nil
	__spectator_chat_addedOptionsList = nil
	__spectator_chat_autocomplete = nil
	__spectator_chat_charSize = nil
	__spectator_chat_chobbyInterface = nil
	__spectator_chat_consoleActivationArea = nil
	__spectator_chat_consoleLineMaxWidth = nil
	__spectator_chat_consolePosY = nil
	__spectator_chat_elementCorner = nil
	__spectator_chat_elementMargin = nil
	__spectator_chat_elementPadding = nil
	__spectator_chat_font2 = nil
	__spectator_chat_font3 = nil
	__spectator_chat_hovering = nil
	__spectator_chat_inputHistoryCurrent = nil
	__spectator_chat_inputTextInsertActive = nil
	__spectator_chat_inputTextPosition = nil
	__spectator_chat_lastLineUnitShare = nil
	__spectator_chat_lastMapmarkCoords = nil
	__spectator_chat_lastUnitShare = nil
	__spectator_chat_lineMaxWidth = nil
	__spectator_chat_maxTimeWidth = nil
	__spectator_chat_myAllyTeamID = nil
	__spectator_chat_myTeamID = nil
	__spectator_chat_textCursorRect = nil
	__spectator_chat_textInputDlist = nil
	__spectator_chat_topbarArea = nil
	__spectator_chat_updateTextInputDlist = nil
	__spectator_chat_widgetScale = nil
end

-- Bundled BAR component: gui_chat.lua
S.factories.chat = function(widget)

function widget:GetInfo()
	return {
		name = "Chat",
		desc = "chat/console (do /clearconsole to wipe history)",
		author = "Floris",
		date = "May 2021",
		license = "GNU GPL, v2 or later",
		layer = -95000,
		enabled = true,
		handler = true,
		modalExempt = true, -- chat stays readable and usable while a window is open
	}
end

-- Forward declarations to avoid upvalue limit (200 max per function)
local drawChatInputCursor, drawChatInput, drawTextInput

-- Localized functions for performance
local mathFloor = math.floor
local mathMin = math.min

-- Localized Spring API for performance
local spGetMyTeamID = Spring.GetLocalTeamID
local spGetMouseState = Spring.GetMouseState
local spEcho = Spring.Echo
local spGetSpectatingState = Spring.GetSpectatingState
local spGetActiveCommand = Spring.GetActiveCommand

local LineTypes = {
	Console = -1,
	Player = 1,
	Spectator = 2,
	Mapmark = 3,
	Battleroom = 4,
	System = 5,
}

local ChatEmoji = (function()
local ChatEmoji = {}

local IMAGE_DIR = ":n:LuaUI/Images/emojis/twemoji/"
local CUSTOM_IMAGE_DIR = ":n:LuaUI/Images/emojis/custom/"

local aliases = {
	["100"] = "100.png",
	angry = "angry.png",
	broken_heart = "broken_heart.png",
	checkmark = "checkmark.png",
	clap = "clap.png",
	confused = "confused.png",
	cookie = { image = "cookie.png", custom = true },
	cool = "cool.png",
	cry = "cry.png",
	facepalm = "facepalm.png",
	fire = "fire.png",
	gg = "gg.png",
	goat = "goat.png",
	grin = "grin.png",
	heart = "heart.png",
	joy = "joy.png",
	joy_cat = "joy_cat.png",
	laughing = "laughing.png",
	mouse = "mouse.png",
	ok_hand = "ok_hand.png",
	party = "party.png",
	pensive = "pensive.png",
	pleading = "pleading.png",
	pray = "praying.png",
	raised_eyebrow = "raised_eyebrow.png",
	rofl = "rofl.png",
	salute = "salute.png",
	shrug = "shrug.png",
	slight_smile = "slight_smile.png",
	smile = "smile.png",
	smiley = "smiley.png",
	sob = "sob.png",
	skull = "skull.png",
	tada = "tada.png",
	thinking = "thinking.png",
	thumbsdown = "thumbsdown.png",
	thumbsup = "thumbsup.png",
	wave = "wave.png",
	wink = "wink.png",
	x = "x.png",
}

local unicode = {
	["100"] = "\240\159\146\175",
	angry = "\240\159\152\160",
	broken_heart = "\240\159\146\148",
	checkmark = "\226\156\133",
	clap = "\240\159\145\143",
	confused = "\240\159\152\149",
	cookie = "\240\159\141\170",
	cool = "\240\159\152\142",
	cry = "\240\159\152\162",
	facepalm = "\240\159\164\166",
	fire = "\240\159\148\165",
	gg = "\240\159\164\157",
	goat = "\240\159\144\144",
	grin = "\240\159\152\129",
	heart = "\226\157\164\239\184\143",
	joy = "\240\159\152\130",
	joy_cat = "\240\159\152\185",
	laughing = "\240\159\152\134",
	mouse = "\240\159\144\173",
	ok_hand = "\240\159\145\140",
	party = "\240\159\165\179",
	pensive = "\240\159\152\148",
	pleading = "\240\159\165\186",
	pray = "\240\159\153\143",
	raised_eyebrow = "\240\159\164\168",
	rofl = "\240\159\164\163",
	salute = "\240\159\171\161",
	shrug = "\240\159\164\183",
	slight_smile = "\240\159\153\130",
	smile = "\240\159\152\138",
	smiley = "\240\159\152\131",
	sob = "\240\159\152\173",
	skull = "\240\159\146\128",
	tada = "\240\159\142\137",
	thinking = "\240\159\164\148",
	thumbsdown = "\240\159\145\142",
	thumbsup = "\240\159\145\141",
	wave = "\240\159\145\139",
	wink = "\240\159\152\137",
	x = "\226\157\140",
}

local autocompleteAliases = {}
for alias in pairs(aliases) do
	autocompleteAliases[#autocompleteAliases + 1] = ":" .. alias .. ":"
end
table.sort(autocompleteAliases)

local ceil = math.ceil
local floor = math.floor
local max = math.max
local sfind = string.find
local ssub = string.sub
local sbyte = string.byte
local sort = table.sort
local tconcat = table.concat

local glColor = gl.Color
local glTexture = gl.Texture
local glTexRect = gl.TexRect

local SEGMENT_TEXT = 1
local SEGMENT_COLOR = 2
local SEGMENT_EMOJI = 3

local MAX_PARSE_CACHE_SIZE = 2048
local parseCache = {}
local parseCacheCount = 0
local MAX_ELIGIBILITY_CACHE_SIZE = 4096
local eligibilityCache = {}
local eligibilityCacheCount = 0
local EMPTY_TABLE = {}

local aliasTokens = {}
local maxAliasTokenLength = 0
local unicodeStartByteLookup = {}
local unicodeStartChars = {}
local aliasImagePaths = {}

local function getImagePath(alias)
	local data = aliases[alias]
	if not data then
		return
	end
	if type(data) == "table" then
		return (data.custom and CUSTOM_IMAGE_DIR or IMAGE_DIR) .. data.image
	end
	return IMAGE_DIR .. data
end

for alias in pairs(aliases) do
	local aliasToken = ":" .. alias .. ":"
	aliasTokens[aliasToken] = alias
	if #aliasToken > maxAliasTokenLength then
		maxAliasTokenLength = #aliasToken
	end
	aliasImagePaths[alias] = getImagePath(alias)
end

for alias, token in pairs(unicode) do
	local startByte = sbyte(token, 1)
	if not unicodeStartByteLookup[startByte] then
		unicodeStartByteLookup[startByte] = {}
		unicodeStartChars[#unicodeStartChars + 1] = string.char(startByte)
	end
	unicodeStartByteLookup[startByte][#unicodeStartByteLookup[startByte] + 1] = {
		token = token,
		alias = alias,
		len = #token,
	}
end

for _, candidates in pairs(unicodeStartByteLookup) do
	sort(candidates, function(a, b)
		return a.len > b.len
	end)
end

local function emojiSize(fontSize)
	return max(12, floor(fontSize * 1.05))
end

local function emojiInlinePadding(fontSize)
	return max(2, floor(fontSize * 0.16))
end

local function emojiVerticalOffset(fontSize, size)
	return -max(3, floor(fontSize * 0.18))
end

local function emojiTexcoordInset()
	return 0.01
end

function ChatEmoji.HasEmojiCandidate(text)
	if not text then
		return false
	end
	local firstColon = sfind(text, ":", 1, true)
	if firstColon and sfind(text, ":", firstColon + 1, true) then
		return true
	end
	for i = 1, #unicodeStartChars do
		if sfind(text, unicodeStartChars[i], nil, true) then
			return true
		end
	end
	return false
end

local function likelyContainsEmoji(text)
	local cached = eligibilityCache[text]
	if cached ~= nil then
		return cached
	end

	local hasEmoji = ChatEmoji.HasEmojiCandidate(text)

	if eligibilityCache[text] == nil then
		eligibilityCacheCount = eligibilityCacheCount + 1
		if eligibilityCacheCount > MAX_ELIGIBILITY_CACHE_SIZE then
			eligibilityCache = {}
			eligibilityCacheCount = 1
		end
	end
	eligibilityCache[text] = hasEmoji

	return hasEmoji
end

function ChatEmoji.HasEmojiAliasCandidate(text)
	if not text then
		return false
	end
	local firstColon = sfind(text, ":", 1, true)
	if not firstColon then
		return false
	end
	return sfind(text, ":", firstColon + 1, true) ~= nil
end

---@param line string
---@return string[]
local function colorSafeWords(line)
	local words = {}
	local count = 0
	local len = #line
	local wordStart = 0
	local pos = 1
	while pos <= len do
		local c = sbyte(line, pos)
		if c == 255 then
			-- Inline color code: 255 followed by three color bytes, kept whole so a wrap cannot split it.
			-- The font eats all four bytes even when fewer than three follow, so do the same here
			if wordStart == 0 then
				wordStart = pos
			end
			pos = pos + 4
		elseif c == 32 or (c >= 9 and c <= 13) then
			-- Whitespace, the same set as %s: space, tab, newline, vertical tab, form feed, carriage return
			if wordStart > 0 then
				count = count + 1
				words[count] = ssub(line, wordStart, pos - 1)
				wordStart = 0
			end
			pos = pos + 1
		else
			if wordStart == 0 then
				wordStart = pos
			end
			pos = pos + 1
		end
	end
	if wordStart > 0 then
		count = count + 1
		words[count] = ssub(line, wordStart, len)
	end

	return words
end

-- Where the character at pos ends: an emoji stays whole, anything else is one UTF-8 character.
local function characterEnd(line, pos)
	local c = sbyte(line, pos)
	if c == 58 then
		local aliasEnd = sfind(line, ":", pos + 1, true)
		if aliasEnd and aliasEnd <= pos + maxAliasTokenLength - 1 and aliasTokens[ssub(line, pos, aliasEnd)] then
			return aliasEnd
		end
	end
	for _, candidate in ipairs(unicodeStartByteLookup[c] or EMPTY_TABLE) do
		if ssub(line, pos, pos + candidate.len - 1) == candidate.token then
			return pos + candidate.len - 1
		end
	end
	return pos + (c < 192 and 0 or (c < 224 and 1 or (c < 240 and 2 or 3)))
end

-- A line's characters; a color code goes with the character after it.
local function splitCharacters(line)
	local chars, count = {}, 0
	local codes = ""
	local pos, len = 1, #line
	while pos <= len do
		if sbyte(line, pos) == 255 then
			codes = codes .. ssub(line, pos, pos + 3)
			pos = pos + 4
		else
			local last = characterEnd(line, pos)
			count = count + 1
			chars[count] = codes .. ssub(line, pos, last)
			codes = ""
			pos = last + 1
		end
	end
	if count > 0 then
		chars[count] = chars[count] .. codes
	end
	return chars, count
end

-- The color code in force after text, given the one before it.
local function colorAfter(text, color)
	local pos = sfind(text, "[\255\8]")
	while pos do
		if sbyte(text, pos) == 255 then
			color = ssub(text, pos, pos + 3)
			pos = pos + 4
		else
			color = ""
			pos = pos + 1
		end
		pos = sfind(text, "[\255\8]", pos)
	end
	return color
end

local function plainTextWidth(text, fontSize, usedFont)
	return usedFont:GetTextWidth(text) * fontSize
end

-- Word wrapping only breaks at whitespace: a line still too wide (a checksum, a long path) is cut after its
-- last character that fits, the next part going on in the color it had reached.
local function breakLongLines(lines, maxWidth, firstLineIndent, textWidth, fontSize, usedFont)
	local result, count = {}, 0
	local firstLineWidth = maxWidth - (firstLineIndent or 0)
	for _, line in ipairs(lines) do
		if textWidth(line, fontSize, usedFont) <= (count == 0 and firstLineWidth or maxWidth) then
			count = count + 1
			result[count] = line
		else
			local chars, charCount = splitCharacters(line)
			local first, color = 1, ""
			while first <= charCount do
				local lineWidth = count == 0 and firstLineWidth or maxWidth
				-- the most characters that fit, at least one
				local low, high = first, charCount
				while low < high do
					local middle = ceil((low + high) / 2)
					if textWidth(tconcat(chars, "", first, middle), fontSize, usedFont) <= lineWidth then
						low = middle
					else
						high = middle - 1
					end
				end
				local part = tconcat(chars, "", first, low)
				count = count + 1
				result[count] = color .. part
				color = colorAfter(part, color)
				first = low + 1
			end
		end
	end
	return result
end

function ChatEmoji.WordWrapPlain(textLines, maxWidth, usedFont, fontSize, firstLineIndent)
	local lines = {}
	local lineCount = 0
	local firstLineWidth = maxWidth - (firstLineIndent or 0)
	for _, line in ipairs(textLines) do
		local linebuffer = ""
		for _, word in ipairs(colorSafeWords(line)) do
			local lineWidth = lineCount == 0 and firstLineWidth or maxWidth
			if linebuffer ~= "" and (usedFont:GetTextWidth(linebuffer .. " " .. word) * fontSize) > lineWidth then
				lineCount = lineCount + 1
				lines[lineCount] = linebuffer
				linebuffer = ""
			end
			linebuffer = (linebuffer ~= "" and (linebuffer .. " " .. word) or word)
		end
		if linebuffer ~= "" then
			lineCount = lineCount + 1
			lines[lineCount] = linebuffer
		end
	end
	return breakLongLines(lines, maxWidth, firstLineIndent, plainTextWidth, fontSize, usedFont)
end

local function parseRichText(text)
	local cached = parseCache[text]
	if cached ~= nil then
		return cached
	end

	local textLen = #text
	local segments = {}
	local segmentCount = 0
	local hasEmoji = false
	local pos = 1
	local chunkStart = 1

	while pos <= textLen do
		local c = sbyte(text, pos)
		local matchedLen = 0
		local matchedAlias
		local consumedColor = false

		if c == 255 and pos + 3 <= textLen then
			if chunkStart < pos then
				segmentCount = segmentCount + 2
				segments[segmentCount - 1] = SEGMENT_TEXT
				segments[segmentCount] = ssub(text, chunkStart, pos - 1)
			end
			segmentCount = segmentCount + 2
			segments[segmentCount - 1] = SEGMENT_COLOR
			segments[segmentCount] = ssub(text, pos, pos + 3)
			pos = pos + 4
			chunkStart = pos
			consumedColor = true
		elseif c == 58 then
			local aliasEnd = sfind(text, ":", pos + 1, true)
			if aliasEnd and aliasEnd <= pos + maxAliasTokenLength - 1 then
				local aliasToken = ssub(text, pos, aliasEnd)
				local aliasMatch = aliasTokens[aliasToken]
				if aliasMatch ~= nil then
					matchedAlias = aliasMatch
					matchedLen = aliasEnd - pos + 1
				end
			end
		end

		if not consumedColor and matchedAlias == nil then
			local unicodeCandidates = unicodeStartByteLookup[c] or EMPTY_TABLE
			for i = 1, #unicodeCandidates do
				local candidate = unicodeCandidates[i]
				if
					pos + candidate.len - 1 <= textLen
					and ssub(text, pos, pos + candidate.len - 1) == candidate.token
				then
					matchedAlias = candidate.alias
					matchedLen = candidate.len
					break
				end
			end
		end

		if consumedColor then
			-- color code already consumed and cursor advanced
		elseif matchedAlias ~= nil and matchedLen > 0 then
			if chunkStart < pos then
				segmentCount = segmentCount + 2
				segments[segmentCount - 1] = SEGMENT_TEXT
				segments[segmentCount] = ssub(text, chunkStart, pos - 1)
			end
			segmentCount = segmentCount + 2
			segments[segmentCount - 1] = SEGMENT_EMOJI
			segments[segmentCount] = matchedAlias
			hasEmoji = true
			pos = pos + matchedLen
			chunkStart = pos
		else
			pos = pos + 1
		end
	end

	if chunkStart <= textLen then
		segmentCount = segmentCount + 2
		segments[segmentCount - 1] = SEGMENT_TEXT
		segments[segmentCount] = ssub(text, chunkStart, textLen)
	end

	local parsed = {
		segments = segments,
		hasEmoji = hasEmoji,
		widthCache = {},
	}

	if not parseCache[text] then
		parseCacheCount = parseCacheCount + 1
		if parseCacheCount > MAX_PARSE_CACHE_SIZE then
			parseCache = {}
			parseCacheCount = 1
		end
	end
	parseCache[text] = parsed

	return parsed
end

local function emojiTextWidth(text, fontSize, usedFont)
	if not text or text == "" then
		return 0
	end
	if not likelyContainsEmoji(text) then
		return usedFont:GetTextWidth(text) * fontSize
	end

	local parsed = parseRichText(text)
	local fontWidths = parsed.widthCache[usedFont]
	if not fontWidths then
		fontWidths = {}
		parsed.widthCache[usedFont] = fontWidths
	end
	local cachedWidth = fontWidths[fontSize]
	if cachedWidth then
		return cachedWidth
	end

	local width = 0.0
	local size = emojiSize(fontSize)
	local padding = emojiInlinePadding(fontSize)
	local segments = parsed.segments
	for i = 1, #segments, 2 do
		local kind = segments[i]
		local value = segments[i + 1]
		if kind == SEGMENT_TEXT then
			width = width + (usedFont:GetTextWidth(value) * fontSize)
		elseif kind == SEGMENT_EMOJI then
			width = width + size + (padding * 2)
		end
	end

	fontWidths[fontSize] = width
	return width
end

function ChatEmoji.GetAutocompleteAliases()
	return autocompleteAliases
end

function ChatEmoji.GetAliases()
	return autocompleteAliases
end

function ChatEmoji.GetImagePath(aliasTokenOrAlias)
	if not aliasTokenOrAlias then
		return nil
	end
	local alias = aliasTokenOrAlias
	if ssub(aliasTokenOrAlias, 1, 1) == ":" and ssub(aliasTokenOrAlias, -1) == ":" then
		alias = ssub(aliasTokenOrAlias, 2, -2)
	end
	return aliasImagePaths[alias]
end

function ChatEmoji.GetRichTextWidth(text, fontSize, usedFont)
	return emojiTextWidth(text, fontSize, usedFont)
end

function ChatEmoji.GetTexcoordInset()
	return emojiTexcoordInset()
end

function ChatEmoji.GetLeadingColorPrefix(text)
	return text and string.byte(text, 1) == 255 and #text >= 4 and ssub(text, 1, 4) or ""
end

function ChatEmoji.WordWrapRichText(text, maxWidth, fontSize, usedFont, firstLineIndent)
	local lines = {}
	local lineCount = 0
	local firstLineWidth = maxWidth - (firstLineIndent or 0)
	local spaceWidth = usedFont:GetTextWidth(" ") * fontSize
	for _, line in ipairs(text) do
		local linebuffer = ""
		local linebufferWidth = 0.0
		local lineHasEmoji = likelyContainsEmoji(line)

		if not lineHasEmoji then
			for _, word in ipairs(colorSafeWords(line)) do
				local lineWidth = lineCount == 0 and firstLineWidth or maxWidth
				if linebuffer ~= "" and (usedFont:GetTextWidth(linebuffer .. " " .. word) * fontSize) > lineWidth then
					lineCount = lineCount + 1
					lines[lineCount] = linebuffer
					linebuffer = ""
				end
				linebuffer = (linebuffer ~= "" and (linebuffer .. " " .. word) or word)
			end
			if linebuffer ~= "" then
				lineCount = lineCount + 1
				lines[lineCount] = linebuffer
			end
		else
			for _, word in ipairs(colorSafeWords(line)) do
				local wordWidth = emojiTextWidth(word, fontSize, usedFont)
				local lineWidth = lineCount == 0 and firstLineWidth or maxWidth
				if linebuffer ~= "" and (linebufferWidth + spaceWidth + wordWidth) > lineWidth then
					lineCount = lineCount + 1
					lines[lineCount] = linebuffer
					linebuffer = word
					linebufferWidth = wordWidth
				else
					if linebuffer == "" then
						linebuffer = word
						linebufferWidth = wordWidth
					else
						linebuffer = linebuffer .. " " .. word
						linebufferWidth = linebufferWidth + spaceWidth + wordWidth
					end
				end
			end
			if linebuffer ~= "" then
				lineCount = lineCount + 1
				lines[lineCount] = linebuffer
			end
		end
	end
	local wrapped = breakLongLines(lines, maxWidth, firstLineIndent, emojiTextWidth, fontSize, usedFont)
	local color = ""
	for index, line in ipairs(wrapped) do
		wrapped[index] = color .. line
		color = colorAfter(line, color)
	end
	return wrapped
end

function ChatEmoji.DrawRichText(usedFont, text, x, y, fontSize, options, outlineColor)
	if not text or text == "" then
		return
	end
	if not likelyContainsEmoji(text) then
		usedFont:Begin(true)
		usedFont:SetOutlineColor(outlineColor[1], outlineColor[2], outlineColor[3], outlineColor[4])
		usedFont:Print(text, x, y, fontSize, options)
		usedFont:End()
		return
	end
	local parsed = parseRichText(text)
	if not parsed.hasEmoji then
		usedFont:Begin(true)
		usedFont:SetOutlineColor(outlineColor[1], outlineColor[2], outlineColor[3], outlineColor[4])
		usedFont:Print(text, x, y, fontSize, options)
		usedFont:End()
		return
	end

	local drawX = x
	local activeColor = ""
	local textActive = false
	local textureBound = false
	local lastTexturePath = nil
	local size = emojiSize(fontSize)
	local emojiPadding = emojiInlinePadding(fontSize)
	local emojiYOffset = emojiVerticalOffset(fontSize, size)

	local function beginText()
		if not textActive then
			usedFont:Begin(true)
			usedFont:SetOutlineColor(outlineColor[1], outlineColor[2], outlineColor[3], outlineColor[4])
			textActive = true
		end
	end

	local function endText()
		if textActive then
			usedFont:End()
			textActive = false
		end
	end

	local function drawTextChunk(chunk)
		if chunk and chunk ~= "" then
			beginText()
			usedFont:Print(activeColor .. chunk, drawX, y, fontSize, options)
			drawX = drawX + (usedFont:GetTextWidth(chunk) * fontSize)
			-- Font rendering may bind its own atlas texture, so force emoji texture rebind next time.
			lastTexturePath = nil
		end
	end

	local segments = parsed.segments
	for i = 1, #segments, 2 do
		local kind = segments[i]
		local value = segments[i + 1]
		if kind == SEGMENT_TEXT then
			drawTextChunk(value)
		elseif kind == SEGMENT_COLOR then
			activeColor = value
		elseif kind == SEGMENT_EMOJI then
			endText()
			glColor(1, 1, 1, 1)
			local texturePath = aliasImagePaths[value]
			local uvInset = emojiTexcoordInset()
			if lastTexturePath ~= texturePath then
				glTexture(texturePath)
				lastTexturePath = texturePath
				textureBound = true
			end
			glTexRect(
				drawX + emojiPadding,
				y + emojiYOffset,
				drawX + emojiPadding + size,
				y + emojiYOffset + size,
				uvInset,
				1 - uvInset,
				1 - uvInset,
				uvInset
			)
			drawX = drawX + size + (emojiPadding * 2)
		end
	end
	if textureBound then
		glTexture(false)
	end
	endText()
end

return ChatEmoji

end)()
local badWords = (function()
--[[
	This file contains a ROT13-encoded list of words and patterns used by the
	client-side chat filter. The list is intentionally stored ROT13'd to avoid
	placing offensive words in plaintext in the repository. Each entry is a
	Lua pattern (regular expression) -- keep regex metacharacters (e.g. ^, $, [], etc.)
	intact when adding new entries.

	Guidelines:
	- Add new words in ROT13 form (to encode, use any ROT13 tool) OR add the
		plain form and let the decode loop below convert them for you (prefer ROT13 when
		possible so reviewers don't see plaintext in the diff).
	- Use case-insensitive patterns where appropriate and avoid overly-broad
		patterns which could cause false positives.
	- Keep comments minimal and do not include raw offensive words in plaintext.
]]

local wordList = {
	--EN
	"^er?r?gneqf?$",
	"^er?r?gneqrq$",
	"^nffshpxre$",
	"^ornare[f]?$",
	"^ohgpuqvxr$",
	"^puvatpubat$",
	"^pbbaf?$",
	"^pheelavttref?$",
	"^pheelzhapuref?$",
	"^qntbf?$",
	"^qnexr?lf?$",
	"^qnexvrf?$",
	"^qvncreurnqf?$",
	"^qbtshpxre$",
	"^qbgurnq$",
	"^qbgurnqf$",
	"^qharpbba$",
	"^qharpbbaf$",
	"^qvxrf?$",
	"^qlxrf?$",
	"^sntt?[v1rb]?g?[mf]?$",
	"^sntont$",
	"^sntshpxre$",
	"^snttrq$",
	"^snttvat$",
	"^snttvgg$",
	"^snttbgpbpx$",
	"^sntgneq$",
	"^snaalshpxre$",
	"^sngshpx$",
	"^sngshpxre$",
	"^shpxgneqf?$",
	"^t[b0][b0]xf?$",
	"^tnlobl$",
	"^tnltvey$",
	"^tnlgneq$",
	"^tnljnq$",
	"^tbbxrlrf?$",
	"^tebvqf?$",
	"^thvqb$",
	"^tjnvyb$",
	"^tjnvybf$",
	"^tjrvyb$",
	"^tjrvybf$",
	"^u[b0]z[b0]f?$",
	"^ubaxr?lf?$",
	"^ubaxvrf?$",
	"^x[lv]xrf?$",
	"^zpsntt[rvb]g$",
	"^zbeba$",
	"^zhssqvire$",
	"^a[v1]tt?nf?$",
	"^a[1v]tt?ref?$",
	"^a[1v]tt?[n3hb]ef?$",
	"^a1te$",
	"^artebvq$",
	"^avtabt$",
	"^avtn?e?f?$",
	"^a[1v]trggrf?$",
	"^a[1v]tt$",
	"^avttneqyl$",
	"^avttneqf?$",
	"^avttreurnq$",
	"^avttreubyr$",
	"^arterff?$",
	"^avtt?erff$",
	"^avtterffrf$",
	"^avtthuf?$",
	"^avtyrg$",
	"^avten?f?$",
	"^avtf$",
	"^enturnqf?$",
	"^fnaqavttref?$",
	"^fabjavttref?$",
	"^fcnturggvavttref?$",
	"^fcvpf?$",
	"^gneqf?$",
	"^gvzoreavttref?$",
	"^gbjryurnqf?$",
	"^genaavrf?$",
	"^genaalf?$",
	"^juvttref?$",
	"^mvccreurnqf?$",
	"^puvaxf?$",
	"^wrrgf?$",
	"^xlf$",
	"^x[1v]yyl?[b0]?hefr?ys$",
	"^zbatf?$",
	"^zbatbybvqf?$",
	"^cnxvf?$",

	--DE
	"^nefputrfvpugr?e?$",
	"^nssranefpusvpxre$",
	"^nssranefpuybpu$",
	"^nssranefpuybrpure$",
	"^nssrasvpxre$",
	"^nssrasbgmra?$",
	"^nssrawhatr$",
	"^nssrafpujnamyhgfpure$",
	"^nanysvpxre$",
	"^nanysbgmra?$",
	"^nanytrfvpugr?e?$",
	"^nanyfpuynzcra?$",
	"^nanygenafra?$",
	"^nefpusvpxre$",
	"^nefpuybpusvpxre$",
	"^nefpusbgmra?$",
	"^nefpuserffra?$",
	"^nefpuyhgfpure$",
	"^nefpuahggra?$",
	"^onfgneqr?$",
	"^ovgpuserffra?$",
	"^penpxahggra?$",
	"^qerpxfsbgmra?$",
	"^qerpxfsbgmrayrpxre$",
	"^qhzzsbgmra?$",
	"^rfrynefpusvpxre$",
	"^svpxre$",
	"^sbgmra?$",
	"^svpxsruyre$",
	"^svpxsbgmra?$",
	"^svpxuhera?$",
	"^svpxfpuynzcra?$",
	"^sbgmratrfvpugr?e?$",
	"^tnffrauhera?$",
	"^unpxserffra?$",
	"^uhe?raf[^s]*ar?a?$",
	"^uhaqrf[^s]*ar?a?$",
	"^uheraxvaqr?e?$",
	"^uheraonfgneqr?$",
	"^uherasvpxre$",
	"^uherasbgmra?$",
	"^uherafpuynzcra?$",
	"^vamrfgfpuynzcra?$",
	"^xnzrysvpxre$",
	"^ahggrasvpxre$",
	"^ahggrafpuynzcra?$",
	"^cravfyhgfpure$",
	"^cvzzrysvpxre$",
	"^cvzzryyhgfpure$",
	"^dhresvpxre$",
	"^fpujnamyhgfpure$",
	"^fpuynzcrasvpxre$",
	"^fpuynzcrasbgmra?$",
	"^fpujhpugrya?$",
	"^fpujhyrggra?$",
	"^fcnfgvp?$",
	"^fcreznsbgmra?$",
	"^fcreznuhera?$",
	"^fcreznafpuyhpxsbgmra?$",
	"^fgevpuahggra?$",
	"^fjvatresbgmra?$",
	"^gvggrasbgmra?$",
	"^gvggrauhera?$",
	"^gvggrafpuynzcra?$",
	"^ghagra?$",
	"^ibyyfcnpxb$",
	"^jvpufre$",
	"^jvpuftrohegr?a?$",
	"^jvpufynccra$",
}

local from = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
local to = "NOPQRSTUVWXYZABCDEFGHIJKLMnopqrstuvwxyzabcdefghijklm"

for index, w in ipairs(wordList) do
	local dword = string.gsub(w, "%a", function(c)
		local decodeIndex = from:find(c, 1, true)
		return decodeIndex and string.sub(to, decodeIndex, decodeIndex)
	end)
	wordList[index] = dword
end

return wordList

end)()
local utf8 = (function()
-- VENDORED FROM: https://github.com/blitmap/lua-utf8-simple/blob/master/utf8_simple.lua
--
-- ABNF from RFC 3629
--
-- UTF8-octets = *( UTF8-char )
-- UTF8-char = UTF8-1 / UTF8-2 / UTF8-3 / UTF8-4
-- UTF8-1 = %x00-7F
-- UTF8-2 = %xC2-DF UTF8-tail
-- UTF8-3 = %xE0 %xA0-BF UTF8-tail / %xE1-EC 2( UTF8-tail ) /
-- %xED %x80-9F UTF8-tail / %xEE-EF 2( UTF8-tail )
-- UTF8-4 = %xF0 %x90-BF 2( UTF8-tail ) / %xF1-F3 3( UTF8-tail ) /
-- %xF4 %x80-8F 2( UTF8-tail )
-- UTF8-tail = %x80-BF

-- 0xxxxxxx                            | 007F   (127)
-- 110xxxxx	10xxxxxx                   | 07FF   (2047)
-- 1110xxxx	10xxxxxx 10xxxxxx          | FFFF   (65535)
-- 11110xxx	10xxxxxx 10xxxxxx 10xxxxxx | 10FFFF (1114111)

local pattern = '[%z\1-\127\194-\244][\128-\191]*'
local positionPattern = '()' .. pattern .. '()'

-- helper function
local posrelat =
	function (pos, len)
		if pos < 0 then
			pos = len + pos + 1
		end

		return pos
	end

local utf8 = {}

-- THE MEAT

-- maps f over s's utf8 characters f can accept args: (visual_index, utf8_character, byte_index)
utf8.map =
	function (s, f, no_subs)
		local i = 0

		if no_subs then
			for b, e in s:gmatch('()' .. pattern .. '()') do
				i = i + 1
				local c = e - b
				f(i, c, b)
			end
		else
			for b, c in s:gmatch('()(' .. pattern .. ')') do
				i = i + 1
				f(i, c, b)
			end
		end
	end

-- THE REST

-- generator for the above -- to iterate over all utf8 chars
utf8.chars =
	function (s, no_subs)
		return coroutine.wrap(function () return utf8.map(s, coroutine.yield, no_subs) end)
	end

-- returns the number of characters in a UTF-8 string
utf8.len =
	function (s)
		-- count the number of non-continuing bytes
		return select(2, s:gsub('[^\128-\193]', ''))
	end

-- replace all utf8 chars with mapping
utf8.replace =
	function (s, map)
		return s:gsub(pattern, map)
	end

-- reverse a utf8 string
utf8.reverse =
	function (s)
		-- reverse the individual greater-than-single-byte characters
		s = s:gsub(pattern, function (c) return #c > 1 and c:reverse() end)

		return s:reverse()
	end

-- strip non-ascii characters from a utf8 string
utf8.strip =
	function (s)
		return s:gsub(pattern, function (c) return #c > 1 and '' end)
	end

-- like string.sub() but i, j are utf8 strings
-- a utf8-safe string.sub()
utf8.sub =
	function (s, i, j)
		local l = utf8.len(s)

		i =       posrelat(i, l)
		j = j and posrelat(j, l) or l

		if i < 1 then i = 1 end
		if j > l then j = l end

		if i > j then return '' end

		-- walks the characters directly; utf8.chars would make a coroutine per call
		local count, first = 0, 1
		for b, e in s:gmatch(positionPattern) do
			count = count + 1
			if count == i then
				first = b
			end
			if count == j then
				return string.sub(s, first, e - 1)
			end
		end

		-- utf8.len counts lead bytes the pattern does not match (\245-\255)
		error("utf8.sub: malformed UTF-8 string")
	end

return utf8

end)()

local L_DEPRECATED = LOG.DEPRECATED
local isDevSingle = (BAR.Utilities.IsDevMode() and BAR.Utilities.Gametype.IsSinglePlayer())

-- Configuration consolidated into table to reduce local variable count
local vsx, vsy = gl.GetViewSizes()
local config = {
	showHistoryWhenChatInput = true,
	showHistoryWhenCtrlShift = true,
	enableShortcutClick = true,
	posY = 0.81,
	posX = 0.3,
	posX2 = 0.74,
	charSize = 21 - (3.5 * ((vsx / vsy) - 1.78)),
	consoleFontSizeMult = 0.85,
	maxLines = 5,
	maxConsoleLines = 2,
	maxLinesScrollFull = 16,
	maxLinesScrollChatInput = 9,
	lineHeightMult = 1.36,
	consoleLineCleanupTarget = BAR.Utilities.IsDevMode() and 1200 or 400,
	orgLineCleanupTarget = BAR.Utilities.IsDevMode() and 1400 or 600,
	backgroundOpacity = 0.25,
	handleTextInput = true,
	maxTextInputChars = 127,
	inputButton = true,
	allowMultiAutocomplete = true,
	allowMultiAutocompleteMax = BAR.Utilities.IsDevMode() and 18 or 12,
	soundErrorsLimit = BAR.Utilities.IsDevMode() and 999 or 10,
	ui_scale = Spring.GetConfigFloat("ui_scale", 1),
	ui_opacity = Spring.GetConfigFloat("ui_opacity", 0.7),
	widgetScale = 1,
	maxLinesScroll = 16, -- maxLinesScrollFull
	hide = false,
	fontsizeMult = 1,
	scrollingPosY = 0.66,
	consolePosY = 0.9,
	hideSpecChat = (Spring.GetConfigInt("HideSpecChat", 0) == 1),
	hideSpecChatPlayer = (Spring.GetConfigInt("HideSpecChatPlayer", 1) == 1),
	playSound = true,
	sndChatFile = "beep4",
	sndChatFileVolume = 0.55,
}

-- Mutable config values (can be changed at runtime and saved)
local maxConsoleLines = config.maxConsoleLines
local fontsizeMult = config.fontsizeMult
local backgroundOpacity = config.backgroundOpacity
local handleTextInput = config.handleTextInput
local inputButton = config.inputButton
local hide = config.hide
local showHistoryWhenChatInput = config.showHistoryWhenChatInput
local showHistoryWhenCtrlShift = config.showHistoryWhenCtrlShift
local enableShortcutClick = config.enableShortcutClick

-- Access config/state/colors/layout via tables to stay under 200 locals
local usedFontSize = config.charSize * config.widgetScale * config.fontsizeMult
local usedConsoleFontSize = usedFontSize * config.consoleFontSizeMult

-- Essential config aliases (most frequently accessed)
local posY, posX, maxLines = config.posY, config.posX, config.maxLines
local lineHeightMult, hideSpecChat, hideSpecChatPlayer =
	config.lineHeightMult, config.hideSpecChat, config.hideSpecChatPlayer
local consoleFontSizeMult, posX2 = config.consoleFontSizeMult, config.posX2
local ui_scale, ui_opacity, lineHeight =
	config.ui_scale, config.ui_opacity, mathFloor(usedFontSize * config.lineHeightMult)
local consoleLineHeight = mathFloor(usedConsoleFontSize * config.lineHeightMult)
local orgLineCleanupTarget, maxTextInputChars = config.orgLineCleanupTarget, config.maxTextInputChars
local allowMultiAutocomplete, allowMultiAutocompleteMax, maxLinesScrollFull =
	config.allowMultiAutocomplete, config.allowMultiAutocompleteMax, config.maxLinesScrollFull
local consoleLineCleanupTarget, soundErrorsLimit = config.consoleLineCleanupTarget, config.soundErrorsLimit
local maxLinesScrollChatInput = config.maxLinesScrollChatInput
local maxLinesScroll = config.maxLinesScroll
local scrollingPosY = config.scrollingPosY

-- Color configuration (keep local for performance)
local colorOther, colorAlly, colorSpec, colorSpecName = { 1, 1, 1 }, { 0, 1, 0 }, { 1, 1, 0 }, { 1, 1, 1 }
local colorOtherAlly, colorGame, colorConsole = { 1, 0.7, 0.45 }, { 0.4, 1, 1 }, { 0.85, 0.85, 0.85 }
local msgColor, msgHighlightColor = "\255\180\180\180", "\255\215\215\215"
local metalColor, metalValueColor = "\255\233\233\233", "\255\255\255\255"
local energyColor, energyValueColor = "\255\255\255\180", "\255\255\255\140"
local chatSeparator, pointSeparator = "\255\210\210\210:", "\255\255\255\255*"
local colorSpecStr, colorAllyStr, colorOtherAllyStr, colorGameStr, colorConsoleStr = "", "", "", "", ""

-- Layout (keep local for performance)
local maxPlayernameWidth, lineSpaceWidth, backgroundPadding = 50, 24 * config.widgetScale, usedFontSize
local channelTagSize = 0.72

-- State tables to reduce local variable count
local state = {
	i18nStrings = {},
	orgLines = {},
	orgLineOffset = 0,
	chatLines = {},
	consoleLines = {},
	ignoredAccounts = {},
	activationArea = { 0, 0, 0, 0 },
	consoleActivationArea = { 0, 0, 0, 0 },
	currentChatLine = 0,
	currentConsoleLine = 0,
	gadgetPaused = false,
	historyMode = false,
	lastMapmarkCoords = nil,
	lastUnitShare = nil,
	lastLineUnitShare = nil,
	-- Rebuild the visible chat rows when the source or layout changes.
	uiDirty = true, ---@type boolean
	myName = Spring.GetPlayerInfo(Spring.GetLocalPlayerID(), false),
	mySpec = spGetSpectatingState(),
	myTeamID = spGetMyTeamID(),
	myAllyTeamID = Spring.GetLocalAllyTeamID(),
	font = nil,
	font2 = nil,
	font3 = nil,
	chobbyInterface = nil,
	hovering = nil,
	RectRound = nil,
	UiElement = nil,
	UiSelectHighlight = nil,
	UiScroller = nil,
	elementCorner = nil,
	elementPadding = nil,
	elementMargin = nil,
	prevGameID = nil,
	prevOrgLines = nil,
	gameOver = false,
	serverGone = false --[[@as boolean]], -- after game over: chat reaches nobody anymore
	serverTraffic = -1,
	serverSilence = 0,
	textInputDlist = nil,
	updateTextInputDlist = true,
	textCursorRect = nil,
	showTextInput = false,
	inputText = "",
	inputTextPosition = 0,
	inputSelectionStart = nil,
	cursorBlinkTimer = 0,
	cursorBlinkDuration = 1,
	inputMode = nil,
	inputModeBeforeLabel = nil,
	mapmarkWorldX = nil,
	mapmarkWorldY = nil,
	mapmarkWorldZ = nil,
	mapmarkTriggerKey = nil,
	mapmarkTriggerScanCode = nil,
	mapmarkTriggerDown = false,
	mapmarkTextInputPending = false,
	mapmarkAwaitingFreshKeyPress = false,
	mapmarkTriggerIdentityCaptured = false,
	mapmarkPressedKeys = nil,
	mapmarkPressedScans = nil,
	mapmarkHistoryDraftIndex = nil,
	mapmarkHistoryDraft = nil,
	mapDrawActive = false,
	mapDrawKey = nil,
	mapDrawScanCode = nil,
	mapDrawLastX = nil,
	mapDrawLastZ = nil,
	mapDrawLastTime = 0,
	mapDrawLastLeftClickTime = 0,
	inputTextInsertActive = false,
	minimapViewportY = select(4, Spring.GetViewGeometry()),
	minimapToWorld = (function()
local mapWidth = Game.mapSizeX
local mapHeight = Game.mapSizeZ

local spGetMiniMapGeometry = Spring.GetMiniMapGeometry
local spGetGroundHeight = Spring.GetGroundHeight
local spGetMiniMapRotation = Spring.GetMiniMapRotation

local math_floor = math.floor
local PI_HALF = math.pi / 2
local PI_THREE_HALF = 3 * math.pi / 2

local function getMiniMapFlipped()
	if not spGetMiniMapRotation then
		return false
	end

	local rot = spGetMiniMapRotation()

	return rot > PI_HALF and rot <= PI_THREE_HALF
end

local ROTATION = {
	DEG_0 = 0, -- 0 degrees
	DEG_90 = 1, -- 90 degrees clockwise
	DEG_180 = 2, -- 180 degrees
	DEG_270 = 3, -- 270 degrees clockwise (or 90 degrees counter-clockwise)
}

local function getCurrentMiniMapRotationOption() -- Spring.GetMiniMapRotation() returns rads, instead here we return iterations of 90 degrees (0, 1, 2, 3)
	if not spGetMiniMapRotation then
		return ROTATION.NONE
	end

	return math_floor((spGetMiniMapRotation() / math.pi * 2 + 0.5) % 4)
end

local function minimapToWorld(x, y, vpy, dualScreen)
	local px, py, sx, sy = spGetMiniMapGeometry()
	if dualScreen == "left" then
		x = x + sx + px
	end
	x = ((x - px) / sx)
	local z = (1 - (y - py + vpy) / sy)

	local currRot = getCurrentMiniMapRotationOption()

	if currRot == ROTATION.DEG_90 then -- rotate 90 degrees
		x, z = z, x
		x = 1 - x
	elseif currRot == ROTATION.DEG_180 then -- rotate 180 degrees
		x = 1 - x
		z = 1 - z
	elseif currRot == ROTATION.DEG_270 then -- rotate 270 degrees
		x, z = z, x
		z = 1 - z
	end

	x = x * mapWidth
	z = z * mapHeight

	y = spGetGroundHeight(x, z)

	return x, y, z
end

return {
	getMiniMapFlipped = getMiniMapFlipped,
	minimapToWorld = minimapToWorld,
	getCurrentMiniMapRotationOption = getCurrentMiniMapRotationOption,
	ROTATION = ROTATION,
}

end)().minimapToWorld,
	inputHistory = {},
	inputHistoryCurrent = 0,
	inputButtonRect = nil,
	emojiButtonRect = nil,
	emojiPickerRect = nil,
	emojiPickerOpen = false,
	emojiPickerItemSize = 0,
	emojiPickerColumns = 0,
	emojiPickerPadding = 0,
	emojiPickerPressFromButton = false,
	emojiPickerOpenBeforePress = false,
	autocompleteWords = {},
	autocompleteInfoText = nil,
	autocompleteDisplayPrefix = nil,
	prevAutocompleteLetters = nil,
	scrolling = false,
}

-- Essential state aliases (heavily accessed - keep as locals)
local i18nStrings, orgLines, chatLines, consoleLines =
	state.i18nStrings, state.orgLines, state.chatLines, state.consoleLines
local activationArea, font = state.activationArea, state.font
local showTextInput, inputText, cursorBlinkTimer, cursorBlinkDuration = false, "", 0, 1
local inputSelectionStart = nil
local inputMode, inputHistory, autocompleteWords, prevAutocompleteLetters = nil, {}, {}, nil
local scrolling, playSound, sndChatFile, sndChatFileVolume =
	false, config.playSound, config.sndChatFile, config.sndChatFileVolume
local myName, mySpec = state.myName, state.mySpec
local currentChatLine, currentConsoleLine = state.currentChatLine, state.currentConsoleLine
local historyMode = state.historyMode
local gameOver = state.gameOver
local prevGameID, prevOrgLines = state.prevGameID, state.prevOrgLines
local ignoredAccounts = state.ignoredAccounts
local emojiAutocompleteAliases = ChatEmoji.GetAutocompleteAliases()
state.emojiButtonTexture = ChatEmoji.GetImagePath("slight_smile")

local anonymousMode = Spring.GetModOptions().teamcolors_anonymous_mode
local anonymousTeamColor = {
	Spring.GetConfigInt("anonymousColorR", 255) / 255,
	Spring.GetConfigInt("anonymousColorG", 0) / 255,
	Spring.GetConfigInt("anonymousColorB", 0) / 255,
}

-- Keep only essential locals for GL/Spring/strings (heavily used in loops)
local glDeleteList, glCreateList, glCallList, glColor = gl.DeleteList, gl.CreateList, gl.CallList, gl.Color
local string_lines, schar, slen, ssub, sfind = string.lines, string.char, string.len, string.sub, string.find
local math_isInRect, floor, clock = math.isInRect, mathFloor, os.clock
local spGetTeamColor, spGetPlayerInfo, spPlaySoundFile = Spring.GetTeamColor, Spring.GetPlayerInfo, Spring.PlaySoundFile
local spGetGameFrame, spGetTeamInfo = Spring.GetGameFrame, Spring.GetTeamInfo
local ColorString, ColorIsDark =
	BAR.Utilities and BAR.Utilities.Color and BAR.Utilities.Color.ToString,
	BAR.Utilities and BAR.Utilities.Color and BAR.Utilities.Color.ColorIsDark

local soundErrors = {}
local teamColorKeys = {}
local teamNames = {}

-- Filter color codes and control characters from player input to prevent injection
-- Based on engine TextWrap.h constants
local function stripColorCodes(text)
	local result = text
	-- Remove color codes and control characters according to Spring's TextWrap.h:
	-- ColorCodeIndicator (0xFF / \255) - followed by 3 bytes RGB
	result = result:gsub("\255...", "")
	result = result:gsub("\255", "") -- ÿ
	result = result:gsub("ÿ", "") -- ÿ
	-- ColorCodeIndicatorEx (0xFE / \254) - followed by 8 bytes RGBA + outline RGBA
	result = result:gsub("\254........", "")
	result = result:gsub("\254", "") -- þ
	result = result:gsub("þ", "") -- þ
	-- ColorResetIndicator (0x08 / \008) - reset to default color
	result = result:gsub("\008", "")
	-- SetColorIndicator (0x01 / \001) - followed by 3 bytes RGB (legacy)
	result = result:gsub("\001...", "")
	-- Also strip any remaining standalone control characters that might affect rendering
	result = result:gsub("\001", "") -- SOH
	return result
end

local function trimHistory(lines, target, preserveMessages)
	local count = #lines
	if count <= target * 1.15 then return 0 end
	local removed = count - target
	if preserveMessages then
		local boundary = removed
		while boundary < count and lines[boundary].orgLineID == lines[boundary + 1].orgLineID do
			boundary = boundary + 1
		end
		if boundary < count then removed = boundary end
	end
	for index = 1, count - removed do lines[index] = lines[index + removed] end
	for index = count - removed + 1, count do lines[index] = nil end
	return removed
end

function state.pruneScouterHistory()
	state.orgLineOffset = state.orgLineOffset + trimHistory(orgLines, orgLineCleanupTarget)
	local chatRemoved = trimHistory(chatLines, orgLineCleanupTarget, true)
	local consoleRemoved = trimHistory(consoleLines, consoleLineCleanupTarget, true)
	if chatRemoved > 0 then
		currentChatLine = math.max(0, currentChatLine - chatRemoved)
	end
	if consoleRemoved > 0 then
		currentConsoleLine = math.max(0, currentConsoleLine - consoleRemoved)
	end
	if chatRemoved > 0 or consoleRemoved > 0 then state.uiDirty = true end
end

local autocompleteCommands = {}

local autocompleteCommandRefs = {}
local autocompleteCommandSources = {
	engine = {},
	widget = {},
	synced = {},
	unsynced = {},
}
local autocompleteGivecatFilters = {
	descriptions = {},
	configParams = {},
	unitCodenameCommands = {
		give = true,
		givecat = true,
		removeunitdef = true,
		spawnunitexplosion = true,
		benchmark = true,
		fightertest = true,
		buildicon = true,
		buildicons = true,
		buildblock = true,
		buildunblock = true,
	},
}

local function formatAutocompleteCommand(source, cmd)
	if source == "synced" or source == "unsynced" then
		return "luarules " .. cmd
	end
	return cmd
end

local function addAutocompleteCommand(source, cmd)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands or sourceCommands[cmd] or type(cmd) ~= "string" or cmd == "" then
		return
	end
	sourceCommands[cmd] = true
	local displayCmd = formatAutocompleteCommand(source, cmd)
	local refCount = autocompleteCommandRefs[displayCmd] or 0
	if refCount == 0 then
		autocompleteCommands[#autocompleteCommands + 1] = displayCmd
	end
	autocompleteCommandRefs[displayCmd] = refCount + 1
end

local function removeAutocompleteCommand(source, cmd)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands or not sourceCommands[cmd] then
		return
	end
	sourceCommands[cmd] = nil
	local displayCmd = formatAutocompleteCommand(source, cmd)
	local refCount = (autocompleteCommandRefs[displayCmd] or 0) - 1
	if refCount > 0 then
		autocompleteCommandRefs[displayCmd] = refCount
		return
	end
	autocompleteCommandRefs[displayCmd] = nil
	for i = 1, #autocompleteCommands do
		if autocompleteCommands[i] == displayCmd then
			table.remove(autocompleteCommands, i)
			break
		end
	end
end

local function clearAutocompleteSource(source)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands then
		return
	end
	for cmd in pairs(sourceCommands) do
		removeAutocompleteCommand(source, cmd)
	end
end

function state.applyAutocompleteCommandSnapshot(source, payload)
	local sourceCommands = autocompleteCommandSources[source]
	if not sourceCommands then
		return
	end
	local commands = {}
	local pos = 1
	local payloadLen = slen(payload)
	while pos <= payloadLen do
		local sepStart, sepEnd = sfind(payload, ":", pos, true)
		if not sepStart then
			return
		end
		local cmdLen = tonumber(ssub(payload, pos, sepStart - 1))
		if not cmdLen or cmdLen < 0 then
			return
		end
		local cmdStart = sepEnd + 1
		local cmdEnd = cmdStart + cmdLen - 1
		if cmdEnd > payloadLen then
			return
		end
		commands[#commands + 1] = ssub(payload, cmdStart, cmdEnd)
		pos = cmdEnd + 1
	end
	clearAutocompleteSource(source)
	for i = 1, #commands do
		addAutocompleteCommand(source, commands[i])
	end
end

local function refreshWidgetAutocompleteCommands()
	clearAutocompleteSource("widget")
	for textAction in pairs({}) do
		if type(textAction) == "string" then
			addAutocompleteCommand("widget", textAction)
		end
	end
end

local function requestGadgetAutocompleteCommands()
	if Spring.SendLuaRulesMsg then
		Spring.SendLuaRulesMsg("gui_chat:requestChatActions")
	end
end

local function getGivecatAutocompletePrefix(text)
	local body = text
	if ssub(body, 1, 1) == "/" then
		body = ssub(body, 2)
	end

	local words = {}
	for word in body:gmatch("%S+") do
		words[#words + 1] = word
	end

	if words[1] ~= "luarules" or words[2] ~= "givecat" then
		return nil
	end

	if ssub(text, -1) == " " then
		return ""
	end

	return words[#words] or ""
end

local function refreshGivecatAutocompleteFilters()
	autocompleteGivecatFilters = {
		descriptions = {},
		cmdTree = nil,
		configParams = {},
		unitCodenameCommands = autocompleteGivecatFilters.unitCodenameCommands,
	}
	if Spring.GetConfigParams then
		for _, configParam in ipairs(Spring.GetConfigParams()) do
			if type(configParam.name) == "string" and configParam.name ~= "" then
				autocompleteGivecatFilters.configParams[#autocompleteGivecatFilters.configParams + 1] = configParam.name
			end
		end
		table.sort(autocompleteGivecatFilters.configParams)
	end

	local language = Spring.GetConfigString("language", "en")
	local interfaceFile = VFS.LoadFile("language/" .. language .. "/interface.json")
		or VFS.LoadFile("language/en/interface.json")
	clearAutocompleteSource("engine")
	addAutocompleteCommand("engine", "set")
	if not interfaceFile then
		for _, keybinding in pairs(Spring.GetKeyBindings() or {}) do
			local cmd = keybinding and keybinding.command
			if type(cmd) == "string" and cmd ~= "" then
				addAutocompleteCommand("engine", cmd)
			end
		end
		return
	end

	local ok, interfaceData = pcall(Json.decode, interfaceFile)
	if not ok or type(interfaceData) ~= "table" then
		for _, keybinding in pairs(Spring.GetKeyBindings() or {}) do
			local cmd = keybinding and keybinding.command
			if type(cmd) == "string" and cmd ~= "" then
				addAutocompleteCommand("engine", cmd)
			end
		end
		return
	end
	autocompleteGivecatFilters.cmdTree = interfaceData.cmd

	-- Do not add top-level interface.json cmd keys as static suggestions.
	-- They include many LuaUI widget chat-actions that must appear/disappear live
	-- with widget enable state. We still keep cmdTree for descriptions/help text.
	for _, keybinding in pairs(Spring.GetKeyBindings() or {}) do
		local cmd = keybinding and keybinding.command
		if type(cmd) == "string" and cmd ~= "" then
			addAutocompleteCommand("engine", cmd)
		end
	end

	if type(autocompleteGivecatFilters.cmdTree) == "table" then
		local luauiNode = autocompleteGivecatFilters.cmdTree.luaui
		if type(luauiNode) == "table" then
			for subcmd, subvalue in pairs(luauiNode) do
				if subcmd ~= "_description" and (type(subvalue) == "string" or type(subvalue) == "table") then
					addAutocompleteCommand("engine", "luaui " .. subcmd)
				end
			end
		end
	end
	addAutocompleteCommand("engine", "lr")

	local givecatFilters
	if type(autocompleteGivecatFilters.cmdTree) == "table" then
		local luarulesNode = autocompleteGivecatFilters.cmdTree.luarules
		if type(luarulesNode) == "table" then
			if type(luarulesNode.givecat) == "table" then
				givecatFilters = luarulesNode.givecat
			else
				givecatFilters = luarulesNode.givecat_filters
			end
		end
	end
	if type(givecatFilters) ~= "table" then
		if
			type(autocompleteGivecatFilters.cmdTree) == "table"
			and type(autocompleteGivecatFilters.cmdTree.givecat) == "table"
		then
			givecatFilters = autocompleteGivecatFilters.cmdTree.givecat
		else
			givecatFilters = interfaceData.cmd and interfaceData.cmd.givecat_filters
		end
	end
	if type(givecatFilters) ~= "table" then
		return
	end

	local filterNames = {}
	for filterName, filterDescription in pairs(givecatFilters) do
		if filterName ~= "_description" and type(filterDescription) == "string" then
			filterNames[#filterNames + 1] = filterName
			autocompleteGivecatFilters.descriptions[filterName] = filterDescription
		end
	end
	table.sort(filterNames)

	for i = 1, #filterNames do
		autocompleteGivecatFilters[#autocompleteGivecatFilters + 1] = filterNames[i]
	end
end

local playernames = {}
local playersList = Spring.GetPlayerList()
local chatProcessors = {}
local unitTranslatedHumanName = {}
local autocompleteText
local autocompletePlayernames = {}
local autocompleteUnitNames = {}
local autocompleteUnitCodename = {}

local function refreshUnitDefs()
	autocompleteUnitNames = {}
	autocompleteUnitCodename = {}
	local uniqueHumanNames = {}
	unitTranslatedHumanName = {}
	for unitDefID, unitDef in pairs(UnitDefs) do
		if not uniqueHumanNames[unitDef.translatedHumanName] then
			uniqueHumanNames[unitDef.translatedHumanName] = true
			autocompleteUnitNames[#autocompleteUnitNames + 1] = unitDef.translatedHumanName
		end
		if not string.find(unitDef.name, "_scav", nil, true) then
			autocompleteUnitCodename[#autocompleteUnitCodename + 1] = unitDef.name:lower()
		end
		unitTranslatedHumanName[unitDefID] = unitDef.translatedHumanName
	end
	uniqueHumanNames = nil
	for featureDefID, featureDef in pairs(FeatureDefs) do
		autocompleteUnitCodename[#autocompleteUnitCodename + 1] = featureDef.name:lower()
	end
end

function widget:LanguageChanged()
	i18nStrings = {
		channelScopeAll = BAR.I18N("ui.chat.channelScopeAll"),
		channelScopeTeam = BAR.I18N("ui.chat.channelScopeTeam"),
		channelScopeSpec = BAR.I18N("ui.chat.channelScopeSpec"),
		channelScopePrivate = BAR.I18N("ui.chat.channelScopePrivate"),
		energy = BAR.I18N("ui.topbar.resources.energy"):lower(),
		metal = BAR.I18N("ui.topbar.resources.metal"):lower(),
		everyone = BAR.I18N("ui.chat.everyone"),
		allies = BAR.I18N("ui.chat.allies"),
		label = BAR.I18N("ui.chat.label"),
		spectators = BAR.I18N("ui.chat.spectators"),
		cmd = BAR.I18N("ui.chat.cmd"),
		noConnection = BAR.I18N("ui.chat.noConnection.mode"),
		shortcut = BAR.I18N("ui.chat.shortcut"),
		nohistory = BAR.I18N("ui.chat.nohistory"),
		scroll = BAR.I18N("ui.chat.scroll", { textColor = "\255\255\255\255", highlightColor = "\255\255\255\001" }),
	}
	refreshGivecatAutocompleteFilters()
	refreshUnitDefs()
	-- Cache color strings after language change (optimization)
	if ColorString then
		colorSpecStr = ColorString(colorSpec[1], colorSpec[2], colorSpec[3]) or ""
		colorAllyStr = ColorString(colorAlly[1], colorAlly[2], colorAlly[3]) or ""
		colorOtherAllyStr = ColorString(colorOtherAlly[1], colorOtherAlly[2], colorOtherAlly[3]) or ""
		colorGameStr = ColorString(colorGame[1], colorGame[2], colorGame[3]) or ""
		colorConsoleStr = ColorString(colorConsole[1], colorConsole[2], colorConsole[3]) or ""
	else
		colorSpecStr = ""
		colorAllyStr = ""
		colorOtherAllyStr = ""
		colorGameStr = ""
		colorConsoleStr = ""
	end
	state.uiDirty = true
end
widget:LanguageChanged()

local function getAIName(teamID)
	local _, _, _, name, _, options = Spring.GetAIInfo(teamID)
	local niceName = Spring.GetGameRulesParam("ainame_" .. teamID)
	if niceName then
		name = niceName
		if BAR.Utilities.ShowDevUI() and options.profile then
			name = name .. " [" .. options.profile .. "]"
		end
	end
	return BAR.I18N("ui.playersList.aiName", { name = name })
end

local lastMessage

local function addConsoleLine(gameFrame, lineType, text, orgLineID, consoleLineID)
	if not text or text == "" then
		return
	end

	consoleLineID = consoleLineID and consoleLineID or #consoleLines + 1

	-- convert /n into lines
	local textLines = string_lines(text)

	-- Console lines are always plain text for performance.
	local wordwrappedText = ChatEmoji.WordWrapPlain(textLines, __spectator_chat_consoleLineMaxWidth, font, usedConsoleFontSize)

	local lineColor = #wordwrappedText > 1 and ChatEmoji.GetLeadingColorPrefix(wordwrappedText[1]) or ""
	local startTime = clock()
	for i, line in ipairs(wordwrappedText) do
		consoleLines[consoleLineID] = {
			startTime = startTime,
			gameFrame = i == 1 and gameFrame,
			lineType = lineType,
			text = (i > 1 and lineColor or "") .. line,
			richText = false,
			orgLineID = orgLineID,
		}
		consoleLineID = consoleLineID + 1
	end

	if historyMode ~= "console" then
		currentConsoleLine = consoleLineID
	end
	state.uiDirty = true
end

local function getPlayerColorString(playername, gameFrame)
	if not ColorString then
		return ""
	end
	local color
	if playernames[playername] then
		if
			playernames[playername][5]
			and (not gameFrame or not playernames[playername][8] or gameFrame < playernames[playername][8])
		then
			if not mySpec and anonymousMode ~= "disabled" then
				color = ColorString(anonymousTeamColor[1], anonymousTeamColor[2], anonymousTeamColor[3])
			else
				color = ColorString(
					playernames[playername][5][1],
					playernames[playername][5][2],
					playernames[playername][5][3]
				)
			end
		else
			color = ColorString(colorSpecName[1], colorSpecName[2], colorSpecName[3])
		end
	else
		color = ColorString(0.7, 0.7, 0.7)
	end
	return color or ""
end

local function setCurrentChatLine(line)
	local i = line
	while i > 0 do
		if not chatLines[i].ignore then
			currentChatLine = i
			break
		end
		i = i - 1
	end
end

local function teamChatColor(allyTeamID)
	return allyTeamID == __spectator_chat_myAllyTeamID and colorAllyStr or colorOtherAllyStr
end

local function addChatLine(
	gameFrame,
	lineType,
	name,
	nameText,
	text,
	orgLineID,
	ignore,
	chatLineID,
	noProcessors,
	channelScope,
	nameTag,
	formerTeamSquare
)
	chatLineID = chatLineID and chatLineID or #chatLines + 1

	if not noProcessors then
		for _, processor in pairs(chatProcessors) do
			if text == nil then
				break
			end
			text = processor(gameFrame, lineType, name, nameText, text, orgLineID, ignore, chatLineID)
		end
	end

	if not text or text == "" then
		return
	end

	-- determine text typing start time
	local startTime = clock()

	local text_orig = text
	local shareToMe = false

	-- metal/energy given
	if lineType == LineTypes.Player and ssub(text, 5, 6) == "> " then
		text = ssub(text, 7)
		lineType = LineTypes.System
		-- a share sent to me is a transfer, not chat, so it shows when the sender is muted
		-- (digits-only amounts: a muted player can't pass text through a fake share)
		local resource, recipient = string.match(text, "^ui%.playersList%.chat%.give(%a+):amount=%d+:name=([^:]+)$")
		if not resource then
			resource, recipient =
				string.match(text, "^ui%.playersList%.chat%.give(%a+)_taxed:amount=%d+:name=([^:]+):amount2=%d+$")
		end
		shareToMe = (resource == "Metal" or resource == "Energy") and recipient == myName
		if shareToMe then
			ignore = nil
		end
		local params = string.split(text, ":")
		local t = {}
		if params[1] then
			for k, v in pairs(params) do
				if k > 1 then
					local pair = string.split(v, "=")
					if pair[2] then
						if playernames[pair[2]] then
							t[pair[1]] = getPlayerColorString(pair[2], gameFrame) .. playernames[pair[2]][7] .. msgColor
						elseif params[1]:lower():find("energy", nil, true) then
							t[pair[1]] = energyValueColor .. pair[2] .. msgColor
						elseif params[1]:lower():find("metal", nil, true) then
							t[pair[1]] = metalValueColor .. pair[2] .. msgColor
						else
							t[pair[1]] = pair[2]
						end
					end
				end
			end
			text = BAR.I18N(params[1], t)
			-- Fix a widget crash that could occur with message "> ."
			if type(text) ~= "string" then
				text = text_orig
			end
			if text:lower():find(i18nStrings.energy, nil, true) then
				local pos = text:lower():find(i18nStrings.energy, nil, true)
				local len = slen(i18nStrings.energy)
				text = ssub(text, 1, pos - 1)
					.. energyColor
					.. ssub(text, pos, pos + len - 1)
					.. msgColor
					.. ssub(text, pos + len)
			end
			if text:lower():find(i18nStrings.metal, nil, true) then
				local pos = text:lower():find(i18nStrings.metal, nil, true)
				local len = slen(i18nStrings.metal)
				text = ssub(text, 1, pos - 1)
					.. metalColor
					.. ssub(text, pos, pos + len - 1)
					.. msgColor
					.. ssub(text, pos + len)
			end
		end
		text = msgColor .. text
	end

	local channelTag, channelTagWidth
	if
		(channelScope == "ALL" or channelScope == "PRIVATE")
		and (lineType == LineTypes.Player or lineType == LineTypes.Spectator)
	then
		channelTag = "["
			.. (channelScope == "ALL" and i18nStrings.channelScopeAll or i18nStrings.channelScopePrivate)
			.. "]"
		channelTagWidth = floor(__spectator_chat_font3:GetTextWidth(channelTag .. " ") * usedFontSize * channelTagSize)
	end

	-- convert /n into lines
	local textLines = string_lines(text)
	local hasEmoji = (lineType == LineTypes.Player or lineType == LineTypes.Spectator)
		and ChatEmoji.HasEmojiCandidate(text)

	-- word wrap text into lines
	local wordwrappedText
	if hasEmoji then
		wordwrappedText = ChatEmoji.WordWrapRichText(textLines, __spectator_chat_lineMaxWidth, usedFontSize, font, channelTagWidth)
	else
		wordwrappedText = ChatEmoji.WordWrapPlain(textLines, __spectator_chat_lineMaxWidth, font, usedFontSize, channelTagWidth)
	end

	local lineColor = ChatEmoji.GetLeadingColorPrefix(wordwrappedText[1])
	local teamChatAllyTeamID
	if lineType == LineTypes.Player and channelScope == "TEAM" and playernames[name] then
		local allyTeamID = playernames[name][1]
		-- Processors may supply their own color. Only defer the normal team-chat color.
		if lineColor == teamChatColor(allyTeamID) then
			teamChatAllyTeamID = allyTeamID
		end
	end
	for i, line in ipairs(wordwrappedText) do
		local lineText = line
		if teamChatAllyTeamID then
			-- Wrapping can repeat the leading color when it splits a long word.
			if ssub(line, 1, #lineColor) == lineColor then
				lineText = ssub(line, #lineColor + 1)
			end
		elseif i > 1 then
			lineText = lineColor .. line
		end
		chatLines[chatLineID] = {
			startTime = startTime,
			gameFrame = i == 1 and gameFrame,
			lineType = lineType,
			playerName = name,
			playerNameText = nameText,
			playerNameTag = nameTag,
			playerFormerTeamSquare = formerTeamSquare,
			channelTag = i == 1 and channelTag or nil,
			textOutline = (
				lineType ~= LineTypes.Spectator
				and playernames[name]
				and not playernames[name][2]
				and playernames[name][5]
				and ColorIsDark(playernames[name][5][1], playernames[name][5][2], playernames[name][5][3])
			) or false,
			text = lineText,
			teamChatAllyTeamID = teamChatAllyTeamID,
			richText = hasEmoji and ChatEmoji.HasEmojiCandidate(line),
			orgLineID = orgLineID,
			ignore = ignore,
			shareToMe = shareToMe,
		}
		if lineType == LineTypes.Mapmark and __spectator_chat_lastMapmarkCoords then
			chatLines[chatLineID].coords = __spectator_chat_lastMapmarkCoords
			__spectator_chat_lastMapmarkCoords = nil
		end
		if lineType == LineTypes.System then
			chatLines[chatLineID].text = line
			if __spectator_chat_lastLineUnitShare and __spectator_chat_lastLineUnitShare.newTeamID == __spectator_chat_myTeamID then
				chatLines[chatLineID].selectUnits = __spectator_chat_lastLineUnitShare.unitIDs
				__spectator_chat_lastLineUnitShare = nil
			end
		end
		chatLineID = chatLineID + 1
	end

	if historyMode ~= "chat" and not ignore then
		setCurrentChatLine(#chatLines)
	end
	state.uiDirty = true

	-- play sound for new player/spectator chat
	if
		not ignore
		and state.orgLineOffset + #orgLines == orgLineID
		and (lineType == LineTypes.Player or lineType == LineTypes.Spectator)
		and playSound
		and not Spring.IsGUIHidden()
	then
		spPlaySoundFile(sndChatFile, sndChatFileVolume, nil, "ui")
	end
end

local function cancelChatInput()
	showTextInput = false
	state.emojiPickerOpen = false
	state.emojiButtonRect = nil
	state.emojiPickerRect = nil
	if showHistoryWhenChatInput then
		historyMode = false
		setCurrentChatLine(#chatLines)
	end
	inputText = ""
	__spectator_chat_inputTextPosition = 0
	inputSelectionStart = nil
	__spectator_chat_inputTextInsertActive = false
	if inputMode == "label" then
		if state.mapmarkHistoryDraftIndex ~= nil then
			inputHistory[state.mapmarkHistoryDraftIndex] = state.mapmarkHistoryDraft
		end
		inputMode = state.inputModeBeforeLabel
	end
	state.inputModeBeforeLabel = nil
	state.mapmarkWorldX = nil
	state.mapmarkWorldY = nil
	state.mapmarkWorldZ = nil
	state.mapmarkTriggerKey = nil
	state.mapmarkTriggerScanCode = nil
	state.mapmarkTriggerDown = false
	state.mapmarkTextInputPending = false
	state.mapmarkAwaitingFreshKeyPress = false
	state.mapmarkTriggerIdentityCaptured = false
	state.mapmarkPressedKeys = nil
	state.mapmarkPressedScans = nil
	state.mapmarkHistoryDraftIndex = nil
	state.mapmarkHistoryDraft = nil
	__spectator_chat_inputHistoryCurrent = #inputHistory
	autocompleteText = nil
	state.autocompleteInfoText = nil
	state.autocompleteDisplayPrefix = nil
	autocompleteWords = {}
	Spring.SDLStopTextInput()
	widget._handler:DisownText(); state.scouterOwnsText = nil -- non handler = true: widget._handler:DisownText()
	state.uiDirty = true
end

local function findBadWords(str)
	str = string.lower(str)
	for w in str:gmatch("%w+") do
		for _, bw in ipairs(badWords) do
			if sfind(w, bw) then
				return w
			end
		end
	end
end

local function alertBadWords(badWord)
	addChatLine(
		Spring.GetGameFrame(),
		LineTypes.System,
		"Moderation",
		"\255\255\000\000" .. BAR.I18N("ui.chat.moderation.prefix"),
		BAR.I18N("ui.chat.moderation.blocked", { badWord = badWord })
	)
end

state.startMapmarkInput = function(x, y, z, triggerKey, triggerScanCode, waitForTriggerRelease)
	if not handleTextInput or __spectator_chat_chobbyInterface or Spring.IsGUIHidden() or showTextInput or state.scouterOwnsText then
		return false
	end

	cancelChatInput()
	state.inputModeBeforeLabel = inputMode
	state.mapmarkHistoryDraftIndex = #inputHistory
	state.mapmarkHistoryDraft = inputHistory[#inputHistory]
	inputMode = "label"
	state.mapmarkWorldX = x
	state.mapmarkWorldY = y
	state.mapmarkWorldZ = z
	state.mapmarkTriggerKey = triggerKey
	state.mapmarkTriggerScanCode = triggerScanCode
	state.mapmarkPressedKeys = waitForTriggerRelease and Spring.GetPressedKeys() or nil
	state.mapmarkPressedScans = waitForTriggerRelease and Spring.GetPressedScans() or nil
	state.mapmarkTriggerIdentityCaptured = triggerKey ~= nil
		or triggerScanCode ~= nil
		or (state.mapmarkPressedKeys and next(state.mapmarkPressedKeys) ~= nil)
		or (state.mapmarkPressedScans and next(state.mapmarkPressedScans) ~= nil)
	state.mapmarkTriggerDown = waitForTriggerRelease or state.mapmarkTriggerIdentityCaptured
	state.mapmarkAwaitingFreshKeyPress = state.mapmarkTriggerDown
	showTextInput = true
	if not widget._handler:OwnText() then showTextInput = false; return false end; state.scouterOwnsText = true
	if not state.mapmarkTriggerDown then
		Spring.SDLStartTextInput()
	end
	__spectator_chat_updateTextInputDlist = true
	state.uiDirty = true
	return true
end

state.areMapmarkTriggerKeysPressed = function()
	if not state.mapmarkTriggerIdentityCaptured then
		return true
	end

	local pressedKeys = Spring.GetPressedKeys()
	if state.mapmarkTriggerKey and Spring.GetKeyState(state.mapmarkTriggerKey) then
		return true
	end
	if state.mapmarkPressedKeys then
		for key in pairs(state.mapmarkPressedKeys) do
			if pressedKeys[key] then
				return true
			end
		end
	end

	local pressedScans = Spring.GetPressedScans()
	if state.mapmarkTriggerScanCode and pressedScans[state.mapmarkTriggerScanCode] then
		return true
	end
	if state.mapmarkPressedScans then
		for scanCode in pairs(state.mapmarkPressedScans) do
			if pressedScans[scanCode] then
				return true
			end
		end
	end
	return false
end

state.finishMapmarkTriggerWait = function()
	state.mapmarkTriggerKey = nil
	state.mapmarkTriggerScanCode = nil
	state.mapmarkTriggerDown = false
	state.mapmarkTriggerIdentityCaptured = false
	state.mapmarkPressedKeys = nil
	state.mapmarkPressedScans = nil
	inputText = ""
	__spectator_chat_inputTextPosition = 0
	inputSelectionStart = nil
	if state.mapmarkHistoryDraftIndex ~= nil then
		inputHistory[state.mapmarkHistoryDraftIndex] = ""
	end
	state.mapmarkTextInputPending = true
	state.mapmarkAwaitingFreshKeyPress = true
	__spectator_chat_updateTextInputDlist = true
end

state.getMapmarkWorldPosition = function(mx, my)
	if not mx or not my then
		mx, my = spGetMouseState()
	end
	for pipNumber = 0, 4 do
		local pipApi = WG["pip" .. pipNumber]
		if pipApi and pipApi.ScreenToWorld then
			local x, z = pipApi.ScreenToWorld(mx, my)
			if x and z then
				return x, Spring.GetGroundHeight(x, z) + 5, z
			end
		end
	end
	if Spring.IsAboveMiniMap(mx, my) then
		local x, y, z = state.minimapToWorld(mx, my, state.minimapViewportY)
		if x and y and z then
			return x, y + 5, z
		end
	end

	local _, pos = Spring.TraceScreenRay(mx, my, true)
	if type(pos) == "table" then
		return pos[1], Spring.GetGroundHeight(pos[1], pos[3]) + 5, pos[3]
	end
end

state.mapActionMatchesCurrentModifiers = function(command, actions)
	local alt, ctrl, meta, shift = Spring.GetModKeyState()
	for i = 1, #actions do
		local action = actions[i]
		if action.command == command and type(action.boundWith) == "string" then
			local keySet = action.boundWith:match("([^,]+)$"):lower():gsub("%s+", "")
			local expectedAlt, expectedCtrl, expectedMeta, expectedShift = false, false, false, false
			local anyModifiers = false
			while true do
				if keySet:find("^any%+") then
					anyModifiers = true
					keySet = keySet:sub(5)
				elseif keySet:find("^%*%+") then
					anyModifiers = true
					keySet = keySet:sub(3)
				elseif keySet:find("^alt%+") then
					expectedAlt = true
					keySet = keySet:sub(5)
				elseif keySet:find("^a%+") then
					expectedAlt = true
					keySet = keySet:sub(3)
				elseif keySet:find("^ctrl%+") then
					expectedCtrl = true
					keySet = keySet:sub(6)
				elseif keySet:find("^c%+") then
					expectedCtrl = true
					keySet = keySet:sub(3)
				elseif keySet:find("^meta%+") then
					expectedMeta = true
					keySet = keySet:sub(6)
				elseif keySet:find("^m%+") then
					expectedMeta = true
					keySet = keySet:sub(3)
				elseif keySet:find("^shift%+") then
					expectedShift = true
					keySet = keySet:sub(7)
				elseif keySet:find("^s%+") then
					expectedShift = true
					keySet = keySet:sub(3)
				elseif keySet:find("^up%+") then
					keySet = keySet:sub(4)
				elseif keySet:find("^u%+") then
					keySet = keySet:sub(3)
				else
					break
				end
			end
			if
				anyModifiers
				or (alt == expectedAlt and ctrl == expectedCtrl and meta == expectedMeta and shift == expectedShift)
			then
				return true
			end
		end
	end
	return false
end

state.handleMapmarkAction = function(_, _, _, _, _, _, actions, key, scanCode)
	if not state.mapActionMatchesCurrentModifiers("drawlabel", actions) then
		return false
	end
	local x, y, z = state.getMapmarkWorldPosition()
	if x and y and z then
		state.stopMapDraw()
		state.startMapmarkInput(x, y, z, key, scanCode, true)
	end
	return true
end

state.handleMapDrawAction = function(_, _, _, _, _, release, actions, key, scanCode)
	if release then
		if state.mapDrawActive and (key == state.mapDrawKey or (scanCode and scanCode == state.mapDrawScanCode)) then
			state.stopMapDraw()
			return true
		end
		return false
	end
	if not state.mapActionMatchesCurrentModifiers("drawinmap", actions) then
		return false
	end
	if state.mapActionMatchesCurrentModifiers("drawlabel", actions) then
		return false
	end
	if not state.mapDrawActive and not Spring.IsGUIHidden() then
		state.mapDrawActive = true
		state.mapDrawKey = key
		state.mapDrawScanCode = scanCode
		state.mapDrawLastX = nil
		state.mapDrawLastZ = nil
		state.mapDrawLastLeftClickTime = 0
	end
	return true
end

state.stopMapDraw = function()
	state.mapDrawActive = false
	state.mapDrawKey = nil
	state.mapDrawScanCode = nil
	state.mapDrawLastX = nil
	state.mapDrawLastZ = nil
end

state.isMapDrawKeyPressed = function()
	if state.mapDrawKey and Spring.GetKeyState(state.mapDrawKey) then
		return true
	end
	return state.mapDrawScanCode ~= nil and Spring.GetPressedScans()[state.mapDrawScanCode] and true or false
end

local function ensureInputHistoryDraft()
	if #inputHistory == 0 or inputHistory[#inputHistory] ~= "" then
		inputHistory[#inputHistory + 1] = ""
	end
	__spectator_chat_inputHistoryCurrent = #inputHistory
end

local function commitInputHistory(text)
	if not text or text == "" then
		ensureInputHistoryDraft()
		return
	end

	if #inputHistory > 0 and inputHistory[#inputHistory] == "" then
		table.remove(inputHistory, #inputHistory)
	end

	for i = #inputHistory, 1, -1 do
		if inputHistory[i] == text then
			table.remove(inputHistory, i)
			break
		end
	end

	inputHistory[#inputHistory + 1] = text
	inputHistory[#inputHistory + 1] = ""
	__spectator_chat_inputHistoryCurrent = #inputHistory
end

function state.getInputTextWidth(text, fontSize, usedFont, isCmd)
	if isCmd then
		return usedFont:GetTextWidth(text) * fontSize
	end
	return ChatEmoji.GetRichTextWidth(text, fontSize, usedFont)
end

function state.closeEmojiPicker()
	state.emojiPickerOpen = false
	state.emojiPickerRect = nil
	state.emojiPickerPressFromButton = false
	state.emojiPickerOpenBeforePress = false
end

function state.drawEmojiPickerButton(rect, iconSize)
	if not rect then
		return
	end
	local uvInset = ChatEmoji.GetTexcoordInset()
	glColor(0, 0, 0, state.emojiPickerOpen and 0.42 or 0.26)
	__spectator_chat_RectRound(rect[1], rect[2], rect[3], rect[4], __spectator_chat_elementCorner * 0.6, 0, 1, 1, 0)
	glColor(1, 1, 1, 0.05)
	gl.Rect(rect[3] - 1, rect[2], rect[3], rect[4])
	if state.emojiButtonTexture then
		local inset = floor(iconSize * 0.18)
		glColor(1, 1, 1, 1)
		gl.Texture(state.emojiButtonTexture)
		gl.TexRect(
			rect[1] + inset,
			rect[2] + inset,
			rect[3] - inset,
			rect[4] - inset,
			uvInset,
			1 - uvInset,
			1 - uvInset,
			uvInset
		)
		gl.Texture(false)
	end
end

function state.drawEmojiPickerGrid(inputAlpha, inputFontSize)
	if not state.emojiPickerOpen or not state.emojiButtonRect then
		state.emojiPickerRect = nil
		return
	end

	local pickerColumns = mathMin(8, #emojiAutocompleteAliases)
	local pickerPadding = floor(__spectator_chat_elementPadding * 1.1)
	local pickerItemSize = floor(inputFontSize * 1.7)
	local pickerRows = math.ceil(#emojiAutocompleteAliases / pickerColumns)
	local pickerWidth = (pickerColumns * pickerItemSize) + ((pickerColumns + 1) * pickerPadding)
	local pickerHeight = (pickerRows * pickerItemSize) + ((pickerRows + 1) * pickerPadding)
	local pickerRight = state.emojiButtonRect[3]
	local pickerLeft = pickerRight - pickerWidth
	local pickerTop = state.emojiButtonRect[2] - pickerPadding
	local pickerBottom = pickerTop - pickerHeight
	local iconInset = floor(pickerItemSize * 0.14)
	local uvInset = ChatEmoji.GetTexcoordInset()

	local dx, dy = S.minimapPopupOffset(pickerLeft, pickerBottom, pickerRight, pickerTop, vsx, vsy)
	if not dx then
		state.emojiPickerRect = nil
		return
	end
	pickerLeft, pickerRight = pickerLeft + dx, pickerRight + dx
	pickerBottom, pickerTop = pickerBottom + dy, pickerTop + dy
	state.emojiPickerRect = { pickerLeft, pickerBottom, pickerRight, pickerTop }
	state.emojiPickerItemSize = pickerItemSize
	state.emojiPickerColumns = pickerColumns
	state.emojiPickerPadding = pickerPadding
	glColor(0, 0, 0, inputAlpha * 1.12)
	__spectator_chat_RectRound(pickerLeft, pickerBottom, pickerRight, pickerTop, __spectator_chat_elementCorner * 0.7, 0, 0, 1, 1)
	for i = 1, #emojiAutocompleteAliases do
		local col = (i - 1) % pickerColumns
		local row = math.floor((i - 1) / pickerColumns)
		local iconLeft = pickerLeft + pickerPadding + (col * (pickerItemSize + pickerPadding))
		local iconBottom = pickerTop - pickerPadding - pickerItemSize - (row * (pickerItemSize + pickerPadding))
		local iconRight = iconLeft + pickerItemSize
		local iconTop = iconBottom + pickerItemSize
		local texturePath = ChatEmoji.GetImagePath(emojiAutocompleteAliases[i])
		if texturePath then
			gl.Texture(false)
			glColor(1, 1, 1, 0.08)
			__spectator_chat_RectRound(iconLeft, iconBottom, iconRight, iconTop, __spectator_chat_elementCorner * 0.35, 1, 1, 1, 1)
			glColor(1, 1, 1, 1)
			gl.Texture(texturePath)
			gl.TexRect(
				iconLeft + iconInset,
				iconBottom + iconInset,
				iconRight - iconInset,
				iconTop - iconInset,
				uvInset,
				1 - uvInset,
				1 - uvInset,
				uvInset
			)
			gl.Texture(false)
		end
	end
	gl.Texture(false)
end

function state.getEmojiPickerHoverRect(x, y)
	if not state.emojiPickerOpen or not state.emojiPickerRect then
		return nil
	end
	if
		not math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)
	then
		return nil
	end
	local localX = x - state.emojiPickerRect[1] - state.emojiPickerPadding
	local localY = state.emojiPickerRect[4] - y - state.emojiPickerPadding
	local stride = state.emojiPickerItemSize + state.emojiPickerPadding
	local col = math.floor(localX / stride)
	local row = math.floor(localY / stride)
	if col < 0 or col >= state.emojiPickerColumns or row < 0 then
		return nil
	end
	if (localX % stride) >= state.emojiPickerItemSize or (localY % stride) >= state.emojiPickerItemSize then
		return nil
	end
	local index = (row * state.emojiPickerColumns) + col + 1
	if not emojiAutocompleteAliases[index] then
		return nil
	end
	local iconLeft = state.emojiPickerRect[1] + state.emojiPickerPadding + (col * stride)
	local iconBottom = state.emojiPickerRect[4] - state.emojiPickerPadding - state.emojiPickerItemSize - (row * stride)
	return index, iconLeft, iconBottom, iconLeft + state.emojiPickerItemSize, iconBottom + state.emojiPickerItemSize
end

function state.getEmojiAliasDeleteLength(cursorPos, backwards)
	if backwards then
		if cursorPos <= 0 then
			return 0
		end
		local leftText = utf8.sub(inputText, 1, cursorPos)
		local aliasToken = leftText:match("(:[^:%s]+:)$")
		if aliasToken and ChatEmoji.GetImagePath(aliasToken) then
			return #aliasToken
		end
		return 0
	end
	if cursorPos >= utf8.len(inputText) then
		return 0
	end
	local rightText = utf8.sub(inputText, cursorPos + 1)
	local aliasToken = rightText:match("^(:[^:%s]+:)")
	if aliasToken and ChatEmoji.GetImagePath(aliasToken) then
		return #aliasToken
	end
	return 0
end

local function commonUnitName(unitIDs)
	local commonUnitDefID = nil
	for _, unitID in pairs(unitIDs) do
		local unitDefID = Spring.GetUnitDefID(unitID)

		-- unitDefID will be nil if shared units are visible only as unidentified radar dots
		-- (when spectating with PlayerView ON from enemy team's point of view)
		if not unitDefID or (commonUnitDefID and unitDefID ~= commonUnitDefID) then
			return #unitIDs > 1 and "units" or "unit"
		end

		commonUnitDefID = unitDefID
	end
	return unitTranslatedHumanName[commonUnitDefID]
end

-- Helper function to clean user text input
local function cleanUserText(text)
	-- Filter occasional starting space
	if ssub(text, 1, 1) == " " then
		text = ssub(text, 2)
	end
	-- Filter color codes from user input
	return stripColorCodes(text)
end

-- Helper function to check if spectator messages should be hidden
local function shouldHideSpecMessage()
	-- Check config values directly to ensure we have the latest settings
	local currentHideSpecChat = (Spring.GetConfigInt("HideSpecChat", 0) == 1)
	local currentHideSpecChatPlayer = (Spring.GetConfigInt("HideSpecChatPlayer", 1) == 1)
	return currentHideSpecChat and (not currentHideSpecChatPlayer or not mySpec)
end

-- Helper function to extract channel prefix and apply color
local function extractChannelPrefix(text)
	if sfind(text, "Allies: ", nil, true) == 1 then
		return ssub(text, 9), "allies"
	elseif sfind(text, "Spectators: ", nil, true) == 1 then
		return ssub(text, 13), "spectators"
	elseif sfind(text, "Private: ", nil, true) == 1 then
		return ssub(text, 10), "private"
	end
	return text, "all"
end

local function getChannelScopeLabel(channelScope)
	if channelScope == "ALL" then
		return "[" .. i18nStrings.channelScopeAll .. "]"
	elseif channelScope == "TEAM" then
		return "[" .. i18nStrings.channelScopeTeam .. "]"
	elseif channelScope == "SPEC" then
		return "[" .. i18nStrings.channelScopeSpec .. "]"
	end
	return "[" .. channelScope .. "]"
end

-- Helper function to get colored player name
local function getColoredPlayerName(name, gameFrame, isSpectator)
	local displayName = (playernames[name] and playernames[name][7]) or name
	if isSpectator then
		local formerTeamColor = playernames[name] and playernames[name][5]
		local becameSpectatorFrame = playernames[name] and playernames[name][8]
		local likelyFormerPlayer = false
		if formerTeamColor and becameSpectatorFrame then
			likelyFormerPlayer = true
		elseif formerTeamColor and playernames[name] then
			local teamID = playernames[name][3]
			if teamID and teamID ~= Spring.GetGaiaTeamID() then
				local _, leader = spGetTeamInfo(teamID, false)
				if leader == playernames[name][4] then
					likelyFormerPlayer = true
				end
			end
		end
		if likelyFormerPlayer then
			local teamColor = colorSpecStr
			if ColorString then
				if not mySpec and anonymousMode ~= "disabled" then
					teamColor = ColorString(anonymousTeamColor[1], anonymousTeamColor[2], anonymousTeamColor[3])
						or colorSpecStr
				else
					teamColor = ColorString(formerTeamColor[1], formerTeamColor[2], formerTeamColor[3]) or colorSpecStr
				end
			end
			return colorSpecStr .. displayName, getChannelScopeLabel("SPEC"), teamColor .. "■"
		end
		return colorSpecStr .. displayName, getChannelScopeLabel("SPEC")
	end
	return getPlayerColorString(name, gameFrame) .. displayName
end

-- Helper function to format system message with player name
local function formatSystemMessage(i18nKey, playername, gameFrame, lineColor, extraParams)
	local params = extraParams or {}
	local displayName = (playernames[playername] and playernames[playername][7]) or playername
	params.name = getPlayerColorString(playername, gameFrame) .. displayName
	params.textColor = lineColor
	return BAR.I18N(i18nKey, params)
end

local function processAddConsoleLine(gameFrame, line, orgLineID, reprocessID)
	local orgLine = line
	local name = ""
	local nameText = ""
	local nameTag, formerTeamSquare
	local text = ""
	local lineType = 0
	local bypassThisMessage = false
	local skipThisMessage = false
	local textcolor, c
	local channelScope = nil

	-- player message
	if playernames[ssub(line, 2, (sfind(line, "> ", nil, true) or 1) - 1)] ~= nil then
		lineType = LineTypes.Player
		name = ssub(line, 2, sfind(line, "> ", nil, true) - 1)
		text = ssub(line, slen(name) + 4)

		local channel
		text, channel = extractChannelPrefix(text)
		text = cleanUserText(text)
		if channel == "all" then
			channelScope = "ALL"
		elseif channel == "allies" then
			channelScope = "TEAM"
		elseif channel == "spectators" then
			channelScope = "SPEC"
		elseif channel == "private" then
			channelScope = "PRIVATE"
		end

		if channel == "allies" then
			c = teamChatColor(playernames[name][1])
		elseif channel == "spectators" then
			c = colorSpecStr
		else
			c = ColorString(colorOther[1], colorOther[2], colorOther[3])
		end

		nameText = getColoredPlayerName(name, gameFrame, false)
		line = c .. text

	-- spectator message
	elseif
		playernames[ssub(line, 2, (sfind(line, "] ", nil, true) or 1) - 1)] ~= nil
		or playernames[ssub(line, 2, (sfind(line, " (replay)] ", nil, true) or 1) - 1)] ~= nil
	then
		lineType = LineTypes.Spectator
		if playernames[ssub(line, 2, (sfind(line, "] ", nil, true) or 1) - 1)] ~= nil then
			name = ssub(line, 2, sfind(line, "] ", nil, true) - 1)
			text = ssub(line, slen(name) + 4)
		else
			name = ssub(line, 2, sfind(line, " (replay)] ", nil, true) - 1)
			text = ssub(line, slen(name) + 13)
		end

		skipThisMessage = shouldHideSpecMessage()

		local channel
		text, channel = extractChannelPrefix(text)
		text = cleanUserText(text)
		if channel == "all" then
			channelScope = "ALL"
		elseif channel == "spectators" then
			channelScope = "SPEC"
		elseif channel == "private" then
			channelScope = "PRIVATE"
		end
		c = (channel == "all" or channel == "private") and ColorString(colorOther[1], colorOther[2], colorOther[3])
			or colorSpecStr

		nameText, nameTag, formerTeamSquare = getColoredPlayerName(name, gameFrame, true)
		line = c .. text

	-- point
	elseif playernames[ssub(line, 1, (sfind(line, " added point: ", nil, true) or 1) - 1)] ~= nil then
		lineType = LineTypes.Mapmark
		name = ssub(line, 1, sfind(line, " added point: ", nil, true) - 1)
		text = ssub(line, slen(name .. " added point: ") + 1)
		text = cleanUserText(text)

		if text == "" then
			text = "Look here!"
		end

		local spectator = playernames[name] and playernames[name][2] or false
		if spectator then
			skipThisMessage = shouldHideSpecMessage()
			textcolor = colorSpecStr
		else
			textcolor = playernames[name][1] == __spectator_chat_myAllyTeamID and colorAllyStr or colorOtherAllyStr
		end

		nameText, nameTag, formerTeamSquare = getColoredPlayerName(name, gameFrame, spectator)
		line = textcolor .. text

	-- battleroom message
	elseif ssub(line, 1, 1) == ">" then
		lineType = LineTypes.Spectator
		text = ssub(line, 3)
		if ssub(line, 1, 3) == "> <" then -- player speaking in battleroom
			local i = sfind(ssub(line, 4, slen(line)), ">", nil, true)
			if i then
				name = ssub(line, 4, i + 2)
				text = ssub(line, i + 5)
			else
				name = "unknown "
			end
		else
			bypassThisMessage = true
		end

		local spectator = playernames[name] and playernames[name][2] or false
		skipThisMessage = hideSpecChat
			and (not playernames[name] or spectator)
			and (not hideSpecChatPlayer or not mySpec)
		text = cleanUserText(text)

		nameText = colorGameStr .. "<" .. (playernames[name] and playernames[name][7] or name) .. ">"
		line = colorGameStr .. text

		-- units given
	elseif playernames[ssub(line, 1, (sfind(line, " shared units to ", nil, true) or 1) - 1)] ~= nil then
		lineType = LineTypes.System

		-- Player1 shared units to Player2: 5 Wind Turbine
		local format = "(.+) shared units to (.+): (.+)"
		local oldTeamName, newTeamName, shareDesc = string.match(line, format)

		-- shared 5 Wind Turbine to Player2
		if newTeamName and newTeamName ~= "" and shareDesc and shareDesc ~= "" then
			local displayName = (playernames[newTeamName] and playernames[newTeamName][7]) or newTeamName
			text = msgColor
				.. BAR.I18N("ui.unitShare.shared", {
					units = msgHighlightColor .. shareDesc:gsub("%f[%a]Advanced%f[%A]", "Adv"):gsub("%f[%a]Construction%f[%A]", "Con") .. msgColor,
					name = getPlayerColorString(newTeamName, gameFrame) .. displayName,
				})
		end

		nameText = getColoredPlayerName(oldTeamName, gameFrame, false)
		line = text

	-- console chat
	else
		lineType = LineTypes.Console
		local lineColor = ""

		-- Define bypass patterns to avoid repetitive checks
		local bypassPatterns = {
			"Input grabbing is ",
			" to access the quit menu",
			"VSync::SetInterval",
			" now spectating team ",
			"TotalHideLobbyInterface, ",
			"HandleLobbyOverlay",
			"Chobby]",
			"liblobby]",
			"[LuaMenu",
			"ClientMessage]",
			"ServerMessage]",
			"->",
			"-> Version",
			"ClientReadNet",
			"Address",
			"self%-destruct in ",
			"Set UnitIconScaleUI to ", -- options re-apply the resolution-adjusted icon scale on load and resize
		}

		-- Check bypass patterns
		for _, pattern in ipairs(bypassPatterns) do
			if sfind(line, pattern, nil, true) then
				bypassThisMessage = true
				break
			end
		end

		if not bypassThisMessage then
			if
				sfind(line, "server=[0-9a-z][0-9a-z][0-9a-z][0-9a-z]")
				or sfind(line, "client=[0-9a-z][0-9a-z][0-9a-z][0-9a-z]")
			then
				bypassThisMessage = true
			elseif sfind(line, "could not load sound", nil, true) then
				if soundErrors[line] or #soundErrors > soundErrorsLimit then
					bypassThisMessage = true
				else
					soundErrors[line] = true
				end
			elseif gameOver and sfind(line, "left the game", nil, true) then
				bypassThisMessage = true
			elseif ssub(line, 1, 6) == "[i18n]" or ssub(line, 1, 6) == "[Font]" then
				lineColor = msgColor
			elseif sfind(line, "Wrong network version", nil, true) then
				local n = sfind(line, "Message", nil, true)
				if n then
					line = ssub(line, 1, n - 3)
				end
			elseif sfind(line, " paused the game", nil, true) then
				if not orgLineID then -- a reprocessed line was shown
					state.gadgetPaused = (Spring.GetGameRulesParam("gamePaused") or 0) == 1
					bypassThisMessage = state.gadgetPaused
				end
				if not bypassThisMessage then
					lineColor = "\255\225\225\255"
					local playername = ssub(line, 1, sfind(line, " paused the game", nil, true) - 1)
					line = formatSystemMessage("ui.chat.pausedthegame", playername, gameFrame, lineColor)
				end
			elseif sfind(line, " unpaused the game", nil, true) then
				if state.gadgetPaused and not orgLineID then
					state.gadgetPaused = false
					bypassThisMessage = true
				else
					lineColor = "\255\225\255\225"
					local playername = ssub(line, 1, sfind(line, " unpaused the game", nil, true) - 1)
					line = formatSystemMessage("ui.chat.unpausedthegame", playername, gameFrame, lineColor)
				end
			elseif sfind(line, "Sync error for", nil, true) then
				local playername = ssub(line, 16, sfind(line, " in frame", nil, true) - 1)
				lineColor = (playernames[playername] and not playernames[playername][2]) and "\255\255\133\133"
					or "\255\255\200\200"
				line = formatSystemMessage("ui.chat.syncerrorfor", playername, gameFrame, lineColor)
			elseif sfind(line, " is lagging behind", nil, true) then
				local playername = ssub(line, 1, sfind(line, " is lagging behind", nil, true) - 1)
				lineColor = (playernames[playername] and not playernames[playername][2]) and "\255\255\133\133"
					or "\255\255\200\200"
				line = formatSystemMessage("ui.chat.laggingbehind", playername, gameFrame, lineColor)
			elseif sfind(line, "Connection attempt from ", nil, true) then
				lineColor = msgHighlightColor
				local startPos, endPos = sfind(line, "Connection attempt from ", nil, true)
				local playername = ssub(line, endPos + 1)
				local spectator = (playernames[playername] and playernames[playername][2])
						and msgColor .. " (" .. BAR.I18N("ui.chat.spectator") .. ")"
					or ""
				-- Format message and append spectator suffix if needed
				local params = { textColor = lineColor, textColor2 = msgColor }
				params.name = getPlayerColorString(playername, gameFrame) .. playername .. spectator
				line = BAR.I18N("ui.chat.connectionattemptfrom", params)
			elseif sfind(line, "left the game:  normal quit", nil, true) then
				local isSpec = sfind(line, "Spectator", nil, true)
				local playername = ssub(line, isSpec and 11 or 8, sfind(line, " left the game", nil, true) - 1)
				lineColor = isSpec and msgHighlightColor or "\255\255\133\133"
				local spectator = isSpec and msgColor .. " (" .. BAR.I18N("ui.chat.spectator") .. ")" or ""
				line = formatSystemMessage(
					"ui.chat.leftthegamenormal",
					playername,
					gameFrame,
					lineColor,
					{ textColor2 = isSpec and msgColor or lineColor }
				)
				if spectator ~= "" then
					-- Append spectator suffix
					line = line .. spectator:gsub(getPlayerColorString(playername, gameFrame) .. playername, "")
				end
			elseif sfind(line, "left the game:  timeout", nil, true) then
				local isSpec = sfind(line, "Spectator", nil, true)
				local playername = ssub(line, isSpec and 11 or 8, sfind(line, " left the game", nil, true) - 1)
				lineColor = isSpec and msgHighlightColor or "\255\255\133\133"
				local spectator = isSpec and msgColor .. " (" .. BAR.I18N("ui.chat.spectator") .. ")" or ""
				line = formatSystemMessage(
					"ui.chat.leftthegametimeout",
					playername,
					gameFrame,
					lineColor,
					{ textColor2 = isSpec and msgColor or lineColor }
				)
				if spectator ~= "" then
					-- Append spectator suffix
					line = line .. spectator:gsub(getPlayerColorString(playername, gameFrame) .. playername, "")
				end
			elseif sfind(line, "Error", nil, true) then
				lineColor = "\255\255\133\133"
			elseif sfind(line, "Warning", nil, true) then
				lineColor = "\255\255\190\170"
			elseif sfind(line, "Failed to load", nil, true) then
				lineColor = "\255\200\200\255"
			elseif
				sfind(line, "Loaded ", nil, true)
				or sfind(ssub(line, 1, 25), "Loading ", nil, true)
				or sfind(ssub(line, 1, 25), "Loading: ", nil, true)
			then
				lineColor = "\255\200\255\200"
			elseif sfind(line, "Removed: ", nil, true) or sfind(line, "Removed widget: ", nil, true) then
				lineColor = "\255\255\230\200"
			end
		end

		if string.byte(line, 1) ~= 255 then
			line = (lineColor ~= "" and lineColor or colorConsoleStr) .. line
		end
	end

	if not bypassThisMessage then
		-- bot command or player ID message
		if (ssub(text, 1, 1) == "!" and ssub(text, 1, 2) ~= "!!") or sfind(line, "My player ID is", nil, true) then
			bypassThisMessage = true
		end

		if not bypassThisMessage and line ~= "" then
			if name ~= "" and ignoredAccounts[name] then
				skipThisMessage = true
			end
			if not orgLineID then
				local index = #orgLines + 1
				orgLineID = state.orgLineOffset + index
				orgLines[index] = { gameFrame, orgLine }
				-- if your name has been mentioned, pass it on
				if lineType > 0 and WG.logo and sfind(text, myName, nil, true) then
					WG.logo.mention()
				end
			end
			if lineType < 1 then
				addConsoleLine(gameFrame, lineType, line, orgLineID, reprocessID)
			else
				addChatLine(
					gameFrame,
					lineType,
					name,
					nameText,
					line,
					orgLineID,
					skipThisMessage,
					reprocessID,
					nil,
					channelScope,
					nameTag,
					formerTeamSquare
				)
			end
		end
	end
end

local function addLastUnitShareMessage(gameFrame)
	if not __spectator_chat_lastUnitShare then
		return
	end
	for _, unitShare in pairs(__spectator_chat_lastUnitShare) do
		-- half a second: shares from one action can be spread over several sim frames by the network
		if gameFrame - unitShare.frame < 15 then
			return
		end
	end
	for _, unitShare in pairs(__spectator_chat_lastUnitShare) do
		local oldTeamName = teamNames[unitShare.oldTeamID]
		local newTeamName = teamNames[unitShare.newTeamID]
		if oldTeamName and newTeamName then
			local shareDescription = commonUnitName(unitShare.unitIDs)
			if #unitShare.unitIDs > 1 then
				shareDescription = #unitShare.unitIDs .. " " .. shareDescription
			end
			-- Player1 shared units to Player2: 5 Wind Turbine
			__spectator_chat_lastLineUnitShare = unitShare
			local line = oldTeamName .. " shared units to " .. newTeamName .. ": " .. shareDescription
			spEcho(line)
		end
	end
	__spectator_chat_lastUnitShare = nil
end

function widget:UnitTaken(unitID, _, oldTeamID, newTeamID)
	local oldAllyTeamID = select(6, spGetTeamInfo(oldTeamID))
	local newAllyTeamID = select(6, spGetTeamInfo(newTeamID))

	local allyTeamShare = (oldAllyTeamID == __spectator_chat_myAllyTeamID and newAllyTeamID == __spectator_chat_myAllyTeamID)
	local selfShare = (oldTeamID == newTeamID) -- may happen if took other player

	local _, _, _, captureProgress, _ = Spring.GetUnitHealth(unitID)
	local captured = (captureProgress == 1)
	if (not mySpec and not allyTeamShare) or selfShare or captured then
		return
	end

	-- units shared by the Share Unit command (luarules/gadgets/cmd_share_unit.lua) aren't announced
	-- when used as part of a factory rally. Otherwise, it would spam the chat.
	if Spring.GetUnitRulesParam(unitID, "isRallyShare") then
		return
	end

	if not __spectator_chat_lastUnitShare then
		__spectator_chat_lastUnitShare = {}
	end

	-- I think it's possible for multiple teams to share in the same frame?
	local key = oldTeamID .. "to" .. newTeamID

	if not __spectator_chat_lastUnitShare[key] then
		__spectator_chat_lastUnitShare[key] = {
			oldTeamID = oldTeamID,
			newTeamID = newTeamID,
			unitIDs = {},
			frame = spGetGameFrame(),
		}
	end
	__spectator_chat_lastUnitShare[key].unitIDs[#__spectator_chat_lastUnitShare[key].unitIDs + 1] = unitID
	__spectator_chat_lastUnitShare[key].frame = spGetGameFrame()
end

local uiSec = 0
function widget:GameFrame(gameFrame)
	addLastUnitShareMessage(gameFrame)
end

-- After game over the engine stops watching the connection, and chat sent over a closed one just vanishes.
-- The server sends each player's info every 2 seconds, also while paused: silence means it is gone.
function state.watchServerLink(dt)
	local traffic = Spring.GetPlayerTraffic(Spring.GetMyPlayerID())
	if traffic ~= state.serverTraffic then
		state.serverTraffic, state.serverSilence = traffic, 0
	else
		state.serverSilence = state.serverSilence + dt
	end
	local gone = traffic > 0 and state.serverSilence > 6
	if gone ~= state.serverGone then
		state.serverGone = gone
		__spectator_chat_updateTextInputDlist = true
	end
end

function widget:Update(dt)
	state.pruneScouterHistory()
	if gameOver and not Spring.IsReplay() then
		state.watchServerLink(dt)
	end

	-- The key's release can go to a text owner or RmlUi instead of reaching this widget.
	if state.mapDrawActive and not state.isMapDrawKeyPressed() then
		state.stopMapDraw()
	end

	if inputMode == "label" and state.mapmarkTriggerDown then
		if state.areMapmarkTriggerKeysPressed() == false then
			state.finishMapmarkTriggerWait()
		end
	elseif inputMode == "label" and state.mapmarkTextInputPending then
		state.mapmarkTextInputPending = false
		inputText = ""
		__spectator_chat_inputTextPosition = 0
		inputSelectionStart = nil
		if state.mapmarkHistoryDraftIndex ~= nil then
			inputHistory[state.mapmarkHistoryDraftIndex] = ""
		end
		Spring.SDLStartTextInput()
		__spectator_chat_updateTextInputDlist = true
	end

	cursorBlinkTimer = cursorBlinkTimer + dt
	if cursorBlinkTimer > cursorBlinkDuration then
		cursorBlinkTimer = 0
	end

	uiSec = uiSec + dt
	if uiSec > 1 then
		uiSec = 0

		-- the top bar can change its bottom after the chat placed itself under it (a top bar laid
		-- out later, or one taking over from another): follow it
		local area = WG.topbar and WG.topbar.GetPosition and WG.topbar.GetPosition()
		local moved = area and (not __spectator_chat_topbarArea or area[1] ~= __spectator_chat_topbarArea[1] or area[2] ~= __spectator_chat_topbarArea[2])
		if moved and widget.ViewResize then
			widget:ViewResize(vsx, vsy)
		end

		-- restore pregame reconnection messages
		--if prevOrgLines and Spring.GetGameRulesParam("GameID") then
		--	if prevGameID == Spring.GetGameRulesParam("GameID") then
		--		orgLines = prevOrgLines
		--	end
		--	prevOrgLines = nil
		--	prevGameID = nil
		--
		--	chatLines = {}
		--	consoleLines = {}
		--	for orgLineID, params in ipairs(orgLines) do
		--		processAddConsoleLine(params[1], params[2], orgLineID)
		--	end
		--	setCurrentChatLine(#chatLines)
		--end

		-- detect team colors changes
		local changedPlayers = {}
		local teams = Spring.GetTeamList()
		for i = 1, #teams do
			local r, g, b = spGetTeamColor(teams[i])
			if teamColorKeys[teams[i]] ~= r .. "_" .. g .. "_" .. b then
				teamColorKeys[teams[i]] = r .. "_" .. g .. "_" .. b
				for _, playerID in ipairs(Spring.GetPlayerList(teams[i])) do
					local name = spGetPlayerInfo(playerID, false)
					name = (
						(WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)
					) or name
					changedPlayers[name] = true
				end
			end
		end
		if WG.ignoredAccounts then
			-- unhide chats from players that used to be ignored
			for accountID_or_name, _ in pairs(ignoredAccounts) do
				if not WG.ignoredAccounts[accountID_or_name] then
					for i = 1, #chatLines do
						if chatLines[i].playerName == accountID_or_name then
							chatLines[i].ignore = nil
							state.uiDirty = true
						end
					end
				end
			end
			-- hide chats from players that are now ignored
			for accountID_or_name, _ in pairs(WG.ignoredAccounts) do
				if not ignoredAccounts[accountID_or_name] then
					for i = 1, #chatLines do
						if chatLines[i].playerName == accountID_or_name and not chatLines[i].shareToMe then
							chatLines[i].ignore = true
							state.uiDirty = true
						end
					end
				end
			end
			ignoredAccounts = table.copy(WG.ignoredAccounts)
		end

		-- add settings option commands
		if not __spectator_chat_addedOptionsList and WG.options and WG.options.getOptionsList then
			local optionsList = WG.options.getOptionsList()
			if optionsList and #optionsList > 0 then
				__spectator_chat_addedOptionsList = true
				for i, option in ipairs(optionsList) do
					autocompleteCommands[#autocompleteCommands + 1] = "option " .. option
				end
			end
		end
	end

	local x, y, _ = spGetMouseState()

	if __spectator_chat_topbarArea then
		scrollingPosY = floor(
			__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
		) / vsy
	end

	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
	if WG.topbar and WG.topbar.showingQuit() then
		historyMode = false
		setCurrentChatLine(#chatLines)
	elseif math_isInRect(x, y, activationArea[1], activationArea[2], activationArea[3], activationArea[4]) then
		local alt, ctrl, meta, shift = Spring.GetModKeyState()
		local _, actCmdID, _, _ = spGetActiveCommand()
		if showHistoryWhenCtrlShift and ctrl and shift and not actCmdID then
			if
				math_isInRect(
					x,
					y,
					__spectator_chat_consoleActivationArea[1],
					__spectator_chat_consoleActivationArea[2],
					__spectator_chat_consoleActivationArea[3],
					__spectator_chat_consoleActivationArea[4]
				)
			then
				historyMode = "console"
			else
				historyMode = "chat"
			end
			maxLinesScroll = maxLinesScrollFull
		end
	elseif
		historyMode
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[2]
		)
	then
		-- do nothing
	else
		if not showHistoryWhenChatInput or not showTextInput then
			historyMode = false
			setCurrentChatLine(#chatLines)
		end
	end
end

function widget:RecvLuaMsg(msg, playerID)
	if msg:sub(1, 18) == "LobbyOverlayActive" then
		__spectator_chat_chobbyInterface = (msg:sub(1, 19) == "LobbyOverlayActive1")
		if not __spectator_chat_chobbyInterface and not state.mapmarkTriggerDown and not state.mapmarkTextInputPending then
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end
	elseif sfind(msg, "gui_chat:chataction:", 1, true) == 1 then
		-- Every client's handler broadcasts the same list, so only our own copy is used.
		if playerID ~= Spring.GetMyPlayerID() then
			return
		end
		local source, mode, cmd = ssub(msg, 21):match("^([^:]+):([^:]+):?(.*)$")
		if source and mode then
			if mode == "snapshot" then
				state.applyAutocompleteCommandSnapshot(source, cmd or "")
			elseif mode == "clear" then
				clearAutocompleteSource(source)
			elseif mode == "add" and cmd ~= "" then
				addAutocompleteCommand(source, cmd)
			elseif mode == "remove" and cmd ~= "" then
				removeAutocompleteCommand(source, cmd)
			end
		end
	end
end

drawChatInputCursor = function()
	if __spectator_chat_textCursorRect then
		local a = 1 - (cursorBlinkTimer * (1 / cursorBlinkDuration)) + 0.15
		glColor(0.7, 0.7, 0.7, a)
		gl.Rect(__spectator_chat_textCursorRect[1], __spectator_chat_textCursorRect[2], __spectator_chat_textCursorRect[3], __spectator_chat_textCursorRect[4])
		glColor(1, 1, 1, 1)
	end
end

drawChatInput = function()
	if showTextInput then
		if __spectator_chat_topbarArea then
			scrollingPosY = floor(
				__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
			) / vsy
		end
		local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
		local inputFontSize = floor(state.scouterWindow.fontSize * state.scouterWindow.scale)
		local inputHeight = floor(inputFontSize * 2.3)
		local leftOffset = floor(lineHeight * 0.7)
		local distance = (historyMode and inputHeight + __spectator_chat_elementMargin + __spectator_chat_elementMargin or __spectator_chat_elementMargin)
		local isLabel = inputMode == "label"
		local isCmd = not isLabel and ssub(inputText, 1, 1) == "/"
		local usedFont = isCmd and __spectator_chat_font3 or font
		local inputBottom = activationArea[2] + chatlogHeightDiff - distance - inputHeight
		local inputTop = activationArea[2] + chatlogHeightDiff - distance
		local noConnection = state.serverGone and not isLabel and not isCmd
		local modeText = i18nStrings.everyone
		if isLabel then
			modeText = i18nStrings.label
		elseif isCmd then
			modeText = i18nStrings.cmd
		elseif noConnection then
			modeText = i18nStrings.noConnection
		elseif inputMode == "a:" then
			modeText = i18nStrings.allies
		elseif inputMode == "s:" then
			modeText = i18nStrings.spectators
		end
		local modeTextPosX = floor(activationArea[1] + __spectator_chat_elementPadding + __spectator_chat_elementPadding + leftOffset)
		local baseTextPosX =
			floor(modeTextPosX + (usedFont:GetTextWidth(modeText) * inputFontSize) + leftOffset + inputFontSize)
		local showEmojiButton = not isCmd and not isLabel
		local emojiButtonSize = (inputTop - __spectator_chat_elementPadding) - (inputBottom + __spectator_chat_elementPadding)
		local emojiButtonSpacing = floor(__spectator_chat_elementPadding * 1.4)
		local buttonReserve = showEmojiButton and (emojiButtonSize + emojiButtonSpacing + __spectator_chat_elementPadding) or 0
		local x2 = activationArea[3]
		__spectator_chat_updateTextInputDlist = false
		__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
		__spectator_chat_textInputDlist = glCreateList(function()
			local modeTextPosX = floor(activationArea[1] + __spectator_chat_elementPadding + __spectator_chat_elementPadding + leftOffset)
			local baseTextPosX =
				floor(modeTextPosX + (usedFont:GetTextWidth(modeText) * inputFontSize) + leftOffset + inputFontSize)
			local textPosX = baseTextPosX
			local emojiButtonY1 = inputBottom + __spectator_chat_elementPadding
			local emojiButtonY2 = inputTop - __spectator_chat_elementPadding
			local textCursorWidth = 1 + mathFloor(inputFontSize / 14)
			if __spectator_chat_inputTextInsertActive then
				textCursorWidth = mathFloor(textCursorWidth * 5)
			end

			-- background
			local r, g, b, a
			local inputAlpha = state.scouterWindow.opacity
			if showEmojiButton then
				state.emojiButtonRect =
					{ x2 - __spectator_chat_elementPadding - emojiButtonSize, emojiButtonY1, x2 - __spectator_chat_elementPadding, emojiButtonY2 }
			else
				state.emojiButtonRect = nil
				state.emojiPickerOpen = false
				state.emojiPickerRect = nil
			end
			local textCursorPos = floor(
				state.getInputTextWidth(utf8.sub(inputText, 1, __spectator_chat_inputTextPosition), inputFontSize, usedFont, isCmd)
			)
			__spectator_chat_UiElement(activationArea[1], inputBottom, x2, inputTop, nil, nil, nil, nil, nil, nil, nil, nil, inputAlpha)

			-- button background
			state.inputButtonRect = {
				activationArea[1] + __spectator_chat_elementPadding,
				inputBottom + __spectator_chat_elementPadding,
				baseTextPosX - inputFontSize,
				inputTop - __spectator_chat_elementPadding,
			}
			if isCmd then
				r, g, b = 0, 0, 0
			elseif noConnection then
				r, g, b = 0.16, 0, 0
			elseif inputMode == "a:" then
				r, g, b = 0, 0.1, 0
			elseif inputMode == "s:" then
				r, g, b = 0.1, 0.094, 0
			else
				r, g, b = 0, 0, 0
			end
			glColor(r, g, b, 0.3)
			__spectator_chat_RectRound(
				state.inputButtonRect[1],
				state.inputButtonRect[2],
				state.inputButtonRect[3],
				state.inputButtonRect[4],
				__spectator_chat_elementCorner * 0.6,
				1,
				0,
				0,
				1
			)
			glColor(1, 1, 1, 0.033)
			gl.Rect(
				state.inputButtonRect[3] - 1,
				state.inputButtonRect[2],
				state.inputButtonRect[3],
				state.inputButtonRect[4]
			)

			if showEmojiButton then
				state.drawEmojiPickerButton(state.emojiButtonRect, emojiButtonSize)
			end

			-- button text
			usedFont:Begin(true)
			usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
			if isCmd then
				r, g, b = 0.65, 0.65, 0.65
			elseif noConnection then
				r, g, b = 0.9, 0.4, 0.4
			elseif inputMode == "a:" then
				r, g, b = 0.55, 0.72, 0.55
			elseif inputMode == "s:" then
				r, g, b = 0.73, 0.73, 0.54
			else
				r, g, b = 0.7, 0.7, 0.7
			end
			usedFont:SetTextColor(r, g, b, 1)
			usedFont:Print(
				modeText,
				modeTextPosX,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
				inputFontSize,
				"o"
			)

			-- colon
			if not isCmd then
				if noConnection then
					r, g, b = 0.8, 0.36, 0.36
				elseif inputMode == "a:" then
					r, g, b = 0.53, 0.66, 0.53
				elseif inputMode == "s:" then
					r, g, b = 0.66, 0.66, 0.5
				else
					r, g, b = 0.55, 0.55, 0.55
				end
				usedFont:SetTextColor(r, g, b, 1)
				usedFont:Print(
					":",
					state.inputButtonRect[3] - 0.5,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"co"
				)
			end

			-- Keep the caret visible inside the fixed-width input field.
            local clipLeft = textPosX
            local clipRight = x2 - buttonReserve - __spectator_chat_elementPadding
            textPosX = textPosX - math.max(0, textCursorPos - math.max(1, clipRight - clipLeft - textCursorWidth - 2))
            usedFont:End()
            gl.Scissor(mathFloor(clipLeft), mathFloor(inputBottom), math.max(1, mathFloor(clipRight - clipLeft)), math.ceil(inputHeight))
            usedFont:Begin(true)
            -- text selection highlight
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selStartPos =
					floor(state.getInputTextWidth(utf8.sub(inputText, 1, selStart), inputFontSize, usedFont, isCmd))
				local selEndPos =
					floor(state.getInputTextWidth(utf8.sub(inputText, 1, selEnd), inputFontSize, usedFont, isCmd))
				glColor(0.55, 0.55, 0.55, 0.5)
				gl.Rect(
					textPosX + selStartPos,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) - (inputFontSize * 0.6),
					textPosX + selEndPos,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) + (inputFontSize * 0.64)
				)
				glColor(1, 1, 1, 1)
			end

			-- text cursor
			__spectator_chat_textCursorRect = {
				textPosX + textCursorPos,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) - (inputFontSize * 0.6),
				textPosX + textCursorPos + textCursorWidth,
				activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.5) + (inputFontSize * 0.64),
			}
			--a = 1 - (cursorBlinkTimer * (1 / cursorBlinkDuration)) + 0.15
			--glColor(0.7,0.7,0.7,a)
			--gl.Rect(textPosX + textCursorPos, activationArea[2]+chatlogHeightDiff-distance-(inputHeight*0.5)-(inputFontSize*0.6), textPosX + textCursorPos + textCursorWidth, activationArea[2]+chatlogHeightDiff-distance-(inputHeight*0.5)+(inputFontSize*0.64))
			--glColor(1,1,1,1)

			-- text message
			if isCmd then
				r, g, b = 0.85, 0.85, 0.85
			elseif noConnection then
				r, g, b = 0.6, 0.6, 0.6
			elseif inputMode == "a:" then
				r, g, b = 0.2, 1, 0.2
			elseif inputMode == "s:" then
				r, g, b = 1, 1, 0.2
			else
				r, g, b = 0.95, 0.95, 0.95
			end
			usedFont:End()
			if isCmd then
				usedFont:Begin(true)
				usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
				usedFont:SetTextColor(r, g, b, 1)
				usedFont:Print(
					inputText,
					textPosX,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"o"
				)
				usedFont:End()
			else
				local inputColorPrefix = ColorString and ColorString(r, g, b) or ""
				ChatEmoji.DrawRichText(
					usedFont,
					inputColorPrefix .. inputText,
					textPosX,
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					"o",
					{ 0.22, 0.22, 0.22, 1 }
				)
			end
			usedFont:Begin(true)
			usedFont:SetOutlineColor(0.22, 0.22, 0.22, 1)
			if autocompleteText and autocompleteWords[1] then
				usedFont:SetTextColor(r, g, b, 0.35)
				usedFont:Print(
					autocompleteText,
					textPosX + floor(state.getInputTextWidth(inputText, inputFontSize, usedFont, isCmd)),
					activationArea[2] + chatlogHeightDiff - distance - (inputHeight * 0.61),
					inputFontSize,
					""
				)
			end

			gl.Scissor(false)
			state.drawEmojiPickerGrid(inputAlpha, inputFontSize)

			-- autocomplete multi-suggestions
			if autocompleteText and autocompleteWords[2] then
				--local letters = ''
				--local isCmd = ssub(inputText, 1, 1) == '/'
				--local textWordCount = 0
				--for word in (ssub(inputText, isCmd and 2 or 1)):gmatch("%S+") do
				--	textWordCount = textWordCount + 1
				--	letters = word
				--end

				local letters = state.autocompleteDisplayPrefix
				if not letters then
					letters = getGivecatAutocompletePrefix(inputText)
				end
				if letters == nil then
					letters = ""
					for word in (isCmd and ssub(inputText, 2) or inputText):gmatch("%S+") do
						letters = word
					end
					if ssub(inputText, #inputText) == " " then
						letters = letters .. " "
					elseif prevAutocompleteLetters then
						letters = prevAutocompleteLetters .. letters
					end
				end
				local letterCount = #letters
				local scale = 0.8
				local autocLineHeight = floor(inputFontSize * scale * 1.3)
				local lettersWidth = floor(usedFont:GetTextWidth(letters) * inputFontSize * scale)
				local xPos = floor(textPosX + textCursorPos - lettersWidth)
				local yPos = activationArea[2] + chatlogHeightDiff - distance - inputHeight
				local height = (
					autocLineHeight * mathMin(allowMultiAutocompleteMax, #autocompleteWords - 1) + leftOffset
				) + (#autocompleteWords > allowMultiAutocompleteMax + 1 and autocLineHeight or 0)
				local suggestionRight = x2 - __spectator_chat_elementMargin
				local dx, dy = S.minimapPopupOffset(xPos - leftOffset, yPos - height, suggestionRight, yPos, vsx, vsy)
				if dx then
					xPos, yPos, suggestionRight = xPos + dx, yPos + dy, suggestionRight + dx
					glColor(0, 0, 0, inputAlpha)
					__spectator_chat_RectRound(xPos - leftOffset, yPos - height, suggestionRight, yPos, __spectator_chat_elementCorner * 0.6, 0, 0, 1, 1)
					local addHeight = floor((inputFontSize * scale) * 1.35) - autocLineHeight
					for i, word in ipairs(autocompleteWords) do
						if i > 1 then
							addHeight = addHeight + autocLineHeight
							usedFont:SetTextColor(r, g, b, 0.8)
							usedFont:Print(letters, xPos, yPos - addHeight, inputFontSize * scale, "")
							usedFont:SetTextColor(r, g, b, 0.35)
							if i <= allowMultiAutocompleteMax + 1 then
								usedFont:Print(
									ssub(word, letterCount + 1),
									xPos + lettersWidth,
									yPos - addHeight,
									inputFontSize * scale,
									""
								)
							else
								local text = ""
								for i = 1, #word do
									text = text .. "."
								end
								usedFont:Print(text, xPos + lettersWidth, yPos - addHeight, inputFontSize * scale, "")
								break
							end
						end
					end
				end
			end

			if state.autocompleteInfoText then
				local infoTop = activationArea[2] + chatlogHeightDiff - distance - inputHeight
				local infoHeight = floor(inputFontSize * 1.6)
				local infoBottom = infoTop - infoHeight
				local infoLeft = activationArea[1] + (__spectator_chat_elementPadding * 10)
				local infoTextX = infoLeft + leftOffset
				local infoTextWidth = floor(usedFont:GetTextWidth(state.autocompleteInfoText) * (inputFontSize * 0.92))
				local infoRight = infoTextX + infoTextWidth + leftOffset
				local dx, dy = S.minimapPopupOffset(infoLeft, infoBottom, infoRight, infoTop, vsx, vsy)
				if dx then
					infoLeft, infoRight, infoTextX = infoLeft + dx, infoRight + dx, infoTextX + dx
					infoBottom, infoTop = infoBottom + dy, infoTop + dy
					glColor(0, 0, 0, inputAlpha * 0.9)
					__spectator_chat_RectRound(infoLeft, infoBottom, infoRight, infoTop, __spectator_chat_elementCorner * 0.45, 0, 1, 1, 1)
					usedFont:SetTextColor(r, g, b, 0.62)
					usedFont:Print(
						state.autocompleteInfoText,
						infoTextX,
						infoBottom + floor(infoHeight * 0.34),
						inputFontSize * 0.92,
						"o"
					)
				end
			end

			usedFont:End()
		end)
	end
end

function widget:FontsChanged()
	__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
	__spectator_chat_updateTextInputDlist = true
	state.uiDirty = true
end

-- Commands (area reclaim, build placement, ...) use the mouse and CTRL themselves,
-- so the chat box must not grab the cursor or clicks while one is active.
function state.hasActiveCommand()
	local _, activeCmdID = spGetActiveCommand()
	return activeCmdID ~= nil
end

drawTextInput = function()
	if handleTextInput then
		if showTextInput and (__spectator_chat_updateTextInputDlist or state.inputMinimapRevision ~= S.minimap.revision) then
			state.inputMinimapRevision = S.minimap.revision
			drawChatInput()
		end
		if showTextInput and __spectator_chat_textInputDlist then
			glCallList(__spectator_chat_textInputDlist)
			drawChatInputCursor()
			-- button hover
			local x, y, _ = spGetMouseState()
			if state.hasActiveCommand() then
				return
			end
			local hoveredEmojiIndex, hoverLeft, hoverBottom, hoverRight, hoverTop = state.getEmojiPickerHoverRect(x, y)
			if hoveredEmojiIndex then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.14)
				__spectator_chat_RectRound(hoverLeft, hoverBottom, hoverRight, hoverTop, __spectator_chat_elementCorner * 0.35, 1, 1, 1, 1)
			end
			if
				state.emojiButtonRect
				and math_isInRect(
					x,
					y,
					state.emojiButtonRect[1],
					state.emojiButtonRect[2],
					state.emojiButtonRect[3],
					state.emojiButtonRect[4]
				)
			then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.075)
				__spectator_chat_RectRound(
					state.emojiButtonRect[1],
					state.emojiButtonRect[2],
					state.emojiButtonRect[3],
					state.emojiButtonRect[4],
					__spectator_chat_elementCorner * 0.6,
					1,
					1,
					1,
					1
				)
			end
			if
				inputMode ~= "label"
				and state.inputButtonRect
				and state.inputButtonRect[1]
				and math_isInRect(
					x,
					y,
					state.inputButtonRect[1],
					state.inputButtonRect[2],
					state.inputButtonRect[3],
					state.inputButtonRect[4]
				)
			then
				Spring.SetMouseCursor("cursornormal")
				glColor(1, 1, 1, 0.075)
				__spectator_chat_RectRound(
					state.inputButtonRect[1],
					state.inputButtonRect[2],
					state.inputButtonRect[3],
					state.inputButtonRect[4],
					__spectator_chat_elementCorner * 0.6,
					1,
					0,
					0,
					1
				)
			end
		elseif __spectator_chat_textInputDlist then
			__spectator_chat_textInputDlist = glDeleteList(__spectator_chat_textInputDlist)
		end
	end
end

local function runAutocompleteSet(wordsSet, searchStr, multi, lower)
	autocompleteWords = {}
	local charCount = slen(searchStr)
	for i, word in ipairs(wordsSet) do
		if
			slen(word) > charCount
			and (
				searchStr == ssub(word, 1, charCount)
				or (lower and searchStr:lower() == ssub(word:lower(), 1, charCount))
			)
		then
			autocompleteWords[#autocompleteWords + 1] = word
			if not autocompleteText then
				autocompleteText = ssub(word, charCount + 1)
				if not multi then
					return true
				end
			end
		end
	end
	return autocompleteText ~= nil
end

local loadedAutocompleteCommands = false
__spectator_chat_autocomplete = function(text, fresh)
	if inputMode == "label" then
		autocompleteText = nil
		state.autocompleteInfoText = nil
		state.autocompleteDisplayPrefix = nil
		autocompleteWords = {}
		return
	end

	if not loadedAutocompleteCommands then
		loadedAutocompleteCommands = true
	end
	refreshWidgetAutocompleteCommands()

	autocompleteText = nil
	state.autocompleteInfoText = nil
	state.autocompleteDisplayPrefix = nil
	if fresh then
		autocompleteWords = {}
	end
	if text == "" then
		return
	end
	local letters = ""
	local isCmd = ssub(text, 1, 1) == "/"
	local trailingSpace = ssub(text, -1) == " "
	local rawWords = {}
	local words = {}
	for word in (ssub(text, isCmd and 2 or 1)):gmatch("%S+") do
		rawWords[#rawWords + 1] = word
		words[#words + 1] = word
		letters = word
	end
	if isCmd and rawWords[1] == "set" and ((trailingSpace and #rawWords >= 2) or #rawWords > 2) then
		autocompleteWords = {}
		prevAutocompleteLetters = nil
	end
	if isCmd then
		if rawWords[1] == "luarules" and not state.gadgetAutocompleteRequestSent then
			local hasGadgetActions = false
			for _ in pairs(autocompleteCommandSources.synced) do
				hasGadgetActions = true
				break
			end
			if not hasGadgetActions then
				for _ in pairs(autocompleteCommandSources.unsynced) do
					hasGadgetActions = true
					break
				end
			end
			if not hasGadgetActions then
				state.gadgetAutocompleteRequestSent = true
				requestGadgetAutocompleteCommands()
			end
		end
	end
	local givecatLetters = getGivecatAutocompletePrefix(text)
	-- if there are still suggestions then try to continue before starting fresh with a new word
	if ssub(inputText, #text) == " " then
		letters = letters .. " "
		if autocompleteWords[1] then
			prevAutocompleteLetters = letters
		end
	else
		if prevAutocompleteLetters and autocompleteWords[1] then
			letters = prevAutocompleteLetters .. letters
			if isCmd then
				words = { [1] = letters }
			end
		else
			prevAutocompleteLetters = nil
		end
	end

	-- find autocompleteWords
	local usedCachedAutocompleteSet = false
	if givecatLetters ~= nil then
		state.autocompleteDisplayPrefix = givecatLetters
		runAutocompleteSet(autocompleteGivecatFilters, givecatLetters, allowMultiAutocomplete, true)
		if not autocompleteWords[1] and rawWords[1] == "luarules" and rawWords[2] == "givecat" and #rawWords == 3 then
			runAutocompleteSet(autocompleteUnitCodename, givecatLetters, allowMultiAutocomplete, true)
		end
	elseif autocompleteWords[2] then
		state.autocompleteDisplayPrefix = letters
		usedCachedAutocompleteSet = runAutocompleteSet(autocompleteWords, letters, allowMultiAutocomplete, true)
	else
		usedCachedAutocompleteSet = false
	end

	if not usedCachedAutocompleteSet and givecatLetters == nil then
		if #letters >= 2 then
			state.autocompleteDisplayPrefix = letters
			runAutocompleteSet(autocompletePlayernames, letters)
		end
		if not autocompleteWords[1] then
			local commandNode
			local commandAutocompleteSet
			if isCmd then
				local cmdTree = autocompleteGivecatFilters.cmdTree
				local typedFromLuarulesNode = rawWords[1] == "luarules" and rawWords[2] ~= nil
				if type(cmdTree) == "table" then
					if typedFromLuarulesNode then
						local luarulesNode = cmdTree.luarules
						if type(luarulesNode) == "table" then
							commandNode = luarulesNode[rawWords[2]]
						end
					elseif rawWords[1] then
						commandNode = cmdTree[rawWords[1]]
					end
				end
				if
					rawWords[1] == "set"
					and ((trailingSpace and #rawWords == 1) or (not trailingSpace and #rawWords == 2))
				then
					commandAutocompleteSet = autocompleteGivecatFilters.configParams
				end

				if type(commandNode) == "table" or commandAutocompleteSet then
					local paramNode = commandNode
					local paramStart = typedFromLuarulesNode and 3 or 2
					if not commandAutocompleteSet then
						local paramEnd = trailingSpace and #rawWords or (#rawWords - 1)
						for i = paramStart, paramEnd do
							if type(paramNode) ~= "table" then
								break
							end
							local token = rawWords[i]
							if not token or token == "" then
								break
							end
							local nextNode = paramNode[token]
							if nextNode == nil and ssub(token, 1, 2) == "no" and #token > 2 then
								nextNode = paramNode[ssub(token, 3)]
							end
							if nextNode == nil then
								break
							end
							paramNode = nextNode
						end
					end

					if not commandAutocompleteSet and rawWords[1] ~= "set" and type(paramNode) == "table" then
						local children = {}
						for key, value in pairs(paramNode) do
							if key ~= "_description" and (type(value) == "string" or type(value) == "table") then
								children[#children + 1] = key
							end
						end
						if #children > 0 then
							table.sort(children)
							commandAutocompleteSet = children
						end
					end
					local paramLetters = trailingSpace and "" or letters
					if commandAutocompleteSet and (trailingSpace or paramLetters ~= "") then
						state.autocompleteDisplayPrefix = paramLetters
						runAutocompleteSet(commandAutocompleteSet, paramLetters, allowMultiAutocomplete, true)
					end
				end
			end

			if isCmd then
				if
					not autocompleteWords[1]
					and words[1] == "luarules"
					and (#words == 1 or (#words == 2 and not trailingSpace))
				then
					local luarulesSearch = trailingSpace and "luarules " or "luarules"
					if #words == 2 and not trailingSpace then
						luarulesSearch = "luarules " .. words[2]
					end
					state.autocompleteDisplayPrefix = luarulesSearch
					runAutocompleteSet(autocompleteCommands, luarulesSearch, allowMultiAutocomplete)
				elseif not autocompleteWords[1] and #words <= 1 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteCommands, letters, allowMultiAutocomplete)
				elseif
					not autocompleteWords[1]
					and (
						rawWords[1] == "give"
						or (rawWords[1] == "luarules" and autocompleteGivecatFilters.unitCodenameCommands[rawWords[2]])
					)
				then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteUnitCodename, letters, allowMultiAutocomplete)
				end
			else
				if ssub(letters, 1, 1) == ":" and #letters >= 2 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(emojiAutocompleteAliases, letters, allowMultiAutocomplete)
				elseif #letters >= 2 then
					state.autocompleteDisplayPrefix = letters
					runAutocompleteSet(autocompleteUnitNames, letters, allowMultiAutocomplete, true)
				end
			end
		end
	end

	-- if prev autocomplete words didn't result in suggestions, redo it freshly
	if prevAutocompleteLetters and not autocompleteWords[1] and ssub(inputText, #text) ~= " " then
		prevAutocompleteLetters = nil
		__spectator_chat_autocomplete(text, true)
	elseif isCmd and not autocompleteWords[2] then
		local commandName
		local hasExactTypedCommand = false
		local typedFromLuarules = false
		if rawWords[1] then
			if rawWords[1] == "luarules" and rawWords[2] then
				commandName = rawWords[2]
				typedFromLuarules = true
				local exactLuarules = "luarules " .. commandName
				for i = 1, #autocompleteCommands do
					if autocompleteCommands[i] == exactLuarules then
						hasExactTypedCommand = true
						break
					end
				end
			else
				commandName = rawWords[1]
				for i = 1, #autocompleteCommands do
					if autocompleteCommands[i] == commandName then
						hasExactTypedCommand = true
						break
					end
				end
			end
		end

		if not hasExactTypedCommand and autocompleteWords[1] then
			if ssub(autocompleteWords[1], 1, 9) == "luarules " then
				commandName = ssub(autocompleteWords[1], 10)
				typedFromLuarules = true
			else
				commandName = autocompleteWords[1]:match("^(%S+)")
			end
		end

		if commandName then
			local cmdTree = autocompleteGivecatFilters.cmdTree
			local node
			if type(cmdTree) == "table" then
				if typedFromLuarules then
					local luarulesNode = cmdTree.luarules
					if type(luarulesNode) == "table" then
						node = luarulesNode[commandName]
					end
				else
					node = cmdTree[commandName]
				end
			end
			if type(node) == "string" then
				state.autocompleteInfoText = node
			elseif type(node) == "table" then
				if type(node._description) == "string" then
					state.autocompleteInfoText = node._description
				end
				local paramStart = typedFromLuarules and 3 or 2
				for i = paramStart, #rawWords do
					local token = rawWords[i]
					if not token or token == "" then
						break
					end
					local nextNode = node[token]
					if nextNode == nil and commandName == "set" then
						for key, value in pairs(node) do
							if type(key) == "string" and key:lower() == token:lower() then
								nextNode = value
								break
							end
						end
					end
					if nextNode == nil and ssub(token, 1, 2) == "no" and #token > 2 then
						nextNode = node[ssub(token, 3)]
					end
					if nextNode == nil then
						break
					end
					if type(nextNode) == "string" then
						state.autocompleteInfoText = nextNode
						break
					elseif type(nextNode) == "table" then
						if type(nextNode._description) == "string" then
							state.autocompleteInfoText = nextNode._description
						end
						node = nextNode
					else
						break
					end
				end
			end

			if not state.autocompleteInfoText then
				local isGadgetChatAction = autocompleteCommandSources.synced[commandName]
					or autocompleteCommandSources.unsynced[commandName]
				if typedFromLuarules and isGadgetChatAction then
					local rulesDescriptionKey = "cmd.luarules." .. commandName .. "._description"
					local rulesDescriptionValue = BAR.I18N(rulesDescriptionKey)
					if type(rulesDescriptionValue) == "string" and rulesDescriptionValue ~= rulesDescriptionKey then
						state.autocompleteInfoText = rulesDescriptionValue
					else
						local rulesKey = "cmd.luarules." .. commandName
						local rulesValue = BAR.I18N(rulesKey)
						if type(rulesValue) == "string" and rulesValue ~= rulesKey then
							state.autocompleteInfoText = rulesValue
						end
					end
				else
					local cmdDescriptionKey = "cmd." .. commandName .. "._description"
					local cmdDescriptionValue = BAR.I18N(cmdDescriptionKey)
					if type(cmdDescriptionValue) == "string" and cmdDescriptionValue ~= cmdDescriptionKey then
						state.autocompleteInfoText = cmdDescriptionValue
					else
						local cmdKey = "cmd." .. commandName
						local cmdValue = BAR.I18N(cmdKey)
						if type(cmdValue) == "string" and cmdValue ~= cmdKey then
							state.autocompleteInfoText = cmdValue
						end
					end
				end
			end
		end
	end
end

function state.insertInputTextAtCursor(text)
	if not text or text == "" then
		return
	end
	if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
		local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
		local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
		inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
		__spectator_chat_inputTextPosition = selStart
		inputSelectionStart = nil
	end
	local replaceCharCount = __spectator_chat_inputTextInsertActive and 1 or 0
	if __spectator_chat_inputTextInsertActive then
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
			.. text
			.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1 + replaceCharCount)
	else
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition) .. text .. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
	end
	__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(text)
	if string.len(inputText) > maxTextInputChars then
		inputText = string.sub(inputText, 1, maxTextInputChars)
		if __spectator_chat_inputTextPosition > maxTextInputChars then
			__spectator_chat_inputTextPosition = maxTextInputChars
		end
	end
	inputHistory[#inputHistory] = inputText
	cursorBlinkTimer = 0
	__spectator_chat_autocomplete(inputText)
	__spectator_chat_updateTextInputDlist = true
	if WG.limitidlefps and WG.limitidlefps.update then
		WG.limitidlefps.update()
	end
end

function widget:TextInput(char) -- if it isn't working: chobby probably hijacked it
	if handleTextInput and not __spectator_chat_chobbyInterface and not Spring.IsGUIHidden() and showTextInput then
		if
			inputMode == "label"
			and (state.mapmarkTriggerDown or state.mapmarkTextInputPending or state.mapmarkAwaitingFreshKeyPress)
		then
			return true
		end
		state.insertInputTextAtCursor(char)
		return true
	end
end

function widget:cycleInputMode(reverse)
	local inputModeOrder = mySpec and { "", "s:" } or { "", "s:", "a:" }
	local modeIndex = table.getKeyOf(inputModeOrder, inputMode) or 1
	local direction = reverse and -1 or 1

	inputMode = inputModeOrder[(modeIndex - 1 + direction) % #inputModeOrder + 1]

	__spectator_chat_updateTextInputDlist = true
end

function widget:KeyRelease(key, mods, label, unicode, scanCode)
	-- Since we grab the keyboard, we need to specify a KeyRelease to make sure other release actions can be triggered
	if
		inputMode == "label"
		and state.mapmarkTriggerDown
		and (
			not state.mapmarkTriggerIdentityCaptured
			or key == state.mapmarkTriggerKey
			or (scanCode and scanCode == state.mapmarkTriggerScanCode)
		)
	then
		state.finishMapmarkTriggerWait()
		return true
	end
	if state.mapDrawActive and (key == state.mapDrawKey or (scanCode and scanCode == state.mapDrawScanCode)) then
		state.stopMapDraw()
		return true
	end
	return false
end

function widget:KeyPress(key, mods, isRepeat, label, unicode, scanCode, actions)
	if Spring.IsGUIHidden() or not handleTextInput then
		return
	end
	if
		inputMode == "label"
		and state.mapmarkAwaitingFreshKeyPress
		and not state.mapmarkTriggerDown
		and not state.mapmarkTextInputPending
		and not isRepeat
	then
		state.mapmarkAwaitingFreshKeyPress = false
	end

	local alt, ctrl, _, shift = Spring.GetModKeyState()

	if key == 13 or key == 271 then -- RETURN / keypad enter
		if showTextInput then
			if inputMode == "label" then
				local badWord = findBadWords(inputText)
				if badWord ~= nil and inputText ~= lastMessage then
					alertBadWords(badWord)
					lastMessage = inputText
					inputText = ""
				end
				if state.mapmarkWorldX and state.mapmarkWorldY and state.mapmarkWorldZ then
					Spring.MarkerAddPoint(
						state.mapmarkWorldX,
						state.mapmarkWorldY,
						state.mapmarkWorldZ,
						inputText,
						false
					)
				end
				cancelChatInput()
			elseif ctrl or alt or shift then
				-- switch mode
				if ctrl then
					inputMode = ""
				elseif alt and not mySpec then
					inputMode = (inputMode == "a:" and "" or "a:")
				else
					inputMode = (inputMode == "s:" and "" or "s:")
				end
			else
				-- send chat/cmd
				if inputText ~= "" then
					local executedInput = inputText
					if ssub(inputText, 1, 1) == "/" then
						local command = ssub(inputText, 2)
						if command == "lr" then
							command = "luaui reload"
						elseif command:lower():find("^take%f[%W]") then
							command = "luarules take2" .. ssub(command, 5)
						else
							local configKey, commandSuffix = command:match("^[sS][eE][tT]%s+(%S+)(.*)$")
							if configKey then
								for _, configParam in ipairs(autocompleteGivecatFilters.configParams) do
									if configParam:lower() == configKey:lower() then
										command = "set " .. configParam .. commandSuffix
										break
									end
								end
							end
						end
						commitInputHistory(executedInput)
						cancelChatInput()
						Spring.SendCommands(command)
					else
						local badWord = findBadWords(inputText)
						if badWord ~= nil and inputText ~= lastMessage then
							alertBadWords(badWord)
						else
							if inputMode == "a:" then
								Spring.SendAllyChat(inputText)
							elseif inputMode == "s:" then
								Spring.SendSpectatorChat(inputText)
							else
								Spring.SendPublicChat(inputText)
							end
							if state.serverGone then
								addChatLine(
									Spring.GetGameFrame(),
									LineTypes.System,
									"Connection",
									"\255\255\000\000" .. BAR.I18N("ui.chat.noConnection.prefix"),
									BAR.I18N("ui.chat.noConnection.message")
								)
							end
						end
						lastMessage = inputText
						commitInputHistory(executedInput)
						cancelChatInput()
					end
				else
					ensureInputHistoryDraft()
					cancelChatInput()
				end
			end
		else
			cancelChatInput()
			showTextInput = true
			if showHistoryWhenChatInput then
				historyMode = "chat"
				maxLinesScroll = maxLinesScrollChatInput
			end
			if not widget._handler:OwnText() then showTextInput = false; return false end; state.scouterOwnsText = true -- non handler = true: widget._handler:OwnText()
			ensureInputHistoryDraft()
			if ctrl then
				inputMode = ""
			elseif alt then
				inputMode = mySpec and "s:" or "a:"
			elseif shift then
				inputMode = "s:"
			elseif inputMode == nil then
				-- First time opening chat - default to allies/spectators
				inputMode = mySpec and "s:" or "a:"
			end
			-- again just to be safe, had report locking could still happen
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end

		__spectator_chat_updateTextInputDlist = true
		return true
	end

	-- history view: PGUP/PGDN page through it, HOME/END jump to its oldest/newest line
	-- (while typing HOME/END move the text cursor, so there it takes CTRL + HOME/END)
	if historyMode then
		local page = key == 280 or key == 281
		if page or ((key == 278 or key == 279) and (ctrl or not showTextInput)) then
			state.scrollHistory(key == 280 or key == 278, page and maxLinesScroll or math.huge)
			return true
		end
	end

	if not showTextInput then
		return false
	end

	if ctrl and key == 118 then -- CTRL + V
		-- Delete selection if any
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
			__spectator_chat_inputTextPosition = selStart
			inputSelectionStart = nil
		end
		local clipboardText = Spring.GetClipboard()
		inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
			.. clipboardText
			.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
		__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(clipboardText)
		if string.len(inputText) > maxTextInputChars then
			inputText = string.sub(inputText, 1, maxTextInputChars)
			if __spectator_chat_inputTextPosition > maxTextInputChars then
				__spectator_chat_inputTextPosition = maxTextInputChars
			end
		end
		inputHistory[#inputHistory] = inputText
		cursorBlinkTimer = 0
		__spectator_chat_autocomplete(inputText, true)
	elseif ctrl and key == 99 then -- CTRL + C
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selectedText = utf8.sub(inputText, selStart + 1, selEnd)
			Spring.SetClipboard(selectedText)
		end
	elseif ctrl and key == 120 then -- CTRL + X
		if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
			local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
			local selectedText = utf8.sub(inputText, selStart + 1, selEnd)
			Spring.SetClipboard(selectedText)
			inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
			__spectator_chat_inputTextPosition = selStart
			inputSelectionStart = nil
			inputHistory[#inputHistory] = inputText
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		end
	elseif ctrl and key == 97 then -- CTRL + A
		inputSelectionStart = 0
		__spectator_chat_inputTextPosition = utf8.len(inputText)
		cursorBlinkTimer = 0
	elseif ctrl and key == 276 then -- CTRL + LEFT (word jump)
		if shift then
			if not inputSelectionStart then
				inputSelectionStart = __spectator_chat_inputTextPosition
			end
		else
			inputSelectionStart = nil
		end
		-- Move to previous word boundary
		local pos = __spectator_chat_inputTextPosition
		-- Skip any spaces before current position
		while pos > 0 and utf8.sub(inputText, pos, pos):match("%s") do
			pos = pos - 1
		end
		-- Skip the word
		while pos > 0 and not utf8.sub(inputText, pos, pos):match("%s") do
			pos = pos - 1
		end
		__spectator_chat_inputTextPosition = pos
		cursorBlinkTimer = 0
	elseif ctrl and key == 275 then -- CTRL + RIGHT (word jump)
		if shift then
			if not inputSelectionStart then
				inputSelectionStart = __spectator_chat_inputTextPosition
			end
		else
			inputSelectionStart = nil
		end
		-- Move to next word boundary
		local textLen = utf8.len(inputText)
		local pos = __spectator_chat_inputTextPosition
		-- Skip the current word
		while pos < textLen and not utf8.sub(inputText, pos + 1, pos + 1):match("%s") do
			pos = pos + 1
		end
		-- Skip any spaces after the word
		while pos < textLen and utf8.sub(inputText, pos + 1, pos + 1):match("%s") do
			pos = pos + 1
		end
		__spectator_chat_inputTextPosition = pos
		cursorBlinkTimer = 0
	elseif not alt and not ctrl then
		if key == 27 then -- ESC
			cancelChatInput()
		elseif key == 8 then -- BACKSPACE
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				-- Delete selection
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
				__spectator_chat_inputTextPosition = selStart
				inputSelectionStart = nil
				inputHistory[#inputHistory] = inputText
				prevAutocompleteLetters = nil
			elseif __spectator_chat_inputTextPosition > 0 then
				local deleteLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, true)
				if deleteLen > 0 then
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition - deleteLen)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
					__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - deleteLen
				else
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition - 1)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
					__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - 1
				end
				inputHistory[#inputHistory] = inputText
				prevAutocompleteLetters = nil
			end
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 127 then -- DELETE
			if inputSelectionStart and inputSelectionStart ~= __spectator_chat_inputTextPosition then
				-- Delete selection
				local selStart = math.min(inputSelectionStart, __spectator_chat_inputTextPosition)
				local selEnd = math.max(inputSelectionStart, __spectator_chat_inputTextPosition)
				inputText = utf8.sub(inputText, 1, selStart) .. utf8.sub(inputText, selEnd + 1)
				__spectator_chat_inputTextPosition = selStart
				inputSelectionStart = nil
				inputHistory[#inputHistory] = inputText
			elseif __spectator_chat_inputTextPosition < utf8.len(inputText) then
				local deleteLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, false)
				if deleteLen > 0 then
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
						.. utf8.sub(inputText, __spectator_chat_inputTextPosition + deleteLen + 1)
				else
					inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition) .. utf8.sub(inputText, __spectator_chat_inputTextPosition + 2)
				end
				inputHistory[#inputHistory] = inputText
			end
			cursorBlinkTimer = 0
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 277 then -- INSERT
			__spectator_chat_inputTextInsertActive = not __spectator_chat_inputTextInsertActive
		elseif key == 276 then -- LEFT
			if shift then
				-- Start or extend selection
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				-- Clear selection
				inputSelectionStart = nil
			end
			local jumpLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, true)
			if jumpLen > 0 then
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - jumpLen
			else
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition - 1
			end
			if __spectator_chat_inputTextPosition < 0 then
				__spectator_chat_inputTextPosition = 0
			end
			cursorBlinkTimer = 0
		elseif key == 275 then -- RIGHT
			if shift then
				-- Start or extend selection
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				-- Clear selection
				inputSelectionStart = nil
			end
			local jumpLen = state.getEmojiAliasDeleteLength(__spectator_chat_inputTextPosition, false)
			if jumpLen > 0 then
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + jumpLen
			else
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + 1
			end
			if __spectator_chat_inputTextPosition > utf8.len(inputText) then
				__spectator_chat_inputTextPosition = utf8.len(inputText)
			end
			cursorBlinkTimer = 0
		elseif key == 278 or key == 280 then -- HOME / PGUP
			if shift then
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				inputSelectionStart = nil
			end
			__spectator_chat_inputTextPosition = 0
			cursorBlinkTimer = 0
		elseif key == 279 or key == 281 then -- END / PGDN
			if shift then
				if not inputSelectionStart then
					inputSelectionStart = __spectator_chat_inputTextPosition
				end
			else
				inputSelectionStart = nil
			end
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
		elseif key == 273 and inputMode ~= "label" then -- UP
			inputSelectionStart = nil
			__spectator_chat_inputHistoryCurrent = __spectator_chat_inputHistoryCurrent - 1
			if __spectator_chat_inputHistoryCurrent < 1 then
				__spectator_chat_inputHistoryCurrent = 1
			end
			if inputHistory[__spectator_chat_inputHistoryCurrent] then
				inputText = inputHistory[__spectator_chat_inputHistoryCurrent]
			end
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
			prevAutocompleteLetters = nil
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 274 and inputMode ~= "label" then -- DOWN
			inputSelectionStart = nil
			__spectator_chat_inputHistoryCurrent = __spectator_chat_inputHistoryCurrent + 1
			if __spectator_chat_inputHistoryCurrent >= #inputHistory then
				__spectator_chat_inputHistoryCurrent = #inputHistory
			end
			inputText = inputHistory[__spectator_chat_inputHistoryCurrent]
			__spectator_chat_inputTextPosition = utf8.len(inputText)
			cursorBlinkTimer = 0
			prevAutocompleteLetters = nil
			__spectator_chat_autocomplete(inputText, true)
		elseif key == 9 and inputMode ~= "label" then -- TAB
			inputSelectionStart = nil
			if inputText == "" and not isRepeat then
				self:cycleInputMode(shift)
			elseif autocompleteText and autocompleteWords[1] then
				inputText = utf8.sub(inputText, 1, __spectator_chat_inputTextPosition)
					.. autocompleteText
					.. utf8.sub(inputText, __spectator_chat_inputTextPosition + 1)
				__spectator_chat_inputTextPosition = __spectator_chat_inputTextPosition + utf8.len(autocompleteText)
				inputHistory[#inputHistory] = inputText
				autocompleteText = nil
				autocompleteWords = {}
			end
		else
			-- regular chars/keys handled in widget:TextInput
		end
	end

	__spectator_chat_updateTextInputDlist = true
	return true
end

function widget:MousePress(x, y, button)
	if state.mapDrawActive then
		local worldX, worldY, worldZ = state.getMapmarkWorldPosition(x, y)
		if worldX and worldY and worldZ then
			local now = clock()
			if button == 1 then
				if now - state.mapDrawLastLeftClickTime < 0.3 then
					local triggerKey = state.mapDrawKey
					local triggerScanCode = state.mapDrawScanCode
					state.stopMapDraw()
					state.startMapmarkInput(worldX, worldY, worldZ, triggerKey, triggerScanCode, true)
					return true
				end
				state.mapDrawLastLeftClickTime = now
				state.mapDrawLastX = worldX
				state.mapDrawLastZ = worldZ
				state.mapDrawLastTime = now
			elseif button == 2 then
				Spring.MarkerAddPoint(worldX, worldY, worldZ, "", false)
			elseif button == 3 then
				Spring.MarkerErasePosition(worldX, worldY, worldZ)
				state.mapDrawLastTime = now
			end
		end
		return true
	end

	if button ~= 1 or not handleTextInput or not showTextInput or Spring.IsGUIHidden() then
		return false
	end
	if state.hasActiveCommand() then
		return false
	end
	state.emojiPickerPressFromButton = false

	if
		state.emojiPickerOpen
		and state.emojiPickerRect
		and math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)
	then
		local localX = x - state.emojiPickerRect[1] - state.emojiPickerPadding
		local localY = state.emojiPickerRect[4] - y - state.emojiPickerPadding
		local stride = state.emojiPickerItemSize + state.emojiPickerPadding
		local col = math.floor(localX / stride)
		local row = math.floor(localY / stride)
		if
			col >= 0
			and col < state.emojiPickerColumns
			and row >= 0
			and (localX % stride) < state.emojiPickerItemSize
			and (localY % stride) < state.emojiPickerItemSize
		then
			local index = (row * state.emojiPickerColumns) + col + 1
			local alias = emojiAutocompleteAliases[index]
			if alias then
				state.insertInputTextAtCursor(alias)
				state.closeEmojiPicker()
				return true
			end
		end
	end

	if
		inputButton
		and state.emojiButtonRect
		and math_isInRect(
			x,
			y,
			state.emojiButtonRect[1],
			state.emojiButtonRect[2],
			state.emojiButtonRect[3],
			state.emojiButtonRect[4]
		)
	then
		state.emojiPickerOpenBeforePress = state.emojiPickerOpen
		state.emojiPickerOpen = true
		state.emojiPickerPressFromButton = true
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	if state.emojiPickerOpen then
		state.closeEmojiPicker()
		__spectator_chat_updateTextInputDlist = true
	end

	if
		inputMode ~= "label"
		and inputButton
		and state.inputButtonRect
		and math_isInRect(
			x,
			y,
			state.inputButtonRect[1],
			state.inputButtonRect[2],
			state.inputButtonRect[3],
			state.inputButtonRect[4]
		)
	then
		self:cycleInputMode()
		return true
	end

	return false
end

function widget:MouseMove(x, y, dx, dy, button)
	if not state.mapDrawActive or (button ~= 1 and button ~= 3) then
		return
	end

	local now = clock()
	if now - state.mapDrawLastTime >= 0.05 then
		local worldX, worldY, worldZ = state.getMapmarkWorldPosition(x, y)
		if worldX and worldY and worldZ then
			if button == 1 and state.mapDrawLastX and state.mapDrawLastZ then
				local lastY = Spring.GetGroundHeight(state.mapDrawLastX, state.mapDrawLastZ) + 5
				Spring.MarkerAddLine(worldX, worldY, worldZ, state.mapDrawLastX, lastY, state.mapDrawLastZ, false)
				state.mapDrawLastX = worldX
				state.mapDrawLastZ = worldZ
			elseif button == 3 then
				Spring.MarkerErasePosition(worldX, worldY, worldZ)
			end
			state.mapDrawLastTime = now
		end
	end
	return true
end

function widget:MouseRelease(x, y, button)
	if state.mapDrawActive and (button == 1 or button == 2 or button == 3) then
		state.mapDrawLastX = nil
		state.mapDrawLastZ = nil
		return true
	end

	if button ~= 1 or not handleTextInput or not showTextInput or Spring.IsGUIHidden() then
		return false
	end

	if not state.emojiPickerPressFromButton then
		return false
	end

	state.emojiPickerPressFromButton = false

	local hoveredEmojiIndex = state.getEmojiPickerHoverRect(x, y)
	if hoveredEmojiIndex then
		local alias = emojiAutocompleteAliases[hoveredEmojiIndex]
		if alias then
			state.insertInputTextAtCursor(alias)
		end
		state.closeEmojiPicker()
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	local releasedOnEmojiButton = inputButton
		and state.emojiButtonRect
		and math_isInRect(
			x,
			y,
			state.emojiButtonRect[1],
			state.emojiButtonRect[2],
			state.emojiButtonRect[3],
			state.emojiButtonRect[4]
		)
	local releasedInsidePicker = state.emojiPickerRect
		and math_isInRect(
			x,
			y,
			state.emojiPickerRect[1],
			state.emojiPickerRect[2],
			state.emojiPickerRect[3],
			state.emojiPickerRect[4]
		)

	if releasedOnEmojiButton and not state.emojiPickerOpenBeforePress then
		state.emojiPickerOpenBeforePress = false
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	if releasedInsidePicker then
		state.emojiPickerOpenBeforePress = false
		__spectator_chat_updateTextInputDlist = true
		return true
	end

	state.closeEmojiPicker()
	__spectator_chat_updateTextInputDlist = true
	return true
end

-- scrolls the history view by scrollAmount lines (math.huge: to its oldest/newest line)
function state.scrollHistory(up, scrollAmount)
	if historyMode == "chat" then
		local scrollCount = 0
		local i = currentChatLine
		while i > 0 and i <= #chatLines do
			i = i + (up and -1 or 1)
			if chatLines[i] and not chatLines[i].ignore then
				currentChatLine = i
				scrollCount = scrollCount + 1
				if scrollCount == scrollAmount then
					break
				end
			end
		end
		if currentChatLine < maxLinesScroll then
			currentChatLine = maxLinesScroll
		end
	else
		if up then
			currentConsoleLine = currentConsoleLine - scrollAmount
			if currentConsoleLine < maxLinesScroll then
				currentConsoleLine = maxLinesScroll
				if currentConsoleLine > #consoleLines then
					currentConsoleLine = #consoleLines
				end
			end
		else
			currentConsoleLine = currentConsoleLine + scrollAmount
			if currentConsoleLine > #consoleLines then
				currentConsoleLine = #consoleLines
			end
			currentChatLine = currentChatLine + scrollAmount
			if currentChatLine > #chatLines then
				currentChatLine = #chatLines
			end
		end
	end
end

function widget:MouseWheel(up, value)
	if historyMode and not Spring.IsGUIHidden() then
		local alt, ctrl, meta, shift = Spring.GetModKeyState()
		state.scrollHistory(up, shift and maxLinesScroll or (ctrl and 3 or 1))
		return true
	else
		return false
	end
end

function widget:WorldTooltip(ttType, data1, data2, data3)
	local x, y, _ = spGetMouseState()
	local chatlogHeightDiff = historyMode and floor(vsy * (scrollingPosY - posY)) or 0
	if
		#chatLines > 0
		and math_isInRect(
			x,
			y,
			activationArea[1],
			activationArea[2] + chatlogHeightDiff,
			activationArea[3],
			activationArea[4]
		)
	then
		return i18nStrings.scroll
	end
end

function widget:MapDrawCmd(playerID, cmdType, x, y, z, a, b, c)
	-- an ignored player's point is dropped and prints no "added point" line to pair with
	if cmdType == "point" and not (WG.ignoreList and WG.ignoreList.isPlayerIgnored(playerID)) then
		__spectator_chat_lastMapmarkCoords = { x, y, z }
	end
end

function widget:AddConsoleLine(lines, priority)
	if priority and priority == L_DEPRECATED and not isDevSingle then
		return
	end
	lines = lines:match("^%[f=[0-9]+%] (.*)$") or lines
	for line in lines:gmatch("[^\n]+") do
		processAddConsoleLine(spGetGameFrame(), line)
	end
end

-- the spectator chat filter changed (the options, /hidespecchat): the lines already there follow
function widget:SettingChanged(key)
	if key ~= "HideSpecChat" and key ~= "HideSpecChatPlayer" then
		return
	end
	hideSpecChat = (Spring.GetConfigInt("HideSpecChat", 0) == 1)
	hideSpecChatPlayer = (Spring.GetConfigInt("HideSpecChatPlayer", 1) == 1)
	local ignored = WG.ignoredAccounts or {}
	for i = 1, #chatLines do
		local line = chatLines[i]
		local spectatorLine = line.lineType == LineTypes.Spectator
		if not spectatorLine and line.lineType == LineTypes.Mapmark then
			-- spectator map points
			spectatorLine = playernames[line.playerName] and playernames[line.playerName][2] or false
		end
		if spectatorLine then
			if shouldHideSpecMessage() then
				line.ignore = true
			else
				line.ignore = ignored[line.playerName] and true or nil
			end
		end
	end
	state.uiDirty = true
end

function widget:ViewResize()
	vsx, vsy = Spring.GetViewGeometry()
	ui_scale = Spring.GetConfigFloat("ui_scale", 1)
	ui_opacity = Spring.GetConfigFloat("ui_opacity", 0.7)
	state.minimapViewportY = select(4, Spring.GetViewGeometry())

	__spectator_chat_widgetScale = vsy * 0.00075 * ui_scale

	__spectator_chat_UiElement = WG.FlowUI.Draw.Element
	__spectator_chat_UiScroller = WG.FlowUI.Draw.Scroller
	__spectator_chat_UiSelectHighlight = WG.FlowUI.Draw.SelectHighlight
	__spectator_chat_elementCorner = WG.FlowUI.elementCorner
	__spectator_chat_elementPadding = WG.FlowUI.elementPadding
	__spectator_chat_elementMargin = WG.FlowUI.elementMargin
	__spectator_chat_RectRound = WG.FlowUI.Draw.RectRound
	__spectator_chat_charSize = 21 * math.clamp(1 + ((1 - (vsy / 1200)) * 0.5), 1, 1.2) -- increase for small resolutions
	usedFontSize = __spectator_chat_charSize * __spectator_chat_widgetScale * fontsizeMult
	usedConsoleFontSize = usedFontSize * consoleFontSizeMult

	font = WG.fonts.getFont()
	__spectator_chat_font2 = WG.fonts.getFont(2, 1.2, 0.13, 20)
	__spectator_chat_font3 = WG.fonts.getFont(3)

	-- get longest player name and calc its width
	if not font then
		return
	end
	local nameFontSize = usedFontSize * 1.03
	local nameSpaceWidth = __spectator_chat_font2:GetTextWidth(" ") * nameFontSize
	local formerTeamSquareWidth = __spectator_chat_font2:GetTextWidth("■") * nameFontSize
	local nameTagWidth = __spectator_chat_font3:GetTextWidth(getChannelScopeLabel("SPEC")) * usedFontSize * channelTagSize
	local namePrefixWidth = formerTeamSquareWidth + nameSpaceWidth + nameTagWidth + nameSpaceWidth
	maxPlayernameWidth = namePrefixWidth
	for _, playerID in ipairs(playersList) do
		local name = spGetPlayerInfo(playerID, false)
		name = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)) or name
		local nameWidth = namePrefixWidth + __spectator_chat_font2:GetTextWidth(name) * nameFontSize
		if nameWidth > maxPlayernameWidth then
			maxPlayernameWidth = nameWidth
		end
	end
	__spectator_chat_maxTimeWidth = __spectator_chat_font3:GetTextWidth("00:00") * usedFontSize
	lineSpaceWidth = 24 * __spectator_chat_widgetScale
	lineHeight = floor(usedFontSize * lineHeightMult)
	consoleLineHeight = mathFloor(usedConsoleFontSize * lineHeightMult)
	backgroundPadding = __spectator_chat_elementPadding + floor(lineHeight * 0.5)

	local posY2 = 0.94
	if WG.topbar ~= nil then
		__spectator_chat_topbarArea = WG.topbar.GetPosition()
		posY2 = floor(__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin) / vsy
		posX = __spectator_chat_topbarArea[1] / vsx
		scrollingPosY = floor(
			__spectator_chat_topbarArea[2] - __spectator_chat_elementMargin - backgroundPadding - backgroundPadding - (lineHeight * maxLinesScroll)
		) / vsy
	end
	__spectator_chat_consolePosY = floor((vsy * posY2) - backgroundPadding - (maxConsoleLines * consoleLineHeight)) / vsy
	posY = floor((__spectator_chat_consolePosY * vsy) - (backgroundPadding * 1.5) - (lineHeight * maxLines)) / vsy

	activationArea = {
		floor(vsx * posX),
		floor(vsy * posY),
		floor(vsx * posX2),
		floor(vsy * posY2),
	}
	__spectator_chat_consoleActivationArea = {
		floor(vsx * posX),
		floor(vsy * __spectator_chat_consolePosY),
		floor(vsx * posX2),
		floor(vsy * posY2),
	}

	local chatPanelWidth = activationArea[3] - activationArea[1]
	local chatTextStartOffset = __spectator_chat_maxTimeWidth + maxPlayernameWidth + lineSpaceWidth
	local chatTextEndMargin = floor(48 * __spectator_chat_widgetScale) -- clear of the history view's scrollbar
	__spectator_chat_lineMaxWidth =
		floor(math.max(120, chatPanelWidth - chatTextStartOffset - chatTextEndMargin - (backgroundPadding * 2)))
	__spectator_chat_consoleLineMaxWidth = floor((activationArea[3] - activationArea[1]) * 0.88)

	state.uiDirty = true
end

function widget:PlayerChanged(playerID)
	mySpec = spGetSpectatingState()
	__spectator_chat_myTeamID = spGetMyTeamID()
	local allyTeamID = Spring.GetLocalAllyTeamID()
	if __spectator_chat_myAllyTeamID ~= allyTeamID then
		__spectator_chat_myAllyTeamID = allyTeamID
		state.uiDirty = true
	end
	if mySpec and inputMode == "a:" then
		inputMode = "s:"
	end
	local name, _, isSpec, teamID, allyTeamID = spGetPlayerInfo(playerID, false)
	--local historyName = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)) or name
	if not playernames[name] then
		widget:PlayerAdded(playerID)
	else
		playernames[name][1] = allyTeamID
		playernames[name][3] = teamID
		if not isSpec and teamID and teamID ~= Spring.GetGaiaTeamID() then
			playernames[name][5] = { spGetTeamColor(teamID) }
		end
		if isSpec ~= playernames[name][2] then
			playernames[name][2] = isSpec
			if isSpec then
				playernames[name][8] = Spring.GetGameFrame() -- log frame of death
				if (not playernames[name][5]) and teamID and teamID ~= Spring.GetGaiaTeamID() then
					playernames[name][5] = { spGetTeamColor(teamID) }
				end
			end
		end
	end
end

function widget:PlayerAdded(playerID)
	local name, _, isSpec, teamID, allyTeamID = spGetPlayerInfo(playerID, false)
	local historyName = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID))
		or name
	local teamColor = nil
	if teamID and teamID ~= Spring.GetGaiaTeamID() then
		local _, leader = spGetTeamInfo(teamID, false)
		if (not isSpec) or leader == playerID then
			teamColor = { spGetTeamColor(teamID) }
		end
	end
	playernames[name] = {
		allyTeamID,
		isSpec,
		teamID,
		playerID,
		teamColor,
		teamColor and ColorIsDark(teamColor[1], teamColor[2], teamColor[3]) or false,
		historyName,
	}
	autocompletePlayernames[#autocompletePlayernames + 1] = name
	if historyName ~= name then
		autocompletePlayernames[#autocompletePlayernames + 1] = historyName
	end
end

local function clearconsoleCmd(_, _, params)
	for index = #orgLines, 1, -1 do orgLines[index] = nil end
	for index = #chatLines, 1, -1 do chatLines[index] = nil end
	for index = #consoleLines, 1, -1 do consoleLines[index] = nil end
	state.orgLineOffset = 0
	state.scouterWindow.rows, state.scouterWindow.offset, state.scouterWindow.followLatest = {}, 0, true
	currentChatLine = 0
	currentConsoleLine = 0

	state.uiDirty = true
end

local function hidespecchatCmd(_, _, params)
	if params[1] then
		hideSpecChat = (params[1] == "1")
	else
		hideSpecChat = not hideSpecChat
	end
	Spring.SetConfigInt("HideSpecChat", hideSpecChat and 1 or 0)
	if hideSpecChat then
		spEcho("Hiding all spectator chat")
	else
		spEcho("Showing all spectator chat again")
	end
end

local function hidespecchatplayerCmd(_, _, params)
	if params[1] then
		hideSpecChatPlayer = (params[1] == "1")
	else
		hideSpecChatPlayer = not hideSpecChatPlayer
	end
	Spring.SetConfigInt("HideSpecChatPlayer", hideSpecChatPlayer and 1 or 0)
	if hideSpecChat then
		spEcho("Hiding all spectator chat when player")
	else
		spEcho("Showing all spectator chat when player again")
	end
end

local function preventhistorymodeCmd(_, _, params)
	showHistoryWhenCtrlShift = not showHistoryWhenCtrlShift
	enableShortcutClick = not enableShortcutClick
	if not showHistoryWhenCtrlShift then
		spEcho("Preventing toggling historymode via CTRL+SHIFT")
	else
		spEcho("Enabled toggling historymode via CTRL+SHIFT")
	end
end

function widget:Initialize()
	gameOver = Spring.IsGameOver()
	Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!

	-- Ensure ColorString and ColorIsDark are initialized
	if not ColorString and BAR.Utilities and BAR.Utilities.Color then
		ColorString = BAR.Utilities.Color.ToString
		ColorIsDark = BAR.Utilities.Color.ColorIsDark
	end

	if WG.ignoredAccounts then
		ignoredAccounts = table.copy(WG.ignoredAccounts)
	end

	-- Initialize team data
	local gaiaTeamID = Spring.GetGaiaTeamID()
	local teams = Spring.GetTeamList()
	for i = 1, #teams do
		local teamID = teams[i]
		local r, g, b = spGetTeamColor(teamID)
		local _, playerID, _, isAiTeam, _, allyTeamID = spGetTeamInfo(teamID, false)
		teamColorKeys[teamID] = r .. "_" .. g .. "_" .. b
		local aiName
		if isAiTeam then
			aiName = getAIName(teamID)
			playernames[aiName] = { allyTeamID, false, teamID, playerID, { r, g, b }, ColorIsDark(r, g, b), aiName }
		end
		if teamID == gaiaTeamID then
			teamNames[teamID] = "Gaia"
		else
			if isAiTeam then
				teamNames[teamID] = aiName
			else
				local name, _, spec, _ = spGetPlayerInfo(playerID, false)
				name = ((WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID))
					or name
				if not spec then
					teamNames[teamID] = name
				end
			end
		end
	end

	widget:ViewResize()
	widget:PlayerChanged(Spring.GetLocalPlayerID())

	Spring.SendCommands("console 0")

	WG.chat = {}
	WG.chat.isInputActive = function()
		return showTextInput
	end
	WG.chat.isMapDrawActive = function()
		return state.mapDrawActive
	end
	WG.chat.startMapmarkInput = function(x, y, z, triggerKey, triggerScanCode)
		return state.startMapmarkInput(x, y, z, triggerKey, triggerScanCode)
	end
	WG.chat.getInputButton = function()
		return inputButton
	end
	WG.chat.setHide = function(value)
		hide = value
	end
	WG.chat.getHide = function()
		return hide
	end
	WG.chat.setChatInputHistory = function(value)
		showHistoryWhenChatInput = value
	end
	WG.chat.getChatInputHistory = function()
		return showHistoryWhenChatInput
	end
	WG.chat.setInputButton = function(value)
		inputButton = value
	end
	WG.chat.getHandleInput = function()
		return handleTextInput
	end
	WG.chat.setHandleInput = function(value)
		handleTextInput = value
		if not handleTextInput then
			cancelChatInput()
		end
		if not state.mapmarkTriggerDown and not state.mapmarkTextInputPending then
			Spring.SDLStartTextInput() -- because: touch chobby's text edit field once and widget:TextInput is gone for the game, so we make sure its started!
		end
	end
	WG.chat.getChatVolume = function()
		return sndChatFileVolume
	end
	WG.chat.setChatVolume = function(value)
		sndChatFileVolume = value
	end
	WG.chat.getBackgroundOpacity = function()
		return backgroundOpacity
	end
	WG.chat.setBackgroundOpacity = function(value)
		backgroundOpacity = value
		state.uiDirty = true
	end
	WG.chat.getMaxLines = function()
		return maxLines
	end
	WG.chat.setMaxLines = function(value)
		maxLines = value
		widget:ViewResize()
	end
	WG.chat.getMaxConsoleLines = function()
		return maxConsoleLines
	end
	WG.chat.setMaxConsoleLines = function(value)
		maxConsoleLines = value
		widget:ViewResize()
	end
	WG.chat.getFontsize = function()
		return fontsizeMult
	end
	WG.chat.setFontsize = function(value)
		fontsizeMult = value
		widget:ViewResize()
	end
	WG.chat.addChatLine = function(
		gameFrame,
		lineType,
		name,
		nameText,
		text,
		orgLineID,
		ignore,
		chatLineID,
		channelScope
	)
		addChatLine(gameFrame, lineType, name, nameText, text, orgLineID, ignore, chatLineID, true, channelScope)
	end
	WG.chat.addChatProcessor = function(id, func)
		if type(func) == "function" then
			chatProcessors[id] = func
		end
	end
	WG.chat.removeChatProcessor = function(id)
		chatProcessors[id] = nil
	end

	for orgLineID, params in ipairs(orgLines) do
		processAddConsoleLine(params[1], params[2], orgLineID)
	end

	widget._handler:AddAction("drawlabel", state.handleMapmarkAction, nil, "p")
	widget._handler:AddAction("drawinmap", state.handleMapDrawAction, nil, "pRr")
	widget._handler:AddAction("clearconsole", clearconsoleCmd, nil, "t")
	widget._handler:AddAction("hidespecchat", hidespecchatCmd, nil, "t")
	widget._handler:AddAction("hidespecchatplayer", hidespecchatplayerCmd, nil, "t")
	widget._handler:AddAction("preventhistorymode", preventhistorymodeCmd, nil, "t")

	for _, playerID in ipairs(playersList) do
		local name, _, isSpec, teamID, allyTeamID = spGetPlayerInfo(playerID, false)
		local historyName = (
			(WG.playernames and WG.playernames.getPlayername) and WG.playernames.getPlayername(playerID)
		) or name
		local teamColor = nil
		if teamID and teamID ~= Spring.GetGaiaTeamID() then
			local _, leader = spGetTeamInfo(teamID, false)
			if (not isSpec) or leader == playerID then
				teamColor = { spGetTeamColor(teamID) }
			end
		end
		playernames[name] = {
			allyTeamID,
			isSpec,
			teamID,
			playerID,
			teamColor,
			teamColor and ColorIsDark(teamColor[1], teamColor[2], teamColor[3]) or false,
			historyName,
		}
		autocompletePlayernames[#autocompletePlayernames + 1] = name
		if historyName ~= name then
			autocompletePlayernames[#autocompletePlayernames + 1] = historyName
		end
	end
end

function widget:Shutdown()
	if state.scouterOwnsText then cancelChatInput() end
	glDeleteList(__spectator_chat_textInputDlist)
	WG.chat = nil

	widget._handler:RemoveAction("drawlabel", "p")
	widget._handler:RemoveAction("drawinmap", "pRr")
	widget._handler:RemoveAction("clearconsole")
	widget._handler:RemoveAction("hidespecchat")
	widget._handler:RemoveAction("hidespecchatplayer")
	widget._handler:RemoveAction("preventhistorymode")
end

function widget:GameOver()
	gameOver = true
end

local function escapePackedField(str)
	return (tostring(str):gsub("%%", "%%25"):gsub("|", "%%7C"):gsub(";", "%%3B"):gsub("\n", "%%0A"))
end

local function unescapePackedField(str)
	if not str or str == "" then
		return ""
	end
	return (str:gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16))
	end))
end

local function packOrgLines(lines, limit)
	if not lines or #lines == 0 then
		return nil
	end

	local packed = {}
	for i = math.max(1, #lines - limit + 1), #lines do
		local entry = lines[i]
		if type(entry) == "table" and type(entry[1]) == "number" and type(entry[2]) == "string" then
			packed[#packed + 1] = string.format("%d|%s", entry[1], escapePackedField(entry[2]))
		end
	end

	if #packed == 0 then
		return nil
	end

	return table.concat(packed, ";")
end

local function unpackOrgLines(packed)
	if type(packed) ~= "string" or packed == "" then
		return nil
	end

	local lines = {}
	for record in string.gmatch(packed, "([^;]+)") do
		local frameStr, packedText = string.match(record, "^([^|]+)|(.+)$")
		local frame = tonumber(frameStr)
		if frame and packedText then
			lines[#lines + 1] = { frame, unescapePackedField(packedText) }
		end
	end

	return lines
end

function widget:GetConfigData(data)
	local inputHistoryLimited = {}
	for k, v in ipairs(inputHistory) do
		if k >= (#inputHistory - 50) then
			inputHistoryLimited[#inputHistoryLimited + 1] = v
		end
	end


	return {
		gameFrame = Spring.GetGameFrame(),
		gameID = Game.gameID and Game.gameID or Spring.GetGameRulesParam("GameID"),
		orgLinesPacked = gameOver and nil or packOrgLines(orgLines, orgLineCleanupTarget),
		orgLinesPackedFormat = 1,
		inputHistory = inputHistoryLimited,
		maxLines = maxLines,
		maxConsoleLines = maxConsoleLines,
		fontsizeMult = fontsizeMult,
		chatBackgroundOpacity = backgroundOpacity,
		sndChatFileVolume = sndChatFileVolume,
		shutdownTime = os.clock(),
		handleTextInput = handleTextInput,
		inputButton = inputButton,
		hide = hide,
		showHistoryWhenChatInput = showHistoryWhenChatInput,
		showHistoryWhenCtrlShift = showHistoryWhenCtrlShift,
		enableShortcutClick = enableShortcutClick,
		soundErrors = soundErrors,
		playernames = playernames,
		version = 1,
	}
end

function widget:SetConfigData(data)
	local loadedOrgLines = unpackOrgLines(data.orgLinesPacked) or data.orgLines
	if loadedOrgLines ~= nil then
		if
			Spring.GetGameFrame() > 0
			or (data.gameID and data.gameID == (Game.gameID and Game.gameID or Spring.GetGameRulesParam("GameID")))
		then
			if data.playernames then
				playernames = data.playernames
			end
			orgLines, state.orgLines, state.orgLineOffset = loadedOrgLines, loadedOrgLines, 0
			if data.soundErrors then
				soundErrors = data.soundErrors
			end
		elseif data.gameID then
			prevGameID = data.gameID
			prevOrgLines = loadedOrgLines
		end
	end
	if data.inputHistory ~= nil then
		inputHistory = data.inputHistory
		__spectator_chat_inputHistoryCurrent = #inputHistory
	end
	if data.sndChatFileVolume ~= nil then
		sndChatFileVolume = data.sndChatFileVolume
	end
	if data.showHistoryWhenCtrlShift ~= nil then
		showHistoryWhenCtrlShift = data.showHistoryWhenCtrlShift
	end
	if data.enableShortcutClick ~= nil then
		enableShortcutClick = data.enableShortcutClick
	end
	if data.chatBackgroundOpacity ~= nil then
		backgroundOpacity = data.chatBackgroundOpacity
	end
	if data.hide ~= nil then
		hide = data.hide
	end
	if data.showHistoryWhenChatInput ~= nil then
		showHistoryWhenChatInput = data.showHistoryWhenChatInput
	end
	if data.maxLines ~= nil then
		maxLines = data.maxLines
	end
	if data.maxConsoleLines ~= nil then
		maxConsoleLines = data.maxConsoleLines
	end
	if data.fontsizeMult ~= nil then
		fontsizeMult = data.fontsizeMult
	end
	if data.inputButton ~= nil then
		inputButton = data.inputButton
	end
	if data.version ~= nil then
		if data.handleTextInput ~= nil then
			handleTextInput = data.handleTextInput
		end
	end
end

-- Appended inside the native chat factory to retain its parser, input and history.
state.scouterWindow = {
	x = 0.3, y = 0.85, width = 440, height = 180, fontSize = 10, bold = true, opacity = 0.8,
	offset = 0, followLatest = true, rows = {}, console = false, showTimestamps = true, nameMode = "Full", infoDrop = 87,
	nativePress = widget.MousePress, nativeMove = widget.MouseMove, nativeRelease = widget.MouseRelease,
	nativeGetConfig = widget.GetConfigData, nativeSetConfig = widget.SetConfigData,
	nativeKeyPress = widget.KeyPress,
}

local chatShell = S.windowShell
local chatHeader = { title = "Chat", titleDrop = 17 }
local chatFade = { left = 66, width = 80, drop = 13 }
local chatButtonColor = { 0.2, 0.23, 0.25, 0.9 }

function state.scouterUiText(value, x, y, size, options)
	gl.Color(1, 1, 1, 1)
	font:Begin()
	font:SetTextColor(1, 1, 1, 1)
	font:SetOutlineColor(0, 0, 0, 1)
	font:Print(value, x, y, size, options)
	font:End()
	font:SetTextColor(1, 1, 1, 1)
end

function state.scouterName(item)
	local name = item.playerNameText or item.playerName or ""
	if name == "" then return end
	local mode = state.scouterWindow.nameMode
	if mode == "Color" then
		return ChatEmoji.GetLeadingColorPrefix(item.playerFormerTeamSquare or name) .. "■"
	elseif mode == "Short" then
		name = ChatEmoji.GetLeadingColorPrefix(name) .. utf8.sub(stripColorCodes(name), 1, 10)
	end
	if item.playerNameTag then name = name .. " " .. item.playerNameTag end
	if item.channelTag then name = name .. " " .. item.channelTag end
	return name .. ": "
end

function state.scouterMessageText(item)
	local allyTeamID = item.teamChatAllyTeamID
	return allyTeamID ~= nil and teamChatColor(allyTeamID) .. item.text or item.text
end

function state.scouterLayout(hitTestOnly)
	local window = state.scouterWindow
	local width, height = Spring.GetViewGeometry()
	window.scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 460, height / 210)
	window.widthPixels = math.min(width, math.max(320 * window.scale, window.width * window.scale))
	window.heightPixels = math.min(height, math.max(100 * window.scale, window.height * window.scale))
	local size = S.manualFontSizes.chat or S.scaledFontSize(window.widthPixels / window.scale, window.heightPixels / window.scale, 440, 180, 10)
	if window.fontSize ~= size then
		window.fontSize, state.uiDirty, __spectator_chat_updateTextInputDlist = size, true, true
	end
	window.toolbarScale = S.toolbarScale(window.scale, size, 10, window.widthPixels, 320)
	window.headerHeight = 24 * window.toolbarScale
	local visibleHeight = window.hidden and window.headerHeight or window.heightPixels
	local avoidanceHeight = window.adjusting and 124 * window.toolbarScale or 0
	if not chatShell.place(window, width, height, window.widthPixels, window.heightPixels, visibleHeight, avoidanceHeight) then return false end
	window.bottom = window.top - window.heightPixels
	if window.lastLeft ~= window.left or window.lastTop ~= window.top or window.lastWidth ~= window.widthPixels or window.lastHeight ~= window.heightPixels then
		__spectator_chat_updateTextInputDlist = true
		if window.lastWidth ~= window.widthPixels then state.uiDirty = true end
		window.lastLeft, window.lastTop, window.lastWidth, window.lastHeight = window.left, window.top, window.widthPixels, window.heightPixels
	end
	window.controlsTop, window.controlsBottom = window.header, window.header - 100 * window.toolbarScale
	chatShell.adjustBounds(window, chatFade)
	window.visibleBottom = window.hidden and window.header or window.bottom
	if window.adjusting then window.visibleBottom = math.min(window.visibleBottom, window.controlsBottom) end

	if hitTestOnly then return true end
	local face = window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf"
	local selectedFont = WG.fonts.getFont(face, 1, 0.2, 2)
	if font ~= selectedFont then font = selectedFont; state.uiDirty = true; __spectator_chat_updateTextInputDlist = true end
	local inputHeight = math.floor(math.floor(window.fontSize * window.scale) * 2.3)
	window.inputReserve = showTextInput and inputHeight + 8 * window.scale or 0
	activationArea[1], activationArea[2] = window.left + 4 * window.scale, window.bottom + 4 * window.scale + inputHeight + __spectator_chat_elementMargin
	activationArea[3], activationArea[4] = window.right - 4 * window.scale, window.top

	window.textInset = window.showTimestamps
		and math.max(53, font:GetTextWidth("00:00") * (window.fontSize - 1) + 14) or 8
	window.lineHeight = window.fontSize + 4
	window.visibleRows = math.max(1, math.floor((window.heightPixels - window.headerHeight - 6 * window.scale - window.inputReserve) / (window.lineHeight * window.scale)))
	local source = window.console and consoleLines or chatLines
	if state.uiDirty or window.source ~= source or window.count ~= #source or window.lastScale ~= window.scale then
		local messages = {}
		for _, item in ipairs(source) do
			if not item.ignore then
				local message = messages[#messages]
				if item.gameFrame or not message or message.id ~= item.orgLineID then
					message = { frame = item.gameFrame or 0, id = item.orgLineID, item = item,
						name = state.scouterName(item), text = "\255\235\235\235" .. state.scouterMessageText(item) }
					messages[#messages + 1] = message
				else message.text = message.text .. " " .. state.scouterMessageText(item) end
			end
		end
		local rows = {}
		for index = 1, #messages do
			local message = messages[index]
			local availableWidth = window.widthPixels - (window.textInset + 17) * window.scale
			local nameSize = window.nameMode == "Color" and window.fontSize or window.fontSize - 1
			local nameLines = message.name and ChatEmoji.WordWrapRichText({ message.name }, availableWidth, nameSize * window.scale, font) or {}
			for line = 1, #nameLines - 1 do
				rows[#rows + 1] = { text = "", name = nameLines[line], nameSize = nameSize, frame = line == 1 and message.frame, item = message.item, part = line }
			end
			local name = nameLines[#nameLines]
			local nameWidth = name and ChatEmoji.GetRichTextWidth(name .. " ", nameSize * window.scale, font) or 0
			local wrapped = ChatEmoji.WordWrapRichText({ message.text }, availableWidth, window.fontSize * window.scale, font, nameWidth)
			for line, text in ipairs(wrapped) do
				rows[#rows + 1] = { text = text, name = line == 1 and name, nameSize = nameSize, nameWidth = line == 1 and nameWidth or 0,
					frame = line == 1 and #nameLines <= 1 and message.frame, item = message.item, part = line + math.max(0, #nameLines - 1) }
			end
		end
		if not window.followLatest and window.source == source then
			local previousRow = window.rows[window.offset + 1]
			local anchor = previousRow and previousRow.item
			if anchor then
				window.offset = 0
				local part = previousRow.part
				for index, row in ipairs(rows) do
					if row.item == anchor then
						window.offset = index - 1
						if row.part == part then break end
					end
				end
			end
		end
		window.rows, window.source, window.count, window.lastScale = rows, source, #source, window.scale
		state.uiDirty = false
	end
	window.offset = math.max(0, math.min(window.offset, #window.rows - window.visibleRows))
	if window.followLatest then window.offset = math.max(0, #window.rows - window.visibleRows) end
	window.rowTop = window.controlsTop - 3 * window.scale - math.max(0, window.visibleRows - #window.rows) * window.lineHeight * window.scale
	local scroller = WG.FlowUI and WG.FlowUI.Scroller
	if scroller and scroller.new and not window.scroller then
		window.scroller = scroller.new(function()
			return #window.rows * window.lineHeight * window.scale, window.offset * window.lineHeight * window.scale,
				math.max(0, #window.rows - window.visibleRows)
		end)
	end
	if window.scroller then
		window.scroller:setRect(window.right - 13 * window.scale, window.bottom + window.inputReserve + 4 * window.scale,
			window.right - 6 * window.scale, window.controlsTop - window.scale)
	end
	return true
end

function state.scouterDrawAdjust()
	local window = state.scouterWindow
	local scale, draw = window.toolbarScale, WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	if draw and draw.Element then draw.Element(window.left, window.controlsBottom, window.right, window.controlsTop, 1, 1, 1, 1)
	else gl.Color(0.1, 0.12, 0.14, 1); gl.Rect(window.left, window.controlsBottom, window.right, window.controlsTop) end
	gl.Color(1, 1, 1, 1)
	if draw and draw.Button then
		draw.Button(window.left + 210 * scale, window.controlsTop - 73 * scale, window.left + 290 * scale, window.controlsTop - 53 * scale)
		draw.Button(window.left + 8 * scale, window.controlsTop - 73 * scale, window.left + 98 * scale, window.controlsTop - 53 * scale)
		draw.Button(window.left + 110 * scale, window.controlsTop - 73 * scale, window.left + 198 * scale, window.controlsTop - 53 * scale)
	end
	state.scouterUiText((window.showTimestamps and "\255\160\245\170" or "\255\170\170\170") .. "Time Stamps", window.left + 250 * scale, window.controlsTop - 67 * scale, chatShell.adjustTextSize() * scale, "oc")
	state.scouterUiText("Opacity", window.left + 8 * scale, window.controlsTop - 17 * scale, chatShell.adjustTextSize() * scale, "o")
	state.scouterUiText(window.bold and "Bold On" or "Bold Off", window.left + 154 * scale, window.controlsTop - 67 * scale, chatShell.adjustTextSize() * scale, "oc")
	state.scouterUiText("Names: " .. window.nameMode, window.left + 53 * scale, window.controlsTop - 67 * scale, chatShell.adjustTextSize() * scale, "oc")
	chatShell.drawSliders(window, "chat", window.controlsTop - 37 * scale, 4)
	chatShell.drawInfoButton(window, draw, function(value, x, y, size, align)
		state.scouterUiText(value, x, y, size * scale, align)
	end, scale)
	gl.Color(1, 1, 1, 1)
end

function widget:IsAbove(x, y)
	if Spring.IsGUIHidden() then return false end
	if not state.scouterLayout(true) then return false end
	local window = state.scouterWindow
	if window.adjusting and x >= window.left and x <= window.right and y >= window.controlsBottom and y <= window.controlsTop then return true end
	return x >= window.left and x <= window.right and y >= (window.hidden and window.header or window.bottom) and y <= window.top
end

function widget:GetTooltip(x, y)
	if state.scouterWindow.adjusting and chatShell.overInfoButton(state.scouterWindow, x, y) then return "Open Chat explanations." end
	if not self:IsAbove(x, y) then return "" end
	local window = state.scouterWindow
	if not window.hidden and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then return "Drag to resize chat" end
	if window.adjusting and y <= window.controlsTop and y >= window.controlsBottom then
		if y <= window.controlsTop - 53 * window.toolbarScale and x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
			return "Timestamps: " .. (window.showTimestamps and "On" or "Off") .. ". Click to toggle."
		end
		if y <= window.controlsTop - 53 * window.toolbarScale and x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then return "Switch between regular and bold chat fonts" end
		if y <= window.controlsTop - 53 * window.toolbarScale then return "Sender names: Full, Short (10 characters), or Color (colored square). Click to cycle." end
		if x >= window.fadeLeft - 4 * window.toolbarScale and x <= window.fadeRight + 4 * window.toolbarScale then return "Chat opacity: " .. math.floor(window.opacity * 100 + 0.5) .. "%" end
		return "Chat UI adjustments"
	end
	if y >= window.header then
		if x >= window.right - 134 * window.toolbarScale and x <= window.right - 86 * window.toolbarScale then return window.hidden and "Show chat" or "Hide chat" end
		if x >= window.right - 76 * window.toolbarScale and x <= window.right - 2 * window.toolbarScale then return window.adjusting and "Close UI adjustments" or "Adjust chat opacity and timestamps" end
		if x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then return "Switch between chat messages and console output" end
		return "Drag to move chat"
	end
	return "Scroll for chat history"
end

function state.scouterPaintRows(window, usedFont, scale)
	for row = 1, window.visibleRows do
		local item = window.rows[window.offset + row]
		if item then
			local y = window.rowTop - (window.fontSize + (row - 1) * window.lineHeight) * scale
			if window.showTimestamps and item.frame then
				local seconds = math.floor(item.frame / Game.gameSpeed)
				state.scouterUiText(string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60),
					window.left + 8 * scale, y, (window.fontSize - 1) * scale, "o")
			end
		end
	end
	for row = 1, window.visibleRows do
		local item = window.rows[window.offset + row]
		if item then
			local y = window.rowTop - (window.fontSize + (row - 1) * window.lineHeight) * scale
			if item.name then
				ChatEmoji.DrawRichText(usedFont, item.name, window.left + window.textInset * scale,
					y, item.nameSize * scale, "o", { 0, 0, 0, 1 })
			end
			ChatEmoji.DrawRichText(usedFont, item.text, window.left + window.textInset * scale + (item.nameWidth or 0), y,
				window.fontSize * scale, "o", { 0, 0, 0, 1 })
		end
	end
end

function widget:DrawScreen()
	if Spring.IsGUIHidden() or __spectator_chat_chobbyInterface then return end
	if not state.scouterLayout() then return end
	local window = state.scouterWindow
	S.recordWindow(self, window.left, window.visibleBottom, window.right, window.top, window.visibleBottom)
	local toolbarScale = window.toolbarScale
	local draw = WG.FlowUI and WG.FlowUI.Draw
	gl.Texture(false)
	gl.Color(1, 1, 1, 1)
	chatShell.drawBackground(window, true)
	chatShell.drawButton(window, draw, true, chatButtonColor)
	chatShell.drawHeaderButton(window, draw, 220, 144, chatButtonColor)
	chatShell.drawButton(window, draw, false, chatButtonColor)
	chatShell.drawHeading(window, chatHeader, font)
	state.scouterUiText(window.console and "Console" or "Messages", window.right - 182 * toolbarScale,
		window.top - 17 * toolbarScale, S.headerTextSize(toolbarScale, 10) * toolbarScale, "oc")
	local scale = window.scale
	if not window.hidden then
	S.cachedPaint(self.paintCache, "chatRows", state.scouterPaintRows, window, font, scale,
		window.rows, window.visibleRows, window.offset, window.rowTop, window.left, window.fontSize,
		window.lineHeight, window.textInset, window.showTimestamps)
	if window.scroller then
		local x, y = Spring.GetMouseState()
		window.scroller:draw(window.scroller:isOverThumb(x, y))
	end
	gl.Color(0.7, 0.72, 0.75, 0.85)
	S.drawCornerGrips(window.left, window.bottom, window.right, scale)
	gl.Color(1, 1, 1, 1)
	historyMode = false
	showHistoryWhenChatInput, showHistoryWhenCtrlShift = false, false
	state.uiDirty = false
	drawTextInput()
	end
	state.uiDirty = false
	if window.adjusting then state.scouterDrawAdjust() end
	font:SetTextColor(1, 1, 1, 1)
end

function widget:MousePress(x, y, button)
	local window = state.scouterWindow
	local overWindow = self:IsAbove(x, y)
	if (overWindow or showTextInput or state.mapDrawActive) and not state.scouterLayout() then return false end
	local wasHidden = window.hidden
	if button == 1 and overWindow and y >= window.header and chatShell.pressHeader(window, x, y, 2, true) then
		window.fadeDragging = nil
		if not wasHidden and window.hidden and showTextInput then window.pendingDraft = inputText; cancelChatInput() end
		return true
	end
	if button == 1 and window.adjusting and overWindow and y >= window.controlsBottom and y <= window.controlsTop then
		if chatShell.pressInfoButton(window, "chat", x, y) then return true end
		if y <= window.controlsTop - 53 * window.toolbarScale then
			if x >= window.left + 8 * window.toolbarScale and x <= window.left + 98 * window.toolbarScale then
				window.nameMode = window.nameMode == "Full" and "Short" or window.nameMode == "Short" and "Color" or "Full"
				state.uiDirty = true; state.scouterLayout()
			elseif x >= window.left + 110 * window.toolbarScale and x <= window.left + 198 * window.toolbarScale then
				window.bold = not window.bold
				state.uiDirty = true; state.scouterLayout()
			elseif x >= window.left + 210 * window.toolbarScale and x <= window.left + 290 * window.toolbarScale then
				window.showTimestamps = not window.showTimestamps
				state.uiDirty = true; state.scouterLayout()
			end
		elseif chatShell.pressOpacity(window, x, y, 8) then
			__spectator_chat_updateTextInputDlist = true
		end
		return true
	end
	if button == 1 and not window.hidden and overWindow and S.cornerDirection(x, y, window.left, window.bottom, window.right, window.scale) then
		chatShell.beginResize(window, x, y, window.heightPixels / window.scale)
		return true
	end
	-- Native input buttons, emoji picker and map-label interactions retain priority.
	if showTextInput or state.mapDrawActive then
		if window.nativePress(self, x, y, button) then return true end
	end
	if not overWindow then return false end
	if button ~= 1 then return true end
	if y >= window.header then
		if x >= window.right - 220 * window.toolbarScale and x <= window.right - 144 * window.toolbarScale then
			window.console, window.source, window.offset, window.followLatest = not window.console, nil, 0, true
		else chatShell.pressHeader(window, x, y, 2) end
	elseif window.scroller and x >= window.scroller.px and x <= window.scroller.sx
		and y >= window.scroller.py and y <= window.scroller.sy then
		local offset = window.scroller:press(y)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	else
		local row = math.floor((window.rowTop - y) / (window.lineHeight * window.scale)) + 1
		local item = window.rows[window.offset + row]
		if item and item.item.coords then Spring.SetCameraTarget(unpack(item.item.coords)) end
		if item and item.item.selectUnits then Spring.SelectUnitArray(item.item.selectUnits) end
	end
	return true
end

function widget:MouseMove(x, y, ...)
	local window = state.scouterWindow
	if window.fadeDragging then
		chatShell.move(window, self, x, y)
		__spectator_chat_updateTextInputDlist = true
	elseif window.resize then
		chatShell.move(window, self, x, y, 320, 100, 440, 180, 10)
		state.scouterLayout()
	elseif window.dragX then
		chatShell.move(window, self, x, y)
	elseif window.scroller and window.scroller:isDragging() then
		local offset = window.scroller:drag(y, true)
		if offset then window.offset = offset; window.followLatest = offset >= #window.rows - window.visibleRows end
	else return window.nativeMove(self, x, y, ...) end
end

function widget:MouseRelease(...)
	local window = state.scouterWindow
	chatShell.release(window)
	if window.scroller then window.scroller:drag(0, false) end
	return window.nativeRelease(self, ...)
end

function widget:MouseWheel(up)
	local x, y = Spring.GetMouseState()
	if not self:IsAbove(x, y) then return false end
	local window = state.scouterWindow
	if window.hidden or window.adjusting and y >= window.controlsBottom then return true end
	state.scouterLayout()
	window.offset = math.max(0, math.min(window.offset + (up and -1 or 1), #window.rows - window.visibleRows))
	window.followLatest = window.offset >= #window.rows - window.visibleRows
	return true
end

function widget:KeyPress(key, ...)
	local window = state.scouterWindow
	if S.hiddenWindows.chat then return false end
	if key == 13 or key == 271 then window.hidden = false end
	local handled = window.nativeKeyPress(self, key, ...)
	if (key == 13 or key == 271) and showTextInput and window.pendingDraft then
		local draft = window.pendingDraft; window.pendingDraft = nil
		state.insertInputTextAtCursor(draft)
	end
	return handled
end

function widget:GetConfigData()
	local config = state.scouterWindow.nativeGetConfig(self)
	config.stockDisplay = state.scouterWindow.stockDisplay
	config.scouterWindow = { x = state.scouterWindow.x, y = state.scouterWindow.y,
		width = state.scouterWindow.width, height = state.scouterWindow.height,
		transparency = 1 - state.scouterWindow.opacity, showTimestamps = state.scouterWindow.showTimestamps, hideBody = state.scouterWindow.hidden,
		nameMode = state.scouterWindow.nameMode, bold = state.scouterWindow.bold }
	return config
end

function widget:SetConfigData(config)
	state.scouterWindow.nativeSetConfig(self, config)
	state.scouterWindow.stockDisplay = config.stockDisplay
	if type(config.scouterWindow) == "table" then
		state.scouterWindow.bold = config.scouterWindow.bold ~= false
		state.scouterWindow.x = tonumber(config.scouterWindow.x) or 0.3
		state.scouterWindow.y = tonumber(config.scouterWindow.y) or 0.85
		state.scouterWindow.width = tonumber(config.scouterWindow.width) or 440
		state.scouterWindow.height = tonumber(config.scouterWindow.height) or 180
		state.scouterWindow.opacity = 1 - math.max(0, math.min(1, tonumber(config.scouterWindow.transparency) or 0.2))
		state.scouterWindow.showTimestamps = config.scouterWindow.showTimestamps ~= false
		state.scouterWindow.hidden = config.scouterWindow.hideBody == true
		state.scouterWindow.nameMode = config.scouterWindow.nameMode == "Short" and "Short" or config.scouterWindow.nameMode == "Color" and "Color" or "Full"
		state.uiDirty = true
	end
end

return widget
end


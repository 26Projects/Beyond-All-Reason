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
	return breakLongLines(lines, maxWidth, firstLineIndent, emojiTextWidth, fontSize, usedFont)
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


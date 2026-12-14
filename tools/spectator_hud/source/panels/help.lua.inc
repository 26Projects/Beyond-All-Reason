S.helpTopics = {
	core = { title = "Scouter", sections = {
		{ "Army, Eco and BP", "Army and Eco are estimated owned unit values: metal cost plus energy cost divided by 60. Construction progress weights unfinished units. Army includes mobile combat units; commanders and static defenses are excluded. Eco includes metal and energy structures. BP is the summed build speed of completed builders and factories. Resource strips show current stores relative to storage capacity when that information is available." },
		{ "Focus: recent investment", "Every 5 game seconds, Focus reviews construction observed during the previous 20 seconds. Only increases in construction progress count as investment; existing units, transfers and combat losses are not new spending. A category taking at least 55% of recent investment normally determines the label: Arming, Scaling, Adding BP, Teching or Fortifying." },
		{ "Adding BP and Spamming", "Adding BP also requires at least 200 equivalent value invested and net growth in completed build power. Spamming takes priority when T1 combat units receive at least 50% of investment, with at least four completions across two or more T1 labs during the window. The player must have completed an advanced factory or own at least 6,000 Eco value." },
		{ "Quiet, Mixed and observation", "Less than 50 equivalent value of recent investment gives Quiet. Spending without a qualifying dominant category gives Mixed. New tracking has a 10-second observation period. Unseen and Last seen indicate missing or stale observations. Focus estimates activity, not intent. Reloading does not reconstruct construction that was never observed." },
		{ "Identity and team ordering", "Connection, flag, rank and OpenSkill identify players. A missing player slot stays as dashes. In games with more than two alliances, fully resigned or eliminated alliances move behind active ones. Disconnection alone does not eliminate a team. Names select a player's view; a double-click follows their camera where supported." },
		{ "Toolbar readouts", "The clock shows game time, observed simulation speed, FPS and local time. Unit counts distinguish the viewed team's count and limit from the total across teams. Wind shows current speed and its range; tidal output appears where applicable. Commander counts distinguish the viewed alliance from opponents. Native camera and music controls remain available through BAR's supported interfaces or stock fallbacks." },
	} },
	teamArmy = { title = "Team Armies", sections = {
		{ "Reading the comparison", "Two sides use tug-of-war bars: each side's width is its share of their combined value. The center badge shows the percentage lead over the smaller value: 200 versus 100 is a 100% lead. Both zero gives 0%; one positive side against zero gives an infinite lead. Stacked bars show shares across all included alliances. Colors identify the sides; hover shows the underlying values." },
		{ "Land, Sea and Air", "These bars total mobile combat value using metal plus energy/60, weighted by construction progress. Flying units are Air; ships and submarines are Sea; other mobile combat units, including hovercraft and amphibious units, are Land. Commanders and static defenses are excluded. This composition value differs from the metal-only Army Value metric below." },
		{ "Metal and energy income", "M/s and E/s sum BAR's current income per second across each alliance. MP and EP sum cumulative metal and energy production reported by BAR. They are production totals, not stored resources or spending. BAR's resource and history updates can lag the visible action slightly." },
		{ "Army Value and Build Power", "The Army Value metric totals the metal cost of completed mobile armed units, excluding commanders. BP sums build speed for completed units that can assist construction. These metrics retain the original Spectator HUD calculation style; they need not equal the roster's equivalent-value Army or its builder/factory BP calculation." },
		{ "Damage and recent losses", "Damage is the cumulative damage dealt from BAR's latest team statistics. Loss is mobile combat value destroyed during the last 60 game seconds, using metal plus energy/60 and construction progress where known. Lower losses are better. Loss tracking starts with the widget's observations and is separate from cumulative damage." },
		{ "Estimated map control", "The map is divided into 1,024-unit cells. The alliance with the strongest weighted presence in an occupied cell owns that cell for this estimate; empty and equally contested cells stay neutral. Static units count three times and commanders receive a large weight; airborne units contribute less. Percentages use the whole grid. Dominion uses actual captured-territory counts when available. This is an estimate of presence, not a visibility or ownership boundary." },
		{ "Teams, players and stacked shares", "Teams combines allied engine teams, including AIs and excluding Gaia. Players compares individual engine team IDs; players sharing control of one engine team share its statistics. In stacked mode, map-control segment widths are relative to controlled territory while their numeric values remain percentages of the whole map. Pair map bars can leave neutral space between the sides." },
		{ "Choosing displayed bars", "Adjust UI has an individual switch for each metric and each Land, Air and Sea bar. Hidden rows are removed from the layout; your choices are saved and apply to both orientations and all comparison modes. The Team bars button still controls the additional metric bars as a group and preserves your individual choices. Individual switches change the display without changing the calculations." },
		{ "Refresh and visibility", "Comparisons refresh about every 5 seconds and require full spectator vision. Unavailable values are shown as unknown rather than treated as zero. Select distinct left/right sides in Compare; All teams restores the multi-alliance overview." },
	} },
	player = { title = "Player Details", sections = {
		{ "Income and average APM", "M/s and E/s are current resource income reported by BAR for the selected engine team. Average APM comes from BAR's existing player APM broadcasts and can initially be unavailable. These values follow the selected or watched player; shared-control players share team resources." },
		{ "Energy sources", "Each owned energy category shows structure count, current energy output per second and its share of all generation counted in this panel. Share = category output / total counted output times 100. Categories with no owned units are omitted. Other includes energy producers that do not fall into the named solar, fusion, tidal or wind categories. Generation shares are not shares of stored energy or total income from every possible source." },
		{ "Army makeup", "Land, Sea and Air shares use mobile combat value: metal plus energy/60, weighted by construction progress. Commanders, builders and static defenses are excluded by Scouter's classification. Flying units count as Air; ships/submarines as Sea; other mobile combat units as Land. Hover for counts and values. An empty army has an unfilled bar." },
		{ "Time in Focus states", "Each bar shows accumulated tracked game time in a Focus category, with its duration beside it. It is a history of Scouter's sampled labels, not a direct measurement of all spending since match start. Time before tracking began cannot be inferred. See Scouter's Info page for the 20-second Focus rules." },
		{ "Labs and production queues", "Labs show their normal build-option order, queued counts and a progress indicator on the option currently under construction. Queue counts aggregate repeated entries of the same unit type. A lab must remain without construction for one second before Idle appears. Click a heading to collapse its options. Unit icons select units for inspection; they do not issue build orders." },
		{ "Unit inventory and visibility", "The inventory groups currently observed owned units by type. Decorations and commander effigies are omitted. It includes more than combat units, so its total differs from Army makeup. Selected-player data refreshes about every half second. Private resource and queue information is read only for allies or full-vision spectators; hidden enemy units are excluded otherwise." },
	} },
	events = { title = "Scouter Events", sections = {
		{ "Lab notifications", "Online means the first completed lab of that type was observed for a player. Started notices identify observed T2/T3 construction. T3 factories are called Gantry or Amphib Gantry. Existing labs at initial tracking are recorded silently. Limited vision may reveal a lab later than its actual start or completion." },
		{ "Commander and power events", "The history records observed commander deaths, self-destructs and resurrections, plus the first observed geothermal, fusion and advanced-fusion completion for each player. Colors distinguish event categories; resurrection uses purple. Missing observations cannot be reconstructed as exact events." },
		{ "History and timestamps", "Times are game time at observation. Newest entries are at the top. Wheel down browses older entries; wheel up returns toward the newest. When already browsing older history, incoming events preserve the anchored entry where possible. Same-match history is saved across LuaUI reloads." },
	} },
	chat = { title = "Chat", sections = {
		{ "History and scrolling", "Messages run oldest at the top to newest at the bottom. At the bottom, new messages are followed automatically. Scroll upward to hold an older position. Messages switches between player chat and console output. Hide collapses the body without stopping message reception." },
		{ "Names, timestamps and text", "Full shows full sender names; Short uses ten UTF-8 characters; Color uses a sender-colored square. Timestamps are game time and can be hidden. Sender names and timestamps are one size smaller than message text. Messages wrap to the available width and rewrap after font or width changes." },
		{ "Typing and channels", "Enter opens the input area inside the window. The channel selector controls the destination. Arrow keys edit the draft and recall sent-message history; Escape cancels input. Emoji and autocomplete use BAR's bundled editor. Shared-unit notices shorten Advanced and Construction to Adv and Con. Scouter does not automatically send test messages." },
	} },
	info = { title = "Unit Details", sections = {
		{ "Single-unit information", "The compact card displays the selected unit, an explicit unit preview, or a hovered unit when no selection takes priority. It shows the portrait, health, metal/energy cost and applicable range, speed, build power, sight and construction progress. These are public unit-definition and observed unit values, not a copy of every field in BAR's stock Info card." },
		{ "Multiple selections", "Multiple units show grouped icons and counts plus summed metal cost, energy cost and build power. Click a group to select those units. Counts describe the current selection rather than every unit the player owns. Scroll to reach additional groups in a small window." },
	} },
	replay = { title = "Replay Controls", sections = {
		{ "Speed and playback", "Speed buttons request the displayed replay multiplier. Pause/Resume controls playback. Skip is available at initial replay startup. The engine can run below the requested speed if the simulation cannot keep up. These controls are only available in replays; they do not change a live match's simulation speed." },
	} },
}

S.factories.help = function(widget)
	local window = { x = 0.27, y = 0.86, width = 560, height = 440, opacity = 0.94, offset = 0 }
	local topic, rows, font, size = "core", {}, nil, 13
	local collapsed, revision, wrapped = {}, 0, {}
	widget.disabled = true

	local function rebuild()
		local width = (window.right - window.left) / window.scale - 34
		if wrapped.topic ~= topic or wrapped.width ~= width or wrapped.size ~= size or wrapped.font ~= font or wrapped.revision ~= revision then
			rows = {}
			local function line(text, section, heading)
				rows[#rows + 1] = { text = text, section = section, heading = heading }
			end
			local function paragraph(text, section, heading)
				local current = ""
				for word in text:gmatch("%S+") do
					local joined = current == "" and word or current .. " " .. word
					if font:GetTextWidth(joined) * (heading and size + 1 or size) <= width then current = joined
					else
						if current ~= "" then line(current, section, heading) end
						current = word
					end
				end
				if current ~= "" then line(current, section, heading) end
			end
			paragraph("Click a heading to collapse or expand its explanation.")
			line("")
			for index, section in ipairs(S.helpTopics[topic].sections) do
				paragraph((collapsed[index] and "[+] " or "[-] ") .. section[1], index, true)
				if not collapsed[index] then paragraph(section[2], index) end
				line("")
			end
			wrapped = { topic = topic, width = width, size = size, font = font, revision = revision }
		end
		window.rowHeight = (size + 5) * window.scale
		window.rows = math.max(0, math.floor((window.contentTop - window.bottom - 10 * window.scale) / window.rowHeight))
		window.offset = math.max(0, math.min(window.offset, #rows - window.rows))
		S.setContentScrollbar(window, false, window.left, window.bottom, window.right, window.contentTop - 3 * window.scale,
			window.scale, window.rows, math.max(0, #rows - window.rows))
	end

	function window.paintRows(activeFont, scale, lines, count, offset, left, top, rowHeight, textSize)
		activeFont:Begin()
		activeFont:SetOutlineColor(0, 0, 0, 1)
		for row = 1, count do
			local entry = lines[offset + row]
			if not entry then break end
			if entry.heading then activeFont:SetTextColor(0.96, 0.85, 0.4, 1)
			else activeFont:SetTextColor(1, 1, 1, 1) end
			activeFont:Print(entry.text, left + 10 * scale, top - row * rowHeight, (textSize + (entry.heading and 1 or 0)) * scale, "o")
		end
		activeFont:End()
	end

	S.attachWindowShell(widget, window, {
		key = "help", title = "Info", titleDrop = 17, adjustEdge = 2, adjustHeight = 74,
		fontSliderDrop = 37, opacityLabelDrop = 17, bodyBehindHeader = true, adjustBackground = true,
		infoTopic = false, scrollbar = true,
		fade = { left = 66, width = 80, drop = 13, knobHeight = 4 },
		resize = { minWidth = 320, minHeight = 160, width = 560, height = 440 },
		close = function() widget.disabled = true; window.adjusting = false; S.windowShell.release(window) end,
		drawTitle = function(activeFont, x, y, scale)
			activeFont:Print("Info - " .. S.helpTopics[topic].title, x, y, S.headerTextSize(scale, 12) * scale, "o")
		end,
		measure = function(width, height)
			local scale = math.min(Spring.GetConfigFloat("ui_scale", 1), width / 320, height / 160)
			size = S.manualFontSizes.help or 13
			local w, h = math.min(width, window.width * scale), math.min(height, window.height * scale)
			return scale, w, h, S.toolbarScale(scale, size, 13, w, 260), size
		end,
		getFont = function()
			font = WG.fonts.getFont(window.bold and "fonts/exo2/Exo2-Bold.ttf" or "fonts/Exo2-Regular.otf", 1, 0.2, 2)
			return font
		end,
		drawContent = function(self)
			rebuild()
			S.cachedPaint(self.paintCache, "helpRows", window.paintRows, font, window.scale, rows, window.rows,
				window.offset, window.left, window.contentTop, window.rowHeight, size)
		end,
		pressContent = function(_, y)
			local row = math.floor((window.contentTop - y) / window.rowHeight) + 1
			local entry = rows[window.offset + row]
			if entry and entry.heading then
				collapsed[entry.section] = not collapsed[entry.section]
				revision = revision + 1
			end
		end,
	})

	function widget:Open(key)
		topic = S.helpTopics[key] and key or "core"
		window.hidden, window.adjusting, window.offset = false, false, 0
		collapsed, revision = {}, revision + 1
		self.disabled = false
	end

	local isAbove = widget.IsAbove
	function widget:IsAbove(x, y)
		return not self.disabled and isAbove(self, x, y)
	end

	function widget:MouseWheel(up)
		local x, y = Spring.GetMouseState()
		if not self:IsAbove(x, y) then return false end
		if not window.adjusting and font then
			rebuild()
			window.offset = math.max(0, math.min(window.offset + (up and -1 or 1), #rows - window.rows))
		end
		return true
	end
end

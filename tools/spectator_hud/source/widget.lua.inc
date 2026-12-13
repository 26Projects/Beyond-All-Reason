-- Scouter standalone widget source. GPL-2.0-or-later.
-- Install this file in LuaUI/Widgets; enable Scouter_Spectator once, then use its top-menu icon.
local widget = widget
BAR = BAR or { Utilities = Spring.Utilities, I18N = Spring.I18N }
local S = { factories = {}, children = {}, saved = {}, privateGlobals = {}, clearGlobals = {}, enabledKey = "ScouterSpectatorEnabled" }
function widget:GetInfo()
	local version = "1.1"
	return { name = "Scouter_Spectator", version = version,
		desc = "v" .. version .. " Performance Overhaul. Spectator controls and analysis. Use the Scouter icon beside the top menu to switch on/off.",
		author = "26Projects, Codex; BAR controls by their original authors", date = "December 2026",
		license = "GNU GPL, v2 or later", layer = 0, enabled = false,
		replaces = Spring.GetSpectatingState() and Spring.GetConfigInt(S.enabledKey, 1) == 1 and {
			"Spectator HUD", "AdvPlayersList", "AdvPlayersList Game Info", "AdvPlayersList Unit Totals", "AdvPlayersList Music Player New",
			"Player-TV", "Clearmapmarks button", "Info", "Build menu", "Grid menu", "Order menu", "Scouter", "Ecostats", "Chat", "Top Bar", "Converter Usage", "Rejoin progress", "Vote interface",
			Spring.IsReplay() and "Replay buttons" or nil } or {} }
end


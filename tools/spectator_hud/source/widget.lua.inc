-- Scouter standalone widget source. GPL-2.0-or-later.
-- Install this file in LuaUI/Widgets; enable Scouter_Spectator once, then use its top-menu icon.
local widget = widget
BAR = BAR or { Utilities = Spring.Utilities, I18N = Spring.I18N }
local S = { factories = {}, children = {}, saved = {}, privateGlobals = {}, clearGlobals = {}, enabledKey = "ScouterSpectatorEnabled" }
function widget:GetInfo()
	local version = "1.1"
	local replaces = {}
	if Spring.GetSpectatingState() and Spring.GetConfigInt(S.enabledKey, 1) == 1 then
		replaces = {
			"Spectator HUD", "AdvPlayersList", "AdvPlayersList Game Info", "AdvPlayersList Unit Totals",
			"Build menu", "Grid menu", "Order menu", "Scouter", "Ecostats", "Top Bar", "Converter Usage", "Clearmapmarks button", "Chat", "Info",
		}
		if Spring.IsReplay() then replaces[#replaces + 1] = "Replay buttons" end
	end
	return { name = "Scouter_Spectator", version = version,
		desc = "v" .. version .. " Performance Overhaul. Spectator controls and analysis. Use the Scouter icon beside the top menu to switch on/off.",
		author = "26Projects, Codex; BAR controls by their original authors", date = "December 2026",
		license = "GNU GPL, v2 or later", layer = 0, enabled = false,
		replaces = replaces }
end


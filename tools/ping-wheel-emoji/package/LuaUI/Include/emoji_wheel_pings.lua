-- SPDX-License-Identifier: GPL-2.0-or-later
-- Original labels, order and colors from SSJGabraham/Ping-Wheel (Errrrrrr / zxbc).
-- https://github.com/SSJGabraham/Ping-Wheel/blob/main/gui_ping_wheel.lua
local commands = { -- the options in the ping wheel, displayed clockwise from 12 o'clock
	{ name = "🎯Attack", color = { 1, 0.5, 0.3, 1 } }, -- color is optional, if no color is chosen it will be white
	{ name = "🤖Com here", color = { 1, 1, 0.4, 1 } },
	{ name = "🛡️Defend", color = { 0.3, 0.8, 1, 1 } },
	{ name = "📡Radar pls", color = { 0.4, 0.8, 0.4, 1 } },
	{ name = "⏸️Wait", color = { 1, 1, 0.4, 1 } },
	{ name = "♻️Reclaim", color = { 0.4, 0.8, 0.4, 1 } },
	{ name = "🛑Stop", color = { 1, 0.2, 0.2, 1 } },
	{ name = "Air", color = { 0.3, 0.8, 1, 1 } },
}

local messages = {
	-- let's give these commands rainbow colors!
	{ name = "D-gun!", color = { 1, 1, 0.1, 1 } },
	{ name = "Nice work" }, -- ,      color = { 0, 0.8, 0.3, 1 } },
	{ name = "Thanks" }, -- ,  color = { 1, 1, 1, 1 } },
	{ name = "Sorry!" }, -- ,   color = { 1, 1, 1, 1 } },
	{ name = "On my way" }, -- , color = { 0.9, 0.7, 1, 1 } },
	{ name = "T3 coming" }, -- ,      color = { 0.6, 0.8, 1, 1 } },
	{ name = "Getting pushed" }, -- ,      color =  { 0.6, 0.8, 1, 1 } },
	{ name = "☢️Nuking here", color = { 1, 0.2, 0.2, 1 } },
}

return { commands = commands, messages = messages }

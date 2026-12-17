-- SPDX-License-Identifier: GPL-2.0-or-later
-- Matches BAR's chat emoji texture inset without overriding its chat module.
return {
	GetTexcoordInset = function()
		return 0.01
	end,
}

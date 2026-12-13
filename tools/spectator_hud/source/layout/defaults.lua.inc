S.layoutPresets = {
	{
		width = 1366, height = 768,
		core = { x = 0.01, y = 0.27, width = 1328, height = 190 },
		events = { x = 0.01, y = 0.71, width = 260, height = 195 },
		teamArmy = { x = 0.195, y = 0.97, width = 720, height = 92 },
		player = { x = 0.73, y = 0.87, width = 350, height = 279 },
		chat = { x = 0.225, y = 0.49, width = 440, height = 150 },
		info = { x = 0.73, y = 0.49, width = 350, height = 125 },
		music = { x = 0.73, y = 0.92, width = 350, height = 26 },
	},
	{
		width = 1920, height = 1080,
		core = { x = 0.02, y = 0.28, width = 1844, height = 260 },
		events = { x = 0.015, y = 0.73, width = 340, height = 225 },
		teamArmy = { x = 0.22, y = 0.97, width = 928, height = 100 },
		player = { x = 0.73, y = 0.89, width = 480, height = 345 },
		chat = { x = 0.23, y = 0.49, width = 550, height = 180 },
		info = { x = 0.73, y = 0.55, width = 480, height = 190 },
		music = { x = 0.73, y = 0.94, width = 480, height = 30 },
	},
	{
		width = 3440, height = 1440,
		core = { x = 0.15, y = 0.25, width = 2400, height = 300 },
		events = { x = 0.01, y = 0.69, width = 460, height = 300 },
		teamArmy = { x = 0.27, y = 0.97, width = 1580, height = 116 },
		player = { x = 0.77, y = 0.91, width = 730, height = 490 },
		chat = { x = 0.02, y = 0.46, width = 640, height = 210 },
		info = { x = 0.77, y = 0.55, width = 730, height = 230 },
		music = { x = 0.77, y = 0.95, width = 730, height = 32 },
	},
}

S.builtInLayouts = {
	["1366x768"] = {
		height = 736,
		layout = {
			chat = {
				height = 208.421036,
				nameMode = "Short",
				showTimestamps = false,
				transparency = 0.59254372,
				width = 437.894745,
				x = 0.44428152,
				y = 0.26902172,
			},
			core = {
				playerIdentityOptions = {
					horizontal = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
					vertical = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
				},
				transparency = 0.42307621,
				vertical = true,
				windowHeights = {
					horizontal = 286.200012,
					vertical = 432.042084,
				},
				windowWidths = {
					horizontal = 910.585083,
					vertical = 366.828979,
				},
				x = 0,
				y = 0.55766302,
			},
			events = {
				height = 209.35791,
				opacity = 0.33706456,
				width = 267.368469,
				x = 0.25548938,
				y = 0.27023101,
			},
			fontSizes = {
				chat = 14,
			},
			info = {
				height = 131.35965,
				width = 363.671112,
				x = 0.38801742,
				y = 1,
			},
			music = {
				height = 30.4386177,
				width = 239.460449,
				x = 0.83322036,
				y = 0.96619564,
			},
			player = {
				height = 433.026306,
				opacity = 0.40043864,
				orientationSizes = {},
				vertical = true,
				width = 243.671097,
				x = 0.83028769,
				y = 0.92690665,
			},
			teamArmy = {
				height = 100.936859,
				opacity = 0.17850879,
				orientationSizes = {},
				vertical = true,
				width = 360,
				x = 0.74926686,
				y = 0.36939231,
			},
			vote = {
				x = 0.45668605,
				y = 0.81527776,
			},
		},
		uiScale = 0.95,
		width = 1364,
	},
	["1920x1080"] = {
		height = 1048,
		layout = {
			chat = {
				height = 177.855743,
				nameMode = "Full",
				showTimestamps = true,
				transparency = 0.59254372,
				width = 792.028564,
				x = 0.30813348,
				y = 1,
			},
			core = {
				playerIdentityOptions = {
					horizontal = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
					vertical = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
				},
				transparency = 0.42307621,
				vertical = false,
				windowHeights = {
					horizontal = 301.473663,
					vertical = 388.336914,
				},
				windowWidths = {
					horizontal = 1330.60974,
					vertical = 955.263184,
				},
				x = 0.20907195,
				y = 0.27328244,
			},
			events = {
				height = 299.298218,
				opacity = 0.33706456,
				width = 268.048157,
				x = 0.86723369,
				y = 0.27131042,
			},
			fontSizes = {
				core = 15,
			},
			info = {
				height = 196.179352,
				width = 342.631592,
				x = 0.83029199,
				y = 0.93226039,
			},
			music = {
				height = 38.0116692,
				width = 342.631592,
				x = 0.83029199,
				y = 0.96671754,
			},
			player = {
				height = 699.999939,
				opacity = 0.40043864,
				orientationSizes = {
					horizontal = {
						height = 531.345032,
						width = 600,
					},
				},
				vertical = true,
				width = 342.631592,
				x = 0.83029199,
				y = 0.90585232,
			},
			teamArmy = {
				height = 121.473694,
				opacity = 0.17850879,
				orientationSizes = {
					horizontal = {
						height = 230.526321,
						width = 758.982544,
					},
				},
				vertical = true,
				width = 422.105255,
				x = 0,
				y = 0.27328244,
			},
			vote = {
				x = 0.43720931,
				y = 0.85694444,
			},
		},
		uiScale = 0.95,
		width = 1918,
	},
	["3440x1440"] = {
		height = 1440,
		layout = {
			chat = {
				height = 475.78952,
				nameMode = "Full",
				showTimestamps = true,
				transparency = 0.59254372,
				width = 746.754211,
				x = 0,
				y = 0.61388892,
			},
			core = {
				playerIdentityOptions = {
					horizontal = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
					vertical = {
						flag = true,
						ping = true,
						rank = true,
						skill = true,
					},
				},
				transparency = 0.42307621,
				vertical = true,
				windowHeights = {
					horizontal = 508.828827,
					vertical = 842.736877,
				},
				windowWidths = {
					horizontal = 1740,
					vertical = 588.421082,
				},
				x = 0.83749998,
				y = 0.55597222,
			},
			events = {
				height = 350.526367,
				opacity = 0.33706456,
				width = 471.578949,
				x = 0.86976743,
				y = 0.78674239,
			},
			fontSizes = {
				core = 19,
				player = 21,
				teamArmy = 15,
			},
			info = {
				height = 191.578934,
				width = 474.736847,
				x = 0.86889535,
				y = 0.93472224,
			},
			music = {
				height = 51.578949,
				width = 474.736847,
				x = 0.86889535,
				y = 0.96875,
			},
			player = {
				height = 454.736877,
				opacity = 0.40043864,
				orientationSizes = {
					vertical = {
						height = 892.631531,
						width = 545.391296,
					},
				},
				vertical = false,
				width = 1066.3158,
				x = 0,
				y = 0.30000001,
			},
			teamArmy = {
				height = 117.052612,
				opacity = 0.17850879,
				orientationSizes = {
					horizontal = {
						height = 438.105255,
						width = 720,
					},
					vertical = {
						height = 92,
						width = 1212.63159,
					},
				},
				vertical = false,
				width = 1243.15796,
				x = 0.32587209,
				y = 1,
			},
			vote = {
				x = 0.43720931,
				y = 0.85694444,
			},
		},
		uiScale = 0.95,
		width = 3440,
	},
}

for _, preset in pairs(S.builtInLayouts) do
	local layout = preset.layout
	layout.hiddenWindows, layout.largeFonts = {}, false
	local common = {
		chat = { bold = true, hideBody = false },
		core = {
			bold = true, hidden = false, scaleMultiplier = 1, showFocus = true, showResources = true, showValues = true,
			rosterNameModes = { horizontal = "Full", vertical = "Full" },
		},
		events = { hidden = false },
		info = {
			bold = true, hidden = false, opacity = 0.60000002,
			nativeDisplay = { alwaysShow = false, displayMapPosition = false, showBuilderBuildlist = true },
		},
		music = { nativeDisplay = { showGUI = true } },
		player = { bold = true, hidden = false, nameMode = "Full", placementVersion = 1, showLabs = true, showUnits = true },
		teamArmy = { bold = true, hidden = false, layoutVersion = 2, showLabels = true, showMetrics = true },
	}
	for panel, defaults in pairs(common) do
		for key, value in pairs(defaults) do
			if layout[panel][key] == nil then layout[panel][key] = value end
		end
	end
end

function S.defaultLayout(width, height)
	local best, bestDistance
	for _, preset in ipairs(S.layoutPresets) do
		local distance = math.log(width / preset.width)^2 + math.log(height / preset.height)^2
		if not bestDistance or distance < bestDistance then best, bestDistance = preset, distance end
	end
	return best
end

function S.defaultPanelConfig(preset, key, width, height, uiScale)
	if key == "replay" then return { x = 0.50, y = 0.75, hidden = false, opacity = 0.7 } end
	local rect = preset[key]
	if not rect then return end
	local w, h = rect.width / preset.width * width / uiScale, rect.height / preset.height * height / uiScale
	local config = { x = rect.x, y = rect.y, width = w, height = h }
	if key == "core" then
		config.vertical = false
		config.windowWidths = { horizontal = w, vertical = preset.player.width / preset.width * width / uiScale }
		config.windowHeights = { horizontal = h, vertical = height * 0.54 / uiScale }
	elseif key == "player" then
		config.placementVersion = 1
		config.vertical = preset.width < 3440
	elseif key == "teamArmy" then
		config.height = rect.height
		config.vertical = false
		config.layoutVersion = 1
	elseif key == "chat" or key == "info" or key == "music" then
		return { scouterWindow = config }
	end
	return config
end

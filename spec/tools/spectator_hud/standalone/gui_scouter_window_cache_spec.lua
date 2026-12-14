local path = "tools/spectator_hud/standalone/gui_scouter_spectator.lua"

local function loadSection(source, pattern, env, suffix)
	local section = assert(source:match(pattern)) .. (suffix or "")
	local chunk = loadstring and setfenv(assert(loadstring(section)), env) or assert(load(section, path, "t", env))
	return chunk()
end

describe("Scouter window caches", function()
	local file = assert(io.open(path, "rb"))
	local source = file:read("*a")
	file:close()

	it("keeps title bars compact regardless of content font size or window width", function()
		local env = setmetatable({ S = {} }, { __index = _G })
		loadSection(source, "(function S%.toolbarScale.-)function S%.limitPanelResize", env)
		for _, scale in ipairs({ 0.75, 1, 1.5 }) do
			for _, fontSize in ipairs({ 10, 11, 14, 20, 24 }) do
				for _, width in ipairs({ 320, 480, 1000 }) do
					assert.equals(math.min(scale * 0.8, width / 260), env.S.toolbarScale(scale, fontSize, 11, width, 260))
				end
			end
		end
	end)

	it("uses the drawn bold bounds and the adjustment scale for slider hits", function()
		local button, fontSlider
		local function noop() end
		local env = setmetatable({
			S = { drawFontSlider = function(_, _, _, scale) fontSlider = scale end },
			gl = { Color = noop, Rect = noop },
		}, { __index = _G })
		loadSection(source, "(S%.windowShell = {}.-)function S%.windowShell.beginDrag", env)
		local shell = env.S.windowShell
		assert.equals(12, shell.adjustTextSize())
		local window = {
			left = 10, controlsTop = 100, toolbarScale = 1,
			fadeLeft = 30, fadeRight = 90, fadeY = 70, opacity = 0.5,
		}
		shell.drawBold(window, { Button = function(...) button = { ... } end }, noop, 80, 0.5)
		assert.is_true(shell.overBold(window, button[1], button[2], 80, 0.5))
		assert.is_false(shell.overBold(window, button[1], button[2] - 1, 80, 0.5))
		shell.drawSliders(window, "player", 40, 4, 0.5)
		assert.equals(0.5, fontSlider)
		assert.is_nil(shell.pressOpacity(window, 90, 75, 8, 0.5))
		assert.is_true(shell.pressOpacity(window, 90, 74, 8, 0.5))
		assert.equals(1, window.opacity)
	end)

	it("invalidates window drawing on a changed argument and falls back if compilation fails", function()
		local compiled, painted, deleted, calls = 0, 0, 0, 0
		local env = setmetatable({
			S = {},
			gl = {
				CreateList = function(painter, value)
					compiled = compiled + 1
					if value == 3 then return 0 end
					painter(value)
					return compiled
				end,
				CallList = function()
					calls = calls + 1
				end,
				DeleteList = function()
					deleted = deleted + 1
				end,
			},
		}, { __index = _G })
		loadSection(source, "(function S%.cachedPaint.-)function S%.paintPanelBackground", env)
		local cache = {}
		local function paint(value)
			painted = value
		end
		env.S.cachedPaint(cache, "rows", paint, 1)
		env.S.cachedPaint(cache, "rows", paint, 1)
		assert.equals(1, compiled)
		assert.equals(2, calls)
		env.S.cachedPaint(cache, "rows", paint, 2)
		assert.equals(2, painted)
		assert.equals(1, deleted)
		env.S.cachedPaint(cache, "rows", paint, 3)
		assert.equals(3, painted)
		assert.equals(2, deleted)
		assert.equals(3, calls)
	end)

	it("keeps icon graphics cached while click targets refresh and rebuilds badges when counts change", function()
		local function noop() end
		local builds, badges, selectedIcon = 0, {}, nil
		local env = setmetatable({
			iconGrid = { cells = {}, count = 0 },
			hits = {},
			panel = {
				left = 0, summaryWidth = 0, bodyBottom = 20, offset = 0, scale = 1,
				fontSize = 12, iconSize = 40, iconPitch = 44, unitScroll = { offset = 0, columns = 1 },
			},
			rows = {},
			font = { GetTextWidth = function(_, value)
				return #value
			end },
			WG = { FlowUI = {} },
			gl = {
				Texture = noop,
				Color = noop,
				Rect = noop,
				TexRect = noop,
				CreateList = function(paint)
					builds = builds + 1
					paint()
					return builds
				end,
				CallList = noop,
				DeleteList = noop,
			},
			number = tostring,
			text = function(value)
				badges[#badges + 1] = value
			end,
			drawIcon = function(definition)
				selectedIcon = definition
			end,
		}, { __index = _G })
		local hitAt = loadSection(source, "(function iconGrid%.deleteList.-)function header%.drawTitle", env, "return playerHitAt")
		local function setUnits(unitID, amount)
			env.rows = { {
				kind = "icons", y = 12, height = 44, horizontalUnits = true,
				cells = { { def = 5, units = { unitID }, amount = amount }, { def = 6, units = { 40 }, amount = 1 } },
			} }
		end
		local renderer = { Unit = noop }
		setUnits(10, 2)
		env.iconGrid.draw(100, renderer)
		assert.equals(5, selectedIcon)
		assert.same({ "2" }, badges)
		assert.equals(10, hitAt(20, 65).cell.units[1])
		setUnits(20, 2)
		env.iconGrid.draw(100, renderer)
		assert.equals(1, builds)
		assert.equals(20, hitAt(20, 65).cell.units[1])
		setUnits(20, 3)
		env.iconGrid.draw(100, renderer)
		assert.equals(2, builds)
		assert.same({ "2", "3" }, badges)
		env.panel.unitScroll.offset = 1
		env.iconGrid.draw(100, renderer)
		assert.equals(3, builds)
		assert.equals(6, selectedIcon)
		assert.equals(40, hitAt(20, 65).cell.units[1])
	end)
end)

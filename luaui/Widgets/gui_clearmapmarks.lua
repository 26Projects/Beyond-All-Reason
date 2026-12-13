local widget = widget ---@type Widget

function widget:GetInfo()
	return {
		name = "Clearmapmarks button",
		desc = "clears mapmarks, located next to advplayerlist",
		author = "Floris",
		date = "24 july 2016",
		license = "GNU GPL, v2 or later",
		layer = -5, -- set to -5 to draw mascotte on top of advplayerlist
		enabled = true,
	}
end

-- Localized Spring API for performance
local spEcho = Spring.Echo

local iconTexture = ":n:LuaUI/Images/mapmarksfx/eraser.dds"
local iconSize = 18

local glTranslate = gl.Translate
local glPushMatrix = gl.PushMatrix
local glPopMatrix = gl.PopMatrix
local glCreateList = gl.CreateList
local glDeleteList = gl.DeleteList
local glCallList = gl.CallList

local toolbarPositionProvider
local drawlist = {}
local xPos = 0
local yPos = 0

local usedImgSize = iconSize
local continuouslyClean = false
local math_isInRect = math.isInRect

local function RectQuad(px, py, sx, sy)
	local o = 0.008 -- texture offset, because else grey line might show at the edges
	gl.TexCoord(o, 1 - o)
	gl.Vertex(px, py, 0)
	gl.TexCoord(1 - o, 1 - o)
	gl.Vertex(sx, py, 0)
	gl.TexCoord(1 - o, o)
	gl.Vertex(sx, sy, 0)
	gl.TexCoord(o, o)
	gl.Vertex(px, sy, 0)
end

local function DrawRect(px, py, sx, sy)
	gl.BeginEnd(GL.QUADS, RectQuad, px, py, sx, sy)
end

local function createList()
	if drawlist[1] ~= nil then
		glDeleteList(drawlist[1])
	end
	drawlist[1] = glCreateList(function()
		gl.Texture(iconTexture)
		DrawRect(-usedImgSize, 0, 0, usedImgSize)
		gl.Texture(false)
	end)
	if WG.tooltip ~= nil then
		WG.tooltip.AddTooltip(
			"clearmapmarks",
			{ xPos - usedImgSize, yPos, xPos, yPos + usedImgSize },
			BAR.I18N("ui.clearMapmarks.tooltipctrl"),
			nil,
			BAR.I18N("ui.clearMapmarks.tooltip")
		)
	end
end

local function clearDrawing()
	if drawlist[1] then
		glDeleteList(drawlist[1])
		drawlist[1] = nil
	end
	if WG.tooltip and WG.tooltip.RemoveTooltip then WG.tooltip.RemoveTooltip("clearmapmarks") end
end

local function updatePosition(force)
	local nextX, nextY, nextSize
	if toolbarPositionProvider then
		local slot = toolbarPositionProvider()
		if slot then
			nextSize = math.floor(iconSize * slot[5])
			nextX = slot[4] - 2 * slot[5]
			nextY = slot[3] + (slot[1] - slot[3] - nextSize) / 2
		end
	elseif WG.advplayerlist_api then
		local viewWidth = Spring.GetViewGeometry()
		local margin = WG.FlowUI.elementPadding
		local position = WG.advplayerlist_api.GetPosition()
		nextX = viewWidth - margin
		nextY = math.max(0, position[3]) + margin
		nextSize = math.floor(iconSize * position[5])
	end
	if not nextX then
		if drawlist[1] then clearDrawing() end
		return false
	end
	if force or not drawlist[1] or nextX ~= xPos or nextY ~= yPos or nextSize ~= usedImgSize then
		xPos, yPos, usedImgSize = nextX, nextY, nextSize
		createList()
	end
	return true
end

local sec = 0
function widget:Update(dt)
	sec = sec + dt
	if sec > 0.5 then
		sec = 0
		updatePosition()
	end
end

function widget:MapDrawCmd(playerID, cmdType, startx, starty, startz, a, b, c)
	if continuouslyClean then
		return true
	end
end

local function drawButton()
	if drawlist[1] ~= nil then
		local mx, my = Spring.GetMouseState()
		glPushMatrix()
		glTranslate(xPos, yPos, 0)
		if math_isInRect(mx, my, xPos - usedImgSize, yPos, xPos, yPos + usedImgSize) then
			--Spring.SetMouseCursor('cursornormal')
			gl.Color(1, 1, 1, 1)
		else
			gl.Color(0.88, 0.88, 0.88, 0.9)
		end
		glCallList(drawlist[1])
		glPopMatrix()
	end
end

local function pressButton(mx, my, mb)
	if mb == 1 and updatePosition() and math_isInRect(mx, my, xPos - usedImgSize, yPos, xPos, yPos + usedImgSize) then
		return true
	end
end

local function releaseButton(mx, my, mb)
	if mb == 1 and updatePosition() and math_isInRect(mx, my, xPos - usedImgSize, yPos, xPos, yPos + usedImgSize) then
		Spring.SendCommands({ "clearmapmarks" })
		updatePosition(true)
		if Script.LuaUI("ClearMapMarks") then
			Script.LuaUI.ClearMapMarks()
		end
		local _, ctrl, _, _ = Spring.GetModKeyState()
		if ctrl then
			continuouslyClean = not continuouslyClean
			WG.clearmapmarks.continuous = continuouslyClean
			if continuouslyClean then
				spEcho("clearmapmarks: continuously cleaning all mapmarks enabled (for current game)")
			else
				spEcho("clearmapmarks: continuously cleaning all mapmarks disabled")
			end
		end
	end
end

function widget:LanguageChanged()
	updatePosition(true)
end


function widget:Initialize()
	WG.clearmapmarks = {
		continuous = continuouslyClean,
		SetToolbarPositionProvider = function(provider)
			if toolbarPositionProvider == provider then return end
			toolbarPositionProvider = provider
			updatePosition(true)
		end,
		DrawToolbarButton = function()
			if toolbarPositionProvider and updatePosition() then drawButton() end
		end,
		PressToolbarButton = function(x, y, button)
			if toolbarPositionProvider then return pressButton(x, y, button) end
		end,
		ReleaseToolbarButton = function(x, y, button)
			if toolbarPositionProvider then releaseButton(x, y, button) end
		end,
	}
	updatePosition(true)
end

function widget:DrawScreen()
	if not toolbarPositionProvider then drawButton() end
end

function widget:MousePress(x, y, button)
	if not toolbarPositionProvider then return pressButton(x, y, button) end
end

function widget:MouseRelease(x, y, button)
	if not toolbarPositionProvider then releaseButton(x, y, button) end
end

function widget:Shutdown()
	clearDrawing()
	WG.clearmapmarks = nil
end

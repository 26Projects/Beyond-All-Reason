S.privateGlobals.info = { "__spectator_info_GetColor", "__spectator_info_checkChanges", "__spectator_info_doUpdate", "__spectator_info_doUpdateClock2", "__spectator_info_infoTex", "__spectator_info_updateTex" }
S.clearGlobals.info = function()
	__spectator_info_GetColor = nil
	__spectator_info_checkChanges = nil
	__spectator_info_doUpdate = nil
	__spectator_info_doUpdateClock2 = nil
	__spectator_info_infoTex = nil
	__spectator_info_updateTex = nil
end

-- Bundled BAR component: gui_info.lua
S.factories.info = function(widget)
local unitWindowAPI = {}

function widget:GetInfo()
	return {
		name = "Info",
		desc = "",
		author = "Floris",
		date = "April 2020",
		license = "GNU GPL, v2 or later",
		layer = 1,
		enabled = true,
	}
end

local alwaysShow = false

local width = 0
local height = 0

local zoomMult = 1.5
local defaultCellZoom = 0 * zoomMult
local rightclickCellZoom = 0.065 * zoomMult
local clickCellZoom = 0.065 * zoomMult
local hoverCellZoom = 0.03 * zoomMult
local showBuilderBuildlist = true
local displayMapPosition = false
local activeCmdID

local emptyInfo = false
local showEngineTooltip = false -- straight up display old engine delivered text

local iconTypes = require("gamedata/icontypes")
local weaponInfo = require("common/weapons")

local vsx, vsy = Spring.GetViewGeometry()

local hoverType, hoverData = "", ""
local customHoverType, customHoverData = nil, nil -- For external widgets (like PIP) to supply hover info
local sound_button = "LuaUI/Sounds/buildbar_add.wav"
local sound_button2 = "LuaUI/Sounds/buildbar_rem.wav"

local ui_scale = tonumber(Spring.GetConfigFloat("ui_scale", 1) or 1)

---@type ScreenRect
local backgroundRect = { 0, 0, 0, 0 }
local currentTooltip = ""
local lastUpdateClock = 0
local infoShows = false
local isPregame

local tooltipTitleColor = "\255\205\255\205"
local tooltipTextColor = "\255\255\255\255"
local tooltipLabelTextColor = "\255\200\200\200"
local tooltipDarkTextColor = "\255\133\133\133"
local tooltipValueColor = "\255\255\255\255"
local tooltipValueWhiteColor = "\255\255\255\255"
local tooltipValueYellowColor = "\255\253\192\76"

-- Cache frequently used color strings
local cachedColorStrings = {
	white = "\255\233\233\233",
	grey = "\255\215\215\215",
}

local selectionHowto = tooltipTextColor
	.. "Left click"
	.. tooltipLabelTextColor
	.. ": Select\n "
	.. tooltipTextColor
	.. "   + CTRL"
	.. tooltipLabelTextColor
	.. ": Select units of this type on map\n "
	.. tooltipTextColor
	.. "   + ALT"
	.. tooltipLabelTextColor
	.. ": Select 1 single unit of this unit type\n "
	.. tooltipTextColor
	.. "Right click"
	.. tooltipLabelTextColor
	.. ": Remove\n "
	.. tooltipTextColor
	.. "    + CTRL"
	.. tooltipLabelTextColor
	.. ": Remove only 1 unit from that unit type\n "
	.. tooltipTextColor
	.. "Middle click"
	.. tooltipLabelTextColor
	.. ": Move to center location\n "
	.. tooltipTextColor
	.. "    + CTRL"
	.. tooltipLabelTextColor
	.. ": Move to center off whole selection"

local anonymousName = "?????"

local bgpadding, ViewResizeUpdate, texOffset, displayMode
local loadedFontSize, font, font2, font2, cfgDisplayUnitID, cfgDisplayUnitDefID, rankTextures
local cellRect, cellPadding, cornerSize, cellsize, cellHovered
local gridHeight, selUnitsSorted, selUnitsCounts, selectionCells, customInfoArea, contentPadding
local displayUnitID, displayUnitDefID, doUpdateClock
local contentWidth, bfcolormap, selUnitTypes

local RectRound, UiUnit, elementCorner

local spGetCurrentTooltip = Spring.GetCurrentTooltip
local spGetSelectedUnits = Spring.GetSelectedUnits
local spGetSelectedUnitsCounts = Spring.GetSelectedUnitsCounts
local spGetSelectedUnitsSorted = Spring.GetSelectedUnitsSorted
local spGetSelectedUnitsCount = Spring.GetSelectedUnitsCount
local SelectedUnitsCount = Spring.GetSelectedUnitsCount()
local selectedUnits = Spring.GetSelectedUnits()
local spGetUnitDefID = Spring.GetUnitDefID
local spGetFeatureDefID = Spring.GetFeatureDefID
local spTraceScreenRay = Spring.TraceScreenRay
local spGetMouseState = Spring.GetMouseState
local spGetModKeyState = Spring.GetModKeyState
local spSelectUnitArray = Spring.SelectUnitArray
local spGetTeamUnitsSorted = Spring.GetTeamUnitsSorted
local spSelectUnitMap = Spring.SelectUnitMap
local spGetUnitHealth = Spring.GetUnitHealth
local spGetUnitResources = Spring.GetUnitResources
local spGetUnitExperience = Spring.GetUnitExperience
local spGetUnitWeaponState = Spring.GetUnitWeaponState
local spGetUnitRulesParam = Spring.GetUnitRulesParam
local spColorString = BAR.Utilities.Color.ToString

local math_floor = math.floor
local math_ceil = math.ceil
local math_min = math.min
local math_max = math.max
local math_isInRect = math.isInRect
local string_lines = string.lines

local os_clock = os.clock

local myTeamID = Spring.GetLocalTeamID()
local mySpec = Spring.GetSpectatingState()

local GL_QUADS = GL.QUADS
local glTexture = gl.Texture
local glTexRect = gl.TexRect
local glColor = gl.Color
local glBlending = gl.Blending
local GL_SRC_ALPHA = GL.SRC_ALPHA
local GL_ONE_MINUS_SRC_ALPHA = GL.ONE_MINUS_SRC_ALPHA
local GL_ONE = GL.ONE

local hideBuildlist

-- Reverse armor type table
local armorIndex = {}
for ii = 1, #Game.armorTypes do
	armorIndex[Game.armorTypes[ii]] = ii
end

local function round(value, numDecimalPlaces)
	if type(numDecimalPlaces) ~= "number" then
		numDecimalPlaces = 0
	end
	if type(value) == "number" and value == value and value > -math.huge and value < math.huge then
		local rounded = math.round(value, numDecimalPlaces)
		if rounded == rounded and rounded > -math.huge and rounded < math.huge then
			return string.format("%0." .. numDecimalPlaces .. "f", rounded)
		end
	end
	return 0
end

local unitDefInfo = {}
local unitRestricted = {}
local isWaterUnit = {}
local isGeothermalUnit = {}

-- Cache frequently used translated strings
local cachedTranslations = {}
local function getCachedTranslation(key)
	if not cachedTranslations[key] then
		cachedTranslations[key] = BAR.I18N(key)
	end
	return cachedTranslations[key]
end

-- String buffer for concatenation to reduce allocations
local stringBuffer = {}
local function clearStringBuffer()
	for i = #stringBuffer, 1, -1 do
		stringBuffer[i] = nil
	end
end

-- Reusable tables to reduce allocations in hot paths
local rightMouseButtonMap = {}
local emptyTable = {}
local shiftTable = { "shift" }
local unloadParams = { 0, 0, 0, 0 } -- x, y, z, unitID
local viewSelectionCmd = { "viewselection" }
local selectionUnitpicWarm = { warmed = {}, queued = {}, queuedSet = {}, candidateSet = {}, count = 0 }
local selectionUnitpicWarmPerFrame = 1

local showWeaponGroups = { ["0"] = true, ["1"] = true } -- <0:=fake weapons, 0:=always active, 1:=primary set, >1:=alternate sets

local function refreshUnitInfo()
	local builderTraits = {
		canBuild = function(def)
			return def.isFactory or next(def.buildOptions) ~= nil
		end,
		canAssist = function(def)
			return not def.isFactory and def.canAssist
		end,
		canCapture = function(def)
			return not def.isFactory and def.canCapture and def.buildDistance > 0
		end,
		canReclaim = function(def)
			return not def.isFactory and def.canReclaim and def.buildDistance > 0
		end,
		canRepair = function(def)
			return not def.isFactory and def.canRepair and def.buildDistance > 0
		end,
		canRestore = function(def)
			return not def.isFactory and def.canRestore and def.buildDistance > 0
		end,
	}
	local function hasBuilderTrait(def)
		for trait, check in pairs(builderTraits) do
			if check(def) then
				return true
			end
		end
		return false
	end

	for unitDefID, unitDef in pairs(UnitDefs) do
		unitDefInfo[unitDefID] = {}

		if unitDef.iconType and iconTypes[unitDef.iconType] and iconTypes[unitDef.iconType].bitmap then
			unitDefInfo[unitDefID].icontype = iconTypes[unitDef.iconType].bitmap
		end

		if
			unitDef.name == "armdl"
			or unitDef.name == "cordl"
			or unitDef.name == "legctl"
			or unitDef.name == "armlance"
			or unitDef.name == "cortitan"
			or unitDef.name == "legatorpbomber"
			or (unitDef.minWaterDepth > 0 or unitDef.modCategories.ship)
		then
			if
				not (unitDef.modCategories.hover or (unitDef.modCategories.mobile and unitDef.modCategories.canbeuw))
			then
				isWaterUnit[unitDefID] = true
			end
		end

		if unitDef.needGeo then
			isGeothermalUnit[unitDefID] = true
		end

		if unitDef.maxThisUnit == 0 then
			unitRestricted[unitDefID] = true
		end

		if unitDef.isAirUnit then
			unitDefInfo[unitDefID].airUnit = true
		end

		unitDefInfo[unitDefID].translatedHumanName = unitDef.translatedHumanName
		if unitDef.maxWeaponRange > 16 then
			unitDefInfo[unitDefID].maxWeaponRange = unitDef.maxWeaponRange
		end
		if unitDef.speed > 0 then
			if (tonumber(unitDef.customParams.speedfactorinwater or 1) or 1) == 1 then
				unitDefInfo[unitDefID].speed = round(unitDef.speed, 0)
			else
				local speed = unitDef.speed
				local speedInWater =
					math.round(speed * math.clamp(tonumber(unitDef.customParams.speedfactorinwater), 0, 1e4))
				unitDefInfo[unitDefID].speedMin = math.min(speed, speedInWater)
				unitDefInfo[unitDefID].speedMax = math.max(speed, speedInWater)
			end
		end
		if unitDef.rSpeed > 0 then
			unitDefInfo[unitDefID].reverseSpeed = round(unitDef.rSpeed, 0)
		end
		if unitDef.stealth then
			unitDefInfo[unitDefID].stealth = true
		end
		if unitDef.cloakCost and unitDef.canCloak then
			unitDefInfo[unitDefID].cloakCost = unitDef.cloakCost
			if unitDef.cloakCostMoving > unitDef.cloakCost then
				unitDefInfo[unitDefID].cloakCostMoving = unitDef.cloakCostMoving
			end
		end
		if unitDef.isTransport then
			unitDefInfo[unitDefID].transport =
				{ unitDef.transportMass, unitDef.transportSize, unitDef.transportCapacity }
		end
		if unitDef.customParams.paralyzemultiplier then
			unitDefInfo[unitDefID].paralyzeMult = tonumber(unitDef.customParams.paralyzemultiplier)
		end
		unitDefInfo[unitDefID].armorType = Game.armorTypes[unitDef.armorType or 0] or "???"

		if unitDef.sightDistance > 0 then
			unitDefInfo[unitDefID].sightDistance = unitDef.sightDistance
		end
		if unitDef.airSightDistance > 0 then
			unitDefInfo[unitDefID].airSightDistance = unitDef.airSightDistance
		end
		if unitDef.radarDistance > 0 then
			unitDefInfo[unitDefID].radarDistance = unitDef.radarDistance
		end
		if unitDef.sonarDistance > 0 then
			unitDefInfo[unitDefID].sonarDistance = unitDef.sonarDistance
		end
		if unitDef.radarDistanceJam > 0 then
			unitDefInfo[unitDefID].radarDistanceJam = unitDef.radarDistanceJam
		end
		if unitDef.sonarDistanceJam > 0 then
			unitDefInfo[unitDefID].sonarDistanceJam = unitDef.sonarDistanceJam
		end
		if unitDef.seismicDistance > 0 then
			unitDefInfo[unitDefID].seismicDistance = unitDef.seismicDistance
		end

		if unitDef.customParams.energyconv_capacity and unitDef.customParams.energyconv_efficiency then
			unitDefInfo[unitDefID].metalmaker = {
				tonumber(unitDef.customParams.energyconv_capacity),
				tonumber(unitDef.customParams.energyconv_efficiency),
			}
		end

		unitDefInfo[unitDefID].description = unitDef.translatedTooltip
		unitDefInfo[unitDefID].energyCost = unitDef.energyCost
		unitDefInfo[unitDefID].metalCost = unitDef.metalCost
		unitDefInfo[unitDefID].energyStorage = unitDef.energyStorage
		unitDefInfo[unitDefID].metalStorage = unitDef.metalStorage

		unitDefInfo[unitDefID].health = unitDef.health
		unitDefInfo[unitDefID].buildTime = unitDef.buildTime
		unitDefInfo[unitDefID].buildPic = unitDef.buildPic and true or false
		if unitDef.canStockpile then
			unitDefInfo[unitDefID].canStockpile = true
		end
		if unitDef.buildSpeed > 0 and hasBuilderTrait(unitDef) then
			unitDefInfo[unitDefID].buildSpeed = unitDef.buildSpeed
		end
		if unitDef.buildOptions[1] then
			unitDefInfo[unitDefID].buildOptions = unitDef.buildOptions
		end
		if unitDef.extractsMetal > 0 then
			unitDefInfo[unitDefID].mex = true
		end
		local weapons = unitDef.weapons

		-----------------------------------------------------
		-- Utility functions for calculating weapon values --
		-----------------------------------------------------

		local function addPrimaryDPS(minDPS, maxDPS)
			unitDefInfo[unitDefID].mindps = (unitDefInfo[unitDefID].mindps or 0) + minDPS
			unitDefInfo[unitDefID].maxdps = (unitDefInfo[unitDefID].maxdps or 0) + maxDPS
		end

		local function addSecondaryDPS(minDPS, maxDPS)
			unitDefInfo[unitDefID].maxdps = (unitDefInfo[unitDefID].maxdps or 0) + maxDPS
		end

		local function calculateLaserDPS(def, damage)
			return weaponInfo.GetDamagePerSecond(def, damage)
		end

		local function calculateWeaponDPS(def, damage)
			local reloadDPS = damage * (def.salvoSize * def.projectiles) / def.reload
			local stockpileDPS = damage
				* (def.salvoSize * def.projectiles)
				/ (def.stockpile and def.stockpileTime / 30 or def.reload)
			return math_min(reloadDPS, stockpileDPS), math_max(reloadDPS, stockpileDPS)
		end

		local function calculateClusterDPS(def, damage)
			local munition = unitDef.name .. "_" .. def.customParams.cluster_def
			local cmNumber = def.customParams.cluster_number
			local cmDamage = WeaponDefNames[munition].damages[0]

			local mainDps = (def.salvoSize * def.projectiles) / def.reload * damage
			local cmunDps = (def.salvoSize * def.projectiles) / def.reload * (cmNumber * cmDamage)
			return mainDps, mainDps + cmunDps
		end

		local function calculateAreaDPS(def, damage)
			local burst = def.salvoSize * def.projectiles
			local impactDps = damage * burst / def.reload
			local areaDps = def.customParams.area_onhit_damage -- by definition
			local damageMax =
				math_max(impactDps + areaDps, areaDps * burst * def.customParams.area_onhit_time / def.reload)
			return impactDps, damageMax
		end

		local function setEnergyAndMetalCosts(def)
			if
				def.energyCost > 0
				and (not unitDefInfo[unitDefID].energyPerShot or def.energyCost > unitDefInfo[unitDefID].energyPerShot)
			then
				unitDefInfo[unitDefID].energyPerShot = def.energyCost
			end
			if
				def.metalCost > 0
				and (not unitDefInfo[unitDefID].metalPerShot or def.metalCost > unitDefInfo[unitDefID].metalPerShot)
			then
				unitDefInfo[unitDefID].metalPerShot = def.metalCost
			end
		end

		-----------------------------------------------------

		local unitExempt = false

		local function refreshUnitWeaponInfo(i, weaponDef, isPrimaryWeapon)
			unitDefInfo[unitDefID].weapons[i] = weaponDef

			if isPrimaryWeapon and weapons[i].onlyTargets.vtol then
				unitDefInfo[unitDefID].isAaUnit = true -- displays airLOS range
			end

			local addDPS = isPrimaryWeapon and addPrimaryDPS or addSecondaryDPS

			if weaponDef.interceptor ~= 0 and weaponDef.coverageRange then
				unitDefInfo[unitDefID].maxCoverage =
					math.max(unitDefInfo[unitDefID].maxCoverage or 1, weaponDef.coverageRange)
			elseif weaponDef.shieldRadius and weaponDef.shieldRadius > 0 then
				if #weapons == 1 then
					unitDefInfo[unitDefID].weapons = {}
					unitDefInfo[unitDefID].shieldOnly = true
				end
				unitDefInfo[unitDefID].shieldRange = weaponDef.shieldRadius
				unitDefInfo[unitDefID].shieldCapacity = weaponDef.shieldPower
				unitDefInfo[unitDefID].shieldRechargeRate = weaponDef.shieldPowerRegen
				unitDefInfo[unitDefID].shieldRechargeCost = weaponDef.shieldPowerRegenEnergy
			else
				if
					unitDef.customParams.weapons_smart_select
					and (
						weaponDef.customParams.smart_priority
						or weaponDef.customParams.smart_backup
						or weaponDef.customParams.smart_trajectory_checker
					)
				then
					unitExempt = true -- NB: I hate this thing
					if weaponDef.customParams.smart_priority then
						addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0]))
					end
				elseif
					unitDef.customParams.evocomlvl -- use primary weapon for evolving commanders
					or unitDef.name == "armcom" -- ignore underwater secondary
					or unitDef.name == "corcom"
					or unitDef.name == "legcom"
					or unitDef.name == "corkarg" -- ignore secondary weapons, kick
					or unitDef.name == "armguard" -- ignore high-trajectory modes
					or unitDef.name == "corpun"
					or unitDef.name == "legcluster"
					or unitDef.name == "leglob"
					or unitDef.name == "legnavyfrigate"
					or unitDef.name == "armamb"
					or unitDef.name == "cortoast"
					or unitDef.name == "armvang"
				then
					unitExempt = true
					if i == 1 then --Calculating using first weapon only
						setEnergyAndMetalCosts(weaponDef)

						if weaponDef.type == "BeamLaser" then
							addDPS(calculateLaserDPS(weaponDef, weaponDef.damages[0]))
						elseif weaponDef.customParams.cluster then -- Bullets that shoot other, smaller bullets
							addDPS(calculateClusterDPS(weaponDef, weaponDef.damages[0]))
						elseif weapons[i].onlyTargets.vtol ~= nil then
							addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[armorIndex.vtol])) --Damage to air category
						else
							addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0])) --Damage to default armor category
						end
					end
				elseif unitDef.name == "corkorg" then --excluding korstomp from dps calculation for juggernaut
					unitExempt = true
					if i == 1 then
						local defDmg
						defDmg = weaponDef.damages[0] --Damage to default armor category
						addDPS(calculateWeaponDPS(weaponDef, defDmg))
					end

					if i == 2 then
						setEnergyAndMetalCosts(weaponDef)
						addDPS(calculateLaserDPS(weaponDef, weaponDef.damages[0]))
					end

					if i == 3 then
						addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0])) --Damage to default armor category
					end
				elseif weaponDef.customParams.area_onhit_damage and weaponDef.customParams.area_onhit_time then
					unitExempt = true
					addDPS(calculateAreaDPS(weaponDef, weaponDef.damages[0]))
				elseif weaponDef.customParams.cluster then -- Bullets that explode into other, smaller bullets
					unitExempt = true
					addDPS(calculateClusterDPS(weaponDef, weaponDef.damages[0]))
				elseif weaponDef.customParams.speceffect == "split" then -- Bullets that split into other, smaller bullets
					unitExempt = true
					local splitd = WeaponDefNames[weaponDef.customParams.speceffect_def].damages[0]
					local splitn = weaponDef.customParams.number or 1
					addDPS(calculateWeaponDPS(weaponDef, splitd * splitn))
				elseif weaponDef.customParams.spark_forkdamage then -- Lightning
					unitExempt = true
					addDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0]))
					-- Sparks cannot retarget the original unit they hit, so add them as secondary damages.
					local forkDamageRate = weaponDef.customParams.spark_forkdamage
					addSecondaryDPS(calculateWeaponDPS(weaponDef, weaponDef.damages[0] * forkDamageRate))
					if unitExempt and weaponDef.paralyzer then -- DPS => EMP
						unitDefInfo[unitDefID].minemp = unitDefInfo[unitDefID].mindps
						unitDefInfo[unitDefID].maxemp = unitDefInfo[unitDefID].maxdps
						unitDefInfo[unitDefID].mindps = nil
						unitDefInfo[unitDefID].maxdps = nil
					end
				end

				if unitDefInfo[unitDefID].mainWeapon == 0 then
					unitDefInfo[unitDefID].mainWeapon = i
					unitDefInfo[unitDefID].range = weaponDef.range
					unitDefInfo[unitDefID].reloadTime = weaponDef.customParams.dronesuesestockpile
							and weaponDef.stockpileTime
						or weaponDef.reload
				end
				if weaponDef.type == "BeamLaser" and not unitExempt then -- BeamLaser dps calc
					local defDmg

					if weapons[1].onlyTargets.vtol ~= nil then --if main weapon isn't dedicated aa, then all weapons calculate using default armor category
						defDmg = weaponDef.damages[armorIndex.vtol]
					else
						defDmg = weaponDef.damages[0]
					end

					setEnergyAndMetalCosts(weaponDef)

					if weaponDef.paralyzer ~= true then
						addDPS(calculateLaserDPS(weaponDef, defDmg))
					else
						local minemp, maxemp = calculateLaserDPS(weaponDef, weaponDef.damages[0])
						unitDefInfo[unitDefID].minemp = (unitDefInfo[unitDefID].minemp or 0) + minemp
						unitDefInfo[unitDefID].maxemp = (unitDefInfo[unitDefID].maxemp or 0) + maxemp
					end
				elseif weaponDef.paralyzer == true and unitDef.name ~= "armthor" then -- exclude thor emp missile
					local defDmg = weaponDef.damages[0] --Damage to default armor category
					local emp = math_floor(defDmg * weaponDef.salvoSize / weaponDef.reload)
					unitDefInfo[unitDefID].minemp = emp
					unitDefInfo[unitDefID].maxemp = emp
					unitDefInfo[unitDefID].range = weaponDef.range
					unitDefInfo[unitDefID].reloadTime = weaponDef.reload
				end
				if weaponDef.type ~= "BeamLaser" and weaponDef.paralyzer ~= true and not unitExempt then
					local defDmg

					if weapons[1].onlyTargets.vtol ~= nil then --if main weapon isn't dedicated aa, then all weapons calculate using default armor category
						defDmg = weaponDef.damages[armorIndex.vtol]
					else
						defDmg = weaponDef.damages[0]
					end

					if defDmg > 0 then
						addDPS(calculateWeaponDPS(weaponDef, defDmg))
						setEnergyAndMetalCosts(weaponDef)
					end
				end
			end
		end
		for i = 1, #weapons do
			if not unitDefInfo[unitDefID].weapons then
				unitDefInfo[unitDefID].weapons = {}
				unitDefInfo[unitDefID].mindps = 0
				unitDefInfo[unitDefID].maxdps = 0
				unitDefInfo[unitDefID].range = 0
				unitDefInfo[unitDefID].reloadTime = 0
				unitDefInfo[unitDefID].mainWeapon = 0
			end
			local weaponDef = WeaponDefs[weapons[i].weaponDef]
			-- Only groups 0 [always active] and 1 [primary weapon set] are aggregated.
			-- Others might be checked for abilities still, e.g. antinuke interceptors.
			if showWeaponGroups[weaponDef.customParams.weapons_group] and weaponDef.customParams.bogus ~= "1" then
				refreshUnitWeaponInfo(i, weaponDef, weaponDef.customParams.weapons_role ~= "secondary")
			end
		end
		if unitDefInfo[unitDefID].mainWeapon == 0 then
			unitDefInfo[unitDefID].mainWeapon = 1 -- All the unit's weapons were fakes.
		end

		if
			unitDef.customParams.unitgroup
			and unitDef.customParams.unitgroup == "explo"
			and unitDef.deathExplosion
			and WeaponDefNames[unitDef.deathExplosion]
		then
			local weapon = WeaponDefs[WeaponDefNames[unitDef.deathExplosion].id]
			if weapon then
				local dmg = weapon.damages[Game.armorTypes.default]
				unitDefInfo[unitDefID].mindps = dmg
				unitDefInfo[unitDefID].maxdps = dmg
				unitDefInfo[unitDefID].reloadTime = nil
			end
		end
	end

	-- Account for sub-unit damages, namely carriers and drones.
	local mins = { "mindps", "minemp" }
	local maxs = { "maxdps", "maxemp" }
	for unitDefID, unitDef in pairs(UnitDefs) do
		local unitInfo = unitDefInfo[unitDefID]
		for index, weapon in ipairs(unitDef.weapons) do
			local weaponDef = WeaponDefs[weapon.weaponDef]
			if weaponDef.customParams.carried_unit and UnitDefNames[weaponDef.customParams.carried_unit] then
				local droneCount = weaponDef.customParams.maxunits or 1
				local droneDef = UnitDefNames[weaponDef.customParams.carried_unit]
				local droneInfo = unitDefInfo[droneDef.id]

				for _, key in ipairs(mins) do
					if droneInfo[key] then
						unitInfo[key] = (unitInfo[key] or 0) -- times zero drones == zero
					end
				end

				for _, key in ipairs(maxs) do
					if droneInfo[key] then
						unitInfo[key] = (unitInfo[key] or 0) + (droneInfo[key] * droneCount)
					end
				end
			end
		end
	end

	-- Convert aggregated values to display formats last to avoid rounding errors.
	local summedKeys = { "mindps", "maxdps", "minemp", "maxemp" }
	for unitDefID, unitInfo in pairs(unitDefInfo) do
		for _, key in pairs(summedKeys) do
			if type(unitInfo[key]) == "number" then
				unitInfo[key] = math_floor(unitInfo[key])
			end
		end
	end
end

local groups, unitGroup = {}, {} -- retrieves from buildmenu in initialize
local unitOrder = {} -- retrieves from buildmenu in initialize

local function clearSelectionUnitpicWarmQueue()
	local warm = selectionUnitpicWarm
	for defID in pairs(warm.queuedSet) do
		warm.queuedSet[defID] = nil
	end
	for i = 1, warm.count do
		warm.queued[i] = nil
	end
	warm.count = 0
end

local function queueSelectionUnitpicWarm(unitDefID)
	local warm = selectionUnitpicWarm
	if unitDefID and not warm.warmed[unitDefID] and not warm.queuedSet[unitDefID] then
		warm.count = warm.count + 1
		warm.queued[warm.count] = unitDefID
		warm.queuedSet[unitDefID] = true
	end
end

local function queueSelectionUnitpicWarmFromSelection(sel)
	clearSelectionUnitpicWarmQueue()
	local warm = selectionUnitpicWarm
	local candidateSet = warm.candidateSet
	for defID in pairs(candidateSet) do
		candidateSet[defID] = nil
	end
	for i = 1, #sel do
		local unitDefID = spGetUnitDefID(sel[i])
		if unitDefID then
			candidateSet[unitDefID] = true
		end
	end
	for _, unitDefID in pairs(unitOrder) do
		if candidateSet[unitDefID] then
			queueSelectionUnitpicWarm(unitDefID)
			candidateSet[unitDefID] = nil
		end
	end
	for unitDefID in pairs(candidateSet) do
		queueSelectionUnitpicWarm(unitDefID)
		candidateSet[unitDefID] = nil
	end
end

local function flushSelectionUnitpicWarmQueue()
	local warm = selectionUnitpicWarm
	local count = warm.count
	if count <= 0 then
		return true
	end

	tracy.ZoneBeginN("W:Info:SelectionUnitpicWarmup")
	local limit = math_min(count, selectionUnitpicWarmPerFrame)
	for i = 1, limit do
		local unitDefID = warm.queued[i]
		if unitDefID then
			if glTexture("#" .. unitDefID) then
				warm.warmed[unitDefID] = true
			end
			warm.queuedSet[unitDefID] = nil
		end
	end
	glTexture(false)
	if limit < count then
		for i = limit + 1, count do
			local unitDefID = warm.queued[i]
			local newIndex = i - limit
			warm.queued[newIndex] = unitDefID
			warm.queued[i] = nil
		end
		warm.count = count - limit
	else
		for i = 1, count do
			warm.queued[i] = nil
		end
		warm.count = 0
	end
	tracy.ZoneEnd()

	return warm.count == 0
end

local unitDisabled = {}
local minWaterUnitDepth = -11
local showWaterUnits = false
local _, _, mapMinWater, _ = Spring.GetGroundExtremes()
if mapMinWater <= minWaterUnitDepth then
	showWaterUnits = true
end
-- make them a disabled unit (instead of removing it entirely)
if not showWaterUnits then
	for unitDefID, _ in pairs(isWaterUnit) do
		unitDisabled[unitDefID] = true
	end
end

local showGeothermalUnits = false
local function checkGeothermalFeatures()
	showGeothermalUnits = false
	local geoThermalFeatures = {}
	for defID, def in pairs(FeatureDefs) do
		if def.geoThermal then
			geoThermalFeatures[defID] = true
		end
	end
	local features = Spring.GetAllFeatures()
	for i = 1, #features do
		if geoThermalFeatures[Spring.GetFeatureDefID(features[i])] then
			showGeothermalUnits = true
			break
		end
	end
	-- make them a disabled unit (instead of removing it entirely)
	for unitDefID, _ in pairs(isGeothermalUnit) do
		if not showGeothermalUnits then
			unitDisabled[unitDefID] = true
		else
			if not isWaterUnit[unitDefID] or showWaterUnits then
				unitDisabled[unitDefID] = nil
			end
		end
	end
end

function widget:PlayerChanged(playerID)
	myTeamID = Spring.GetLocalTeamID()
	mySpec = Spring.GetSpectatingState()
end

function widget:ViewResize()
	tracy.ZoneBeginN("W:Info:ViewResize")
	ViewResizeUpdate = true
	ui_scale = Spring.GetConfigFloat("ui_scale", 1)

	vsx, vsy = Spring.GetViewGeometry()

	width = 0.2125
	height = 0.14 * ui_scale
	width = width / (vsx / vsy) * 1.78 -- make smaller for ultrawide screens
	width = width * ui_scale
	-- make pixel aligned
	height = math_floor(height * vsy) / vsy
	width = math_floor(width * vsx) / vsx

	bgpadding = WG.FlowUI.elementPadding
	elementCorner = WG.FlowUI.elementCorner

	RectRound = WG.FlowUI.Draw.RectRound
	UiUnit = WG.FlowUI.Draw.Unit

	unitWindowAPI.applySize()
	backgroundRect = { 0, 0, width * vsx, height * vsy }
	self:UpdateSpectatorDock()

	__spectator_info_doUpdate = true
	if __spectator_info_infoTex then
		gl.DeleteTexture(__spectator_info_infoTex)
		__spectator_info_infoTex = nil
	end


	font, loadedFontSize = WG.fonts.getFont()
	font2 = WG.fonts.getFont(2)
	unitWindowAPI.applyFonts()
	tracy.ZoneEnd()
end

function __spectator_info_GetColor(colormap, slider)
	local coln = #colormap
	if slider >= 1 then
		local col = colormap[coln]
		return col[1], col[2], col[3], col[4]
	end
	if slider < 0 then
		slider = 0
	elseif slider > 1 then
		slider = 1
	end
	local posn = 1 + (coln - 1) * slider
	local iposn = math_floor(posn)
	local aa = posn - iposn
	local ia = 1 - aa

	local col1, col2 = colormap[iposn], colormap[iposn + 1]

	return col1[1] * ia + col2[1] * aa,
		col1[2] * ia + col2[2] * aa,
		col1[3] * ia + col2[3] * aa,
		col1[4] * ia + col2[4] * aa
end

function widget:GameFrame()
	isPregame = false
	if checkGeothermalFeatures then
		checkGeothermalFeatures()
		checkGeothermalFeatures = nil
		widget._handler:RemoveCallIn("GameFrame")
	end
end

function widget:Initialize()
	tracy.ZoneBeginN("W:Info:Initialize")
	isPregame = Spring.GetGameFrame() < 1

	tracy.ZoneBeginN("W:Info:Initialize:RefreshUnitInfo")
	refreshUnitInfo()
	tracy.ZoneEnd()

	tracy.ZoneBeginN("W:Info:Initialize:CheckGeothermal")
	checkGeothermalFeatures()
	tracy.ZoneEnd()

	widget:ViewResize()

	-- load the kill count skull now, its first lazy load stalled a battle frame by up to 24 ms
	gl.DeleteList(gl.CreateList(function()
		glTexture(":l:LuaUI/Images/skull.dds")
		glTexture(false)
	end))

	WG.info = {}
	WG.info.getShowBuilderBuildlist = function()
		return showBuilderBuildlist
	end
	WG.info.setShowBuilderBuildlist = function(value)
		showBuilderBuildlist = value
	end
	WG.info.getDisplayMapPosition = function()
		return displayMapPosition
	end
	WG.info.setDisplayMapPosition = function(value)
		displayMapPosition = value
	end
	WG.info.getAlwaysShow = function()
		return alwaysShow
	end
	WG.info.setAlwaysShow = function(value)
		alwaysShow = value
	end
	WG.info.displayUnitID = function(unitID)
		cfgDisplayUnitID = unitID
	end
	WG.info.clearDisplayUnitID = function()
		cfgDisplayUnitID = nil
	end
	WG.info.displayUnitDefID = function(unitDefID)
		cfgDisplayUnitDefID = unitDefID
	end
	WG.info.clearDisplayUnitDefID = function()
		cfgDisplayUnitDefID = nil
	end
	WG.info.getPosition = function()
		return width, height
	end
	WG.info.getIsShowing = function()
		return infoShows
	end
	WG.info.setCustomHover = function(hType, hData)
		-- Allow external widgets to supply custom hover info (e.g., PIP window)
		customHoverType = hType
		customHoverData = hData
	end
	WG.info.clearCustomHover = function()
		customHoverType = nil
		customHoverData = nil
	end
	if WG.buildmenu then
		if WG.buildmenu.getGroups then
			groups, unitGroup = WG.buildmenu.getGroups()
		end
		if WG.buildmenu.getOrder then
			unitOrder = WG.buildmenu.getOrder()

			-- order buildoptions
			for uDefID, def in pairs(unitDefInfo) do
				if def.buildOptions then
					local temp = {}
					for i, udid in pairs(def.buildOptions) do
						temp[udid] = i
					end
					local newBuildOptions = {}
					local newBuildOptionsCount = 0
					for k, orderUDefID in pairs(unitOrder) do
						if temp[orderUDefID] then
							newBuildOptionsCount = newBuildOptionsCount + 1
							newBuildOptions[newBuildOptionsCount] = orderUDefID
						end
					end
					unitDefInfo[uDefID].buildOptions = newBuildOptions
				end
			end
		end
	end

	Spring.SetDrawSelectionInfo(false) -- disables springs default display of selected units count
	Spring.SendCommands("tooltip 0")

	if WG.rankicons then
		rankTextures = WG.rankicons.getRankTextures()
	end

	bfcolormap = {}
	local hpcolormap = { { 1, 0.0, 0.0, 1 }, { 0.8, 0.60, 0.0, 1 }, { 0.0, 0.75, 0.0, 1 } }
	for hp = 0, 100 do
		bfcolormap[hp] = { __spectator_info_GetColor(hpcolormap, hp * 0.01) }
	end
	tracy.ZoneEnd()
end

function widget:Shutdown()
	Spring.SetDrawSelectionInfo(true) --disables springs default display of selected units count
	Spring.SendCommands("tooltip 1")
	if __spectator_info_infoTex then
		gl.DeleteTexture(__spectator_info_infoTex)
	end
end

local sec2 = 0
local sec = 0
local lastCameraPanMode = false
local lastMouseOffScreen = false
function widget:Update(dt)
	self:UpdateSpectatorDock()
	tracy.ZoneBeginN("W:Info:Update")
	infoShows = false
	local x, y, b, b2, b3, mouseOffScreen, cameraPanMode = spGetMouseState()

	-- Early exit for common case
	if not alwaysShow and ((cameraPanMode and not __spectator_info_doUpdate) or mouseOffScreen) and not isPregame then
		tracy.ZoneEnd()
		return
	end

	-- Only check changes when camera or mouse state changes
	if lastCameraPanMode ~= cameraPanMode or lastMouseOffScreen ~= mouseOffScreen then
		tracy.ZoneBeginN("W:Info:Update:CheckChangesState")
		lastCameraPanMode = cameraPanMode
		lastMouseOffScreen = mouseOffScreen
		__spectator_info_checkChanges()
		__spectator_info_doUpdate = true
		tracy.ZoneEnd()
	end

	sec2 = sec2 + dt
	if sec2 > 0.5 then
		tracy.ZoneBeginN("W:Info:Update:HalfSecond")
		sec2 = 0

		if not rankTextures and WG.rankicons then
			rankTextures = WG.rankicons.getRankTextures()
		end

		local _, _, mapMinWater, _ = Spring.GetGroundExtremes()
		if mapMinWater <= minWaterUnitDepth then
			if not showWaterUnits then
				showWaterUnits = true

				for unitDefID, _ in pairs(isWaterUnit) do
					if not isGeothermalUnit[unitDefID] or showGeothermalUnits then -- make sure geothermal units keep being disabled if that should be the case
						unitDisabled[unitDefID] = nil
					end
				end
			end
		end
		tracy.ZoneEnd()
	end

	sec = sec + dt
	if sec > 0.035 then
		tracy.ZoneBeginN("W:Info:Update:CheckChangesTick")
		sec = 0
		__spectator_info_checkChanges()
		tracy.ZoneEnd()
	end

	if ViewResizeUpdate then
		ViewResizeUpdate = nil
	end

	if __spectator_info_doUpdate or (doUpdateClock and os_clock() >= doUpdateClock) or (os_clock() >= __spectator_info_doUpdateClock2) then
		tracy.ZoneBeginN("W:Info:Update:ScheduleTexture")
		doUpdateClock = nil
		__spectator_info_doUpdateClock2 = os_clock() + 0.9
		__spectator_info_updateTex = true
		__spectator_info_doUpdate = nil
		lastUpdateClock = os_clock()
		tracy.ZoneEnd()
	end

	if displayUnitID and not Spring.ValidUnitID(displayUnitID) then
		displayMode = "text"
		displayUnitID = nil
		displayUnitDefID = nil
	end

	if not alwaysShow and (cameraPanMode or mouseOffScreen) and SelectedUnitsCount == 0 and not isPregame then
		tracy.ZoneEnd()
		return
	end

	if alwaysShow or not emptyInfo or (isPregame and not mySpec) then
		infoShows = true
	end
	tracy.ZoneEnd()
end


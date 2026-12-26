-- WorldSatNav Main Module
local api = require("api")
local helpers = require("WorldSatNav/helpers")
local constants = require("WorldSatNav/core/constants")
local settingsModule = require("WorldSatNav/core/settings")
local eventbus = require("WorldSatNav/core/eventbus")
local eventtopics = require("WorldSatNav/core/eventtopics")
local coordinates = require("WorldSatNav/core/coordinates")
local playerpos = require("WorldSatNav/core/playerpos")
local configui = require("WorldSatNav/ui/configui")
local maplayout = require("WorldSatNav/ui/maplayout")
local maprendering = {}

local TOPICS = eventtopics.topics

local GetCurrentPosition
local FocusOnMe

-- Mirrors dawnsdrop's active tool (via dawnsdrop.mapModeChanged) so icon clicks
-- know whether the Add tool should consume the click instead of opening the tracker.
local dawnsMapMode = "Select"

-- Mirrors calibration.modeChanged: while true, map clicks record calibration
-- anchors and icon clicks are routed to the calibration tool.
local calibrating = false


-- Active window layout (see ui/maplayout); switched live by ApplyLayout.
local layout = maplayout.standard

-- Module state
local WorldSatNavState = {
	zoom = 0,
	maxZoom = 4, -- the lowest level is layout.minZoom
	scrollX = 0,
	scrollY = 0,
	lastMouseX = 0,
	lastMouseY = 0,
	isDragging = false,
	userPanned = false,
	iconSize = 15,
	zoomLevel = 0,
	LastRenderConfig = {
		level = nil,
		scrollX = nil,
		scrollY = nil,
		playerIconSextant = nil,
		iconsversion = false,
	},
}

local iconsStore = {}
local iconsStoreIndexCounter = 1
local flashModeTicks = 0

-- Active/free-list bookkeeping so icon reuse and redraw don't have to scan the whole pool.
local activeIcons = {}          -- set: icon -> true, only icons currently inuse
local freeIconsByTexture = {}   -- texture path -> array of free icons using that texture
local freeIconsAny = {}         -- array of free icons, any texture

-- Current tracking/radar target, drawn as a ring (maprendering.targetIcon).
-- Kept here as well as on the icon because HideIcon wipes icon.sextant.
local TARGET_ICON_TEXTURE = "icons/target.dds"
local TARGET_ICON_SIZE = 12 -- just outside the size-7 map/ship icons it surrounds
local trackedTargetSextant = nil
-- map mode -> setting that opts that mode out of drawing the target ring
local TARGET_ICON_HIDE_SETTING = {
	maps = "HideTargetIconMaps",
	ships = "HideTargetIconShips",
	events = "HideTargetIconEvents",
	demos = "HideTargetIconDemos",
	dawns = "HideTargetIconDawns",
	timers = "HideTargetIconTimers",
}
-- tracked type (tracking event "name") -> the map mode that owns it
local TRACKED_TYPE_MODE = {
	Map = "maps",
	Ship = "ships",
	Event = "events",
	Demo = "demos",
	Dawns = "dawns",
	Timer = "timers",
}
-- map mode -> render event that asks the owning feature to draw its icons
local MODE_RENDER_TOPIC = {
	maps = TOPICS.render.maps,
	ships = TOPICS.render.ships,
	events = TOPICS.render.events,
	demos = TOPICS.render.demos,
	dawns = TOPICS.render.dawnsdrop,
	timers = TOPICS.render.timers,
}
local trackedTargetMode = nil -- nil: not tied to a mode (e.g. custom goto), drawn in every mode

-- Player and target icons live for the whole session and are re-attached
-- after every HideAllIcons, so they must never enter the free pools.
local function IsPersistentIcon(icon)
	return icon == maprendering.playerIcon or icon == maprendering.targetIcon
end

local function markIconActive(icon)
	activeIcons[icon] = true
end

local function markIconInactive(icon)
	activeIcons[icon] = nil
end

-- Release an icon back to the free pool so findOrCreateIcon can reuse it in O(1).
-- Idempotent: an already-free icon is already in the free lists, and pushing it
-- again would grow them by the whole pool on every HideAllIcons.
local function releaseIcon(icon)
	if icon.inuse == false then
		return
	end
	icon.inuse = false
	markIconInactive(icon)
	if IsPersistentIcon(icon) then
		return
	end
	if icon.textureNode then
		local bucket = freeIconsByTexture[icon.textureNode]
		if bucket == nil then
			bucket = {}
			freeIconsByTexture[icon.textureNode] = bucket
		end
		table.insert(bucket, icon)
	end
	table.insert(freeIconsAny, icon)
end

local function SextantEquals(left, right)
	if left == nil or right == nil then
		return left == right
	end
	return left.longitude == right.longitude
		and left.latitude == right.latitude
		and left.deg_long == right.deg_long
		and left.min_long == right.min_long
		and left.sec_long == right.sec_long
		and left.deg_lat == right.deg_lat
		and left.min_lat == right.min_lat
		and left.sec_lat == right.sec_lat
end


local function ApplyIconSize(icon, customIconSize)
	local size = customIconSize or WorldSatNavState.iconSize
	local uiScale = settingsModule.Get("uiDrawScale")
	local zoomScale = 1
	local renderSettings = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
	if renderSettings ~= nil then
		zoomScale = 1 + ((renderSettings.zoomfactor or 0) * 0.1)
	end
	local scaledSize = size * uiScale * zoomScale
	if icon.baseSize == size and icon.appliedUiScale == uiScale and icon.appliedZoomScale == zoomScale then
		return
	end
	icon.baseSize = size
	icon.appliedUiScale = uiScale
	icon.appliedZoomScale = zoomScale
	icon.scaledSize = scaledSize
	icon:SetExtent(scaledSize, scaledSize)
	icon.button:SetExtent(scaledSize, scaledSize)
end

local iconIdIndex = 0
local lastClickedIndex = nil

local function SelectActiveMapIcon(icon)
	if icon == nil then
		helpers.DevLog("Cannot update texture for selected ship, icon is nil")
		return
	end
	if icon.indexId == nil then
		helpers.DevLog("Cannot update texture for selected ship, icon indexId is nil")
		return
	end
	lastClickedIndex = icon.indexId
	local displayName = nil
	if icon.sourceType == "Map" and icon.count ~= nil then
		displayName = "Map (" .. icon.count .. ")"
		if icon.grade ~= nil then
			displayName = displayName .. " [" .. icon.grade .. "]"
		end
	elseif icon.label ~= nil then
		-- DawnsGuided, and named dawnsdrop entries such as Taming (monster name)
		displayName = icon.label
	end
	if icon.sourceType == "Ship" then
		-- SelectShipBySextant already triggers tracking.custom for the target;
		-- also firing tracking.start here would run setTargetGoto twice.
		helpers.DevLog("Publishing ship select by sextant event")
		eventbus.TriggerEvent(TOPICS.ships.selectBySextant, icon.sextant, true, displayName)
	elseif icon.sourceType == "DawnsGuided" then
		-- Same reasoning as ships: dawnsdrop republishes tracking.custom itself.
		helpers.DevLog("Publishing dawnsdrop guided select by sextant event")
		eventbus.TriggerEvent(TOPICS.dawnsdrop.selectBySextant, icon.sextant, true, displayName)
	else
		helpers.DevLog("Selected icon source type is not Ship")
		helpers.DevLog("Publishing icon click event for sourceType: "..tostring(icon.sourceType))
		eventbus.TriggerEvent(TOPICS.tracking.start, icon.sextant, icon.sourceType, true, displayName)
	end
	maprendering.ToggleMap()
end


local function findOrCreateIcon(withTexturePath, customIconSize)
	customIconSize = customIconSize or WorldSatNavState.iconSize
	-- First look for a free icon already using this texture (no SetTexture needed)
	local sameTextureBucket = freeIconsByTexture[withTexturePath]
	if sameTextureBucket ~= nil then
		while #sameTextureBucket > 0 do
			local icon = table.remove(sameTextureBucket)
			-- icon.textureNode can drift from this bucket's key: the "any free
			-- icon" path below reassigns textureNode without purging the icon
			-- from its old bucket, leaving a stale entry here. Skip it.
			if icon.inuse == false and icon.textureNode == withTexturePath then
				icon.inuse = true
				markIconActive(icon)
				ApplyIconSize(icon, customIconSize)
				return icon
			end
		end
	end
	-- No free icons with the same texture, take any free icon
	while #freeIconsAny > 0 do
		local icon = table.remove(freeIconsAny)
		if icon.inuse == false and not IsPersistentIcon(icon) then
			icon.inuse = true
			icon.textureNode = withTexturePath
			icon:SetTexture(constants.folderPath.."images/" .. withTexturePath)
			markIconActive(icon)
			ApplyIconSize(icon, customIconSize)
			return icon
		end
	end
	-- No free icons, create a new one
	if not maprendering.MapUI then
		api.Log:Err("Cannot create icon, MapUI is not initialized")
		return nil
	end
	local icon = maprendering.MapUI:CreateImageDrawable("icon_" .. iconsStoreIndexCounter, "overlay")
	icon.textureNode = withTexturePath
	icon.inuse = true
	icon.sextant = nil
	icon.renderedZoomLevel = nil
	icon.renderedXstate = nil
	icon.renderedYstate = nil
	icon.attachedto = nil
	icon.sourceType = "none"
	icon.indexId = iconIdIndex
	icon:SetTexture(constants.folderPath.."images/" .. withTexturePath)
	icon:Show(false)
	iconsStoreIndexCounter = iconsStoreIndexCounter + 1
    local button = maprendering.MapUI:CreateChildWidget("button", "iconButton_" .. iconIdIndex, 0, true)
	iconIdIndex = iconIdIndex + 1
	button:AddAnchor("TOPLEFT", icon, "TOPLEFT" , 0, 0)
	button:SetExtent(1, 1)
    button:Show(true)
    button:Enable(true)
    if button.SetSounds ~= nil then
        button:SetSounds("my_farm_info")
    end
    button:Raise()
	function button:OnClick()
		if calibrating then
			-- Anchor markers delete their anchor; any other icon (the player icon
			-- included) is just in the way of a map click.
			if icon.sourceType == "Calibration" and icon.sextant ~= nil then
				eventbus.TriggerEvent(TOPICS.calibration.removeAnchor, icon.sextant)
			elseif maprendering.MapUI ~= nil and maprendering.MapUI.OnClick ~= nil then
				maprendering.MapUI:OnClick()
			end
			return
		end
		if icon.indexId == 0 then
			helpers.DevLog("Player icon clicked, ignoring")
			return
		end
		if maprendering.GetCurrentMode() == "dawns" then
			if dawnsMapMode == "Add" then
				if maprendering.MapUI ~= nil and maprendering.MapUI.OnClick ~= nil then
					maprendering.MapUI:OnClick()
				end
				return
			end
			if dawnsMapMode == "Ignore" then
				return
			end
		end
		--maprendering.ToggleMap()
		helpers.DevLog("Icon clicked, sourceType: "..tostring(icon.sourceType)..", indexId: "..tostring(icon.indexId))
		SelectActiveMapIcon(icon)
	end
	button:SetHandler("OnClick", button.OnClick)
	icon.button = button
	iconsStore[iconsStoreIndexCounter] = icon
	markIconActive(icon)
	ApplyIconSize(icon, customIconSize)
	return icon
end

local configWindowVisible = false

local devModeClickCount = 0
local devModeClickResetTime = nil
local DEV_MODE_CLICK_RESET_SECONDS = 1.5
local DEV_MODE_CLICKS_REQUIRED = 9
local currentMapMode = "maps"
-- Mode button definitions, in display order. Assigned below the mode click
-- handlers (which need UpdateMapMode), declared here so UpdateMapMode can use it.
local modeButtonDefs = {}

-- Checks the button for `mode`, unchecks the rest. `override` lets a checked radio
-- button be clicked again (used when a mode was forced from outside the buttons).
local function SetModeButtonStates(mode, override)
	for _, def in ipairs(modeButtonDefs) do
		helpers.SetCheckBoxOverride(def.id, override)
		helpers.SetCheckboxState(def.id, def.mode == mode)
	end
end

local function IsKnownMode(mode)
	return MODE_RENDER_TOPIC[mode] ~= nil
end


function maprendering.ChangeSelectedIcon(sextant, withTexturePath)
	if sextant == nil then
		helpers.DevLog("Cannot change selected icon, sextant is nil")
		return
	end
	for _, icon in pairs(iconsStore) do
		-- The target ring shares its sextant with the icon it surrounds.
		if icon ~= maprendering.targetIcon and icon.sextant ~= nil and SextantEquals(icon.sextant, sextant) then
			icon.textureNode = withTexturePath
			icon:SetTexture(constants.folderPath.."images/" .. withTexturePath)
			return
		end
	end
	helpers.DevLog("No icon found for sextant, cannot change selected icon")
end

function maprendering.GetLastSelectedIconSextant()
	if lastClickedIndex == nil then
		helpers.DevLog("No last clicked icon index, cannot get last selected icon sextant")
		return nil, nil
	end
	for _, icon in pairs(iconsStore) do
		if icon.indexId == lastClickedIndex then
			helpers.DevLog("Last selected icon found with indexId: "..tostring(icon.indexId)..", sourceType: "..tostring(icon.sourceType))
			return icon.indexId, icon.sextant
		end
	end
	helpers.DevLog("No icon found for last clicked index: "..tostring(lastClickedIndex))
	return nil, nil
end
function maprendering.DisableIconBySextent(sextent,matchtype)
	if lastClickedIndex == nil then
		return
	end
	for _, icon in pairs(iconsStore) do
		if icon.sourceType == matchtype then
			if icon.sextant ~= nil and SextantEquals(icon.sextant, sextent) then
				icon:Show(false)
				releaseIcon(icon)
				return
			end
		end
	end
end

local inFlashSelectedMode = false
local selectedFlashIcon = nil
local flashState = false

local function AttachDrawableIcon(icon, sextant, drawTarget)
	if not icon then
		helpers.DevLog("Cannot attach icon, icon is nil")
		return
	end
	if not drawTarget then
		helpers.DevLog("Cannot attach icon, drawTarget is nil")
		return
	end
	if icon and drawTarget then
		icon.inuse = true
		markIconActive(icon)
		if sextant ~= nil then
			icon.sextant = sextant
		end
		WorldSatNavState.LastRenderConfig.iconsversion = false
		icon.renderedZoomLevel = nil
		icon.renderedXstate = nil
		icon.renderedYstate = nil
		icon.renderedSextant = nil
		icon.projectedFor = nil -- calibration may have moved it
		icon.drawnVisible = nil -- unknown: callers show and hide icons themselves
		icon:RemoveAllAnchors()
		icon:AddAnchor("TOPLEFT", drawTarget, "TOPLEFT", 0, 0)
		icon.attachedto = drawTarget
		icon:Show(true)
	end
end

local function IsValidSextant(sextant)
	sextant = coordinates.NormalizeSextant(sextant)
	if not sextant then
		return false
	end
	return sextant.longitude ~= nil
		and sextant.latitude ~= nil
		and sextant.deg_long ~= nil
		and sextant.min_long ~= nil
		and sextant.sec_long ~= nil
		and sextant.deg_lat ~= nil
		and sextant.min_lat ~= nil
		and sextant.sec_lat ~= nil
end

local function HideIcon(index)
	if iconsStore[index] then
		local iconU = iconsStore[index]
		-- Already released and cleared by an earlier HideIcon: skip the UI calls.
		if iconU.inuse == false and iconU.sextant == nil then
			return
		end
		iconU:Show(false)
		releaseIcon(iconU)
		iconU.sextant = nil
		iconU.renderedZoomLevel = nil
		iconU.renderedXstate = nil
		iconU.renderedYstate = nil
		iconU:RemoveAllAnchors()
		iconU:AddAnchor("TOPLEFT", maprendering.MapUI, "TOPLEFT", 0, 0)
		iconsStore[index] = iconU
	end
end

local function HideAllIcons()
	for index, _ in pairs(iconsStore) do
		HideIcon(index)
	end
end

function maprendering.CreateIconAttachedToMap(sextant, withTexturePath, sourceType, customIconSize, count, grade, label)
	local icon = findOrCreateIcon(withTexturePath, customIconSize)
	if not icon then
		helpers.DevLog("Failed to create or find icon for texture: " .. withTexturePath)
		return nil
	end
	icon.sourceType = sourceType
	icon.count = count
	icon.grade = grade
	icon.label = label
	AttachDrawableIcon(icon, sextant, maprendering.MapUI.mapImage)
	return icon
end


local function CopySextant(sextant)
	sextant = coordinates.NormalizeSextant(sextant)
	if sextant == nil then
		return nil
	end
	return {
		longitude = sextant.longitude,
		latitude = sextant.latitude,
		deg_long = sextant.deg_long,
		min_long = sextant.min_long,
		sec_long = sextant.sec_long,
		deg_lat = sextant.deg_lat,
		min_lat = sextant.min_lat,
		sec_lat = sextant.sec_lat
	}
end

local function AttachTargetIcon()
	local icon = maprendering.targetIcon
	if icon == nil or maprendering.MapUI == nil or maprendering.MapUI.mapImage == nil then
		return
	end
	local hideSetting = TARGET_ICON_HIDE_SETTING[currentMapMode]
	local hiddenForMode = hideSetting ~= nil and settingsModule.Get(hideSetting) == true
	local otherModesTarget = trackedTargetMode ~= nil and trackedTargetMode ~= currentMapMode
	if hiddenForMode or otherModesTarget or trackedTargetSextant == nil or not IsValidSextant(trackedTargetSextant) then
		icon.inuse = false
		markIconInactive(icon)
		icon.sextant = nil
		icon:Show(false)
		return
	end
	icon.sourceType = "target"
	AttachDrawableIcon(icon, CopySextant(trackedTargetSextant), maprendering.MapUI.mapImage)
end

-- tracking.custom / tracking.start handler; sextant may use engine field names.
function maprendering.SetTrackedTarget(sextant, name)
	trackedTargetSextant = CopySextant(sextant)
	trackedTargetMode = TRACKED_TYPE_MODE[name]
	AttachTargetIcon()
end

function maprendering.ClearTrackedTarget()
	trackedTargetSextant = nil
	trackedTargetMode = nil
	AttachTargetIcon()
end

local function redrawMapIcons(drawTarget)
	local needsRedraw = false
	local why = "unknown reason"

	if drawTarget == nil then
		helpers.DevLog("Cannot redraw map icons, drawTarget is nil")
		return
	end
	local renderSettings = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
	if renderSettings == nil then
		helpers.DevLog("Cannot trigger map redraw, renderSettings for current zoom level is not available")
		return
	end
	if WorldSatNavState.LastRenderConfig == nil then
		WorldSatNavState.LastRenderConfig = {
			level = nil,
			scrollX = nil,
			scrollY = nil,
			playerIconSextant = nil,
			iconsversion = false
		}
		needsRedraw = true
		why = "no last render config"
	end
	local playerSextant = nil
	if maprendering.playerIcon ~= nil then
		if maprendering.playerIcon.sextant ~= nil then
			playerSextant = maprendering.playerIcon.sextant
		end
	end
	if playerSextant ~= nil then
		local playerChanged = not SextantEquals(playerSextant, WorldSatNavState.LastRenderConfig.playerIconSextant)
		if playerChanged then
			needsRedraw = true
			why = "player position changed"
		end
	end

	if WorldSatNavState.LastRenderConfig.iconsversion == false then
		needsRedraw = true
		why = "icons version is false"
	end
	if renderSettings.level ~= WorldSatNavState.LastRenderConfig.level then
		needsRedraw = true
		why = "map zoom changed"
	end
	-- Whole pixels, like the map texture itself (ApplyMapView); otherwise the icons
	-- wobble against the map while panning.
	local scrollX, scrollY = math.floor(WorldSatNavState.scrollX), math.floor(WorldSatNavState.scrollY)
	if scrollX ~= WorldSatNavState.LastRenderConfig.scrollX or scrollY ~= WorldSatNavState.LastRenderConfig.scrollY then
		needsRedraw = true
		why = "map scroll changed"
	end

	if needsRedraw == false then
		return
	end
		
	WorldSatNavState.LastRenderConfig.level = renderSettings.level
	WorldSatNavState.LastRenderConfig.scrollX = scrollX
	WorldSatNavState.LastRenderConfig.scrollY = scrollY
	WorldSatNavState.LastRenderConfig.playerIconSextant = CopySextant(playerSextant)
	WorldSatNavState.LastRenderConfig.iconsversion = true

	local viewWidth = renderSettings.viewWidth
	local viewHeight = renderSettings.viewHeight
	local imageWidth = drawTarget:GetWidth()
	local imageHeight = drawTarget:GetHeight()
	if viewWidth <= 0 or viewHeight <= 0 or imageWidth <= 0 or imageHeight <= 0 then
		helpers.DevLog("Cannot redraw icons, invalid view or image size")
		return
	end

	local scaleX = imageWidth / viewWidth
	local scaleY = imageHeight / viewHeight
	for icon in pairs(activeIcons) do
		if icon.inuse == true and icon.sextant ~= nil and icon.attachedto == drawTarget then
			if icon.renderedZoomLevel ~= renderSettings.level then
				ApplyIconSize(icon, icon.baseSize or WorldSatNavState.iconSize)
			end
			if icon.renderedZoomLevel ~= renderSettings.level or icon.renderedXstate ~= scrollX or icon.renderedYstate ~= scrollY or icon.renderedSextant ~= icon.sextant then
				-- The map position only depends on the sextant and the zoom level, so
				-- panning can reuse it. Sextant tables are replaced, never edited.
				if icon.projectedFor ~= renderSettings or icon.renderedSextant ~= icon.sextant then
					icon.projectedX, icon.projectedY = coordinates.SextantToMapCoordinates(icon.sextant, renderSettings)
					icon.projectedFor = renderSettings
				end
				local mapX, mapY = icon.projectedX, icon.projectedY
				icon.renderedSextant = icon.sextant
				icon.renderedZoomLevel = renderSettings.level
				icon.renderedXstate = scrollX
				icon.renderedYstate = scrollY
				local inView = false
				if mapX ~= nil and mapY ~= nil then
					local halfSize = icon.scaledSize / 2
					local margin = halfSize - (icon.scaledSize * 0.05) -- may stick out slightly
					local relX = (mapX - scrollX) * scaleX
					local relY = (mapY - scrollY) * scaleY
					inView = relX >= margin and relX <= imageWidth - margin
						and relY >= margin and relY <= imageHeight - margin
					if inView then
						icon:RemoveAllAnchors()
						icon:AddAnchor("TOPLEFT", drawTarget, "TOPLEFT", relX - halfSize, relY - halfSize)
					end
				else
					helpers.DevLog("Failed to convert sextant to map coordinates for icon index " .. tostring(icon.indexId) .. ", hiding icon")
				end
				if icon.drawnVisible ~= inView then
					icon.drawnVisible = inView
					icon:Show(inView)
				end
			end
		end
	end
end

function maprendering.FlashModeIcon(sextant, withTexturePath, sourceType, customIconSize)
	if inFlashSelectedMode == true then
		return
	end
	HideAllIcons()
	maprendering.playerIcon.inuse = true
	markIconActive(maprendering.playerIcon)
	selectedFlashIcon = maprendering.CreateIconAttachedToMap(sextant, withTexturePath, sourceType, customIconSize)
	flashModeTicks = 0
	flashState = true
	WorldSatNavState.LastRenderConfig.iconsversion = false
	maprendering.TriggerMapRedraw()
	inFlashSelectedMode = true
end

function maprendering.ExitFlashMode()
	if inFlashSelectedMode == false then
		return
	end
	inFlashSelectedMode = false
	maprendering.RequestModeRedraw()
end



function maprendering.convertMapCoordinatesToSextant(x, y, renderSettings)
	if x == nil or y == nil or renderSettings == nil then
		helpers.DevLog("Cannot convert map coordinates to sextant, x, y or renderSettings is nil")
		return nil
	end

	local longValue, latValue = coordinates.MapCoordinatesToValues(x, y, renderSettings)

	local longDir = "E"
	if longValue < 0 then
		longDir = "W"
		longValue = -longValue
	end
	local latDir = "S"
	if latValue < 0 then
		latDir = "N"
		latValue = -latValue
	end

	local degLong = math.floor(longValue)
	local minFloatLong = (longValue - degLong) * 60
	local minLong = math.floor(minFloatLong)
	local secLong = math.floor(((minFloatLong - minLong) * 60) + 0.5)

	local degLat = math.floor(latValue)
	local minFloatLat = (latValue - degLat) * 60
	local minLat = math.floor(minFloatLat)
	local secLat = math.floor(((minFloatLat - minLat) * 60) + 0.5)

	return {
		longitude = longDir,
		latitude = latDir,
		deg_long = degLong,
		min_long = minLong,
		sec_long = secLong,
		deg_lat = degLat,
		min_lat = minLat,
		sec_lat = secLat,
	}
end


function maprendering.TriggerMapRedraw()
	if maprendering.MapUI == nil or maprendering.MapUI.mapImage == nil then
		helpers.DevLog("Cannot trigger map redraw, MapUI or mapImage is not initialized")
		return
	end
	if maprendering.playerIcon == nil then
		helpers.DevLog("Player icon is not initialized")
	end
	if maprendering.playerIcon ~= nil then
		local currentPosition = GetCurrentPosition()
		if currentPosition ~= nil then
			maprendering.playerIcon.sextant = currentPosition
		end
	end
	if inFlashSelectedMode == true and selectedFlashIcon ~= nil then
		flashModeTicks = flashModeTicks + 1
		if flashModeTicks == 4 then
			flashModeTicks = 0
			flashState = not flashState
			selectedFlashIcon:Show(flashState)
		end
		return
	else
		redrawMapIcons(maprendering.MapUI.mapImage)
	end
end

local function LoadMapTexture(givenzoomLevel)
	local mapInfo = layout.levels[givenzoomLevel + 1]
	if not mapInfo then
		api.Log:Err("Invalid zoom level: " .. givenzoomLevel)
		return nil, 0, 0, 0, nil
	end
	local texturePath = constants.folderPath.."images/map2/" .. mapInfo.texture
	return texturePath, mapInfo.width, mapInfo.height, mapInfo.zoomfactor, mapInfo
end

local function ApplyMapView()
	if maprendering.MapUI == nil or maprendering.MapUI.mapImage == nil then
		helpers.DevLog("Cannot apply map view, MapUI or mapImage is not initialized")
		return
	end
	local mapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
	local viewWidth = mapInfo.viewWidth
	local viewHeight = mapInfo.viewHeight
	local maxX = math.max(0, mapInfo.width - viewWidth)
	local maxY = math.max(0, mapInfo.height - viewHeight)
	WorldSatNavState.scrollX = math.min(math.max(WorldSatNavState.scrollX, 0), maxX)
	WorldSatNavState.scrollY = math.min(math.max(WorldSatNavState.scrollY, 0), maxY)
	maprendering.MapUI.mapImage:SetCoords(math.floor(WorldSatNavState.scrollX), math.floor(WorldSatNavState.scrollY), viewWidth, viewHeight)
	redrawMapIcons(maprendering.MapUI.mapImage)
end

function maprendering.GetMapInfoForZoom(givenzoomLevel)
	return layout.levels[givenzoomLevel + 1]
end

local function GetMouseFocusForZoom(mapImage, givenzoomLevel)
	if not mapImage or not mapImage.GetEffectiveOffset then
		return nil, nil
	end
	local mapInfo = maprendering.GetMapInfoForZoom(givenzoomLevel)
	if not mapInfo then
		return nil, nil
	end
	local mouseX, mouseY = api.Input:GetMousePos()
	local mapX, mapY = mapImage:GetEffectiveOffset()
	local viewWidth = mapInfo.viewWidth
	local viewHeight = mapInfo.viewHeight
	local imageWidth = layout.mapWidth
	local imageHeight = layout.mapHeight
	if mapImage.GetWidth then
		local width = mapImage:GetWidth()
		if width and width > 0 then
			imageWidth = width
		end
	end
	if mapImage.GetHeight then
		local height = mapImage:GetHeight()
		if height and height > 0 then
			imageHeight = height
		end
	end
	local relX = mouseX - mapX
	local relY = mouseY - mapY
	if relX < 0 then
		relX = 0
	elseif relX > imageWidth then
		relX = imageWidth
	end
	if relY < 0 then
		relY = 0
	elseif relY > imageHeight then
		relY = imageHeight
	end
	local scaleX = 1
	local scaleY = 1
	if imageWidth > 0 then
		scaleX = viewWidth / imageWidth
	end
	if imageHeight > 0 then
		scaleY = viewHeight / imageHeight
	end
	local mapXPos = WorldSatNavState.scrollX + (relX * scaleX)
	local mapYPos = WorldSatNavState.scrollY + (relY * scaleY)
	return maplayout.ToNormalized(mapInfo, mapXPos, mapYPos)
end

local function GetViewCenterNormalized(zoomLevel)
	local mapInfo = maprendering.GetMapInfoForZoom(zoomLevel)
	if not mapInfo then
		return nil, nil
	end
	local viewWidth = mapInfo.viewWidth
	local viewHeight = mapInfo.viewHeight
	local centerX = WorldSatNavState.scrollX + (viewWidth / 2)
	local centerY = WorldSatNavState.scrollY + (viewHeight / 2)
	return maplayout.ToNormalized(mapInfo, centerX, centerY)
end

-- True while the cursor is on the map itself, not the title bar or side panel.
local function IsMouseOverMap(mapImage)
	local mouseX, mouseY = api.Input:GetMousePos()
	local mapX, mapY = mapImage:GetEffectiveOffset()
	if mouseX == nil or mouseY == nil or mapX == nil or mapY == nil then
		return true
	end
	return mouseX >= mapX and mouseX <= mapX + mapImage:GetWidth()
		and mouseY >= mapY and mouseY <= mapY + mapImage:GetHeight()
end

-- True when the "Map style controls" option is on and the cursor is on the title bar:
-- the strip above the map in the wide layout. The standard layout has no such strip
-- over its map, only the heading of its settings, list and form pages.
local function IsOnFreeDragTitleBar()
	local window = maprendering.MapUI
	if window == nil or settingsModule.Get("MapStyleControls") ~= true then
		return false
	end
	local titleHeight = layout.mapY
	if not layout.hasPanel then
		if window.mapImage:IsVisible() then
			return false
		end
		titleHeight = 40
	end
	local _, mouseY = api.Input:GetMousePos()
	local _, windowY = window:GetEffectiveOffset()
	if mouseY == nil or windowY == nil then
		return false
	end
	return mouseY - windowY < titleHeight * settingsModule.Get("uiDrawScale")
end

-- Ctrl + wheel zooms from anywhere on the window; with "Map style controls" on, the
-- wheel alone does while the cursor is on the map.
local function IsWheelZoomAllowed(mapImage)
	if api.Input:IsControlKeyDown() then
		return true
	end
	return settingsModule.Get("MapStyleControls") == true and mapImage:IsVisible() and IsMouseOverMap(mapImage)
end

local function ZoomButtonId(level)
	return "zoomButton" .. (level + 1) -- numbered like the label on the button
end

-- The zoom buttons only exist once CreateUiElements has run; until then this no-ops.
local function UpdateZoomButtons()
	for level = maplayout.wide.minZoom, WorldSatNavState.maxZoom do
		helpers.SetCheckboxState(ZoomButtonId(level), level == WorldSatNavState.zoomLevel)
	end
end

local function SetMapZoom(givenzoomLevel, mapImage, focusX, focusY)
	local texture, texWidth, texHeight, _, mapInfo = LoadMapTexture(givenzoomLevel)
	if not texture then
		api.Log:Err("Failed to load map texture for zoom level: " .. givenzoomLevel)
		return nil
	end
	mapImage:SetTexture(texture)
	WorldSatNavState.zoomLevel = givenzoomLevel
	UpdateZoomButtons()
	eventbus.TriggerEvent(TOPICS.render.zoomChanged, givenzoomLevel)
	local viewWidth = mapInfo.viewWidth
	local viewHeight = mapInfo.viewHeight
	if focusX ~= nil and focusY ~= nil then
		WorldSatNavState.scrollX = math.floor(focusX - (viewWidth / 2))
		WorldSatNavState.scrollY = math.floor(focusY - (viewHeight / 2))
		WorldSatNavState.userPanned = true
	elseif not WorldSatNavState.userPanned then
		WorldSatNavState.scrollX = math.floor((texWidth - viewWidth) / 2)
		WorldSatNavState.scrollY = math.floor((texHeight - viewHeight) / 2)
	end
	ApplyMapView()
end

local function CreateWorldSatNavWindow()
	local window = api.Interface:CreateEmptyWindow("WorldSatNav")
	window:AddAnchor("TOPLEFT", "UIParent", settingsModule.Get("MainWindowX"), settingsModule.Get("MainWindowY"))
	window.DrawHeight = layout.windowHeight*settingsModule.Get("uiDrawScale")
	window.DrawWidth = layout.windowWidth*settingsModule.Get("uiDrawScale")
	-- Width available to forms, lists and attached bars; the same in every layout.
	window.contentWidth = window.DrawWidth
	window:SetExtent(window.DrawWidth, window.DrawHeight)
	window:SetCloseOnEscape(true)
	window:SetSounds("world_map")

	local windowBackground = window:CreateImageDrawable("mapimage", "background")
	windowBackground:SetExtent(window.DrawWidth, window.DrawHeight)
	windowBackground:AddAnchor("TOPLEFT", window, "TOPLEFT", 0, 0)
	windowBackground:SetTexture(api.baseDir .. "/WorldSatNav/images/mainuibackground3.dds")
	windowBackground:Show(true)
	if windowBackground.Lower then
		windowBackground:Lower()
	end

	local mapBackground = window:CreateColorDrawable(199/255, 184/255, 115/255, 1, "background")
	mapBackground:SetExtent(layout.mapWidth*settingsModule.Get("uiDrawScale"), layout.mapHeight*settingsModule.Get("uiDrawScale"))
	mapBackground:AddAnchor("TOPLEFT", window, "TOPLEFT", 5*settingsModule.Get("uiDrawScale"), 4*settingsModule.Get("uiDrawScale"))
	mapBackground:Show(true)
	if mapBackground.Lower then
		mapBackground:Lower()
	end

	local menuBackground = window:CreateImageDrawable("mapimagemenubackground", "background")
	-- Tall enough for every mode button plus the settings/location/goto buttons under them.
	local menuHeight = 65 + (25 * #modeButtonDefs)
	menuBackground:SetExtent(55*settingsModule.Get("uiDrawScale"),menuHeight*settingsModule.Get("uiDrawScale"))
	menuBackground:AddAnchor("TOPLEFT", window, "TOPLEFT", (layout.windowWidth-5)*settingsModule.Get("uiDrawScale"), 125*settingsModule.Get("uiDrawScale"))
	menuBackground:SetTexture(api.baseDir .. "/WorldSatNav/images/mainuibackground3.dds")
	menuBackground:Show(true)
	if menuBackground.Lower then
		menuBackground:Lower()
	end

	-- Frame around the map in the wide layout; made before mapImage so it is drawn under it.
	local mapFrame = window:CreateImageDrawable("mapframe", "background")
	mapFrame:SetTexture(api.baseDir .. "/WorldSatNav/images/" .. maplayout.wide.mapFrameTexture)
	mapFrame:Show(false)

	local mapImage = window:CreateImageDrawable("mapimage", "background")
	mapImage:SetExtent(layout.mapWidth*settingsModule.Get("uiDrawScale"), layout.mapHeight*settingsModule.Get("uiDrawScale"))
	mapImage:AddAnchor("TOPLEFT", window, "TOPLEFT", 5*settingsModule.Get("uiDrawScale"), 4*settingsModule.Get("uiDrawScale"))
	SetMapZoom(WorldSatNavState.zoomLevel, mapImage)
	mapImage:Show(true)

	function window:DragStart()
		if api.Input:IsShiftKeyDown() or not IsMouseOverMap(mapImage) then
			return
		end
		WorldSatNavState.isDragging = true
		local mouseX, mouseY = api.Input:GetMousePos()
		WorldSatNavState.lastMouseX = mouseX
		WorldSatNavState.lastMouseY = mouseY
	end
	function window:DragStop()
		if api.Input:IsShiftKeyDown() then
			return
		end
		WorldSatNavState.isDragging = false
		WorldSatNavState.userPanned = true
		redrawMapIcons(maprendering.MapUI.mapImage)
	end

	-- A stationary click (no drag past the threshold) fires OnClick instead of
	-- OnDragStart/OnDragStop, so map-placement clicks need their own handler.
	function window:OnClick()
		if not IsMouseOverMap(mapImage) then
			return
		end
		if calibrating then
			local normX, normY = GetMouseFocusForZoom(mapImage, WorldSatNavState.zoomLevel)
			if normX == nil or normY == nil or normX < 0 or normX > 1 then
				return -- no position, or beside the map at zoom 0
			end
			local clickedMapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
			local clickedX, clickedY = maplayout.FromNormalized(clickedMapInfo, normX, normY)
			local baseX, baseY = coordinates.ToBasePixels(clickedX, clickedY, clickedMapInfo)
			eventbus.TriggerEvent(TOPICS.calibration.mapClick, baseX, baseY)
			return
		end
		if currentMapMode ~= "dawns" then
			return
		end
		local normX, normY = GetMouseFocusForZoom(mapImage, WorldSatNavState.zoomLevel)
		if normX == nil or normY == nil or normX < 0 or normX > 1 then
			return
		end
		local clickedMapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
		local clickedX, clickedY = maplayout.FromNormalized(clickedMapInfo, normX, normY)
		local clickedSextant = maprendering.convertMapCoordinatesToSextant(clickedX, clickedY, clickedMapInfo)
		if clickedSextant ~= nil then
			eventbus.TriggerEvent(TOPICS.dawnsdrop.mapClick, clickedSextant, clickedMapInfo)
		end
	end
	window:SetHandler("OnClick", window.OnClick)

	helpers.makeWindowDraggable(window, window.DragStart, window.DragStop, true, true, "MainWindowX", "MainWindowY", true, true, IsOnFreeDragTitleBar)
	function window:OnWheelUp(arg)
		if not IsWheelZoomAllowed(mapImage) then
			return
		end
		if WorldSatNavState.zoomLevel >= WorldSatNavState.maxZoom then
			return
		end
		local normX, normY = GetMouseFocusForZoom(mapImage, WorldSatNavState.zoomLevel)
		if normX == nil or normY == nil then
			normX, normY = GetViewCenterNormalized(WorldSatNavState.zoomLevel)
		end
		WorldSatNavState.zoomLevel = math.min(WorldSatNavState.zoomLevel + 1, WorldSatNavState.maxZoom)
		local newMapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
		local focusX, focusY = maplayout.FromNormalized(newMapInfo, normX, normY)
		SetMapZoom(WorldSatNavState.zoomLevel, mapImage, focusX, focusY)
		WorldSatNavState.isDragging = false
		local mouseX, mouseY = api.Input:GetMousePos()
		WorldSatNavState.lastMouseX = mouseX
		WorldSatNavState.lastMouseY = mouseY
	end
	window:SetHandler("OnWheelUp", window.OnWheelUp)
	function window:OnWheelDown(arg)
		if not IsWheelZoomAllowed(mapImage) then
			return
		end
		if WorldSatNavState.zoomLevel <= layout.minZoom then
			return
		end
		local normX, normY = GetMouseFocusForZoom(mapImage, WorldSatNavState.zoomLevel)
		if normX == nil or normY == nil then
			normX, normY = GetViewCenterNormalized(WorldSatNavState.zoomLevel)
		end
		WorldSatNavState.zoomLevel = math.max(WorldSatNavState.zoomLevel - 1, layout.minZoom)
		local newMapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
		local focusX, focusY = maplayout.FromNormalized(newMapInfo, normX, normY)
		SetMapZoom(WorldSatNavState.zoomLevel, mapImage, focusX, focusY)
		WorldSatNavState.isDragging = false
		local mouseX, mouseY = api.Input:GetMousePos()
		WorldSatNavState.lastMouseX = mouseX
		WorldSatNavState.lastMouseY = mouseY
	end
	window:SetHandler("OnWheelDown", window.OnWheelDown)

	function window:OnClose()
		maprendering.ToggleMap()
	end
	window:SetHandler("OnClose", window.OnClose)
	window:SetHandler("OnCloseByEsc", window.OnClose)

	window.closeBtn = window:CreateChildWidget("button", "closeBtn", 0, true)
	window.closeBtn:AddAnchor("TOPLEFT", window, window.DrawWidth - (20*settingsModule.Get("uiDrawScale")), 3*settingsModule.Get("uiDrawScale"))
	api.Interface:ApplyButtonSkin(window.closeBtn, BUTTON_BASIC.WINDOW_SMALL_CLOSE)
	window.closeBtn:Show(true)
	window.closeBtn:SetHandler("OnClick", window.OnClose)

	window.mapImage = mapImage
	window.mapBackground = mapBackground
	window.mapFrame = mapFrame
	window.background = windowBackground
	window.menuBackground = menuBackground
	return window
end

-- Reused across calls so polling an unmoved player doesn't allocate a table every tick.
local positionScratch = {}
local cachedPosition = nil

--- Get the current player position as sextant coordinates
-- @return table sextant coordinate structure with longitude, latitude, deg_long, min_long, sec_long, deg_lat, min_lat, sec_lat
GetCurrentPosition = function()
	local raw = playerpos.Get()
	if raw == nil then
		return nil
	end
	coordinates.NormalizeSextant(raw, positionScratch)
	if cachedPosition ~= nil and SextantEquals(cachedPosition, positionScratch) then
		return cachedPosition
	end
	cachedPosition = {
		longitude = positionScratch.longitude,
		latitude = positionScratch.latitude,
		deg_long = positionScratch.deg_long,
		min_long = positionScratch.min_long,
		sec_long = positionScratch.sec_long,
		deg_lat = positionScratch.deg_lat,
		min_lat = positionScratch.min_lat,
		sec_lat = positionScratch.sec_lat,
	}
	return cachedPosition
end

function maprendering.GetCurrentMode()
	return currentMapMode
end

function maprendering.GetCurrentZoomLevel()
	return WorldSatNavState.zoomLevel
end

function maprendering.GetPlayerPosition()
	return GetCurrentPosition()
end


local function UpdateMapMode(mode)
	-- While the settings page is up the mode buttons are tab buttons and the map
	-- is unloaded. Background redraws (bag changes, flash-mode exit) must not
	-- tear that down; just remember the mode and let HideConfigPage render it.
	if configWindowVisible == true then
		helpers.DevLog("Deferring map mode change to '" .. tostring(mode) .. "' until config page closes")
		currentMapMode = mode
		eventbus.TriggerEventImmediate(TOPICS.render.modeSelected, mode)
		return
	end
	SetModeButtonStates(mode, false)
	maprendering.ReloadUIItems()
	maprendering.ClearUIState()
	currentMapMode = mode
	eventbus.TriggerEventImmediate(TOPICS.render.modeSelected, mode)
    if not maprendering.MapUI or not maprendering.MapUI.mapImage then
        return
    end
    if not maprendering.MapUI:IsVisible() then
		helpers.DevLog("Not triggering update for map mode change because map is not visible")
        return
    end
	HideAllIcons()
	eventbus.TriggerEvent(TOPICS.render.clearUiState)
	maprendering.playerIcon.inuse = true
	maprendering.playerIcon.sextant = GetCurrentPosition()
	maprendering.playerIcon.sourceType = "player"
	maprendering.playerIcon.textureNode = "icons/player.dds"
	maprendering.playerIcon:SetTexture(constants.folderPath.."images/icons/player.dds")
	AttachDrawableIcon(maprendering.playerIcon, maprendering.playerIcon.sextant, maprendering.MapUI.mapImage)
	if not IsValidSextant(maprendering.playerIcon.sextant) then
		maprendering.playerIcon:Show(false)
	end
	AttachTargetIcon()
	WorldSatNavState.LastRenderConfig.iconsversion = false
	if settingsModule.Get("CenterOnPlayerOnModeChange") == true then
		FocusOnMe()
	end
	eventbus.TriggerEvent(TOPICS.render.modeChanged, mode)
	local renderTopic = MODE_RENDER_TOPIC[mode]
	if renderTopic ~= nil then
		helpers.DevLog("Publishing " .. renderTopic .. " due to map mode change")
		eventbus.TriggerEvent(renderTopic)
	else
		helpers.DevLog("Unknown map mode: " .. tostring(mode))
	end
	maprendering.TriggerMapRedraw()
end

function maprendering.RequestModeRedraw()
	UpdateMapMode(currentMapMode)
end

local function renderTick(dt)
    if not maprendering.MapUI or not maprendering.MapUI.mapImage then
        return
    end
    if not maprendering.MapUI:IsVisible() then
        return
    end
	if not maprendering.MapUI.mapImage:IsVisible() then
		return
	end
	maprendering.TriggerMapRedraw()
end

local throttledRenderTick = helpers.throttle(constants.timing.fastPoll, renderTick)

-- Follows the cursor while the map is being dragged. Runs every frame: at the render
-- tick's pace the map visibly jumps.
local function PanWithCursor()
	local window = maprendering.MapUI
	if window == nil or window.mapImage == nil or not window:IsVisible() or not window.mapImage:IsVisible() then
		return
	end
	local mouseX, mouseY = api.Input:GetMousePos()
	local dx = mouseX - WorldSatNavState.lastMouseX
	local dy = mouseY - WorldSatNavState.lastMouseY
	if dx == 0 and dy == 0 then
		return
	end
	WorldSatNavState.lastMouseX = mouseX
	WorldSatNavState.lastMouseY = mouseY
	local mapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
	local imageWidth = window.mapImage:GetWidth()
	-- Texture pixels per screen pixel: the map stays under the cursor.
	local dragFactor = (imageWidth ~= nil and imageWidth > 0) and (mapInfo.viewWidth / imageWidth) or 1
	if settingsModule.Get("MapStyleControls") ~= true then
		-- The original controls pan faster than the cursor when zoomed in.
		dragFactor = math.max((mapInfo.zoomfactor + 1) / 4, dragFactor)
	end
	WorldSatNavState.scrollX = WorldSatNavState.scrollX - (dx * dragFactor)
	WorldSatNavState.scrollY = WorldSatNavState.scrollY - (dy * dragFactor)
	ApplyMapView()
end

function maprendering.OnUpdate(dt)
	if WorldSatNavState.isDragging then
		PanWithCursor()
	end
	throttledRenderTick(dt)
end


function FocusOnMe()
	if not maprendering.MapUI or not maprendering.MapUI.mapImage then
		helpers.DevLog("Cannot focus on player, MapUI or mapImage is not initialized")
		return
	end
	local currentPosition = GetCurrentPosition()
	if currentPosition == nil then
		helpers.DevLog("Cannot focus on player, current position is nil")
		return
	end
	local mapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
	if mapInfo == nil then
		helpers.DevLog("Cannot focus on player, map info for current zoom level is not available")
		return
	end
	local focusX, focusY = coordinates.SextantToMapCoordinates(currentPosition, mapInfo)
	if focusX == nil or focusY == nil then
		helpers.DevLog("Cannot focus on player, failed to convert sextant to map coordinates")
		return
	end
	SetMapZoom(WorldSatNavState.zoomLevel, maprendering.MapUI.mapImage, focusX, focusY)
end

local function OnMapsModeClick() UpdateMapMode("maps") end
local function OnShipsModeClick()
	eventbus.TriggerEvent(TOPICS.ships.resetVisited)
	UpdateMapMode("ships")
end
local function OnEventsModeClick() UpdateMapMode("events") end
local function OnDemosModeClick() UpdateMapMode("demos") end
local function OnDawnsModeClick() UpdateMapMode("dawns") end
local function OnTimersModeClick() UpdateMapMode("timers") end

-- These buttons normally switch map mode. While the settings page is open,
-- maprendering.SetModeButtonsForSettings repurposes them into tab buttons
-- (see below), so their default label/handler/mode are kept here to restore.
modeButtonDefs = {
	{ id = "mapsModeButton", label = "Maps", mode = "maps", handler = OnMapsModeClick },
	{ id = "timersModeButton", label = "Timers", mode = "timers", handler = OnTimersModeClick },
	{ id = "shipsModeButton", label = "Ships", mode = "ships", handler = OnShipsModeClick },
	{ id = "eventsModeButton", label = "Events", mode = "events", handler = OnEventsModeClick },
	{ id = "demosModeButton", label = "Demos", mode = "demos", handler = OnDemosModeClick },
	{ id = "dawnsModeButton", label = "Dawns", mode = "dawns", handler = OnDawnsModeClick },
}

local inSettingsButtonMode = false

local function SetModeButtonTextures(index, def)
	local textures = inSettingsButtonMode and layout.settingsButtonTextures or layout.buttonTextures
	local active, ready = textures.active, textures.ready
	if inSettingsButtonMode and configui.TAB_NAMES[index] == nil then
		if layout.settingsBackTexture ~= nil then
			active, ready = layout.settingsBackTexture, layout.settingsBackTexture
			helpers.SetCheckboxText(def.id, "Back to map")
		else
			helpers.SetCheckboxText(def.id, "<- Back")
		end
	end
	helpers.SetCheckboxTextures(def.id, active, ready)
end

-- Swaps the mode buttons between "switch map mode" and "switch settings tab"
-- duty. The first #configui.TAB_NAMES buttons become tab selectors. Any spare
-- button becomes "<- Back" to close the settings page (none while every button
-- is a tab; the settings button closes the page instead).
function maprendering.SetModeButtonsForSettings(enabled)
	if enabled == inSettingsButtonMode then
		return
	end
	inSettingsButtonMode = enabled
	if enabled then
		local settingsUI = configui
		local tabNames = settingsUI.TAB_NAMES
		local activeTab = settingsUI.GetActiveTab()
		for i, def in ipairs(modeButtonDefs) do
			local tabName = tabNames[i]
			SetModeButtonTextures(i, def)
			if tabName ~= nil then
				helpers.SetCheckboxText(def.id, tabName)
				helpers.SetCheckboxOnClick(def.id, function(checked)
					if checked == true then
						settingsUI.SelectTab(tabName)
					end
				end)
				helpers.SetCheckboxState(def.id, tabName == activeTab)
			else
				helpers.SetCheckboxOnClick(def.id, function(checked)
					if checked == true then
						maprendering.HideConfigPage()
					end
				end)
				helpers.SetCheckboxState(def.id, false)
			end
		end
	else
		for i, def in ipairs(modeButtonDefs) do
			helpers.SetCheckboxText(def.id, def.label)
			helpers.SetCheckboxOnClick(def.id, def.handler)
			SetModeButtonTextures(i, def)
			helpers.SetCheckboxState(def.id, def.mode == currentMapMode)
		end
	end
end

local toolButtons = {} -- settings / myPos / goto_ buttons, keyed like layout.toolButtonPositions

local isUIUnloaded = false -- map hidden, showing a list, form or the settings page
local titleLabel = nil
local panelHeaderLabel = nil
local zoomLabel = nil
local helpLabel = nil
local modeIcons = {}
local panelCloseButton = nil

-- The wide layout keeps a frame where the map goes, also while a list, a form or the
-- settings page takes the map's place.
local function UpdateMapFrame()
	local frame = maprendering.MapUI.mapFrame
	if not layout.hasPanel then
		frame:Show(false)
		return
	end
	local texture = layout.mapFrameTexture
	if configWindowVisible then
		texture = layout.settingsFrameTexture
	elseif isUIUnloaded then
		texture = layout.pageFrameTexture
	end
	frame:SetTexture(api.baseDir .. "/WorldSatNav/images/" .. texture)
	frame:Show(true)
end

-- What sits behind the map: a plain color in the standard layout, a frame in the wide one.
local function ShowMapBacking(visible)
	maprendering.MapUI.mapBackground:Show(visible and not layout.hasPanel)
	UpdateMapFrame()
	if helpLabel ~= nil then
		helpLabel:Show(visible and layout.hasPanel == true)
	end
end

local function PlaceModeButtons()
	local labelOffset = layout.modeLabelOffset
	if configWindowVisible and layout.settingsLabelOffset ~= nil then
		labelOffset = layout.settingsLabelOffset
	end
	for i, def in ipairs(modeButtonDefs) do
		local x, y = layout.modeButtonPosition(i)
		helpers.PlaceCheckbox(def.id, maprendering.MapUI, x, y, {
			width = layout.modeButtonSize[1],
			height = layout.modeButtonSize[2],
			imageSize = layout.modeCheckSize,
			labelOffset = labelOffset,
			labelColor = layout.modeLabelColor,
		})
	end
end

-- Backgrounds plus the texts and zoom buttons of the wide layout, for whichever
-- of the map or the settings page is showing.
local function UpdateWindowChrome()
	local window = maprendering.MapUI
	if window == nil then
		return
	end
	local folder = api.baseDir .. "/WorldSatNav/images/"
	local standard = maplayout.standard
	window.background:SetTexture(folder .. (configWindowVisible and layout.settingsBackground or layout.background))
	window.menuBackground:SetTexture(folder .. (configWindowVisible and standard.settingsBackground or standard.background))
	window.menuBackground:Show(layout.showMenuBackground)

	local hasPanel = layout.hasPanel == true
	UpdateMapFrame()
	if titleLabel ~= nil then
		titleLabel:Show(hasPanel and not configWindowVisible) -- the settings page has its own title
	end
	if helpLabel ~= nil then
		helpLabel:SetText(settingsModule.Get("MapStyleControls") == true
			and "Mouse wheel: zoom    Drag: move the map    Drag title bar: move the window"
			or "Ctrl + mouse wheel: zoom    Drag: move the map    Shift + drag: move the window")
	end
	if panelHeaderLabel ~= nil then
		panelHeaderLabel:SetText(configWindowVisible and "Settings" or "Show on map")
		panelHeaderLabel:Show(hasPanel)
	end
	if hasPanel then
		PlaceModeButtons() -- the labels sit closer to the boxes on the settings page
	end
	for _, icon in ipairs(modeIcons) do
		icon:Show(hasPanel and not configWindowVisible) -- the buttons are settings tabs then
	end
	-- The standard close button is hard to see on the panel; the wide layout has its own.
	window.closeBtn:Show(not hasPanel)
	if panelCloseButton ~= nil then
		panelCloseButton:Show(hasPanel)
		if panelCloseButton.imageDrawable ~= nil then
			panelCloseButton.imageDrawable:Show(hasPanel)
		end
	end
	local showZoom = hasPanel and not configWindowVisible
	if zoomLabel ~= nil then
		zoomLabel:Show(showZoom)
	end
	for level = maplayout.wide.minZoom, WorldSatNavState.maxZoom do
		helpers.ToggleCheckboxVisable(ZoomButtonId(level), showZoom)
	end
end

-- Texts and zoom buttons of the wide layout's title bar and side panel. Hidden by
-- UpdateWindowChrome while the standard layout is active.
local function CreatePanelElements(window)
	local wide = maplayout.wide
	local uiScale = settingsModule.Get("uiDrawScale")
	titleLabel = helpers.createLabel("satNavTitle", window, "SatNav", wide.titlePosition[1], wide.titlePosition[2], 22, false, nil, wide.titleWidth * uiScale)
	if titleLabel ~= nil then
		titleLabel.style:SetAlign(ALIGN.CENTER)
		-- The label covers the title bar, so let it move the window too.
		titleLabel.parent = window
		helpers.makeWindowDraggable(titleLabel, nil, nil, true, true, "MainWindowX", "MainWindowY", nil, nil, function()
			return settingsModule.Get("MapStyleControls") == true
		end)
	end
	panelHeaderLabel = helpers.createLabel("satNavPanelHeader", window, "Show on map", wide.panelHeaderPosition[1], wide.panelHeaderPosition[2], 16, false, nil, 110 * uiScale)
	zoomLabel = helpers.createLabel("satNavZoomLabel", window, "Zoom:", wide.zoomLabelPosition[1], wide.zoomLabelPosition[2], 14, false, nil, 38 * uiScale)
	helpLabel = helpers.createLabel("satNavHelp", window, "", wide.helpPosition[1], wide.helpPosition[2], 13, false, nil, 560 * uiScale)
	for level = maplayout.wide.minZoom, WorldSatNavState.maxZoom do
		local x, y = wide.zoomButtonPosition(level)
		helpers.CreateSkinnedCheckbox(ZoomButtonId(level), window, tostring(level + 1), x, y, level == WorldSatNavState.zoomLevel, function()
			local centerX, centerY = GetViewCenterNormalized(WorldSatNavState.zoomLevel)
			local mapInfo = maprendering.GetMapInfoForZoom(level)
			SetMapZoom(level, window.mapImage, maplayout.FromNormalized(mapInfo, centerX, centerY))
		end, wide.zoomButtonSize, wide.zoomButtonSize, "MapZoom", "artwork", true, "zoom_on.dds", "zoom_off.dds", nil, false)
		helpers.PlaceCheckbox(ZoomButtonId(level), window, x, y, {
			width = wide.zoomButtonSize,
			height = wide.zoomButtonSize,
			labelOffset = wide.zoomDigitOffset,
			labelColor = wide.modeLabelColor,
		})
	end
	for i, def in ipairs(modeButtonDefs) do
		local x, y = wide.modeButtonPosition(i)
		local icon = window:CreateImageDrawable("satNavModeIcon" .. i, "overlay")
		icon:AddAnchor("TOPLEFT", window, "TOPLEFT", (x + wide.modeIconOffset[1]) * uiScale, (y + wide.modeIconOffset[2]) * uiScale)
		icon:SetExtent(wide.modeIconSize * uiScale, wide.modeIconSize * uiScale)
		icon:SetTexture(constants.folderPath .. "images/panel/mode_" .. def.mode .. ".dds")
		modeIcons[i] = icon
	end
	panelCloseButton = helpers.CreateImageButton("satNavPanelClose", window, "panel/close2.dds", wide.panelClosePosition[1], wide.panelClosePosition[2],
		wide.panelCloseSize, wide.panelCloseSize, window.OnClose, true, "panel/close_hover2.dds")
	helpLabel:Show(false)
	UpdateWindowChrome()
end

-- Re-place the main window's parts for the layout picked in the settings. Safe to
-- call while the window is open, on the map or on the settings page.
local function ApplyLayout()
	local window = maprendering.MapUI
	local newLayout = maplayout.Pick(settingsModule.Get("WideLayout"))
	if window == nil or window.mapImage == nil or newLayout == layout then
		return
	end
	-- Keep looking at the same spot on the map.
	local centerX, centerY = GetViewCenterNormalized(WorldSatNavState.zoomLevel)
	layout = newLayout
	-- The full map level only exists in the wide layout.
	WorldSatNavState.zoomLevel = math.max(WorldSatNavState.zoomLevel, layout.minZoom)
	WorldSatNavState.isDragging = false

	local uiScale = settingsModule.Get("uiDrawScale")
	window.DrawWidth = layout.windowWidth * uiScale
	window.DrawHeight = layout.windowHeight * uiScale
	-- The wide window may not fit where the standard one was. Shift it on screen
	-- without saving, so switching back returns to the player's own position.
	local x, y = settingsModule.Get("MainWindowX"), settingsModule.Get("MainWindowY")
	local screenWidth = api.Interface:GetScreenWidth()
	if layout == maplayout.wide and screenWidth ~= nil and screenWidth > 0 then
		x = math.max(0, math.min(x, screenWidth - window.DrawWidth))
	end
	window:RemoveAllAnchors()
	window:AddAnchor("TOPLEFT", "UIParent", x, y)
	window:SetExtent(window.DrawWidth, window.DrawHeight)
	window.background:SetExtent(window.DrawWidth, window.DrawHeight)
	window.mapImage:RemoveAllAnchors()
	window.mapImage:AddAnchor("TOPLEFT", window, "TOPLEFT", layout.mapX * uiScale, layout.mapY * uiScale)
	window.mapImage:SetExtent(layout.mapWidth * uiScale, layout.mapHeight * uiScale)
	if layout.hasPanel then
		local border = layout.mapFrameBorder
		window.mapFrame:RemoveAllAnchors()
		window.mapFrame:AddAnchor("TOPLEFT", window, "TOPLEFT", (layout.mapX - border) * uiScale, (layout.mapY - border) * uiScale)
		window.mapFrame:SetExtent((layout.mapWidth + (border * 2)) * uiScale, (layout.mapHeight + (border * 2)) * uiScale)
	end
	ShowMapBacking(not isUIUnloaded)
	UpdateWindowChrome()

	PlaceModeButtons()
	for i, def in ipairs(modeButtonDefs) do
		SetModeButtonTextures(i, def)
	end
	local toolPositions = layout.toolButtonPositions(#modeButtonDefs)
	for name, button in pairs(toolButtons) do
		helpers.PlaceImageButton(button, toolPositions[name][1], toolPositions[name][2], layout.toolButtonSize, layout.toolTextures[name])
	end

	window.actionButtonPositions = layout.actionButtonPositions
	window.isWide = layout == maplayout.wide
	window.panelSlot = layout.panelSlot
	window.listArea = layout.listArea
	window.formOffset = layout.formOffset
	eventbus.TriggerEvent(TOPICS.UI.layoutApplied)

	-- Icons remember where they were last drawn; the map under them just changed size.
	for icon in pairs(activeIcons) do
		icon.renderedZoomLevel = nil
	end
	WorldSatNavState.LastRenderConfig.iconsversion = false
	local mapInfo = maprendering.GetMapInfoForZoom(WorldSatNavState.zoomLevel)
	SetMapZoom(WorldSatNavState.zoomLevel, window.mapImage, maplayout.FromNormalized(mapInfo, centerX, centerY))
end

local cleanup = {}
local windowUIButton = nil
local function CreateUiElements()
    maprendering.MapUI = CreateWorldSatNavWindow()
	if maprendering.MapUI == nil then
		helpers.DevLog("Failed to create MapUI")
		return
	end
	maprendering.MapUI:Show(false)

	maprendering.playerIcon = findOrCreateIcon("icons/player.dds")
	if not maprendering.playerIcon then
		helpers.DevLog("Failed to create player icon")
		return
	end
	maprendering.playerIcon.sourceType = "player"
	maprendering.playerIcon.textureNode = "icons/player.dds"
	maprendering.playerIcon:SetTexture(constants.folderPath.."images/icons/player.dds")
	maprendering.playerIcon.sextant = GetCurrentPosition()
	AttachDrawableIcon(maprendering.playerIcon, maprendering.playerIcon.sextant, maprendering.MapUI.mapImage)
	if not IsValidSextant(maprendering.playerIcon.sextant) then
		maprendering.playerIcon:Show(false)
	end

	maprendering.targetIcon = findOrCreateIcon(TARGET_ICON_TEXTURE, TARGET_ICON_SIZE)
	if maprendering.targetIcon ~= nil then
		-- Display only: the ring is larger than the icon it surrounds, so its
		-- button would swallow clicks meant for that icon.
		maprendering.targetIcon.button:Show(false)
		AttachTargetIcon()
	else
		helpers.DevLog("Failed to create target icon")
	end
	redrawMapIcons(maprendering.MapUI.mapImage)

	for i, def in ipairs(modeButtonDefs) do
		local buttonX, buttonY = layout.modeButtonPosition(i)
		helpers.CreateSkinnedCheckbox(def.id, maprendering.MapUI, def.label, buttonX, buttonY, def.mode == "maps", def.handler, 62, 25, "DisplayMode", "artwork", true, "button_active.dds", "button_ready.dds", "mail",false)
	end
	local toolPositions = layout.toolButtonPositions(#modeButtonDefs)

	--helpers.createSkinnedButton("gotoLocation", maprendering.MapUI, "Goto ->", "controls/button_ready.dds", 400, 450, 55, 25, nil, nil, nil, false)
	toolButtons.goto_ = helpers.CreateImageButton("gotoLocation", maprendering.MapUI, "ui/goto.dds", toolPositions.goto_[1], toolPositions.goto_[2], 25, 25, function()
		eventbus.TriggerEvent(TOPICS.UI.toggleGoto)
	end, true, nil, "Location input", "item_enchant")
	toolButtons.settings = helpers.CreateImageButton("settingsButton", maprendering.MapUI, "ui/settings.dds", toolPositions.settings[1], toolPositions.settings[2], 25, 25, function()
		if configWindowVisible then
			maprendering.HideConfigPage()
		else
			maprendering.ShowConfigPage()
		end
	end, true, nil, "Settings", "item_enchant")
	toolButtons.myPos = helpers.CreateImageButton("myPosButton", maprendering.MapUI, "ui/mypos.dds", toolPositions.myPos[1], toolPositions.myPos[2], 25, 25, function()
		local now = tonumber(helpers.GetCurrentTimestamp())
		if devModeClickResetTime == nil or now == nil or (now - devModeClickResetTime) > DEV_MODE_CLICK_RESET_SECONDS then
			devModeClickCount = 0
		end
		devModeClickResetTime = now
		devModeClickCount = devModeClickCount + 1
		local remainingClicks = DEV_MODE_CLICKS_REQUIRED - devModeClickCount
		if devModeClickCount >= DEV_MODE_CLICKS_REQUIRED then
			devModeClickCount = 0
			constants.DEV_MODE = not constants.DEV_MODE
			api.Chat:DispatchChatMessage(4, "[WorldSatNav] Dev mode " .. (constants.DEV_MODE and "enabled" or "disabled"))
			eventbus.TriggerEvent(TOPICS.dev.modeChanged, constants.DEV_MODE)
		elseif remainingClicks >= 1 and remainingClicks <= 3 then
			local devModeAction = constants.DEV_MODE and "disable" or "enable"
			local clickWord = remainingClicks == 1 and "click" or "clicks"
			api.Chat:DispatchChatMessage(4, "[WorldSatNav] " .. remainingClicks .. " more " .. clickWord .. " to " .. devModeAction .. " dev mode")
		end
		FocusOnMe()
	end,true,nil,"My location","item_enchant")
	CreatePanelElements(maprendering.MapUI)

	local openX, openY = tonumber(settingsModule.Get("OpenButtonX")), tonumber(settingsModule.Get("OpenButtonY"))
	local screenWidth, screenHeight = api.Interface:GetScreenWidth(), api.Interface:GetScreenHeight()
	if openX == nil or openY == nil then
		openX = 50
		openY = 50
	end
	if screenWidth ~= nil and screenHeight ~= nil and screenWidth > 0 and screenHeight > 0 then
		openX = math.max(0, math.min(openX, screenWidth - 50))
		openY = math.max(0, math.min(openY, screenHeight - 50))
	end

	local windowUIbUTTON = api.Interface:CreateEmptyWindow("WorldSatNav")
	windowUIbUTTON:AddAnchor("TOPLEFT", "UIParent", openX, openY)
	windowUIbUTTON:SetExtent(50*settingsModule.Get("uiDrawScale"),50*settingsModule.Get("uiDrawScale"))
	windowUIbUTTON:SetCloseOnEscape(false)
	windowUIbUTTON:Show(true)
	local mainUIButton = helpers.CreateImageButton("MainUIButton", windowUIbUTTON, "icons/main_ui.dds", 0, 0, 50, 50, maprendering.ToggleMap, true, "icons/main_ui_hover.dds", "Open satnav","portal")
	helpers.makeWindowDraggable(mainUIButton, nil, nil, true, true, "OpenButtonX", "OpenButtonY")
	
	windowUIButton = mainUIButton.parent
	table.insert(cleanup, windowUIButton)
	table.insert(cleanup, maprendering.MapUI)
end

function maprendering.UiButtonState(show)
	if windowUIButton ~= nil and windowUIButton.Show ~= nil then
		windowUIButton:Show(show == true)
	end
end

function maprendering.ClearUIState()
	HideAllIcons()
	eventbus.TriggerEvent(TOPICS.render.clearUiState)
end

function maprendering.IsConfigPageVisible()
	return configWindowVisible == true
end

-- Swap the main window over to the settings page. No-op if it is already showing.
-- Assumes the main window itself is already open (see ForceOpenConfigUI).
function maprendering.ShowConfigPage()
	if configWindowVisible == true then
		return
	end
	HideAllIcons()
	eventbus.TriggerEvent(TOPICS.render.config)
	maprendering.UnloadUIItems()
	maprendering.SetModeButtonsForSettings(true)
	configWindowVisible = true
	UpdateWindowChrome()
end

-- Undo the settings page chrome (tab buttons, backgrounds) without rendering a
-- map mode. Callers decide what gets drawn next.
local function LeaveConfigChrome()
	maprendering.SetModeButtonsForSettings(false)
	configWindowVisible = false
	UpdateWindowChrome()
end

-- Leave the settings page, restoring the last map mode. No-op if not on it.
function maprendering.HideConfigPage()
	if configWindowVisible ~= true then
		return
	end
	maprendering.ReloadUIItems()
	LeaveConfigChrome()
	UpdateMapMode(currentMapMode)
end

function maprendering.ToggleMap()
	eventbus.TriggerEvent(TOPICS.UI.closeGoto)
	if maprendering.MapUI:IsVisible() then
		maprendering.MapUI:Show(false)
		eventbus.TriggerEvent(TOPICS.UI.close)
	else
		maprendering.MapUI:Show(true)
		eventbus.TriggerEvent(TOPICS.UI.open)
		if maprendering.IsConfigPageVisible() then
			maprendering.HideConfigPage()
		end
		if currentMapMode == nil then
			currentMapMode = "maps"
		end
		UpdateMapMode(currentMapMode) -- Ensure the correct mode is displayed when opening display again
	end
end

-- Show the main window without kicking off a map-mode render. Use this when the
-- caller is about to switch straight to the config page: going through ToggleMap
-- would queue a render.maps that fires after ShowConfigPage has unloaded the map,
-- re-showing it behind the settings panel.
function maprendering.ShowMainWindow()
	if maprendering.MapUI == nil or maprendering.MapUI:IsVisible() then
		return
	end
	eventbus.TriggerEvent(TOPICS.UI.closeGoto)
	maprendering.MapUI:Show(true)
	eventbus.TriggerEvent(TOPICS.UI.open)
	if currentMapMode == nil then
		currentMapMode = "maps"
	end
end

function maprendering.UnloadUIItems()
	if isUIUnloaded == true then
		return
	end
	HideAllIcons()
	maprendering.MapUI.mapImage:Show(false)
	isUIUnloaded = true
	ShowMapBacking(false)
end

function maprendering.ReloadUIItems()
	if isUIUnloaded == false then
		return
	end
	maprendering.MapUI.mapImage:Show(true)
	isUIUnloaded = false
	ShowMapBacking(true)
end

local function BulkDrawIcons(iconsData)
	if configWindowVisible == true then
		-- A render queued before the settings page opened; HideConfigPage re-renders.
		helpers.DevLog("Ignoring bulk icon draw because config page is visible")
		return
	end
	maprendering.ClearUIState()
	maprendering.ReloadUIItems()
	-- Calibration hides the player icon: it sits at the spot being corrected.
	if not calibrating and maprendering.playerIcon ~= nil and maprendering.MapUI ~= nil and maprendering.MapUI.mapImage ~= nil then
		maprendering.playerIcon.inuse = true
		maprendering.playerIcon.sourceType = "player"
		maprendering.playerIcon.textureNode = "icons/player.dds"
		maprendering.playerIcon:SetTexture(constants.folderPath.."images/icons/player.dds")
		maprendering.playerIcon.sextant = GetCurrentPosition()
		AttachDrawableIcon(maprendering.playerIcon, maprendering.playerIcon.sextant, maprendering.MapUI.mapImage)
		if not IsValidSextant(maprendering.playerIcon.sextant) then
			maprendering.playerIcon:Show(false)
		end
	end
	AttachTargetIcon()
	iconsData = iconsData or {}
	helpers.DevLog("Received request to bulk draw icons, count: " .. tostring(#iconsData))
	for _, iconData in pairs(iconsData) do
		maprendering.CreateIconAttachedToMap(iconData.sextant, iconData.texture, iconData.sourceType, iconData.customIconSize, iconData.count, iconData.grade, iconData.label)
	end
	-- Do not request a full mode redraw here: that path clears icons and republishes render events.
	WorldSatNavState.LastRenderConfig.iconsversion = false
	maprendering.TriggerMapRedraw()
	helpers.DevLog("Bulk drew " .. tostring(#iconsData) .. " icons and triggered map redraw")
end

function maprendering.ForceSelectUIMode(mode)
	if not IsKnownMode(mode) then
		helpers.DevLog("Invalid map mode: " .. tostring(mode))
		return
	end
	eventbus.TriggerEvent(TOPICS.UI.close)
	eventbus.TriggerEvent(TOPICS.UI.closeGoto)
	maprendering.MapUI:Show(true)
	currentMapMode = mode
	eventbus.TriggerEventImmediate(TOPICS.render.modeSelected, mode)
	AttachTargetIcon() -- this path skips HideAllIcons, so re-check the ring's mode here
	-- UI.close hides the settings panel itself; also drop its tab buttons and
	-- background so the forced view isn't drawn on top of settings chrome.
	if configWindowVisible == true then
		LeaveConfigChrome()
	end
	WorldSatNavState.LastRenderConfig.iconsversion = false -- Force icons to redraw with the new mode
	SetModeButtonStates(mode, true)
	eventbus.TriggerEvent(TOPICS.UI.forcedUIModeReady, mode)
end
-- Addon initialization
function maprendering.OnLoad()
	eventbus.WatchEvent(TOPICS.icons.drawIcon, maprendering.CreateIconAttachedToMap, "maprendering")
	eventbus.WatchEvent(TOPICS.icons.ChangeIcon, maprendering.ChangeSelectedIcon, "maprendering")
	eventbus.WatchEvent(TOPICS.icons.clearIcon, maprendering.DisableIconBySextent, "maprendering")
	-- onlyForMode: optional; when given, skip the redraw unless that mode is showing.
	eventbus.WatchEvent(TOPICS.render.redrawMap, function(onlyForMode)
		if onlyForMode ~= nil and onlyForMode ~= currentMapMode then
			return
		end
		maprendering.RequestModeRedraw()
	end, "maprendering")
	eventbus.WatchEvent(TOPICS.render.flashIcon, maprendering.FlashModeIcon, "maprendering")
	eventbus.WatchEvent(TOPICS.render.exitFlash, maprendering.ExitFlashMode, "maprendering")
	eventbus.WatchEvent(TOPICS.tracking.custom, maprendering.SetTrackedTarget, "maprendering")
	eventbus.WatchEvent(TOPICS.tracking.start, maprendering.SetTrackedTarget, "maprendering")
	eventbus.WatchEvent(TOPICS.tracking.stop, maprendering.ClearTrackedTarget, "maprendering")
	eventbus.WatchEvent(TOPICS.dawnsdrop.mapModeChanged, function(mode)
		dawnsMapMode = mode
	end, "maprendering")
	eventbus.WatchEvent(TOPICS.calibration.modeChanged, function(enabled)
		calibrating = enabled == true
		-- Hidden until calibration ends; the redraw that follows (Done, mode
		-- change, or reopening the map) re-attaches it via UpdateMapMode.
		local playerIcon = maprendering.playerIcon
		if calibrating and playerIcon ~= nil then
			playerIcon.inuse = false
			markIconInactive(playerIcon)
			playerIcon:Show(false)
		end
	end, "maprendering")
	eventbus.WatchEvent(TOPICS.icons.BulkDrawIconsAndRedraw, BulkDrawIcons, "maprendering")
	eventbus.WatchEvent(TOPICS.UI.clearItems, maprendering.ClearUIState, "maprendering")
	eventbus.WatchEvent(TOPICS.UI.EmptyUI, maprendering.UnloadUIItems, "maprendering")
	eventbus.WatchEvent(TOPICS.UI.ReloadUI, maprendering.ReloadUIItems, "maprendering")
	eventbus.WatchEvent(TOPICS.UI.forcedUIMode, maprendering.ForceSelectUIMode, "maprendering")
	eventbus.WatchEvent(TOPICS.UI.requestUIMode, UpdateMapMode, "maprendering")
	CreateUiElements()
	local newMapInfo = maprendering.GetMapInfoForZoom(0)
	local focusX = newMapInfo.width / 2
	local focusY = newMapInfo.height / 2
	SetMapZoom(WorldSatNavState.zoomLevel, maprendering.MapUI.mapImage, focusX, focusY)
	ApplyLayout() -- the window is built in the standard layout
	eventbus.WatchEvent(TOPICS.UI.layoutChanged, ApplyLayout, "maprendering")
	eventbus.TriggerEvent(TOPICS.UI.MainUILoaded, maprendering.MapUI)
end

function maprendering.OnUnload()
	for _, obj in pairs(cleanup) do
		if obj ~= nil and obj.Show ~= nil then
			obj:Show(false)
		end
		api.Interface:Free(obj)
		obj = nil
	end
	cleanup = nil
end

return maprendering
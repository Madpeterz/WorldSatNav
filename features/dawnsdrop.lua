local api = require("api")
local settingsModule = require("WorldSatNav/core/settings")
local helpers = require("WorldSatNav/helpers")
local eventbus = require("WorldSatNav/core/eventbus")
local eventtopics = require("WorldSatNav/core/eventtopics")
local constants = require("WorldSatNav/core/constants")
local coordinates = require("WorldSatNav/core/coordinates")
local regionmap = require("WorldSatNav/ui/regionmap")

local dawnsdropTypes = {
    ["Logging"] = {
        "Sequoia",
        "Spruce",
        "Rubber",
        "Larch",
        "Beech",
        "Camphor",
        "Bamboo",
        "Ebony",
        "Oak",
        "Ash",
        "Juniper",
        "Willow",
        "Fir",
        "Cedar",
        "Hornbeam",
        "Pine",
        "Aspen"
    },
    ["Farming"] = {
        "Rice Plant",
        "Millet",
        "Barley",
        "Corn",
        "Potato",
        "Carrot",
        "Garlic",
        "Onion",
        "Cucumber",
        "Tomato",
        "Oats",
        "Wheat",
        "Rye",
        "Peanut",
        "Strawberry",
        "Pumpkin",
        "Quinoa",
        "Bean",
        "Blueberry",
    },
    ["Gathering"] = {
        "Pearl Oyster",
        "Ginkgo Tree",
        "Moringa Tree",
        "Apple Tree",
        "Avocado Tree",
        "Palm Tree",
        "Orange Tree",
        "Olive Tree",
        "Bay Tree",
        "Apricot Tree",
        "Pomegranate Tree",
        "Cherry Tree",
        "Chestnut Tree",
        "Lemon Tree",
        "Fig Tree",
        "Banana Tree",
        "Baobab Tree",
        "Jujube Tree",
        "Cottonwood Tree",
        "Lavender",
        "Narcissus",
        "Azalea",
        "Clover",
        "Rose",
        "Iris",
        "Thistle",
        "Mushroom",
        "Cotton",
        "Rosemary",
        "Cornflower",
        "Lily",
        "Sunflower",
        "Lotus",
        "Mint",
        "Aloe",
        "Cactus",
        "Poppy",
        "Turmeric",
        "Saffron",
        "Chili Pepper",
        "Cultivated Ginseng",
        "Black Pepper",
        "Red Flower",
        "Blue Flower",
    },
    ["Exploration"] = {
        "Old Jar",
        "Old Relic Container",
        "Explorers Bag",
    },
    ["Resources"] = {
        "Mineral Water",
        "Burning Log",
        "Mysterious Crate"
    },
    ["Mining"] = {
        "Iron Vein",
    },
	["Events"] = {
		"Ghost ships",
		"World boss",
	},
    ["Points of Interest"] = {
        "Teleports",
    },
    -- One file per monster in data/Taming (see GetDataFilePath).
    ["Taming"] = {
        "Ant",
        "Bat",
        "Bee",
        "Bladewing",
        "Boar",
        "Collector",
        "Crab",
        "Crayfish",
        "Earth Elemental",
        "Grub",
        "Jabberwock",
        "Mandragora",
        "Mantis",
        "Owl",
        "Razorbeak",
        "Scorpion",
        "Skyfin",
        "Spider",
        "Starfish",
        "Turtle",
    },
}

local dawnsdrop = {}

local dawnsdropWindow = nil
local TYPE_LABEL = ">"
local ALL_TYPES = "All" -- DEV_MODE-only Taming type combo entry: every monster

local DawnsMapMode = "Select"

-- Types whose stored data is accurate enough to guide to directly (ships-style):
-- clicking one starts tracking the nearest, and the tracker gets a "Next nearest"
-- button that cycles through the rest, marking each visited (hidden) as you go.
--   true = stay visited until the type is reselected or the addon reloads
--   <number> = stay visited for that many minutes, then the marker returns
local GUIDED_TYPES = {
	["Old Jar"] = 15,
	["Old Relic Container"] = true,
}
local GUIDED_HIGHLIGHT_TEXTURE = "icons/marker3.png"
local guidedLocations = {}       -- { {sextant=, key=}, ... } for the currently rendered guided type
local guidedActiveType = nil     -- "task/itemType" id of the set held in guidedLocations/visitedGuided
local guidedActiveItemType = nil -- bare itemType of that set, for GUIDED_TYPES TTL lookups
-- SextantKey -> visited state, cleared when the guided type changes. Value is
-- `true` for a permanent visit, or a unix expiry timestamp (seconds) for a timed
-- one; isGuidedVisited drops the entry once that timestamp passes.
local visitedGuided = {}
local lastGuidedSextant = nil
local lastGuidedLabel = nil

local DEV_MODE_BUTTON_LABELS = { "Add", "Select", "Ignore" }
local DEV_MODE_BUTTON_IDS = { "dawnsAddModeButton", "dawnsSelectModeButton", "dawnsIgnoreModeButton" }
local devModeButtonsBackground = nil
local markHereButton = nil

-- Points of Interest / Teleports: always selectable, but new entries can only be
-- added in DEV_MODE. The side-tag row (west / east / shared) tags newly added markers.
local POI_TASK = "Points of Interest"
local POI_SIDE_BUTTON_LABELS = { "West only", "East only", "Shared" }
local POI_SIDE_BUTTON_IDS = { "dawnsPoiWestButton", "dawnsPoiEastButton", "dawnsPoiSharedButton" }
local POI_SIDE_VALUES = { "west", "east", "shared" }
local DawnsPoiSide = "shared"
local poiSideButtonsBackground = nil
local poiLocationNameInput = nil -- text box on the POI dev row; value stored as entry.locationName
local ShowDevModeButtons -- forward declaration; assigned below

-- Taming: one data file per monster in data/Taming (outside data/Dawnsdrop).
-- No faction sides. Entries are stored as { sextant, name } (not the
-- location/group shape the other types use) and render with one of
-- TAMING_ICON_COUNT colored orbs (images/icons/taming_<n>.png) picked from the name.
local TAMING_TASK = "Taming"
local TAMING_ICON_COUNT = constants.icons.orbCount

-- Orb texture for a monster name: sum of each letter's alphabet position
-- (A=1 ... Z=26, case-insensitive, non-letters skipped) mod TAMING_ICON_COUNT,
-- so a name always gets the same orb.
local function TamingIconTexture(name)
	local sum = 0
	for letter in string.lower(tostring(name or "")):gmatch("%a") do
		sum = sum + (string.byte(letter) - string.byte("a") + 1)
	end
	return "icons/taming_" .. (sum % TAMING_ICON_COUNT) .. ".png"
end

-- Current text of a POI dev-row text box, trimmed; nil when empty/unavailable.
local function GetTrimmedInputText(input)
	if input == nil or input.GetText == nil then
		return nil
	end
	local text = input:GetText()
	if type(text) ~= "string" then
		return nil
	end
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then
		return nil
	end
	return text
end

-- Taming entries keep their position in entry.sextant; every other type uses
-- entry.location.
local function EntrySextant(entry)
	return entry.sextant or entry.location
end

local function SetDawnsMapMode(mode)
	DawnsMapMode = mode
	eventbus.TriggerEventImmediate(eventtopics.topics.dawnsdrop.mapModeChanged, mode)
end

local function SetDawnsPoiSide(value)
	DawnsPoiSide = value
end

local function GetTaskNames()
	local names = {}
	for taskName, _ in pairs(dawnsdropTypes) do
		table.insert(names, taskName)
	end
	table.sort(names)
	return names
end

local function GetDataFilePath(task, itemType)
	if task == TAMING_TASK then
		return "WorldSatNav/data/Taming/" .. itemType .. ".dat"
	end
	return "WorldSatNav/data/Dawnsdrop/" .. task .. "/" .. itemType .. ".dat"
end

local function LoadLocations(task, itemType)
	local path = GetDataFilePath(task, itemType)
	return api.File:Read(path) or {}
end

-- Type combo entries for a task. In DEV_MODE the Taming list starts with
-- ALL_TYPES, which renders every monster at once (Taming is already read-only).
local function GetTypeComboItems(task)
	local items = dawnsdropTypes[task]
	if items == nil or task ~= TAMING_TASK or constants.DEV_MODE ~= true then
		return items
	end
	local withAll = { ALL_TYPES }
	for _, itemType in ipairs(items) do
		table.insert(withAll, itemType)
	end
	return withAll
end

local function PopulateTypeComboBox(task)
	if dawnsdropWindow == nil or dawnsdropWindow.typeCombo == nil then
		return
	end
	local items = GetTypeComboItems(task)
	if items == nil then
		dawnsdropWindow:SetShown(dawnsdropWindow.typeCombo, false)
		return
	end
	dawnsdropWindow.typeCombo.dropdownItem = items
	dawnsdropWindow:SetShown(dawnsdropWindow.typeCombo, true)
	dawnsdropWindow.typeCombo:Select(1)
end

-- Player factions on each continent. api.Unit:GetFactionName returns one of these
-- quoted names, not "Nuia" / "Haranya".
local FACTION_SIDE = {
	-- Nuia (West)
	["dreamwaker exiles"]  = "west", -- Elves (in-game spelling)
	["dreamwalker exiles"] = "west", -- Elves (alt spelling)
	["queen's crown"]      = "west", -- Nuians
	["andelph"]            = "west", -- Dwarves
	["followers of twilight"] = "west",
	-- Haranya (East)
	["west ishvara"]       = "east", -- Harani (in-game spelling)
	["west ishvaran"]      = "east", -- Harani (alt spelling)
	["wandering winds"]    = "east", -- Firran
	["repentant shadows"]  = "east", -- Warborn
	["guardians of dawn"]  = "east",
}

-- Substring fallbacks, in case GetFactionName returns a variant spelling.
local FACTION_SIDE_HINTS = {
	{ "exile", "west" }, { "queen", "west" }, { "andelph", "west" }, { "nuia", "west" }, { "twilight", "west" },
	{ "ishvara", "east" }, { "wandering wind", "east" }, { "repentant", "east" }, { "haranya", "east" }, { "guardians of dawn", "east" },
}

-- Maps the player's faction to a POI side key: "west" (Nuia) or "east" (Haranya).
-- Returns nil when the faction is unrecognised (e.g. pirate / player nation) so
-- filtering fails open rather than hiding every hint.
local function GetPlayerSideKey()
	local ok, faction = pcall(function() return api.Unit:GetFactionName("player") end)
	if not ok or type(faction) ~= "string" then
		return nil
	end
	local f = faction:lower()
	local side = FACTION_SIDE[f]
	if side == nil then
		for _, hint in ipairs(FACTION_SIDE_HINTS) do
			if f:find(hint[1], 1, true) then
				side = hint[2]
				break
			end
		end
	end
	helpers.DevLog("POI faction filter: GetFactionName='" .. tostring(faction) .. "' -> side=" .. tostring(side))
	return side
end

-- Returns true when a POI/Teleport entry is reachable by the player, given the
-- faction filter side ("west"/"east"/nil). "shared" entries and untagged legacy
-- entries (treated as "west") follow the same rules as RenderTypeLocations.
local function PoiEntryAllowed(entry, filterSide)
	if filterSide == nil then
		return true
	end
	local entrySide = entry.side or "west"
	return entrySide == "shared" or entrySide == filterSide
end

-- Finds the Teleport POI nearest to targetSextant, across every region. When
-- applyFilter is true, teleports the player's faction cannot use are skipped.
-- Returns { regionName, locationName, name (both joined for display),
-- location = sextant } or nil.
--
-- No same-region restriction: the caller's cost model (fixed teleport cost +
-- walk from the POI to the target) already rejects a POI that lands too far from
-- the target. Restricting to the target's own region only broke far-away targets
-- whose region has no teleport entry at all.
function dawnsdrop.FindNearestTeleport(targetSextant, applyFilter)
	if targetSextant == nil then
		return nil
	end

	local filterSide = nil
	if applyFilter then
		filterSide = GetPlayerSideKey()
	end

	local locations = LoadLocations(POI_TASK, "Teleports")

	local best, bestDistSq = nil, math.huge
	for _, entry in ipairs(locations) do
		if entry.location ~= nil and PoiEntryAllowed(entry, filterSide) then
			local distSq = helpers.distSqToPlayer(entry.location, targetSextant)
			if distSq < bestDistSq then
				best, bestDistSq = entry, distSq
			end
		end
	end

	if best == nil then
		return nil
	end
	local regionName = best.regionName
	local locationName = best.locationName
	local name = locationName
	if regionName ~= nil and regionName ~= "" then
		name = (locationName ~= nil and locationName ~= "")
			and (regionName .. " / " .. locationName)
			or regionName
	end
	return {
		regionName = regionName,
		locationName = locationName,
		name = name,
		location = best.location,
	}
end

local function IsGuidedType(itemType)
	if itemType == nil then
		return false
	end
	local mode = GUIDED_TYPES[itemType]
	return mode == true or type(mode) == "number"
end

-- Marks a guided location visited. A numeric GUIDED_TYPES entry stores an expiry
-- timestamp so the marker comes back after that many minutes; anything else
-- stores `true` and stays hidden until the type changes or the addon reloads.
local function markGuidedVisited(key)
	local mode = GUIDED_TYPES[guidedActiveItemType]
	if type(mode) == "number" then
		-- Time text when it comes back; `true` (hidden until reload) without a clock.
		visitedGuided[key] = helpers.TimeTextAdd(helpers.GetCurrentTimestampText(), mode * 60) or true
	else
		visitedGuided[key] = true
	end
end

-- True while `key` should stay hidden. Lazily forgets an expired timed visit so
-- the next render brings its marker back.
local function isGuidedVisited(key)
	local state = visitedGuided[key]
	if state == nil then
		return false
	end
	if state == true then
		return true
	end
	local secondsLeft = helpers.SecondsUntil(state)
	if secondsLeft == nil then
		return true -- no clock to judge expiry; keep it hidden for now
	end
	if secondsLeft <= 0 then
		visitedGuided[key] = nil
		return false
	end
	return true
end

-- Appends the markers for one task/type's stored locations to iconsData.
local function AppendTypeIcons(iconsData, task, itemType, guided, selectedKey, poiSideFilter)
	local locations = LoadLocations(task, itemType)
	if task == POI_TASK then
		helpers.DevLog("RenderTypeLocations POI: setting="
			.. tostring(settingsModule.Get("TeleportHintFiltered"))
			.. " poiSideFilter=" .. tostring(poiSideFilter)
			.. " entries=" .. tostring(#locations))
	end

	for _, entry in ipairs(locations) do
		local entrySide = entry.side or "west" -- untagged legacy entries treated as west
		local entryKey = helpers.SextantKey(EntrySextant(entry))
		local hidden = task == POI_TASK and poiSideFilter ~= nil
			and entrySide ~= "shared" and entrySide ~= poiSideFilter
		if guided and isGuidedVisited(entryKey) then
			hidden = true -- already looted this run; drop it like ships drop visited ships
		end
		if not hidden then
			local texture = "icons/marker1.png"
			local iconSize = 5
			if task == TAMING_TASK then
				-- Taming markers are colored per monster name.
				iconSize = 10
				texture = TamingIconTexture(itemType)
			elseif task == POI_TASK then
				-- Points of Interest markers use per-side object icons, not group tiers.
				iconSize = 8
				local objType = entrySide
				if objType ~= "east" and objType ~= "shared" then
					objType = "west" -- west / untagged
				end
				texture = "icons/tp_orb_" .. objType .. ".png"
			elseif entry.group == 2 then
				texture = "icons/marker2.png"
				iconSize = 8
			elseif entry.group == 3 then
				texture = "icons/marker3.png"
				iconSize = 9
			end
			if guided then
				guidedLocations[#guidedLocations + 1] = { sextant = EntrySextant(entry), key = entryKey }
				if selectedKey ~= nil and entryKey == selectedKey then
					texture = GUIDED_HIGHLIGHT_TEXTURE
					iconSize = 10
				end
			end
			local label = guided and itemType or nil
			local sourceType = guided and "DawnsGuided" or itemType
			if task == TAMING_TASK then
				sourceType = TAMING_TASK -- itemType is the monster name
				if entry.name ~= nil and entry.name ~= "" then
					label = entry.name -- radar shows it as "Target: <name>"
				end
			end
			table.insert(iconsData, {
				sextant = EntrySextant(entry),
				texture = texture,
				sourceType = sourceType,
	            customIconSize = iconSize,
				label = label,
			})
		end
	end
end

local function RenderTypeLocations(task, itemType)
	local iconsData = {}

	-- Guided types track ships-style: keep a live list of their locations, reset
	-- the visited set when the selected type changes, and paint the active one
	-- with the highlight texture.
	local guided = IsGuidedType(itemType)
	if guided then
		local setId = tostring(task) .. "/" .. tostring(itemType)
		if setId ~= guidedActiveType then
			guidedActiveType = setId
			guidedActiveItemType = itemType
			visitedGuided = {}
			lastGuidedSextant = nil
			lastGuidedLabel = itemType
		end
		guidedLocations = {}
	end
	local selectedKey = lastGuidedSextant ~= nil and helpers.SextantKey(lastGuidedSextant) or nil

	-- Points of Interest can be limited to the player's faction:
	-- West = Nuia, East = Haranya, Shared = both. nil filter = show all.
	local poiSideFilter = nil
	if task == POI_TASK and settingsModule.Get("TeleportHintFiltered") ~= false then
		poiSideFilter = GetPlayerSideKey()
	end

	if itemType == ALL_TYPES then
		for _, eachType in ipairs(dawnsdropTypes[task] or {}) do
			AppendTypeIcons(iconsData, task, eachType, false, selectedKey, poiSideFilter)
		end
	else
		AppendTypeIcons(iconsData, task, itemType, guided, selectedKey, poiSideFilter)
	end
	eventbus.TriggerEvent(eventtopics.topics.icons.BulkDrawIconsAndRedraw, iconsData)
end

-- Re-render the icons for whatever task/type is currently selected. Used when an
-- external change (e.g. the "Teleport hint filtered" setting) affects visibility.
local function RerenderCurrentSelection()
	if dawnsdropWindow == nil or not dawnsdropWindow:IsVisible() then
		return
	end
	local task = helpers.getComboBoxValue(dawnsdropWindow.taskCombo)
	local itemType = helpers.getComboBoxValue(dawnsdropWindow.typeCombo)
	if task ~= nil and itemType ~= nil then
		RenderTypeLocations(task, itemType)
	end
end

local function OnTaskSelected(task)
	if task == nil then
		return
	end
	settingsModule.Update("DawnsLastTask", task)
	eventbus.TriggerEvent(eventtopics.topics.dawnsdrop.selectTypeChanged, task)
	PopulateTypeComboBox(task)
	if ShowDevModeButtons ~= nil and dawnsdropWindow ~= nil and dawnsdropWindow:IsVisible() then
		ShowDevModeButtons(true)
	end
end

local function OnTypeSelected(itemType)
	if itemType == nil or dawnsdropWindow == nil then
		return
	end
	local task = helpers.getComboBoxValue(dawnsdropWindow.taskCombo)
	settingsModule.Update("DawnsLastType", itemType)
	eventbus.TriggerEvent(eventtopics.topics.dawnsdrop.selectItemChanged, task, itemType)
	if task ~= nil then
		RenderTypeLocations(task, itemType)
	end
end

-- Finds the closest stored location to a click, within a 10px on-screen tolerance.
local function FindClosestLocationIndex(locations, clickedSextant, mapInfo)
	local clickedX, clickedY = coordinates.SextantToMapCoordinates(clickedSextant, mapInfo)
	if clickedX == nil or clickedY == nil then
		return nil
	end
	local closestIndex = nil
	local closestDistance = nil
	for index, entry in ipairs(locations) do
		local x, y = coordinates.SextantToMapCoordinates(EntrySextant(entry), mapInfo)
		if x ~= nil and y ~= nil then
			local distance = math.sqrt(((x - clickedX) ^ 2) + ((y - clickedY) ^ 2))
			if closestDistance == nil or distance < closestDistance then
				closestDistance = distance
				closestIndex = index
			end
		end
	end
	if closestIndex == nil or closestDistance > 10 then
		return nil
	end
	return closestIndex
end

-- Clicking an existing location upgrades its marker tier (1 -> 2 -> 3), and
-- clicking it again at tier 3 removes it entirely (next click there starts
-- fresh at tier 1). Clicking empty space adds a new tier-1 location.
-- Points of Interest have no tiers: clicking an existing one removes it outright.
-- When alwaysAdd is true (e.g. "Mark here"), always insert a fresh tier-1
-- location and never merge into or upgrade a nearby one.
-- mapInfo: the zoom level's map info the click was made at (from dawnsdrop.mapClick);
-- only needed when alwaysAdd is false.
local function AddOrUpgradeLocation(task, itemType, clickedSextant, alwaysAdd, mapInfo)
	local path = GetDataFilePath(task, itemType)
	local locations = LoadLocations(task, itemType)
	local closestIndex = nil
	if not alwaysAdd and mapInfo ~= nil then
		closestIndex = FindClosestLocationIndex(locations, clickedSextant, mapInfo)
	end
	if closestIndex ~= nil then
		local entry = locations[closestIndex]
		if task == POI_TASK or entry.group >= 3 then
			-- Points of Interest have no tier steps: clicking an existing one removes it.
			table.remove(locations, closestIndex)
			helpers.DevLog("Removed dawnsdrop location at " .. path)
		else
			entry.group = entry.group + 1
			helpers.DevLog("Upgraded dawnsdrop location to group " .. entry.group .. " at " .. path)
		end
	else
		local entry = { location = clickedSextant, group = 1 }
		if task == POI_TASK then
			entry.side = DawnsPoiSide
			entry.locationName = GetTrimmedInputText(poiLocationNameInput)
			local _, regionName = regionmap.GetRegionForSextant(clickedSextant)
			if regionName ~= nil and regionName ~= "?" then
				entry.regionName = regionName
			end
		end
		table.insert(locations, entry)
		helpers.DevLog("Added dawnsdrop location to " .. path
			.. (entry.side ~= nil and (" [" .. entry.side .. "]") or "")
			.. (entry.locationName ~= nil and (" '" .. entry.locationName .. "'") or ""))
	end
	api.File:Write(path, locations)
	RenderTypeLocations(task, itemType)
end

local function OnMapClicked(sextant, mapInfo)
	if sextant == nil or dawnsdropWindow == nil then
		return
	end
	if DawnsMapMode ~= "Add" then
		return
	end
	local task = helpers.getComboBoxValue(dawnsdropWindow.taskCombo)
	local itemType = helpers.getComboBoxValue(dawnsdropWindow.typeCombo)
	if task == TAMING_TASK then
		return -- Taming has no dev controls; Add mode may still be set from another task
	end
	if task == nil or itemType == nil then
		helpers.DevLog("Cannot modify dawnsdrop location, task or type is not selected")
		return
	end
	AddOrUpgradeLocation(task, itemType, sextant, false, mapInfo)
end

local function CreateUI(parent, width, height)
	local uiScale = settingsModule.Get("uiDrawScale")
	local windowWidth = width
	local windowHeight = 50 * uiScale
	local rowY = 10 * uiScale
	local sideMargin = 10 * uiScale
	local arrowWidth = 20 * uiScale
	local comboHeight = 29 * uiScale
	local comboWidth = (windowWidth - (sideMargin * 2) - arrowWidth) / 2

	local window = helpers.CreateWidgetGroup()
	window.Background = parent:CreateImageDrawable("dawnsdropBackground", "background")
	window.Background:SetExtent(windowWidth, windowHeight)
	window.Background:AddAnchor("TOPLEFT", parent, "TOPLEFT", 0, height)
	window.Background:SetTexture(api.baseDir .. "/WorldSatNav/images/mainuibackground3.png")
	window.Background:SetColor(1, 1, 1, 0.9)

	local taskNames = GetTaskNames()
	window.taskCombo = helpers.CreateComboBox(parent, taskNames, sideMargin, rowY, comboWidth, comboHeight, false, FONT_COLOR.BLACK, taskNames[1], nil, "dawnsdropTaskCombo")
	local originalTaskSelect = window.taskCombo.Select
	function window.taskCombo:Select(index)
		originalTaskSelect(self, index)
		OnTaskSelected(helpers.getComboBoxValue(self))
	end

	local arrowX = sideMargin + comboWidth
	window.typeArrow = helpers.createLabel("dawnsdropTypeArrow", parent, TYPE_LABEL, 0, 0, 14, false, FONT_COLOR.BLACK)

	local typeComboX = arrowX + arrowWidth
	window.typeCombo = helpers.CreateComboBox(parent, {}, typeComboX, rowY, comboWidth, comboHeight, false, FONT_COLOR.BLACK, nil, nil, "dawnsdropTypeCombo")
	window:SetShown(window.taskCombo, true)
	window:SetShown(window.typeCombo, false) -- until it has items

	-- Two boxes side by side in a bar under the window, or stacked in the side panel
	-- when the main window's layout has one.
	function window.PlaceForLayout()
		local slot = parent.panelSlot
		local inPanel = type(slot) == "table"
		window.taskCombo:RemoveAllAnchors()
		window.typeCombo:RemoveAllAnchors()
		window.typeArrow:RemoveAllAnchors()
		window.typeArrow:AddAnchor("TOPLEFT", parent, arrowX, height + rowY + (comboHeight / 4))
		if inPanel then
			local slotX, slotY, slotWidth = slot.x * uiScale, slot.y * uiScale, slot.width * uiScale
			window.taskCombo:SetExtent(slotWidth, comboHeight)
			window.taskCombo:AddAnchor("TOPLEFT", parent, slotX, slotY)
			window.typeCombo:SetExtent(slotWidth, comboHeight)
			window.typeCombo:AddAnchor("TOPLEFT", parent, slotX, slotY + comboHeight + (rowY / 2))
		else
			window.taskCombo:SetExtent(comboWidth, comboHeight)
			window.taskCombo:AddAnchor("TOPLEFT", parent, sideMargin, height + rowY)
			window.typeCombo:SetExtent(comboWidth, comboHeight)
			window.typeCombo:AddAnchor("TOPLEFT", parent, typeComboX, height + rowY)
		end
		window:SetShown(window.Background, not inPanel)
		window:SetShown(window.typeArrow, not inPanel)
	end
	window.PlaceForLayout()
	local originalTypeSelect = window.typeCombo.Select
	function window.typeCombo:Select(index)
		originalTypeSelect(self, index)
		OnTypeSelected(helpers.getComboBoxValue(self))
	end

	return window
end

local function CreateDevModeButtons(mapUI)
	local uiScale = settingsModule.Get("uiDrawScale")
	local margin = 5
	local spacing = 115
	local y = -30
	local markHereX = margin + (#DEV_MODE_BUTTON_LABELS * spacing)
	local rowWidth = markHereX + 65

	devModeButtonsBackground = mapUI:CreateImageDrawable("dawnsdropDevModeBackground", "background")
	devModeButtonsBackground:SetExtent(rowWidth * uiScale, 26 * uiScale)
	devModeButtonsBackground:AddAnchor("TOPLEFT", mapUI, "TOPLEFT", (margin - 5) * uiScale, (y - 3) * uiScale)
	devModeButtonsBackground:SetTexture(api.baseDir .. "/WorldSatNav/images/mainuibackground3.png")
	devModeButtonsBackground:SetColor(1, 1, 1, 0.9)
	devModeButtonsBackground:Show(false)

	for index, label in ipairs(DEV_MODE_BUTTON_LABELS) do
		local id = DEV_MODE_BUTTON_IDS[index]
		local x = margin + ((index - 1) * spacing)
		helpers.CreateSkinnedCheckbox(id, mapUI, label, x, y, label == DawnsMapMode, function()
			SetDawnsMapMode(label)
			if dawnsdropWindow ~= nil then
				local task = helpers.getComboBoxValue(dawnsdropWindow.taskCombo)
				local itemType = helpers.getComboBoxValue(dawnsdropWindow.typeCombo)
				if task ~= nil and itemType ~= nil then
					RenderTypeLocations(task, itemType)
				end
			end
		end, nil, nil, "DawnsMapMode", nil, true)
		helpers.ToggleCheckboxVisable(id, false)
	end

	-- createButton doesn't scale its offsets internally (unlike CreateSkinnedCheckbox), so pre-scale here to line up with the row above.
	markHereButton = helpers.createButton("dawnsMarkHereButton", mapUI, "Mark here", markHereX * uiScale, y * uiScale)
	markHereButton:Raise()
	markHereButton:SetHandler("OnClick", function()
		local task = dawnsdropWindow ~= nil and helpers.getComboBoxValue(dawnsdropWindow.taskCombo) or nil
		local itemType = dawnsdropWindow ~= nil and helpers.getComboBoxValue(dawnsdropWindow.typeCombo) or nil
		if task == nil or itemType == nil then
			helpers.DevLog("Cannot mark location, task or type is not selected")
			return
		end
		local playerSextant = coordinates.NormalizeSextant(api.Map:GetPlayerSextants())
		if playerSextant == nil then
			helpers.DevLog("Cannot mark location, player position unavailable")
			return
		end
		AddOrUpgradeLocation(task, itemType, playerSextant, true)
	end)
	markHereButton:Show(false)

	-- Second dev row: side tag + location-name box for Points of Interest markers.
	-- Only shown when DEV_MODE is on and that task is selected (see ShowPoiSideButtons).
	local poiRowY = y - 28
	local poiNameX = margin + (#POI_SIDE_BUTTON_LABELS * spacing)
	local poiNameWidth = 200
	local poiRowWidth = poiNameX + poiNameWidth + 10

	poiSideButtonsBackground = mapUI:CreateImageDrawable("dawnsdropPoiSideBackground", "background")
	poiSideButtonsBackground:SetExtent(poiRowWidth * uiScale, 26 * uiScale)
	poiSideButtonsBackground:AddAnchor("TOPLEFT", mapUI, "TOPLEFT", (margin - 5) * uiScale, (poiRowY - 3) * uiScale)
	poiSideButtonsBackground:SetTexture(api.baseDir .. "/WorldSatNav/images/mainuibackground3.png")
	poiSideButtonsBackground:SetColor(1, 1, 1, 0.9)
	poiSideButtonsBackground:Show(false)

	for index, label in ipairs(POI_SIDE_BUTTON_LABELS) do
		local id = POI_SIDE_BUTTON_IDS[index]
		local value = POI_SIDE_VALUES[index]
		local x = margin + ((index - 1) * spacing)
		helpers.CreateSkinnedCheckbox(id, mapUI, label, x, poiRowY, value == DawnsPoiSide, function()
			SetDawnsPoiSide(value)
		end, nil, nil, "DawnsPoiSide", nil, true)
		helpers.ToggleCheckboxVisable(id, false)
	end

	poiLocationNameInput = helpers.createTextInput("dawnsPoiLocationNameInput", mapUI, poiNameX, poiRowY,
		poiNameWidth, 22, "Location name", 60, nil, nil, false, FONT_COLOR.BLACK)
	if poiLocationNameInput ~= nil then
		poiLocationNameInput:Show(false)
	end
end

local function IsPoiTaskSelected()
	if dawnsdropWindow == nil or dawnsdropWindow.taskCombo == nil then
		return false
	end
	return helpers.getComboBoxValue(dawnsdropWindow.taskCombo) == POI_TASK
end

local function IsTamingTaskSelected()
	if dawnsdropWindow == nil or dawnsdropWindow.taskCombo == nil then
		return false
	end
	return helpers.getComboBoxValue(dawnsdropWindow.taskCombo) == TAMING_TASK
end

local function ShowPoiSideButtons(visible)
	if visible and (constants.DEV_MODE ~= true or not IsPoiTaskSelected()) then
		visible = false
	end
	for _, id in ipairs(POI_SIDE_BUTTON_IDS) do
		helpers.ToggleCheckboxVisable(id, visible)
	end
	if poiSideButtonsBackground ~= nil then
		poiSideButtonsBackground:Show(visible)
	end
	if poiLocationNameInput ~= nil then
		poiLocationNameInput:Show(visible)
	end
end

-- Assigns the forward-declared upvalue so callers defined earlier (OnTaskSelected)
-- can reach it. Taming is read-only, so the whole dev UI stays hidden for it.
ShowDevModeButtons = function(visible)
	if visible and (constants.DEV_MODE ~= true or IsTamingTaskSelected()) then
		visible = false
	end
	for _, id in ipairs(DEV_MODE_BUTTON_IDS) do
		helpers.ToggleCheckboxVisable(id, visible)
	end
	if devModeButtonsBackground ~= nil then
		devModeButtonsBackground:Show(visible)
	end
	if markHereButton ~= nil then
		markHereButton:Show(visible)
		markHereButton:Enable(visible)
	end
	ShowPoiSideButtons(visible)
end

local function MainUIReady(MainUI)
	if MainUI == nil then
		helpers.DevLog("MainUIReady event triggered but MainUI is nil")
		return
	end
	local width = MainUI.contentWidth or MainUI:GetWidth()
	local height = MainUI:GetHeight()
	dawnsdropWindow = CreateUI(MainUI, width, height)
	CreateDevModeButtons(MainUI)
end

-- Wipe guided-tracking progress. Fired when the map mode changes away from
-- dawnsdrop, so the next entry starts the "Next point" run fresh. Opening/closing
-- the map while still in dawnsdrop mode must NOT reset it.
local function ResetGuidedState()
	guidedActiveType = nil
	guidedActiveItemType = nil
	guidedLocations = {}
	visitedGuided = {}
	lastGuidedSextant = nil
	lastGuidedLabel = nil
end

local function OnRenderModeChanged(mode)
	if mode ~= "dawns" then
		ResetGuidedState()
	end
end

function dawnsdrop.RequestDawnsDropForRender()
	if dawnsdropWindow == nil then
		helpers.DevLog("Dawnsdrop window not initialized yet")
		return
	end
	local taskNames = GetTaskNames()
	local savedTask = settingsModule.Get("DawnsLastTask")
	if savedTask == nil or savedTask == "" or dawnsdropTypes[savedTask] == nil then
		savedTask = taskNames[1]
	end
	-- Cache the saved type before selecting the task: selecting a task
	-- repopulates and auto-selects the type combo, which overwrites
	-- DawnsLastType with that default before we get a chance to restore it.
	local savedType = settingsModule.Get("DawnsLastType")
	if dawnsdropWindow.taskCombo ~= nil and savedTask ~= nil then
		helpers.SelectComboBoxByText(dawnsdropWindow.taskCombo, savedTask, taskNames[1])
	end
	if dawnsdropWindow.typeCombo ~= nil and savedType ~= nil and savedType ~= "" then
		helpers.SelectComboBoxByText(dawnsdropWindow.typeCombo, savedType)
	end
	dawnsdropWindow:Show(true)
	SetDawnsMapMode("Select")
	helpers.SetCheckboxState("dawnsSelectModeButton", true)
	helpers.SetCheckboxState("dawnsAddModeButton", false)
	helpers.SetCheckboxState("dawnsIgnoreModeButton", false)
	for index, id in ipairs(POI_SIDE_BUTTON_IDS) do
		helpers.SetCheckboxState(id, POI_SIDE_VALUES[index] == DawnsPoiSide)
	end
	ShowDevModeButtons(true)
end

function dawnsdrop.HideUI()
	ShowDevModeButtons(false)
	if dawnsdropWindow == nil then
		return
	end
	dawnsdropWindow:Show(false)
end

-- Ships-style selection for a guided type. Highlights the picked marker and hands
-- the sextant to the tracker as a "Dawns" target, which gives it the Next button.
function dawnsdrop.SelectGuidedBySextant(sextant, showMapMarker, label)
	if sextant == nil then
		helpers.DevLog("Cannot select guided dawnsdrop location: sextant is nil")
		return
	end
	lastGuidedSextant = sextant
	if type(label) == "string" and label ~= "" then
		lastGuidedLabel = label
	end
	eventbus.TriggerEvent(eventtopics.topics.icons.ChangeIcon, sextant, GUIDED_HIGHLIGHT_TEXTURE, "DawnsGuided")
	eventbus.TriggerEvent(eventtopics.topics.tracking.custom, sextant, "Dawns", showMapMarker or false, lastGuidedLabel or "Location")
end

-- "Next nearest" button handler: mark the current location visited (and hide its
-- marker), then guide to the closest remaining unvisited one.
function dawnsdrop.GetNextGuided()
	if lastGuidedSextant == nil then
		api.Log:Info("WorldSatNav: No guided location selected")
		return
	end
	markGuidedVisited(helpers.SextantKey(lastGuidedSextant))
	eventbus.TriggerEvent(eventtopics.topics.icons.clearIcon, lastGuidedSextant, "DawnsGuided")

	local playerSextant = api.Map:GetPlayerSextants()
	local best, bestDistSq = nil, nil
	for _, loc in ipairs(guidedLocations) do
		if not isGuidedVisited(loc.key) then
			local distSq = helpers.distSqToPlayer(loc.sextant, playerSextant)
			if bestDistSq == nil or distSq < bestDistSq then
				bestDistSq, best = distSq, loc
			end
		end
	end
	if best == nil then
		api.Log:Info("WorldSatNav: No more " .. tostring(lastGuidedLabel or "guided") .. " locations to track")
		eventbus.TriggerEvent(eventtopics.topics.tracking.stop)
		return
	end
	dawnsdrop.SelectGuidedBySextant(best.sextant, false, lastGuidedLabel)
end

local function OnDevModeChanged(devModeEnabled)
	if dawnsdropWindow == nil or not dawnsdropWindow:IsVisible() then
		return
	end
	-- Add/remove the DEV_MODE-only Taming ALL_TYPES entry, keeping the current
	-- type selected when it still exists.
	if IsTamingTaskSelected() then
		local currentType = helpers.getComboBoxValue(dawnsdropWindow.typeCombo)
		PopulateTypeComboBox(TAMING_TASK)
		if currentType ~= nil and currentType ~= ALL_TYPES then
			helpers.SelectComboBoxByText(dawnsdropWindow.typeCombo, currentType)
		end
	end
	ShowDevModeButtons(devModeEnabled == true)
end

-- Timed guided visits (numeric GUIDED_TYPES) already expire silently inside
-- isGuidedVisited; this periodic sweep forgets the lapsed ones and re-renders so
-- their markers reappear without waiting for another render trigger. Cheap: the
-- loop only runs over the current type's visited keys, and re-renders only when
-- something actually expired.
dawnsdrop.onUpdate = helpers.throttle(constants.timing.dawnsGuidedRefresh, function()
	if helpers.GetCurrentTimestampText() == nil then
		return
	end
	local expired = false
	for key, state in pairs(visitedGuided) do
		local secondsLeft = state ~= true and helpers.SecondsUntil(state)
		if secondsLeft and secondsLeft <= 0 then
			visitedGuided[key] = nil
			expired = true
		end
	end
	if expired then
		RerenderCurrentSelection()
	end
end)

function dawnsdrop.OnLoad()
	eventbus.WatchEvent(eventtopics.topics.UI.MainUILoaded, MainUIReady, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.dev.modeChanged, OnDevModeChanged, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.render.modeChanged, dawnsdrop.HideUI, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.render.modeChanged, OnRenderModeChanged, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.UI.close, dawnsdrop.HideUI, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.render.config, dawnsdrop.HideUI, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.render.dawnsdrop, dawnsdrop.RequestDawnsDropForRender, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.UI.layoutApplied, function()
		if dawnsdropWindow ~= nil then
			dawnsdropWindow.PlaceForLayout()
		end
	end, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.dawnsdrop.mapClick, OnMapClicked, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.dawnsdrop.refresh, RerenderCurrentSelection, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.dawnsdrop.selectBySextant, dawnsdrop.SelectGuidedBySextant, "dawnsdrop")
	eventbus.WatchEvent(eventtopics.topics.tracking.nextGuided, dawnsdrop.GetNextGuided, "dawnsdrop")
end

function dawnsdrop.OnUnload()
	-- Made of children of the map window, which maprendering.OnUnload has freed.
	dawnsdropWindow = nil
end

return dawnsdrop

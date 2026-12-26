local helpers = require("WorldSatNav/helpers")
local settingsModule = require("WorldSatNav/core/settings")
local eventbus = require("WorldSatNav/core/eventbus")
local eventtopics = require("WorldSatNav/core/eventtopics")
local constants = require("WorldSatNav/core/constants")

local configui = {}

local configElements = {}   -- elements always shown/hidden with the whole panel (title)
local titleDivider = nil    -- tall layout only
local tabRegistry = {}      -- tabName -> { checkboxIds = {}, labelWidgets = {}, tallWidgets = {}, wideWidgets = {} }
local configWindow = nil
local wideApplied = false    -- the elements are currently placed for the wide layout
local panelVisible = false
local currentTab = "SatNav"
local settingsTitleLabel = nil
local refreshZoneCheck = nil -- set once the Config tab's zone check label exists

local TAB_ORDER = { "SatNav", "Demos", "Events", "Config", "Equip" }
configui.TAB_NAMES = TAB_ORDER -- tab switching is driven by maprendering's mode buttons, see SelectTab/GetActiveTab
for _, tab in ipairs(TAB_ORDER) do
    tabRegistry[tab] = { checkboxIds = {}, labelWidgets = {}, tallWidgets = {}, wideWidgets = {} }
end

local function RegisterCheckbox(tab, id)
    table.insert(tabRegistry[tab].checkboxIds, id)
end

local function RegisterLabel(tab, widget)
    table.insert(tabRegistry[tab].labelWidgets, widget)
end

-- Headings and dividers of the tall layout; the wide one has its own (wideWidgets).
local function RegisterTallOnly(tab, widget)
    table.insert(tabRegistry[tab].tallWidgets, widget)
end

local function ShowTabElements(reg, visible)
    for _, id in ipairs(reg.checkboxIds) do
        helpers.ToggleCheckboxVisable(id, visible)
    end
    for _, widget in ipairs(reg.labelWidgets) do
        widget:Show(visible)
    end
    for _, widget in ipairs(reg.tallWidgets) do
        widget:Show(visible and not wideApplied)
    end
    for _, widget in ipairs(reg.wideWidgets) do
        widget:Show(visible and wideApplied)
    end
end

local function SetActiveTab(tabName)
    if tabRegistry[tabName] == nil then
        return
    end
    currentTab = tabName
    for tab, reg in pairs(tabRegistry) do
        ShowTabElements(reg, tab == tabName)
    end
    if settingsTitleLabel ~= nil then
        settingsTitleLabel:SetText("Settings / "..tabName)
    end
end

-- Public API used by maprendering to drive tab switching from the repurposed mode buttons.
function configui.SelectTab(tabName)
    SetActiveTab(tabName)
end

function configui.GetActiveTab()
    return currentTab
end

local function ToggleUIVisibleState(newState)
    panelVisible = newState
    if titleDivider ~= nil then
        titleDivider:Show(newState and not wideApplied)
    end
    for _, element in pairs(configElements) do
        if element and element:IsVisible() ~= newState then
            element:Show(newState)
        end
    end
    if newState == true then
        SetActiveTab(currentTab)
    else
        for _, reg in pairs(tabRegistry) do
            ShowTabElements(reg, false)
        end
    end
end

function configui.ShowConfigUI()
    ToggleUIVisibleState(true)
    if refreshZoneCheck ~= nil then
        refreshZoneCheck()
    end
end
function configui.HideConfigUI()
    ToggleUIVisibleState(false)
end

-- Checkboxes worded positively ("Alert for X") over settings stored as opt-outs
-- ("DisableAlertX"). The saved key keeps its old meaning so existing settings files
-- still work; the checkbox shows and writes the opposite.
local INVERTED_CHECKBOXES = {
    eventsAlertWarehouseRaid = true,
    eventsAlertCrate = true,
    eventsAlertGhostship = true,
    eventsAlertLeviathan = true,
    eventsAlertPerdita = true,
    eventsAlertSunfish = true,
    targetIconShowMaps = true,
    targetIconShowShips = true,
    targetIconShowEvents = true,
    targetIconShowDemos = true,
    targetIconShowDawns = true,
    targetIconShowTimers = true,
}

-- Checked state for a checkbox over a stored setting.
local function CheckedFor(checkboxId, settingName)
    local stored = settingsModule.Is(settingName, true)
    if INVERTED_CHECKBOXES[checkboxId] then
        return not stored
    end
    return stored
end

local function CheckBoxUpdate(checkState, checkboxId)
    local SettingName = nil
    if checkboxId == "demosShowNextHour" then SettingName = "DrawDemosInNextHour"
    elseif checkboxId == "demosEnableAddUI" then SettingName = "showDemoCreatePlus"
    elseif checkboxId == "demosEnableAlerts" then SettingName = "EnableAlertDemo"
    elseif checkboxId == "demosSortByTime" then SettingName = "SortDemosByTime"
    elseif checkboxId == "locationOutput" then SettingName = "EnableLocationOutput"
    elseif checkboxId == "locationGuideRegion" then SettingName = "UseTeleportHint"
    elseif checkboxId == "locationOpenRealMap" then SettingName = "OpenRealMap"
    elseif checkboxId == "locationEnableShowOnTracking" then SettingName = "EnableShowOnTracking"
    elseif checkboxId == "locationShowTargetInfoInChat" then SettingName = "ShowTargetInfoInChat"
    elseif checkboxId == "locationAutoGotoNextMap" then SettingName = "AutoGotoNextMap"
    elseif checkboxId == "teleportHintFiltered" then SettingName = "TeleportHintFiltered"
    elseif checkboxId == "eventsTrack" then SettingName = "EnableWorldEvents"
    elseif checkboxId == "eventsAlert" then SettingName = "EnableEventAlerts"
    elseif checkboxId == "equipSwapWaterTitle" then SettingName = "SwapToWaterTitle"
    elseif checkboxId == "equipSwapWaterEquipment" then SettingName = "SwapToWaterEquipment"
    elseif checkboxId == "mapsAlwaysShowRegions" then SettingName = "AlwaysShowRegions"
    elseif checkboxId == "mapsColorIconByGrade" then SettingName = "ColorMapIconByGrade"
    elseif checkboxId == "mapsCenterOnPlayerOnModeChange" then SettingName = "CenterOnPlayerOnModeChange"
    elseif checkboxId == "mapsWideLayout" then SettingName = "WideLayout"
    elseif checkboxId == "mapStyleControls" then SettingName = "MapStyleControls"
    elseif checkboxId == "eventsAlertWarehouseRaid" then SettingName = "DisableAlertWarehouseRaid"
    elseif checkboxId == "eventsAlertCrate" then SettingName = "DisableAlertCrate"
    elseif checkboxId == "eventsAlertGhostship" then SettingName = "DisableAlertGhostship"
    elseif checkboxId == "eventsAlertLeviathan" then SettingName = "DisableAlertLeviathan"
    elseif checkboxId == "eventsAlertPerdita" then SettingName = "DisableAlertPerdita"
    elseif checkboxId == "eventsAlertSunfish" then SettingName = "DisableAlertSunfish"
    elseif checkboxId == "targetIconShowMaps" then SettingName = "HideTargetIconMaps"
    elseif checkboxId == "targetIconShowShips" then SettingName = "HideTargetIconShips"
    elseif checkboxId == "targetIconShowEvents" then SettingName = "HideTargetIconEvents"
    elseif checkboxId == "targetIconShowDemos" then SettingName = "HideTargetIconDemos"
    elseif checkboxId == "targetIconShowDawns" then SettingName = "HideTargetIconDawns"
    elseif checkboxId == "targetIconShowTimers" then SettingName = "HideTargetIconTimers"
    elseif checkboxId == "timersShowDone" then SettingName = "ShowDoneTimers"
    elseif checkboxId == "alertSoundDemos" then SettingName = "AlertSoundDemos"
    elseif checkboxId == "alertSoundEvents" then SettingName = "AlertSoundEvents"
    elseif checkboxId == "alertSoundTimers" then SettingName = "AlertSoundTimers"
    end
    if SettingName ~= nil then
        if INVERTED_CHECKBOXES[checkboxId] then
            checkState = not checkState
        end
        settingsModule.Update(SettingName, checkState)
        if checkboxId == "teleportHintFiltered" then
            eventbus.TriggerEvent(eventtopics.topics.dawnsdrop.refresh)
        elseif checkboxId == "mapsWideLayout" then
            eventbus.TriggerEvent(eventtopics.topics.UI.layoutChanged)
        end
    else
        helpers.DevLog("Unknown checkboxId: "..checkboxId)
    end
end

local tallCheckboxPositions = {} -- checkbox id -> { x, y }
local inputs = {}                -- id -> { widget = , x = , y = } for the text boxes and the combo box

-- Creates a checkbox and registers it against the given tab for show/hide on tab switch.
local function CreateTabCheckbox(tab, id, parent, text, x, y, checked, onClick, sizeX, sizeY, radioGroup, renderlayer, showText)
    helpers.CreateSkinnedCheckbox(id, parent, text, x, y, checked, onClick, sizeX, sizeY, radioGroup, renderlayer, showText)
    RegisterCheckbox(tab, id)
    tallCheckboxPositions[id] = { x, y }
end

-- A heading of the tall layout.
local function CreateTabLabel(tab, id, parent, text, x, y, fontSize)
    local label = helpers.createLabel(id, parent, text, x, y, fontSize)
    RegisterTallOnly(tab, label)
    return label
end

-- Thin separator line between setting groups, hidden/shown with the rest of the tab.
local function CreateTabDivider(tab, id, parent, y)
    local div = parent:CreateImageDrawable(id, "background")
    div:SetExtent(370*settingsModule.Get("uiDrawScale"), 1*settingsModule.Get("uiDrawScale"))
    div:AddAnchor("TOPLEFT", parent, "TOPLEFT", 40*settingsModule.Get("uiDrawScale"), y*settingsModule.Get("uiDrawScale"))
    div:SetTexture("bg_quest")
    div:SetColor(1,1,1,0.15)
    div:Show(true)
    if div.Lower then
        div:Lower()
    end
    RegisterTallOnly(tab, div)
    return div
end

-- Text box bound to a string setting, shown/hidden with the given tab.
local function CreateTabTextInput(tab, id, parent, x, y, width, labelText, setting)
    local input = helpers.createTextInput(id, parent, x, y, width, 29, nil, 60, labelText, function(text)
        settingsModule.Update(setting, text)
    end, false, FONT_COLOR.BLACK)
    input:SetText(settingsModule.Get(setting) or "")
    RegisterLabel(tab, input)
    if input.label ~= nil then
        RegisterLabel(tab, input.label)
    end
    inputs[id] = { widget = input, x = x, y = y }
    return input
end

-- ---------------------------------------------------------------------------
-- Wide layout: each tab is two columns of titled sections. A section row is a list
-- of checkbox ids sharing the row, or { input = id } / { label = id }.
-- ---------------------------------------------------------------------------
local WIDE_COLUMN_X = { 40, 410 }
local WIDE_COLUMN_WIDTH = 330
local WIDE_TOP = 50
local WIDE_TITLE_HEIGHT = 32
local WIDE_ROW_HEIGHT = 25
local WIDE_SECTION_GAP = 18

local WIDE_TABS = {
    SatNav = {
        {
            { title = "Next button picks the nearest map", rows = {
                { "nextMapModeRegionOnly", "nextMapModeAnywhere", "nextMapModeRegionThenAnywhere" } } },
            { title = "Tracking display", rows = {
                { "trackingModeGuide", "trackingModeCompass", "radarEnabled" } } },
            { title = "Show target ring on", rows = {
                { "targetIconShowMaps", "targetIconShowTimers", "targetIconShowShips" },
                { "targetIconShowEvents", "targetIconShowDemos", "targetIconShowDawns" } } },
        },
        {
            { title = "Tracking", rows = {
                { "locationOpenRealMap" }, { "locationEnableShowOnTracking" }, { "locationShowTargetInfoInChat" },
                { "locationAutoGotoNextMap" }, { "locationGuideRegion" }, { "teleportHintFiltered" } } },
            { title = "Map icons and labels", rows = {
                { "mapsAlwaysShowRegions" }, { "mapsColorIconByGrade" }, { "timersShowDone" } } },
        },
    },
    Demos = {
        { { title = "On the map", rows = { { "demosShowNextHour" }, { "demosEnableAddUI" } } } },
        { { title = "List and alerts", rows = { { "demosSortByTime" }, { "demosEnableAlerts" } } } },
    },
    Events = {
        {
            { title = "World events", rows = { { "eventsTrack" }, { "eventsAlert" } } },
            { title = "Keep events for (minutes)", rows = { { "eventsKeep5", "eventsKeep10", "eventsKeep15" } } },
            { title = "Alert sounds", rows = { { "alertSoundDemos", "alertSoundEvents", "alertSoundTimers" } } },
        },
        {
            { title = "Show alerts for", rows = {
                { "eventsAlertWarehouseRaid" }, { "eventsAlertGhostship" }, { "eventsAlertCrate" },
                { "eventsAlertLeviathan" }, { "eventsAlertPerdita" }, { "eventsAlertSunfish" } } },
        },
    },
    Config = {
        {
            { title = "Window and map", rows = { { "mapsWideLayout" }, { "mapStyleControls" }, { "mapsCenterOnPlayerOnModeChange" } } },
            { title = "Other tools", rows = { { "locationOutput" } } },
        },
        {
            { title = "Clock", rows = { { input = "timeZone" }, { label = "zoneCheckTitle" }, { label = "zoneCheck" } } },
        },
    },
    Equip = {
        {
            { title = "When entering or leaving water", rows = { { "equipSwapWaterTitle" }, { "equipSwapWaterEquipment" } } },
        },
        {
            { title = "Equipment to swap (item names)", rows = { { input = "equipmentSwimInput" }, { input = "equipmentNormalInput" } } },
        },
    },
}
configui.WIDE_TABS = WIDE_TABS
local WIDE_INPUT_HEIGHT = 62 -- a text above a box

local zoneLabels = {} -- key -> { widget = , x = , y = }, the two clock check lines
local wideHeadingsCreated = false

local function MoveTo(widget, x, y)
    local uiScale = settingsModule.Get("uiDrawScale")
    widget:RemoveAllAnchors()
    widget:AddAnchor("TOPLEFT", configWindow, x * uiScale, y * uiScale)
end

local function MoveInput(id, x, y)
    local entry = inputs[id]
    if entry == nil then
        return
    end
    if entry.widget.label ~= nil then
        MoveTo(entry.widget.label, x, y)
    end
    if not entry.followsLabel then
        MoveTo(entry.widget, x, y + 20) -- createTextInput puts the box 20 under its label
    end
end

local function CreateWideHeading(tab, title, x, y)
    local uiScale = settingsModule.Get("uiDrawScale")
    local count = #tabRegistry[tab].wideWidgets
    local label = helpers.createLabel("settingsWide" .. tab .. count, configWindow, title, x, y, 17, false, nil, WIDE_COLUMN_WIDTH * uiScale)
    local line = configWindow:CreateImageDrawable("settingsWideLine" .. tab .. count, "background")
    line:SetExtent(WIDE_COLUMN_WIDTH * uiScale, 1 * uiScale)
    line:AddAnchor("TOPLEFT", configWindow, "TOPLEFT", x * uiScale, (y + 25) * uiScale)
    line:SetTexture("bg_quest")
    line:SetColor(0.35, 0.22, 0.08, 0.35)
    table.insert(tabRegistry[tab].wideWidgets, label)
    table.insert(tabRegistry[tab].wideWidgets, line)
end

local function PlaceWide()
    for tab, columns in pairs(WIDE_TABS) do
        for columnIndex, sections in ipairs(columns) do
            local x, y = WIDE_COLUMN_X[columnIndex], WIDE_TOP
            for _, section in ipairs(sections) do
                if not wideHeadingsCreated then
                    CreateWideHeading(tab, section.title, x, y)
                end
                y = y + WIDE_TITLE_HEIGHT
                for _, row in ipairs(section.rows) do
                    if row.input ~= nil then
                        MoveInput(row.input, x, y)
                        y = y + WIDE_INPUT_HEIGHT
                    elseif row.label ~= nil then
                        MoveTo(zoneLabels[row.label].widget, x, y)
                        y = y + 20
                    else
                        local cellWidth = WIDE_COLUMN_WIDTH / #row
                        for index, id in ipairs(row) do
                            helpers.PlaceStyledCheckbox(id, configWindow, x + (cellWidth * (index - 1)), y, true)
                        end
                        y = y + WIDE_ROW_HEIGHT
                    end
                end
                y = y + WIDE_SECTION_GAP
            end
        end
    end
    wideHeadingsCreated = true
    -- Centered in the title bar, where the map shows its own title.
    local uiScale = settingsModule.Get("uiDrawScale")
    MoveTo(settingsTitleLabel, 248, 5)
    settingsTitleLabel:SetExtent(280 * uiScale, 30)
    settingsTitleLabel.style:SetAlign(ALIGN.CENTER)
    settingsTitleLabel.style:SetFontSize(22)
end

-- Back to the positions everything was created with.
local function PlaceTall()
    for id, position in pairs(tallCheckboxPositions) do
        helpers.PlaceStyledCheckbox(id, configWindow, position[1], position[2], false)
    end
    for id, entry in pairs(inputs) do
        MoveInput(id, entry.x, entry.y)
    end
    for _, entry in pairs(zoneLabels) do
        MoveTo(entry.widget, entry.x, entry.y)
    end
    MoveTo(settingsTitleLabel, 25, 10)
    settingsTitleLabel:SetExtent(350, 30)
    settingsTitleLabel.style:SetAlign(ALIGN.LEFT)
    settingsTitleLabel.style:SetFontSize(25)
end

-- Re-flows the settings page for the main window's current layout.
function configui.ApplyLayout()
    if configWindow == nil then
        return
    end
    local wide = configWindow.isWide == true
    if wide == wideApplied then
        return
    end
    wideApplied = wide
    if wide then
        PlaceWide()
    else
        PlaceTall()
    end
    ToggleUIVisibleState(panelVisible)
end

function configui.CreateConfigUI(MapUIWindow)
    if MapUIWindow == nil then
        helpers.DevLog("MapUIWindow is nil, cannot create config UI")
        return
    end
    configWindow = MapUIWindow
    local settingsText = helpers.createLabel("settingsLabel", MapUIWindow, "Settings / "..currentTab, 25, 10, 25, false, nil, 350)
    table.insert(configElements, settingsText)
    settingsTitleLabel = settingsText
    -- The label covers the title bar of the settings page, so let it move the window too.
    settingsText.parent = MapUIWindow
    helpers.makeWindowDraggable(settingsText, nil, nil, true, true, "MainWindowX", "MainWindowY", nil, nil, function()
        return settingsModule.Get("MapStyleControls") == true
    end)

    local titleDiv = MapUIWindow:CreateImageDrawable("settingPanelDiv", "background")
    titleDiv:SetExtent(400*settingsModule.Get("uiDrawScale"),3*settingsModule.Get("uiDrawScale"))
    titleDiv:AddAnchor("TOPLEFT", MapUIWindow, "TOPLEFT", 25*settingsModule.Get("uiDrawScale"), 40*settingsModule.Get("uiDrawScale"))
    titleDiv:SetTexture("bg_quest")
    titleDiv:SetColor(0,0,0,0.5)
    titleDiv:Show(true)
    if titleDiv.Lower then
        titleDiv:Lower()
    end
    titleDivider = titleDiv

    local col1, col2 = 40, 290

    -- Maps tab (maps + tracking settings)
    CreateTabLabel("SatNav", "nextMapModeLabel", MapUIWindow, "Next button picks the nearest map:", 40, 65, 12)
    CreateTabCheckbox("SatNav", "nextMapModeRegionOnly", MapUIWindow, "In my region", 40, 89, settingsModule.Is("NextMapMode", 1),
        function(checked) if checked == true then settingsModule.Update("NextMapMode", 1) end end, nil, nil, "nextMapMode", nil, true)
    CreateTabCheckbox("SatNav", "nextMapModeAnywhere", MapUIWindow, "Anywhere", 210, 89, settingsModule.Is("NextMapMode", 2),
        function(checked) if checked == true then settingsModule.Update("NextMapMode", 2) end end, nil, nil, "nextMapMode", nil, true)
    CreateTabCheckbox("SatNav", "nextMapModeRegionThenAnywhere", MapUIWindow, "Region first", 320, 89, settingsModule.Is("NextMapMode", 3),
        function(checked) if checked == true then settingsModule.Update("NextMapMode", 3) end end, nil, nil, "nextMapMode", nil, true)

    CreateTabLabel("SatNav", "trackingModeLabel", MapUIWindow, "Display type:", 40, 119, 12)
    CreateTabCheckbox("SatNav", "trackingModeGuide", MapUIWindow, "Guide", 40, 143, settingsModule.Is("RadarEnabled", false) and settingsModule.Is("trackingMode","Guide"),
        function(checked)
            if checked == true then
                eventbus.TriggerEvent(eventtopics.topics.radar.setEnabled, false)
                settingsModule.Update("trackingMode", "Guide")
            end
        end, nil, nil, "TrackingDisplayType", nil, true)
    CreateTabCheckbox("SatNav", "trackingModeCompass", MapUIWindow, "Compass", 150, 143, settingsModule.Is("RadarEnabled", false) and settingsModule.Is("trackingMode","Compass"),
        function(checked)
            if checked == true then
                eventbus.TriggerEvent(eventtopics.topics.radar.setEnabled, false)
                settingsModule.Update("trackingMode", "Compass")
            end
        end, nil, nil, "TrackingDisplayType", nil, true)
    CreateTabCheckbox("SatNav", "radarEnabled", MapUIWindow, "Radar", 260, 143, settingsModule.Is("RadarEnabled", true),
        function(checked)
            if checked == true then
                eventbus.TriggerEvent(eventtopics.topics.radar.setEnabled, true)
            end
        end, nil, nil, "TrackingDisplayType", nil, true)

    CreateTabDivider("SatNav", "satNavDiv1", MapUIWindow, 171)

    CreateTabCheckbox("SatNav", "mapsAlwaysShowRegions", MapUIWindow, "Keep map region label on inventory", col1, 183, settingsModule.Is("AlwaysShowRegions", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "locationAutoGotoNextMap", MapUIWindow, "Auto goto next map", col2, 183, settingsModule.Is("AutoGotoNextMap", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "locationOpenRealMap", MapUIWindow, "Open real map on tracking start", col1, 209, settingsModule.Is("OpenRealMap", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "locationEnableShowOnTracking", MapUIWindow, "Use \"Show\" button", col2, 209, settingsModule.Is("EnableShowOnTracking", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "locationGuideRegion", MapUIWindow, "Use teleport hints when tracking", col1, 235, settingsModule.Is("UseTeleportHint", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "locationShowTargetInfoInChat", MapUIWindow, "Target info in chat", col2, 235, settingsModule.Is("ShowTargetInfoInChat", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "teleportHintFiltered", MapUIWindow, "Filter teleport locations by faction", col1, 261, settingsModule.Is("TeleportHintFiltered", true), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "mapsColorIconByGrade", MapUIWindow, "Color icon for grade", col2, 261, settingsModule.Is("ColorMapIconByGrade", true), CheckBoxUpdate)

    CreateTabDivider("SatNav", "satNavDiv2", MapUIWindow, 289)

    CreateTabLabel("SatNav", "targetIconHideLabel", MapUIWindow, "Show target ring on:", 40, 301, 9)
    CreateTabCheckbox("SatNav", "targetIconShowMaps", MapUIWindow, "Maps", col1, 323, CheckedFor("targetIconShowMaps", "HideTargetIconMaps"), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "targetIconShowShips", MapUIWindow, "Ships", col2, 323, CheckedFor("targetIconShowShips", "HideTargetIconShips"), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "targetIconShowEvents", MapUIWindow, "Events", col1, 349, CheckedFor("targetIconShowEvents", "HideTargetIconEvents"), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "targetIconShowDemos", MapUIWindow, "Demos", col2, 349, CheckedFor("targetIconShowDemos", "HideTargetIconDemos"), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "targetIconShowDawns", MapUIWindow, "Dawns", col1, 375, CheckedFor("targetIconShowDawns", "HideTargetIconDawns"), CheckBoxUpdate)
    CreateTabCheckbox("SatNav", "targetIconShowTimers", MapUIWindow, "Timers", col2, 375, CheckedFor("targetIconShowTimers", "HideTargetIconTimers"), CheckBoxUpdate)

    CreateTabDivider("SatNav", "satNavDiv3", MapUIWindow, 403)

    CreateTabCheckbox("SatNav", "timersShowDone", MapUIWindow, "Show finished timers on map", col1, 415, settingsModule.Is("ShowDoneTimers", true), CheckBoxUpdate)

    -- Demos tab
    CreateTabCheckbox("Demos", "demosShowNextHour", MapUIWindow, "Show only in the next hour", col1, 65, settingsModule.Is("DrawDemosInNextHour", true), CheckBoxUpdate)
    CreateTabCheckbox("Demos", "demosEnableAddUI", MapUIWindow, "Show Add button", col2, 65, settingsModule.Is("showDemoCreatePlus", true), CheckBoxUpdate)

    CreateTabDivider("Demos", "demosDiv1", MapUIWindow, 92)

    CreateTabCheckbox("Demos", "demosSortByTime", MapUIWindow, "Sort by time remaining", col1, 104, settingsModule.Is("SortDemosByTime", true), CheckBoxUpdate)
    CreateTabCheckbox("Demos", "demosEnableAlerts", MapUIWindow, "Enable alerts for demos", col2, 104, settingsModule.Is("EnableAlertDemo", true), CheckBoxUpdate)

    -- Events tab
    CreateTabLabel("Events", "KeepEventsLabel", MapUIWindow, "Keep events for [X] mins:", 40, 65, 9)
    CreateTabCheckbox("Events", "eventsKeep5", MapUIWindow, "5", 40, 87, settingsModule.Is("WorldEventsKeptFor",5),
        function(checked) if checked == true then settingsModule.Update("WorldEventsKeptFor", 5) end end, nil, nil, "eventsKeep", nil, true)
    CreateTabCheckbox("Events", "eventsKeep10", MapUIWindow, "10", 100, 87, settingsModule.Is("WorldEventsKeptFor",10),
        function(checked) if checked == true then settingsModule.Update("WorldEventsKeptFor", 10) end end, nil, nil, "eventsKeep", nil, true)
    CreateTabCheckbox("Events", "eventsKeep15", MapUIWindow, "15", 160, 87, settingsModule.Is("WorldEventsKeptFor",15),
        function(checked) if checked == true then settingsModule.Update("WorldEventsKeptFor", 15) end end, nil, nil, "eventsKeep", nil, true)

    CreateTabDivider("Events", "eventsDiv1", MapUIWindow, 115)

    CreateTabCheckbox("Events", "eventsTrack", MapUIWindow, "Enable world events", col1, 127, settingsModule.Is("EnableWorldEvents", true), CheckBoxUpdate)
    CreateTabCheckbox("Events", "eventsAlert", MapUIWindow, "Show alerts for events", col2, 127, settingsModule.Is("EnableEventAlerts", true), CheckBoxUpdate)
    CreateTabLabel("Events", "disableAlertsLabel", MapUIWindow, "Show alerts for:", 40, 155, 9)
    CreateTabCheckbox("Events", "eventsAlertWarehouseRaid", MapUIWindow, "Warehouse opening & Raid", col1, 177, CheckedFor("eventsAlertWarehouseRaid", "DisableAlertWarehouseRaid"), CheckBoxUpdate)
    CreateTabCheckbox("Events", "eventsAlertCrate", MapUIWindow, "Crates", col2, 177, CheckedFor("eventsAlertCrate", "DisableAlertCrate"), CheckBoxUpdate)
    CreateTabCheckbox("Events", "eventsAlertGhostship", MapUIWindow, "Delphinad Ghostship", col1, 203, CheckedFor("eventsAlertGhostship", "DisableAlertGhostship"), CheckBoxUpdate)
    CreateTabCheckbox("Events", "eventsAlertLeviathan", MapUIWindow, "Leviathan", col2, 203, CheckedFor("eventsAlertLeviathan", "DisableAlertLeviathan"), CheckBoxUpdate)
    CreateTabCheckbox("Events", "eventsAlertPerdita", MapUIWindow, "Perdita", col1, 229, CheckedFor("eventsAlertPerdita", "DisableAlertPerdita"), CheckBoxUpdate)
    CreateTabCheckbox("Events", "eventsAlertSunfish", MapUIWindow, "Sunfish", col2, 229, CheckedFor("eventsAlertSunfish", "DisableAlertSunfish"), CheckBoxUpdate)

    CreateTabDivider("Events", "eventsDiv2", MapUIWindow, 257)

    CreateTabLabel("Events", "alertSoundsLabel", MapUIWindow, "Alert sounds:", 40, 269, 9)
    CreateTabCheckbox("Events", "alertSoundDemos", MapUIWindow, "Demos", 40, 291, settingsModule.Is("AlertSoundDemos", true), CheckBoxUpdate)
    CreateTabCheckbox("Events", "alertSoundEvents", MapUIWindow, "Events", 150, 291, settingsModule.Is("AlertSoundEvents", true), CheckBoxUpdate)
    CreateTabCheckbox("Events", "alertSoundTimers", MapUIWindow, "Timers", 260, 291, settingsModule.Is("AlertSoundTimers", true), CheckBoxUpdate)

    -- Config tab
    CreateTabCheckbox("Config", "locationOutput", MapUIWindow, "Output location to file", 40, 65, settingsModule.Is("EnableLocationOutput", true), CheckBoxUpdate)
    CreateTabCheckbox("Config", "mapsCenterOnPlayerOnModeChange", MapUIWindow, "Center on player on mode change", 40, 91, settingsModule.Is("CenterOnPlayerOnModeChange", true), CheckBoxUpdate)

    CreateTabCheckbox("Config", "mapsWideLayout", MapUIWindow, "Wide layout (like the game map)", 40, 117, settingsModule.Is("WideLayout", true), CheckBoxUpdate)

    CreateTabCheckbox("Config", "mapStyleControls", MapUIWindow, "Map style controls (no Shift / Ctrl)", 40, 143, settingsModule.Is("MapStyleControls", true), CheckBoxUpdate)

    CreateTabDivider("Config", "configDiv1", MapUIWindow, 170)

    local timeZoneCombo = helpers.CreateComboBox(MapUIWindow, helpers.GetTimeZoneLabels(), 40, 182, 300, 29, false, FONT_COLOR.BLACK,
        helpers.GetTimeZoneLabel(settingsModule.Get("TimeZone")), "Time zone (demo times):", "configTimeZone")
    local function OnTimeZonePicked(combo, source)
        local zoneId = helpers.GetTimeZoneId(helpers.getComboBoxValue(combo))
        helpers.DevLog("Time zone picked via " .. source .. ": " .. tostring(zoneId))
        if zoneId ~= nil then
            settingsModule.Update("TimeZone", zoneId)
        end
        if refreshZoneCheck ~= nil then
            refreshZoneCheck()
        end
    end
    -- A pick from the dropdown list arrives as SelectedProc; Select only covers calls
    -- made from code. Both are hooked, and a repeat is harmless (Update skips no-ops).
    function timeZoneCombo:SelectedProc()
        OnTimeZonePicked(self, "SelectedProc")
    end
    local originalTimeZoneSelect = timeZoneCombo.Select
    function timeZoneCombo:Select(index)
        originalTimeZoneSelect(self, index)
        OnTimeZonePicked(self, "Select")
    end
    RegisterLabel("Config", timeZoneCombo)
    -- The combo box is anchored to its label, so only the label has to be moved.
    inputs.timeZone = { widget = timeZoneCombo, x = 40, y = 182, followsLabel = true }
    if timeZoneCombo.label ~= nil then
        RegisterLabel("Config", timeZoneCombo.label)
    end

    -- Fixed sample so the player can check the picked zone against their own clock.
    local zoneCheckTitle = helpers.createLabel("configZoneCheckTitle", MapUIWindow, "In two hours it will be", 40, 242, 12)
    local zoneCheckLabel = helpers.createLabel("configZoneCheck", MapUIWindow, "", 40, 264, 12)
    RegisterLabel("Config", zoneCheckTitle)
    RegisterLabel("Config", zoneCheckLabel)
    zoneLabels.zoneCheckTitle = { widget = zoneCheckTitle, x = 40, y = 242 }
    zoneLabels.zoneCheck = { widget = zoneCheckLabel, x = 40, y = 264 }
    refreshZoneCheck = function()
        zoneCheckLabel:SetText(helpers.FormatUserDateAt(helpers.GetCurrentTimestampText(), constants.timing.zoneCheckAhead)
            or "Current time is unavailable.")
    end

    -- Equip tab (title IDs live in settings: title_id_swim / title_id_normal)
    CreateTabCheckbox("Equip", "equipSwapWaterTitle", MapUIWindow, "Swap to water title", col1, 65, settingsModule.Is("SwapToWaterTitle", true), CheckBoxUpdate)

    CreateTabDivider("Equip", "equipDiv1", MapUIWindow, 96)

    CreateTabCheckbox("Equip", "equipSwapWaterEquipment", MapUIWindow, "Swap to water equipment", col1, 108, settingsModule.Is("SwapToWaterEquipment", true), CheckBoxUpdate)
    CreateTabTextInput("Equip", "equipmentSwimInput", MapUIWindow, col1, 138, 160, "Water equipment:", "equipment_swim")
    CreateTabTextInput("Equip", "equipmentNormalInput", MapUIWindow, 205, 138, 160, "Normal equipment:", "equipment_normal")

    SetActiveTab(currentTab)
    configui.HideConfigUI()
    configui.ApplyLayout()
end


function configui.OnLoad()
    eventbus.WatchEvent(eventtopics.topics.UI.MainUILoaded, configui.CreateConfigUI, "configui")
    eventbus.WatchEvent(eventtopics.topics.UI.layoutApplied, configui.ApplyLayout, "configui")
    eventbus.WatchEvent(eventtopics.topics.render.modeChanged, configui.HideConfigUI, "configui")
    eventbus.WatchEvent(eventtopics.topics.UI.close, configui.HideConfigUI, "configui")
    eventbus.WatchEvent(eventtopics.topics.UI.open, configui.HideConfigUI, "configui")
    eventbus.WatchEvent(eventtopics.topics.render.config, configui.ShowConfigUI, "configui")
end

function configui.OnUnload()
end

return configui

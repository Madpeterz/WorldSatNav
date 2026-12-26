
local api = require("api")
local helpers = require("WorldSatNav/helpers")
local constants = require("WorldSatNav/core/constants")
local settingsModule = require("WorldSatNav/core/settings")
local eventbus = require("WorldSatNav/core/eventbus")
local eventtopics = require("WorldSatNav/core/eventtopics")
local regionmap = require("WorldSatNav/ui/regionmap")
local coordinates = require("WorldSatNav/core/coordinates")
local userdata = require("WorldSatNav/helpers/userdata")

local demos = {}
local demosData = {}
local DEMOS_FILE = "demos.dat" -- in WorldSatNav/.data/ (see helpers/userdata.lua)

local demoAddButton = nil
local demoWindow = nil
local demoControlsListMenubutton = nil
local demoImportButton = nil
local demoListAddButton = nil -- list page only; ignores showDemoCreatePlus
local TableListControlForDemos = nil
local DEMO_LIST_PAGE_SIZE = 8

-- Demo times are time text (unix seconds as a digit string) everywhere: in memory, in
-- demos.dat, and in share codes. As numbers the engine would round them to 128s steps.
local function normalizeTimestamp(value)
    return helpers.ToTimeText(value)
end

local function serializeTimestamp(value)
    return helpers.ToTimeText(value)
end

-- Expiry time text for a demo starting at `startAt` (time text), or nil.
local function expireTimeFor(startAt)
	if startAt == nil then
		return nil
	end
	return helpers.TimeTextAdd(startAt, constants.timing.demoExpireTime + 30)
end

function demos.ShowDemoWindow()
	eventbus.TriggerEvent(eventtopics.topics.UI.forcedUIMode, "demos")
end

local function demoFormElements()
	local elements = {}
	local function addElement(element)
		if element ~= nil then
			table.insert(elements, element)
		else
			helpers.DevLog("Attempted to add nil element to demo window UI elements list, skipping")
		end
	end

	addElement(demoWindow.demo.ownernameInput)
	addElement(demoWindow.demo.ownernameInput and demoWindow.demo.ownernameInput.label)
	addElement(demoWindow.demo.buildingnameInput)
	addElement(demoWindow.demo.buildingnameInput and demoWindow.demo.buildingnameInput.label)
	addElement(demoWindow.demo.dateinput)
	addElement(demoWindow.demo.dateinput and demoWindow.demo.dateinput.label)
	addElement(demoWindow.demo.timeinput)
	addElement(demoWindow.demo.timeinput and demoWindow.demo.timeinput.label)
	addElement(demoWindow.demo.utcClockLabel)
	addElement(demoWindow.demo.userClockLabel)
	addElement(demoWindow.demo.CreateButton)
	addElement(demoWindow.demo.AutoButton)
	return elements
end

local function setDemoWindowUIStatue(status)
	if demoWindow == nil then
		helpers.DevLog("Demo window not initialized yet")
		return
	end
	if demoWindow.demo == nil then
		helpers.DevLog("Demo window controls not initialized yet")
		return
	end

	for _, element in ipairs(demoFormElements()) do
		if element.Show ~= nil then
			element:Show(status)
		end
	end
end

-- Current time in UTC and on the user's clock (their picked time zone), so they can
-- check the zone before typing a demo time.
local function updateDemoClockLabels()
	if demoWindow == nil or demoWindow.demo == nil or demoWindow.demo.utcClockLabel == nil then
		return
	end
	if demoWindow.demo.userClockLabel == nil then
		return
	end
	local nowText = helpers.GetCurrentTimestampText()
	demoWindow.demo.utcClockLabel:SetText("UTC: " .. (helpers.FormatUtcClock(nowText) or "Unknown"))
	demoWindow.demo.userClockLabel:SetText("Your time: " .. (helpers.FormatUserClock(nowText) or "Unknown"))
end

function demos.DemosWindowDisplay(mode)
	if mode ~= "demos" then
		helpers.DevLog("Not showing demo window add, current mode is: " .. tostring(mode))
		return
	end
	if demoWindow == nil then
		helpers.DevLog("Demo window not initialized yet")
		return
	end
	if demoWindow.demo == nil then
		helpers.DevLog("Demo window controls not initialized yet")
		return
	end
	eventbus.TriggerEvent(eventtopics.topics.UI.EmptyUI)
	helpers.DevLog("Setting up demo add window for display")
	if demoWindow.demo.ownernameInput == nil or demoWindow.demo.dateinput == nil or demoWindow.demo.timeinput == nil then
		helpers.DevLog("Demo window inputs not created")
		return
	end
	demoWindow.demo.ownernameInput.text = ""
	if demoWindow.demo.buildingnameInput ~= nil then
		helpers.SelectComboBoxByText(demoWindow.demo.buildingnameInput, "Unknown")
	end
	demoWindow.demo.dateinput.text = helpers.getTodayDateText()
	demoWindow.demo.timeinput.text = "HH:MM"
	updateDemoClockLabels()
	helpers.DevLog("Showing demo add window UI elements")
	-- update main UI from w/e mode its in to demos add mode
	setDemoWindowUIStatue(true)
	helpers.DevLog("Finished setting up demo add window for display")
end

function demos.HideAllDemoUI()
	if demoWindow == nil then
		helpers.DevLog("Demo window not initialized yet")
		return
	end
	if demoControlsListMenubutton ~= nil and demoControlsListMenubutton:IsVisible() then
		demoControlsListMenubutton:Show(false)
		demoControlsListMenubutton:SetText("List demos")
	end
	if demoImportButton ~= nil and demoImportButton:IsVisible() then
		demoImportButton:Show(false)
	end
	if demoListAddButton ~= nil and demoListAddButton:IsVisible() then
		demoListAddButton:Show(false)
	end
	if TableListControlForDemos ~= nil then
		TableListControlForDemos.Show(false)
		
	end
	helpers.DevLog("Hiding all demo UI elements")
	setDemoWindowUIStatue(false)
end

local function SaveDemosFile()
	local demosToSave = {}
	local demoCount = 0
	for _, demo in pairs(demosData) do
		local entry = {
			location = demo.sextent,
			ownername = demo.ownername,
			buildingname = demo.buildingname,
			startat = serializeTimestamp(demo.startat),
		}
		table.insert(demosToSave, entry)
		demoCount = demoCount + 1
	end
	if #demosToSave < demoCount then
		helpers.DevLog("Warning: Number of demos to save does not match number of demos in memory. This should not happen. Not saving to file to prevent potential data loss.")
		return false
	end
	userdata.Write(DEMOS_FILE, demosToSave)
	return true
end

local function createDemoWindowControls(OnAutoButtonClickCallback, OnCreateButtonClickCallback)
	if demoWindow == nil then
		helpers.DevLog("error mapUI has not been created, and I use that for demo windows")
		return nil
	end
	demoWindow.demo = {}
	-- create button
	local createButton = helpers.createButton("CreateDemoButton", demoWindow, "Create", 50*settingsModule.Get("uiDrawScale"), 400*settingsModule.Get("uiDrawScale"))
	createButton:SetHandler("OnClick", OnCreateButtonClickCallback)
	demoWindow.demo.CreateButton = createButton
	-- auto button
	local autoButton = helpers.createButton("AutoDemoButton", demoWindow, "Auto fill", 350*settingsModule.Get("uiDrawScale"), 400*settingsModule.Get("uiDrawScale"))
	autoButton:SetHandler("OnClick", OnAutoButtonClickCallback)
	demoWindow.demo.AutoButton = autoButton
	-- inputs
	local selectedfontcolor = FONT_COLOR.BLACK
	demoWindow.demo.ownernameInput = helpers.createTextInput("ownernameInput", demoWindow, 60, 30, 306, 29, "Owner name for demo", 100, "Owner", function(text)
		demoWindow.demo.ownernameInput.text = text
	end,false,selectedfontcolor)
	demoWindow.demo.buildingnameInput = helpers.CreateComboBox(demoWindow, helpers.GetBuildingNames(), 60, 90,300, 29, false, selectedfontcolor, "Unknown","Building", "buildingnameInput")
	local todaysdate = helpers.getTodayDateText()
	demoWindow.demo.dateinput = helpers.createTextInput("dateinput", demoWindow, 60, 150, 299, 29, todaysdate, 100, "Date", function(text)
		demoWindow.demo.dateinput.text = text
	end,false,selectedfontcolor)
	demoWindow.demo.timeinput = helpers.createTextInput("timeinput", demoWindow, 60, 215, 299, 29, "HH:MM", 100, "Time", function(text)
		demoWindow.demo.timeinput.text = text
	end,false,selectedfontcolor)
	demoWindow.demo.utcClockLabel = helpers.createLabel("demoUtcClock", demoWindow, "UTC:", 60, 275, 14, false, selectedfontcolor, 300)
	demoWindow.demo.userClockLabel = helpers.createLabel("demoUserClock", demoWindow, "Your time:", 60, 300, 14, false, selectedfontcolor, 300)


end
local function CreateDemoAddUI(onClickCallback)
	local overlayWnd = api.Interface:CreateEmptyWindow("overlayDemoPlus", "UIParent")
	overlayWnd:SetExtent(35*settingsModule.Get("uiDrawScale"), 40*settingsModule.Get("uiDrawScale"))
	overlayWnd:AddAnchor("TOPLEFT", "UIParent", settingsModule.Get("OpenDemoAddButtonX"), settingsModule.Get("OpenDemoAddButtonY"))
	overlayWnd.bg = overlayWnd:CreateImageDrawable("bg", "background")
	overlayWnd.bg:SetTexture(constants.folderPath.."images/ui/demo_add.png")
	overlayWnd.bg:AddAnchor("TOPLEFT", overlayWnd, "TOPLEFT", 0, 0)
	overlayWnd.bg:SetExtent(35*settingsModule.Get("uiDrawScale"), 40*settingsModule.Get("uiDrawScale"))
	overlayWnd.bg:Show(true)
	overlayWnd:Show(false)
	overlayWnd:Lower()

	-- Drag events for overlay button
	-- Click handler
	local clickBtn = overlayWnd:CreateChildWidget("button", "clickBtn", 0, true)
	clickBtn:AddAnchor("TOPLEFT", overlayWnd, "TOPLEFT", 0, 0)
	clickBtn:AddAnchor("BOTTOMRIGHT", overlayWnd, "BOTTOMRIGHT", 0, 0)
	clickBtn:Show(true)
	clickBtn:Enable(true)
	clickBtn:SetSounds("store_drain")
	clickBtn.parent = overlayWnd

	helpers.makeWindowDraggable(clickBtn, nil, nil, true, true, "OpenDemoAddButtonX" , "OpenDemoAddButtonY", false, true)

	function clickBtn:HoverStart()
		local mouseX, mouseY = overlayWnd:GetEffectiveOffset()
		api.Interface:SetTooltipOnPos("Show demo add", overlayWnd, mouseX + overlayWnd:GetWidth(), mouseY + (overlayWnd:GetHeight()*2))
		overlayWnd.bg:SetTexture(constants.folderPath.."images/ui/demo_add_hover.png")
	end

	function clickBtn:HoverEnd()
		api.Interface:SetTooltipOnPos("", overlayWnd, 0, 0)
		overlayWnd.bg:SetTexture(constants.folderPath.."images/ui/demo_add.png")
	end
	clickBtn:SetHandler("OnEnter", clickBtn.HoverStart)
	clickBtn:SetHandler("OnLeave", clickBtn.HoverEnd)

	function clickBtn:OnClick()
		if onClickCallback then
			onClickCallback()
		end
	end
	
	clickBtn:SetHandler("OnClick", clickBtn.OnClick)

	return overlayWnd
end

local function DEMO_EXPIRE()
	local expiredDemos = {}
	for sextantKey, demo in pairs(demosData) do
		local untilExpire = demo.expiretime and helpers.SecondsUntil(demo.expiretime)
		if untilExpire ~= nil and untilExpire < 0 then
			table.insert(expiredDemos, sextantKey)
		end
	end
	if #expiredDemos == 0 then
		return
	end
	helpers.DevLog("Expiring " .. #expiredDemos .. " demos")
	-- Memory only: a bad clock reading must not wipe demos from demos.dat. Stale rows
	-- are dropped from the file by the next create/remove save.
	for _, sextantKey in pairs(expiredDemos) do
		demosData[sextantKey] = nil
	end
	-- An open list would otherwise keep showing rows (and buttons) for demos that
	-- are gone.
	if TableListControlForDemos ~= nil and TableListControlForDemos.IsVisible() then
		demos.RedrawDemosList(true)
	end
end

local function DEMO_TRIGGER_ALERT()
	local selectedKey = nil
	local selectedSecondsLeft = nil
	for sextantKey, demo in pairs(demosData) do
		if demo.alertTriggered == false and demo.startat ~= nil then
			local secondsLeft = helpers.SecondsUntil(demo.startat)
			if secondsLeft ~= nil and secondsLeft <= 300 then
				selectedKey = sextantKey
				selectedSecondsLeft = secondsLeft
				break
			end
		end
	end
	if selectedKey == nil then
		return
	end
	helpers.DevLog("Triggering alert for demo at sextant: " .. tostring(demosData[selectedKey].sextent) .. " starting at: " .. tostring(demosData[selectedKey].startat))
	demosData[selectedKey].alertTriggered = true
	local _, alertRegionname = regionmap.GetRegionForSextant(demosData[selectedKey].sextent)
	local alertData = {
		title = "Demo Alert!",
		lines = {
			{ label = "Region:", value = alertRegionname or "Unknown" },
			{ label = "Owner:", value = demosData[selectedKey].ownername or "Unknown" },
			{ label = "Building:", value = demosData[selectedKey].buildingname or "Unknown" },
		},
		countdownLabel = "Time to start:",
		countdownSeconds = selectedSecondsLeft,
		countdownEndText = "Starting soon!",
		trackText = "Track",
		source = "demo",
		countUpTo5Minutes = false,
		payload = {
			sextant = demosData[selectedKey].sextent,
			trackType = "Demo",
		},
	}
	eventbus.TriggerEvent(eventtopics.topics.alert.show, alertData)

end

local function loadDemosData()
	local demosDataFromFile = userdata.Read(DEMOS_FILE)
	if demosDataFromFile == nil then
		helpers.DevLog("No demos data file found")
		return
	end
	local newDemoscount = 0
	for _, demo in pairs(demosDataFromFile) do
		local normalizedLocation = type(demo) == "table" and coordinates.NormalizeSextant(demo.location) or nil
		if type(normalizedLocation) == "table" then
			local sextentKey = helpers.SextantKey(normalizedLocation)
			local startAt = normalizeTimestamp(demo.startat)
			local existing = demosData[sextentKey]
			demosData[sextentKey] = {
				sextent = normalizedLocation,
				ownername = demo.ownername,
				buildingname = demo.buildingname,
				startat = startAt,
				expiretime = expireTimeFor(startAt),
				-- Keep a fired alert fired: reloading must not alert for the same demo twice.
				alertTriggered = existing ~= nil and existing.startat == startAt and existing.alertTriggered == true,
			}
			if existing == nil then
				newDemoscount = newDemoscount + 1
			end
		end
	end
	helpers.DevLog("Loaded " .. newDemoscount .. " demos from file new total count: " .. #demosData)
	DEMO_EXPIRE()
end

function demos.RequestDemosForRender()
	demos.HideAllDemoUI()
	loadDemosData()
	helpers.DevLog("Rendering " .. #demosData .. " demos on map")
	local bulkRenderData = {}
	for _, entry in pairs(demosData) do
		local skipThis = false
		if settingsModule.Get("DrawDemosInNextHour") == true then
			local secondsLeft = entry.startat and helpers.SecondsUntil(entry.startat)
			if entry.startat == nil then
				helpers.DevLog("Demo entry start time is nil, skipping demo alert time check for this entry and rendering it")
			elseif secondsLeft == nil then
				helpers.DevLog("Current time is not numeric, skipping demo alert time check for this entry and rendering it")
			elseif secondsLeft > 3600 then
				skipThis = true
			end
		end
		if skipThis == false then
			local thisEntry = {
				sextant = entry.sextent,
				texture = "icons/demo.png",
				sourceType = "Demo",
				customIconSize = 15,
			}
			table.insert(bulkRenderData, thisEntry)
		end
	end
	if demoControlsListMenubutton ~= nil then
		demoControlsListMenubutton:Show(true)
	end
	if demoImportButton ~= nil then
		demoImportButton:Show(true)
	end
	eventbus.TriggerEvent(eventtopics.topics.icons.BulkDrawIconsAndRedraw, bulkRenderData)
end

local ranChatFilterTest = false
local function HideDemoAddonButton()
	if demoAddButton:IsVisible() then
		demoAddButton:Show(false)
	end
end
local function DEMO_AUTOHIDE_PLUS()
	if demoAddButton == nil then 
		helpers.DevLog("Demo add button not initialized yet")
		return
	end
	if demoWindow == nil then
		helpers.DevLog("Demo window not initialized yet")
		return
	end

	if TableListControlForDemos ~= nil and TableListControlForDemos.IsVisible() then
		HideDemoAddonButton()
		return
	end

	local targetName = api.Unit:UnitName("target")
	local UnitDistance = api.Unit:UnitDistance("target")
	-- A demo-add target must be an unclaimed target: an unnamed nameplate with no
	-- unit id, class, or modifier info, and not itself targeting something.
	local isIneligibleTarget = settingsModule.Get("showDemoCreatePlus") == false
		or targetName == nil or targetName == ""
		or api.Unit:GetUnitId("target") ~= nil
		or UnitDistance == nil or UnitDistance > 10
		or api.Unit:UnitInfo("target") ~= nil
		or api.Unit:UnitModifierInfo("target") ~= nil
		or api.Unit:UnitClass("target") ~= nil
		or api.Unit:TargetUnit("target") ~= nil
	if isIneligibleTarget then
		HideDemoAddonButton()
		return
	end
	if not demoAddButton:IsVisible() then
		demoAddButton:Show(true)
	end
end

local throttledAutohide = helpers.throttle(constants.timing.demoAutohidePoll, DEMO_AUTOHIDE_PLUS)
local throttledExpireSweep = helpers.throttle(constants.timing.demoExpirePoll, function()
	DEMO_EXPIRE()
	DEMO_TRIGGER_ALERT()
end)
local throttledClockLabels = helpers.throttle(constants.timing.demoClockPoll, function()
	if demoWindow ~= nil and demoWindow.demo ~= nil and demoWindow.demo.utcClockLabel ~= nil
		and demoWindow.demo.utcClockLabel:IsVisible() then
		updateDemoClockLabels()
	end
end)
function demos.onUpdate(dt)
	throttledAutohide(dt)
	throttledExpireSweep(dt)
	throttledClockLabels(dt)
end

-- Pull the owner name out of the target unit frame's tooltip text, which reads
-- like "Owner: Cawyn\nHealth : |p2; / |p3; (|p4;%)". Returns nil if unavailable.
local function GetTargetOwnerName()
	local function getFrame()
		local ok, frame = pcall(function() return ADDON:GetContent(UIC.TARGET_UNITFRAME) end)
		if ok and type(frame) == "table" then
			return frame
		end
		return nil
	end

	local frame = getFrame()
	if frame == nil or type(frame.tooltipText) ~= "string" then
		-- Frame not available/populated yet: force it visible, then retry once.
		pcall(function() ADDON:ShowContent(UIC.TARGET_UNITFRAME, true) end)
		frame = getFrame()
	end
	if frame == nil or type(frame.tooltipText) ~= "string" then
		return nil
	end
	local owner = frame.tooltipText:match("Owner:%s*([^\r\n]+)")
	if owner == nil then
		return nil
	end
	owner = owner:gsub("%s+$", "")
	if owner == "" then
		return nil
	end
	return owner
end

function demos.AutoFillClicked()
	if demoWindow == nil then
		helpers.DevLog("Demo window not initialized yet")
		return
	end
	local buildingname = api.Unit:UnitName("target")
	if buildingname == nil or buildingname == "" then
		api.Log:Info("WorldSatNav: Auto fill abort - no target selected")
		return
	end
	local targetpos = coordinates.NormalizeSextant(api.Map:GetPlayerSextants())
	if targetpos == nil then
		api.Log:Info("WorldSatNav: Auto fill abort - could not get player position")
		return
	end
	helpers.SelectComboBoxByText(demoWindow.demo.buildingnameInput, buildingname, "Unknown")

	local ownername = GetTargetOwnerName()
	if ownername ~= nil and demoWindow.demo.ownernameInput ~= nil then
		if demoWindow.demo.ownernameInput.SetText ~= nil then
			demoWindow.demo.ownernameInput:SetText(ownername)
		end
		demoWindow.demo.ownernameInput.text = ownername
	end

	if ownername ~= nil then
		api.Log:Info(string.format("Auto-filled demo info - Building: %s, Owner: %s", buildingname, ownername))
	else
		api.Log:Info(string.format("Auto-filled demo info - Building: %s", buildingname))
	end
end

function demos.CreateDemo(ownername, buildingname, dateText, timeText, timestamp)
    local playerSextants = coordinates.NormalizeSextant(api.Map:GetPlayerSextants())
    if type(playerSextants) ~= "table" then
        api.Log:Info("WorldSatNav: Unable to create demo because player coordinates are unavailable.")
        return false
    end

    local demoTimestamp = timestamp
    if demoTimestamp == nil then
        demoTimestamp = helpers.ParseDateTimeToUnixtime(dateText, timeText)
    end
    demoTimestamp = normalizeTimestamp(demoTimestamp)
    if demoTimestamp == nil then
        api.Log:Info("WorldSatNav: Unable to create demo because the date/time could not be converted.")
        return false
    end
	local newDemo = {
		sextent = playerSextants,
		ownername = ownername,
		buildingname = buildingname,
		startat = demoTimestamp,
		expiretime = expireTimeFor(demoTimestamp),
		alertTriggered = false,
    }
	local sextantKey = helpers.SextantKey(playerSextants)
	demosData[sextantKey] = newDemo
	if SaveDemosFile() == false then
		api.Log:Info("WorldSatNav: Failed to save demo data to file after creating a new demo.")
		return false
	end
    helpers.DevLog(string.format("Created demo '%s' for '%s' at %s", tostring(buildingname), tostring(ownername), tostring(demoTimestamp)))
    return true
end

local function ImportDemoFromShareCode(rawText)
	local text = rawText and rawText:match("^%s*(.-)%s*$") or ""
	if text == "" then
		api.Log:Info("WorldSatNav: Import aborted - no sharecode provided")
		return
	end
	local buildingId, sextant, owner, unixtime = helpers.Decode(text)
	unixtime = unixtime and normalizeTimestamp(unixtime)
	if buildingId == nil or type(sextant) ~= "table" then
		api.Log:Info("WorldSatNav: Import aborted - sharecode could not be decoded")
		return
	end
	local secondsLeft = unixtime and helpers.SecondsUntil(unixtime)
	if unixtime ~= nil and secondsLeft == nil then
		api.Log:Info("WorldSatNav: Import aborted - current time unavailable")
		return
	end
	if secondsLeft == nil or secondsLeft <= 0 then
		api.Log:Info("WorldSatNav: Import aborted - sharecode start time is not in the future")
		return
	end
	local buildingname = helpers.GetBuildingNameById(buildingId) or "Unknown"
	local ownername = owner
	if ownername == nil or ownername == "" then
		ownername = "Unknown"
	end
	local newDemo = {
		sextent = sextant,
		ownername = ownername,
		buildingname = buildingname,
		startat = unixtime,
		expiretime = expireTimeFor(unixtime),
		alertTriggered = false,
	}
	demosData[helpers.SextantKey(sextant)] = newDemo
	if SaveDemosFile() == false then
		api.Log:Info("WorldSatNav: Failed to save demo data to file after importing sharecode.")
		return
	end
	local _, importedRegionname = regionmap.GetRegionForSextant(sextant)
	api.Log:Info(string.format("WorldSatNav: Imported demo '%s' for '%s' in region '%s'", buildingname, ownername, importedRegionname or "Unknown"))
	eventbus.TriggerEvent(eventtopics.topics.UI.requestUIMode, "demos")
end

function demos.ImportShareCodeClicked()
	eventbus.TriggerEvent(eventtopics.topics.UI.openImportSharecode, ImportDemoFromShareCode)
end

function demos.CreateDemoClicked()
	if demoWindow == nil then 
		helpers.DevLog("Demo window not initialized yet")
		return
	end
	if demoWindow.demo == nil or demoWindow.demo.ownernameInput == nil or demoWindow.demo.dateinput == nil or demoWindow.demo.timeinput == nil then
		helpers.DevLog("Demo window inputs not created")
		return
	end
	helpers.DevLog("Creating demo with input data")
	-- Drop typing focus now, from the click, so the form hide next frame never hides a
	-- focused edit box (that hangs the client).
	helpers.ClearInputFocus(demoWindow.demo.ownernameInput)
	helpers.ClearInputFocus(demoWindow.demo.dateinput)
	helpers.ClearInputFocus(demoWindow.demo.timeinput)
	local ownername = demoWindow.demo.ownernameInput:GetText() or "Unknown"
	local buildingname = helpers.getComboBoxValue(demoWindow.demo.buildingnameInput, "Unknown")
	local date = demoWindow.demo.dateinput:GetText() or "Unknown"
	local time = demoWindow.demo.timeinput:GetText() or "Unknown"
	if buildingname == "Unknown" then
		api.Log:Info("WorldSatNav: Invalid building input for demo creation")
		return
	end
	if ownername == "Unknown" then
		api.Log:Info("WorldSatNav: Invalid owner input for demo creation")
		return
	end
	if date == "Unknown" then
		api.Log:Info("WorldSatNav: Invalid date input for demo creation")
		return
	end
	if time == "Unknown" then
		api.Log:Info("WorldSatNav: Invalid time input for demo creation")
		return
	end
	local timestamp, parseError = helpers.ParseDateTimeToUnixtime(date, time)
	if timestamp == nil then
		api.Log:Info("WorldSatNav: " .. tostring(parseError))
		return
	end
	local timeleft = helpers.SecondsUntil(timestamp) or 0
	local hours, mins, secs = helpers.SecondsToTime(timeleft)
	api.Log:Info(string.format("WorldSatNav: Creating demo - Owner: %s, Building: %s, Date: %s, Time: %s, Time left: %02d:%02d:%02d", ownername, buildingname, date, time, hours, mins, secs))
	if not demos.CreateDemo(ownername, buildingname, date, time, timestamp) then
		api.Log:Info("WorldSatNav: Failed to create demo entry.")
		return
	end
	eventbus.TriggerEvent(eventtopics.topics.UI.requestUIMode, "demos")
end

local function handleAlertTrack(alertData)
	if type(alertData) ~= "table" then
		return
	end
	if alertData.source ~= "demo" then
		return
	end
	local payload = alertData.payload
	local targetSextant = payload and payload.sextant or nil
	if targetSextant == nil then
		helpers.DevLog("No sextant payload provided for demo alert tracking")
		return
	end
	eventbus.TriggerEvent(eventtopics.topics.tracking.start, targetSextant, "Demo", true)
end

local function getDemoByRow(row)
	if TableListControlForDemos == nil then
		helpers.DevLog("TableListControlForDemos is nil, cannot get demo by row")
		return nil
	end
	local index = tonumber(row)
	if index == nil then
		return nil
	end
	local rowKeys = TableListControlForDemos.rowKeys
	if type(rowKeys) == "table" then
		local demoKey = rowKeys[index]
		if demoKey ~= nil then
			return demosData[demoKey]
		end
		return nil
	end
	local currentIndex = 0
	for _, demo in pairs(demosData) do
		currentIndex = currentIndex + 1
		if currentIndex == index then
			return demo
		end
	end
	return nil
end

function demos.ListMenuGotoClicked(row,col)
	helpers.DevLog("Goto clicked for row: " .. tostring(row) .. " col: " .. tostring(col))
	if TableListControlForDemos == nil then
		helpers.DevLog("TableListControlForDemos is nil, cannot hide demo list UI")
		return
	end
	local demo = getDemoByRow(row)
	if demo == nil then
		helpers.DevLog("Could not find demo for row: " .. tostring(row))
		api.Log:Info("WorldSatNav: That demo has expired or was removed.")
		return
	end
	eventbus.TriggerEvent(eventtopics.topics.UI.requestUIMode, "demos")
	eventbus.TriggerEvent(eventtopics.topics.tracking.start, demo.sextent, "Demo", true)
	helpers.DevLog("Started tracking demo at sextant: " .. tostring(demo.sextent))
end

function demos.ListMenuExportClicked(row,col)
	helpers.DevLog("Export clicked for row: " .. tostring(row) .. " col: " .. tostring(col))
	local demo = getDemoByRow(row)
	if demo == nil then
		helpers.DevLog("Could not find demo for row: " .. tostring(row))
		api.Log:Info("WorldSatNav: That demo has expired or was removed.")
		return
	end
	local buildingId = helpers.GetBuildingId(demo.buildingname) or 0
	local shareCode = helpers.Encode(buildingId, demo.sextent, demo.ownername, demo.startat)
	eventbus.TriggerEvent(eventtopics.topics.UI.openExportSharecode, shareCode)
end

function demos.ListMenuRemoveClicked(row,col)
	helpers.DevLog("Remove clicked for row: " .. tostring(row) .. " col: " .. tostring(col))
	if TableListControlForDemos == nil then
		helpers.DevLog("TableListControlForDemos is nil, cannot hide demo list UI")
		return
	end
	local demo = getDemoByRow(row)
	if demo == nil then
		helpers.DevLog("Could not find demo for row: " .. tostring(row))
		api.Log:Info("WorldSatNav: That demo has expired or was removed.")
		return
	end
	TableListControlForDemos.Show(false)
	demosData[helpers.SextantKey(demo.sextent)] = nil
	SaveDemosFile()
	helpers.DevLog("Removed demo at sextant: " .. tostring(demo.sextent))
	demos.RedrawDemosList(true)
end

-- keepPage: stay on the current page (clamped to the new last page) instead of
-- jumping back to the first.
function demos.RedrawDemosList(keepPage)
	if TableListControlForDemos == nil then
		helpers.DevLog("TableListControlForDemos is nil, cannot redraw demo list UI")
		return
	end
	local rowData = {}
	local rowKeys = {}
	local sortedDemos = {}
	if settingsModule.Is("SortDemosByTime", true) then
		for sextantKey, demosDataEntry in pairs(demosData) do
			table.insert(sortedDemos, { key = sextantKey, entry = demosDataEntry })
		end
		table.sort(sortedDemos, function(left, right)
			if left.entry.startat == nil then
				return false
			end
			if right.entry.startat == nil then
				return true
			end
			local diff = helpers.TimeTextDiff(left.entry.startat, right.entry.startat)
			if diff == nil or diff == 0 then
				-- Tie-break on the key: table.sort needs a strict order.
				return left.key < right.key
			end
			return diff < 0
		end)
	else
		for sextantKey, demosDataEntry in pairs(demosData) do
			table.insert(sortedDemos, { key = sextantKey, entry = demosDataEntry })
		end
	end
	for _, sortedDemo in ipairs(sortedDemos) do
		local sextantKey = sortedDemo.key
		local demosDataEntry = sortedDemo.entry
		local _, rowRegionname = regionmap.GetRegionForSextant(demosDataEntry.sextent)
		local statusText = "Unknown"
		if demosDataEntry.startat then
			statusText = helpers.TimeRemaining(demosDataEntry.startat)
			local realTime = helpers.FormatUserClockShort(demosDataEntry.startat)
			if realTime ~= nil then
				statusText = statusText .. "\n" .. realTime
			end
		end
		local thisRow = {
			"»",
			"|>",
			string.format("%s\n in %s", demosDataEntry.buildingname or "Unknown", rowRegionname or "Unknown"),
			statusText,
			"×",
		}
		table.insert(rowData, thisRow)
		table.insert(rowKeys, sextantKey)
	end
	local page = 0
	if keepPage then
		local lastPage = math.max(0, math.ceil(#rowData / DEMO_LIST_PAGE_SIZE) - 1)
		page = math.min(TableListControlForDemos._PageNumber or 0, lastPage)
	end
	TableListControlForDemos.rowKeys = rowKeys
	TableListControlForDemos.SetPageControl(page, DEMO_LIST_PAGE_SIZE)
	TableListControlForDemos.Update(rowData)
	helpers.DevLog("WorldSatNav: Demo list UI SetData attempted")
end

local function PlaceMainButtons()
	if demoWindow == nil or demoControlsListMenubutton == nil or demoImportButton == nil or demoListAddButton == nil then
		return
	end
	if demoWindow.demo ~= nil then
		helpers.PlaceFormWidgets(demoFormElements(), demoWindow)
	end
	helpers.PlaceActionButton(demoControlsListMenubutton, demoWindow, "right")
	helpers.PlaceActionButton(demoImportButton, demoWindow, "left")
	demoListAddButton:RemoveAllAnchors()
	if type(demoWindow.actionButtonPositions) == "table" then
		-- No room beside Import in the side panel: use the free corner under the list.
		demoListAddButton:AddAnchor("BOTTOMLEFT", demoWindow, 20, -14)
	else
		-- Chain off Import's edge: the button skin sets its own width, not createButton's 55.
		demoListAddButton:AddAnchor("BOTTOMLEFT", demoImportButton, "BOTTOMRIGHT", 5, 0)
	end
end

function demos.MainUIReady(MainUIWindow)
	demoWindow = MainUIWindow
	helpers.DevLog("Demos module loaded")
	loadDemosData()
    demoAddButton = CreateDemoAddUI(demos.ShowDemoWindow)
	DEMO_AUTOHIDE_PLUS()
	createDemoWindowControls(demos.AutoFillClicked, demos.CreateDemoClicked)
	demoControlsListMenubutton = helpers.createButton("DemoControlListShow",MainUIWindow,"List demos", MainUIWindow:GetWidth() - 85, MainUIWindow:GetHeight() - 35)
	demoControlsListMenubutton:Show(false)
	demoImportButton = helpers.createButton("DemoImportButton", MainUIWindow, "Import", 10, MainUIWindow:GetHeight() - 35)
	demoImportButton:Show(false)
	demoImportButton:SetHandler("OnClick", demos.ImportShareCodeClicked)
	demoListAddButton = helpers.createButton("DemoListAddButton", MainUIWindow, "Add", 70, MainUIWindow:GetHeight() - 35)
	PlaceMainButtons()
	demoListAddButton:Show(false)
	-- Same path as the target overlay "+" button; UI.close hides the list first.
	demoListAddButton:SetHandler("OnClick", demos.ShowDemoWindow)
	demoControlsListMenubutton:SetHandler("OnClick", function(button)
		button = button or demoControlsListMenubutton
		if button:GetText() == "List demos" then
			button:SetText("Hide list")
			eventbus.TriggerEvent(eventtopics.topics.UI.clearItems)
			eventbus.TriggerEvent(eventtopics.topics.UI.EmptyUI)
			helpers.DevLog("WorldSatNav: Demo list click handler running")
			if TableListControlForDemos == nil then
				TableListControlForDemos = helpers.CreateListTable(MainUIWindow, 30, 30, {"Goto", "Share", "Info", "Status", "Del"})
				TableListControlForDemos.ConfigCol(1, true, demos.ListMenuGotoClicked) -- set goto as a button
				TableListControlForDemos.ConfigCol(2, true, demos.ListMenuExportClicked) -- set export as a button
				TableListControlForDemos.ConfigCol(5, true, demos.ListMenuRemoveClicked) -- set remove as a button
				TableListControlForDemos.setColSize(1, 60)
				TableListControlForDemos.setColSize(2, 60)
				TableListControlForDemos.setColSize(3, 225)
				TableListControlForDemos.setColSize(4, 150)
				TableListControlForDemos.setColSize(5, 60)
			end
			demos.RedrawDemosList()
			demoListAddButton:Show(true)
		else
			button:SetText("List demos")
			demoListAddButton:Show(false)
			if TableListControlForDemos ~= nil then
				TableListControlForDemos.Show(false)
			end
			eventbus.TriggerEvent(eventtopics.topics.UI.closeGoto)
			eventbus.TriggerEvent(eventtopics.topics.UI.requestUIMode, "demos")
		end
	end)
end

function demos.OnLoad()
	eventbus.WatchEvent(eventtopics.topics.UI.MainUILoaded, demos.MainUIReady, "demos")
	eventbus.WatchEvent(eventtopics.topics.UI.layoutApplied, PlaceMainButtons, "demos")
	eventbus.WatchEvent(eventtopics.topics.render.modeChanged, demos.HideAllDemoUI, "demos")
	eventbus.WatchEvent(eventtopics.topics.UI.close, demos.HideAllDemoUI, "demos")
	eventbus.WatchEvent(eventtopics.topics.UI.open, demos.HideAllDemoUI, "demos")
	eventbus.WatchEvent(eventtopics.topics.render.demos, demos.RequestDemosForRender, "demos")
	eventbus.WatchEvent(eventtopics.topics.render.config, demos.HideAllDemoUI, "demos")
	eventbus.WatchEvent(eventtopics.topics.UI.forcedUIModeReady, demos.DemosWindowDisplay, "demos")
	eventbus.WatchEvent(eventtopics.topics.alert.track, handleAlertTrack, "demos")
end

function demos.OnUnload()
	if demoAddButton ~= nil then
		if demoAddButton:IsVisible() then
			demoAddButton:Show(false)
		end
		api.Interface:Free(demoAddButton)
		demoAddButton = nil
	end
end

return demos;
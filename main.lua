-- WorldSatNav Main Module
local api = require("api")
local maprendering = require("WorldSatNav/ui/maprendering")
local treasuremaps = require("WorldSatNav/features/treasuremaps")
local demos = require("WorldSatNav/features/demos")
local timers = require("WorldSatNav/features/timers")
local ships = require("WorldSatNav/features/ships")
local events = require("WorldSatNav/features/worldevents")
local alertwindow = require("WorldSatNav/ui/alertwindow")
local tracking = require("WorldSatNav/features/tracking")
local radar = require("WorldSatNav/features/radar")
local gps = require("WorldSatNav/features/gps")
local gotolocation = require("WorldSatNav/features/gotolocation")
local pathfinder = require("WorldSatNav/features/pathfinder")
local dawnsdrop = require("WorldSatNav/features/dawnsdrop")
local equip = require("WorldSatNav/features/equip")
local calibration = require("WorldSatNav/features/calibration")
local helpers = require("WorldSatNav/helpers")
local configui = require("WorldSatNav/ui/configui")
local sound = require("WorldSatNav/helpers/sound")
local eventbus = require("WorldSatNav/core/eventbus")
local eventtopics = require("WorldSatNav/core/eventtopics")
local settings = require("WorldSatNav/core/settings")
local playerpos = require("WorldSatNav/core/playerpos")

local WorldSatNav = {
	name = "WorldSatNav",
	author = "Madpeter",
	version = "1.7.5",
	desc = "Im still not sure where to go"
}

local function toggleUIbutton()
	showUIbutton = settings.Get("showUIbutton")
	showUIbutton = not showUIbutton
	settings.Update("showUIbutton", showUIbutton)
	maprendering.UiButtonState(settings.Get("showUIbutton"))
end

-- Addon initialization
local function OnLoad()
	api.Log:Info("[" .. WorldSatNav.name .. "] Starting version " .. WorldSatNav.version)
	-- Calibration anchors first: every later map conversion uses them.
	calibration.OnLoad()
	configui.OnLoad()
	tracking.OnLoad()
	radar.OnLoad()
	alertwindow.OnLoad()
	demos.OnLoad()
	timers.OnLoad()
	gotolocation.OnLoad()
	pathfinder.OnLoad()
	dawnsdrop.OnLoad()
	treasuremaps.OnLoad()
	ships.OnLoad()
	events.OnLoad()
	equip.OnLoad()
	eventbus.SetDeferredBudgetPerTick(100)
	-- fire up everything else first then the main UI drawing system
	maprendering.OnLoad()
	-- Register update loop
	-- Each step runs protected: an error thrown every frame would otherwise abort the
	-- rest of the frame's updates and repeat ~60 times a second. Each failing step is
	-- logged once.
	local reportedUpdateErrors = {}
	local function safeStep(name, fn, dt)
		local ok, err = pcall(fn, dt)
		if not ok and not reportedUpdateErrors[name] then
			reportedUpdateErrors[name] = true
			api.Log:Info("WorldSatNav: " .. name .. " update failed: " .. tostring(err))
		end
	end
	local updateSteps = {
		{ "events pump", function() eventbus.ProcessDeferredEvents() end },
		{ "clock", helpers.AdvanceCurrentTimestamp },
		{ "maprendering", maprendering.OnUpdate },
		{ "tracking", tracking.onUpdate },
		{ "radar", radar.onUpdate },
		{ "gps", gps.onUpdate },
		{ "demos", demos.onUpdate },
		{ "timers", timers.onUpdate },
		{ "alertwindow", alertwindow.onUpdate },
		{ "treasuremaps", treasuremaps.onUpdate },
		{ "events", events.onUpdate },
		{ "dawnsdrop", dawnsdrop.onUpdate },
		-- Pump again for events queued by module updates in this same frame.
		{ "events pump", function() eventbus.ProcessDeferredEvents() end },
	}
	api.On("UPDATE", function(dt)
		playerpos.NextFrame()
		for i = 1, #updateSteps do
			safeStep(updateSteps[i][1], updateSteps[i][2], dt)
		end
	end)
	-- attach events
	function WorldSatNav:EventListener(event, ...)
		if(event == "WORLD_MESSAGE") then
			events.WorldMessageProcessor(event, ...)
		elseif(event == "REMOVED_ITEM") then
			eventbus.TriggerEvent(eventtopics.topics.bag.itemRemoved, ...)
		elseif(event == "BAG_UPDATE") then
			eventbus.TriggerEvent(eventtopics.topics.bag.updated, ...)
		end
	end
	if maprendering.MapUI == nil then
		helpers.DevLog("Failed to initialize WorldSatNav: MapUI is nil")
		return
	end
	maprendering.MapUI:SetHandler("OnEvent", WorldSatNav.EventListener)
    maprendering.MapUI:RegisterEvent("WORLD_MESSAGE")
    maprendering.MapUI:RegisterEvent("REMOVED_ITEM")
    maprendering.MapUI:RegisterEvent("BAG_UPDATE")

	ESCMenu = ESCMenu or {}
	ESCMenu.queue = ESCMenu.queue or {}
	table.insert(ESCMenu.queue, {
		name     = "SatNav",                        -- row label + dedupe key
		callback = function() toggleUIbutton() end,  -- run on click; menu closes itself
		category = "Shop/Quality of Life",                         -- optional: Characters / Combat /
													-- Shop/Quality of Life / Vocation /
													-- System/Addons (default). Prefixes ok.
		icon     = "map",                      -- optional, from the list below
	})
	maprendering.UiButtonState(settings.Get("showUIbutton"))
end

-- Addon cleanup
local function OnUnload()
	-- Unregister hooks
	api.On("UPDATE", function() return end)
	-- Unregister events
	if maprendering.MapUI ~= nil then
		maprendering.MapUI:ReleaseHandler("OnEvent")
	end
	-- Clean up modules
	maprendering.OnUnload()
	tracking.OnUnload()
	radar.OnUnload()
	gotolocation.OnUnload()
	pathfinder.OnUnload()
	dawnsdrop.OnUnload()
	demos.OnUnload()
	timers.OnUnload()
	alertwindow.OnUnload()
	treasuremaps.OnUnload()
	ships.OnUnload()
	events.OnUnload()
	calibration.OnUnload()
	sound.Release()
end

-- Open the main map window (if hidden) and switch it to the settings page (if not
-- already there). Safe to call repeatedly.
local function ForceOpenConfigUI()
	if maprendering.MapUI == nil then
		helpers.DevLog("ForceOpenConfigUI: MapUI not initialised")
		return
	end
	maprendering.ShowMainWindow()
	maprendering.ShowConfigPage()
end

WorldSatNav.OnSettingToggle = ForceOpenConfigUI

WorldSatNav.OnLoad = OnLoad
WorldSatNav.OnUnload = OnUnload

return WorldSatNav
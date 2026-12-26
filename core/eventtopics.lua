local eventtopics = {
	topics = {
		dawnsdrop = {
			selectTypeChanged = "dawnsdrop.selectType",
			selectItemChanged = "dawnsdrop.selectItem",
			mapClick = "dawnsdrop.mapClick",
			refresh = "dawnsdrop.refresh",
			selectBySextant = "dawnsdrop.selectBySextant",
			mapModeChanged = "dawnsdrop.mapModeChanged",
		},
		dev = {
			modeChanged = "dev.modeChanged",
		},
		calibration = {
			modeChanged = "calibration.modeChanged",
			mapClick = "calibration.mapClick",
			removeAnchor = "calibration.removeAnchor",
		},
		tracking = {
			start = "tracking.start",
			stop = "tracking.stop",
			nextMap = "tracking.nextMap",
			nextShip = "tracking.nextShip",
			nextGuided = "tracking.nextGuided",
			nextPath = "tracking.nextPath",
			custom = "tracking.custom",
			targetRenamed = "tracking.targetRenamed",
		},
		demo = {
			triggerAlert = "demo.triggerAlert",
			openAddWindow = "demo.openAddWindow",
			listDemos = "demo.listDemos",
		},
		alert = {
			show = "alert.show",
			hide = "alert.hide",
			track = "alert.track",
		},
		bag = {
			itemRemoved = "bag.itemRemoved",
			updated = "bag.updated",
		},
		UI = {
			open = "ui.open",
			close = "ui.close",
			MainUILoaded = "ui.mainui.loaded",
			toggleGoto = "ui.toggleGoto",
			closeGoto = "ui.closeGoto",
			openImportSharecode = "ui.openImportSharecode",
			openExportSharecode = "ui.openExportSharecode",
			clearItems = "ui.clearItems",
			EmptyUI = "ui.empty",
			ReloadUI = "ui.reload",
			forcedUIMode = "ui.forcedMode",
			forcedUIModeReady = "ui.forcedModeReady",
			requestUIMode = "ui.requestMode",
			layoutChanged = "ui.layoutChanged", -- the setting changed
			layoutApplied = "ui.layoutApplied", -- the main window has been re-arranged
		},
		icons = {
			drawIcon = "icons.drawIcon",
			clearIcon = "icons.clearIcon",
			ChangeIcon = "icons.changeIcon",
			BulkDrawIconsAndRedraw = "icons.bulkDrawIconsAndRedraw",
		},
		ships = {
			selectBySextant = "ships.selectBySextant",
			resetVisited = "ships.resetVisited",
		},
		radar = {
			setEnabled = "radar.setEnabled",
		},
		pathfinder = {
			start = "pathfinder.start",
		},
		render = {
			redrawMap = "render.redrawMap",
			modeChanged = "render.modeChanged",
			modeSelected = "render.modeSelected",
			flashIcon = "render.flashIcon",
			exitFlash = "render.exitFlash",
			maps = "render.maps",
			ships = "render.ships",
			demos = "render.demos",
			events = "render.events",
			config = "render.config",
			demoadd = "render.demoadd",
			dawnsdrop = "render.dawnsdrop",
			timers = "render.timers",
			clearUiState = "render.clearUiState",
			zoomChanged = "render.zoomChanged",
		},
	}
}

local topicSet = nil

local function rebuildTopicSet()
	topicSet = {}
	for _, topics in pairs(eventtopics.topics) do
		for _, value in pairs(topics) do
			topicSet[value] = true
		end
	end
end

rebuildTopicSet()

function eventtopics.HasTopic(topic)
	if topic == nil then
		return false
	end
	local set = topicSet
	if set == nil then
		return false
	end
	return set[topic] == true
end

return eventtopics

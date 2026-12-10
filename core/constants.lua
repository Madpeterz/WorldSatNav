-- WorldSatNav Constants
-- Central location for all magic numbers and configuration values
local api = require("api")

-- Base cadence for the addon's periodic work. Every per-feature interval below is
-- derived from this so a single knob retunes the whole update loop.
local updateRate = 325

local Constants = {
	-- Map center point and coordinate conversion
	DEV_MODE = false,  -- Set to true to enable dev/debug UI controls and test data
	DEV_MODE_LOAD_DEMO_EVENTS = false, -- Set to true to load demo events in DEV_MODE

	-- SetSounds keys played together (stacked) whenever an alert window opens
	alertSounds = { "ranking", "skill_book" },

	-- Window dimensions and positions
	window = {
		widthPadding = 10,  -- Extra width for main window (929 + 100)
		heightPadding = 50, -- Extra height for main window (557 + 100)
	},

	coordCoef = 0.00097657363894522145695357130138029, -- Coefficient to convert in-game coordinates to map coordinates (calibrated for AA Classic)
	addonName = "WorldSatNav",
	folderPath = api.baseDir .. "/WorldSatNav/",
	
	timing = {
		updateRate = updateRate, -- Update timing (in milliseconds)
		demoExpireTime = 1800, -- Time after which demo events expire (in seconds) (currently set to 30 minutes)
		zoneCheckAhead = 2 * 3600, -- "In two hours it will be" sample under the Config tab time zone (in seconds)

		-- Per-feature onUpdate cadences, in milliseconds. Consumed via helpers.throttle.
		fastPoll = updateRate / 4,        -- ~81ms: GPS movement tracking, map render tick
		trackingPoll = updateRate / 1.25, -- 260ms: tracking window data refresh
		demoAutohidePoll = updateRate * 2, -- 650ms: demo "+" button auto-hide check
		demoExpirePoll = updateRate * 30,  -- 9750ms: demo expiry + alert sweep
		demoClockPoll = updateRate * 3,    -- 975ms: UTC / your time labels on the demo add window
		dawnsGuidedRefresh = 45000,        -- 45s: sweep expired timed guided visits, re-render if any lapsed
		eventExpirePoll = 30000,           -- world-event expiry sweep
		timerPoll = 1000,                  -- 1s: user timer trigger check
		timerClockPoll = updateRate / 4,   -- ~81ms: watch for the clock's next second (open timer list)
	},

	-- Map icon sets shared between features
	icons = {
		orbCount = 5,              -- colored orbs images/icons/taming_0..(orbCount-1).png (taming spots, timers)
		orbDone = "icons/taming_done.png", -- grey orb for a single timer that has fired
	},
	
	-- Game-specific constants
	game = {
		portalZoneId = 323,
		portalZoomLevel = 100,
		treasureMapItemName = "Treasure Map with Coordinates",
	},
	
	-- Region colors (R, G, B, Alpha)
	regionColors = {
		["?"] = {171/255, 164/255, 164/255, 0.3},         -- Unknown (grey)
		["Nuia"] = {23/255, 222/255, 20/255, 0.3},        -- Green
		["Haranya"] = {224/255, 26/255, 4/255, 0.3},      -- Red
		["Halcy Golf"] = {4/255, 4/255, 224/255, 0.3},     -- Blue
		["Castaway"] = {73/255, 233/255, 245/255, 0.3},   -- Cyan
		["Arcadian"] = {10/255, 13/255, 13/255, 0.3},     -- Dark grey/black
		["Auroria"] = {238/255, 255/255, 5/255, 0.3},     -- Yellow
	},
	
	-- Overlay text styling
	overlay = {
		fontSize = 10,
		heightOffset = -2,
		height = 14,
	},
	
	-- Tracking window styling
	tracking = {
		backgroundColor = {0, 0, 0, 0.5},
	},
}

return Constants

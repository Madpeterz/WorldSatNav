-- Pathfinder: track a list of sextants one after another.
-- Entered in the goto Destination box as "path|||" followed by the sextants,
-- e.g. path|||33°12'10" N, 120°03'04" E, 34°01'00" N, 121°00'00" E
-- Tracking starts at the first point; the tracker's Next button moves on.
local api = require("api")
local eventbus = require("WorldSatNav/core/eventbus")
local eventtopics = require("WorldSatNav/core/eventtopics")
local log = require("WorldSatNav/helpers/log")

local pathfinder = {}

pathfinder.PREFIX = "path|||"
pathfinder.TRACK_TYPE = "Path"

local points = {}
local currentIndex = 0

-- One sextant: deg/min/sec + N/S, then deg/min/sec + E/W. Anything that is not
-- a digit or a direction letter separates the numbers (°, ', ", spaces), and
-- anything between two sextants (commas, semicolons, new lines) is skipped.
-- That keeps the CSV unambiguous even though each sextant contains a comma.
local SEP = "[^%dNSEW]"
local SEXTANT_PATTERN =
	"(%d+)" .. SEP .. "+(%d+)" .. SEP .. "+(%d+)" .. SEP .. "*([NS])" .. SEP .. "*" ..
	"(%d+)" .. SEP .. "+(%d+)" .. SEP .. "+(%d+)" .. SEP .. "*([EW])"

local function ChatMessage(text)
	if api.Chat ~= nil and api.Chat.DispatchChatMessage ~= nil then
		api.Chat:DispatchChatMessage(4, "[WorldSatNav] " .. text)
	end
end

-- True when the goto box text asks for a path rather than a single destination.
function pathfinder.IsPathInput(rawText)
	if type(rawText) ~= "string" then
		return false
	end
	local text = rawText:match("^%s*(.-)$") or ""
	return text:sub(1, #pathfinder.PREFIX):lower() == pathfinder.PREFIX
end

-- Parses "path|||<sextants>" (prefix optional) into a list of sextant tables.
-- Returns an empty list when nothing usable is found.
function pathfinder.ParsePath(rawText)
	local result = {}
	if type(rawText) ~= "string" then
		return result
	end
	local text = rawText:match("^%s*(.-)$") or ""
	if text:sub(1, #pathfinder.PREFIX):lower() == pathfinder.PREFIX then
		text = text:sub(#pathfinder.PREFIX + 1)
	end
	text = text:upper()
	for latDeg, latMin, latSec, latDir, longDeg, longMin, longSec, longDir in text:gmatch(SEXTANT_PATTERN) do
		table.insert(result, {
			latitude = latDir,
			deg_lat = tonumber(latDeg),
			min_lat = tonumber(latMin),
			sec_lat = tonumber(latSec),
			longitude = longDir,
			deg_long = tonumber(longDeg),
			min_long = tonumber(longMin),
			sec_long = tonumber(longSec),
		})
	end
	return result
end

local function TrackCurrent()
	local sextant = points[currentIndex]
	if sextant == nil then
		return
	end
	local displayName = "Path " .. currentIndex .. "/" .. #points
	if currentIndex == #points then
		displayName = displayName .. " (last)"
	end
	eventbus.TriggerEvent(eventtopics.topics.tracking.custom, sextant, pathfinder.TRACK_TYPE, true, displayName)
end

local function Clear()
	points = {}
	currentIndex = 0
end

function pathfinder.Start(rawText)
	local parsed = pathfinder.ParsePath(rawText)
	if #parsed == 0 then
		log.DevLog("Pathfinder: no sextants found in input")
		ChatMessage("Pathfinder: no sextants found. Use path||| then sextants, e.g. 33 12 10 N, 120 3 4 E")
		return
	end
	points = parsed
	currentIndex = 1
	log.DevLog("Pathfinder: loaded " .. #points .. " points")
	ChatMessage("Pathfinder: loaded " .. #points .. " point(s)")
	TrackCurrent()
end

function pathfinder.Next()
	if #points == 0 then
		log.DevLog("Pathfinder: Next pressed with no path loaded")
		return
	end
	if currentIndex >= #points then
		log.DevLog("Pathfinder: path complete")
		ChatMessage("Pathfinder: path complete")
		Clear()
		eventbus.TriggerEvent(eventtopics.topics.tracking.stop)
		return
	end
	currentIndex = currentIndex + 1
	TrackCurrent()
end

-- Current position in the path: index, total (0, 0 when no path is loaded).
function pathfinder.GetProgress()
	return currentIndex, #points
end

-- Another feature took over tracking: the path is abandoned.
local function OnTrackingStarted(_, name)
	if name ~= pathfinder.TRACK_TYPE and #points > 0 then
		log.DevLog("Pathfinder: tracking switched to '" .. tostring(name) .. "', dropping path")
		Clear()
	end
end

function pathfinder.OnLoad()
	local topics = eventtopics.topics
	eventbus.WatchEvent(topics.pathfinder.start, pathfinder.Start, "pathfinder")
	eventbus.WatchEvent(topics.tracking.nextPath, pathfinder.Next, "pathfinder")
	eventbus.WatchEvent(topics.tracking.custom, OnTrackingStarted, "pathfinder")
	eventbus.WatchEvent(topics.tracking.start, OnTrackingStarted, "pathfinder")
	eventbus.WatchEvent(topics.tracking.stop, Clear, "pathfinder")
end

function pathfinder.OnUnload()
	Clear()
end

return pathfinder

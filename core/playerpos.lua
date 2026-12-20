-- Player position, read from the engine at most once per frame.
--
-- Radar, GPS, tracking and the map each want the player's sextant several times per
-- update; every api.Map:GetPlayerSextants() call crosses into the client. main.lua's
-- UPDATE handler calls playerpos.NextFrame() first, and Get() then returns the same
-- table for the rest of that frame.
--
-- The returned table is shared: callers must only read it. Code that stores the
-- position (new timers, demos, anchors, ...) keeps calling the engine directly.
local api = require("api")

local playerpos = {}

-- The frame counter wraps at FRAME_WRAP: engine numbers are 32-bit floats, so an
-- ever-growing counter would stop changing after 2^24 frames (~3 days at 60 fps).
local FRAME_WRAP = 1000

local frame = 0
local cachedFrame = -1
local cached = nil

function playerpos.NextFrame()
	frame = frame + 1
	if frame >= FRAME_WRAP then
		frame = 0
		-- A position cached before the wrap must not match a later frame number.
		cachedFrame = -1
	end
end

function playerpos.Get()
	if cachedFrame ~= frame then
		cached = api.Map:GetPlayerSextants()
		cachedFrame = frame
	end
	return cached
end

return playerpos

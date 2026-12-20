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

local frame = 0
local cachedFrame = -1
local cached = nil

function playerpos.NextFrame()
	frame = frame + 1
end

function playerpos.Get()
	if cachedFrame ~= frame then
		cached = api.Map:GetPlayerSextants()
		cachedFrame = frame
	end
	return cached
end

return playerpos

-- Player-made data files (timers, demos) live in WorldSatNav/.data/, apart from the
-- data/ folder the addon ships with, so updating the addon can't overwrite them.
-- Files saved by older versions in data/ are moved across the first time they are read.
local api = require("api")
local log = require("WorldSatNav/helpers/log")

local userdata = {}

local USER_DATA_FOLDER = "WorldSatNav/.data/"
local LEGACY_DATA_FOLDER = "WorldSatNav/data/"

function userdata.Path(fileName)
	return USER_DATA_FOLDER .. fileName
end

function userdata.LegacyPath(fileName)
	return LEGACY_DATA_FOLDER .. fileName
end

local function ReadTable(path)
	local ok, rows = pcall(function()
		return api.File:Read(path)
	end)
	if ok and type(rows) == "table" then
		return rows
	end
	return nil
end

-- pairs, not next: the game's addon sandbox does not offer every Lua builtin.
local function IsEmpty(rows)
	for _ in pairs(rows) do
		return false
	end
	return true
end

function userdata.Write(fileName, rows)
	api.File:Write(userdata.Path(fileName), rows)
end

-- Copies an older data/ file into .data. Only once the copy reads back is the old file
-- blanked, so a file emptied later (e.g. every timer removed) can't come back from it.
local function MoveToUserFolder(fileName, legacyRows)
	local legacyPath = userdata.LegacyPath(fileName)
	userdata.Write(fileName, legacyRows)
	if ReadTable(userdata.Path(fileName)) ~= nil then
		api.File:Write(legacyPath, {})
		log.DevLog("Moved " .. legacyPath .. " to " .. userdata.Path(fileName))
	else
		log.DevLog("Could not move " .. legacyPath .. " to " .. userdata.Path(fileName) .. ", old copy kept")
	end
end

-- The saved table for fileName, or nil when there is none. Never throws.
-- When .data has no copy yet but data/ has one from an older version, that copy is
-- returned and moved to .data; if the move fails it is still returned, and left in place.
function userdata.Read(fileName)
	local rows = ReadTable(userdata.Path(fileName))
	if rows ~= nil then
		return rows
	end
	local legacyRows = ReadTable(userdata.LegacyPath(fileName))
	if legacyRows == nil or IsEmpty(legacyRows) then
		return nil
	end
	local ok, err = pcall(MoveToUserFolder, fileName, legacyRows)
	if not ok then
		log.DevLog("Moving " .. fileName .. " to .data failed: " .. tostring(err))
	end
	return legacyRows
end

return userdata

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

function userdata.Write(fileName, rows)
	api.File:Write(userdata.Path(fileName), rows)
end

-- The saved table for fileName, or nil when there is none.
-- When .data has no copy yet but data/ has one from an older version, it is copied to
-- .data. Only once the copy reads back is the old file blanked, so a file deleted
-- later (e.g. every timer removed) can't come back from the old copy.
function userdata.Read(fileName)
	local rows = ReadTable(userdata.Path(fileName))
	if rows ~= nil then
		return rows
	end
	local legacyPath = userdata.LegacyPath(fileName)
	local legacyRows = ReadTable(legacyPath)
	if legacyRows == nil or next(legacyRows) == nil then
		return nil
	end
	userdata.Write(fileName, legacyRows)
	if ReadTable(userdata.Path(fileName)) ~= nil then
		api.File:Write(legacyPath, {})
		log.DevLog("Moved " .. legacyPath .. " to " .. userdata.Path(fileName))
	else
		log.DevLog("Could not move " .. legacyPath .. " to " .. userdata.Path(fileName) .. ", old copy kept")
	end
	return legacyRows
end

return userdata

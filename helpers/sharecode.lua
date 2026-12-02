local digits = require("WorldSatNav/helpers/digits")

local sharecode = {}

-- Fixed reference point so timestamps encode as a small delta instead of the full unix value.
local EPOCH_TEXT = "1700000000"
local DELTA_SPLIT = 65536

local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

local function b64encode(data)
    local out = {}
    local len = #data
    local i = 1
    while i <= len do
        local b1, b2, b3 = string.byte(data, i, i + 2)
        b2 = b2 or 0
        b3 = b3 or 0
        local n = b1 * 65536 + b2 * 256 + b3
        local rem = len - i + 1
        out[#out + 1] = string.sub(B64_CHARS, math.floor(n / 262144) % 64 + 1, math.floor(n / 262144) % 64 + 1)
        out[#out + 1] = string.sub(B64_CHARS, math.floor(n / 4096) % 64 + 1, math.floor(n / 4096) % 64 + 1)
        if rem >= 2 then
            out[#out + 1] = string.sub(B64_CHARS, math.floor(n / 64) % 64 + 1, math.floor(n / 64) % 64 + 1)
        end
        if rem >= 3 then
            out[#out + 1] = string.sub(B64_CHARS, n % 64 + 1, n % 64 + 1)
        end
        i = i + 3
    end
    return table.concat(out)
end

-- Index (0-63) of one code character; nil for "" and for anything not in B64_CHARS.
local function b64index(char)
    if char == "" then
        return nil
    end
    local position = string.find(B64_CHARS, char, 1, true)
    if position == nil then
        return nil
    end
    return position - 1
end

-- nil when `str` holds a character that cannot be in a code (a typo or a stray space).
local function b64decode(str)
    local out = {}
    local len = #str
    local i = 1
    while i <= len do
        local s1, s2, s3, s4 = string.sub(str, i, i), string.sub(str, i + 1, i + 1), string.sub(str, i + 2, i + 2), string.sub(str, i + 3, i + 3)
        local c1 = b64index(s1)
        local c2 = b64index(s2)
        if s2 == "" then
            c2 = 0
        end
        local c3 = b64index(s3)
        local c4 = b64index(s4)
        if c1 == nil or c2 == nil or (s3 ~= "" and c3 == nil) or (s4 ~= "" and c4 == nil) then
            return nil
        end
        local n = c1 * 262144 + c2 * 4096 + (c3 or 0) * 64 + (c4 or 0)
        out[#out + 1] = string.char(math.floor(n / 65536) % 256)
        if c3 then
            out[#out + 1] = string.char(math.floor(n / 256) % 256)
        end
        if c4 then
            out[#out + 1] = string.char(n % 256)
        end
        i = i + 4
    end
    return table.concat(out)
end

-- Packs an unsigned integer into `nbytes` big-endian raw bytes (arithmetic only, no bit ops needed).
local function intToBytes(value, nbytes)
    value = math.floor(value or 0)
    local bytes = {}
    for i = nbytes, 1, -1 do
        bytes[i] = value % 256
        value = math.floor(value / 256)
    end
    local chars = {}
    for i = 1, nbytes do
        chars[i] = string.char(bytes[i])
    end
    return table.concat(chars)
end

local function bytesToInt(str)
    local value = 0
    for i = 1, #str do
        value = value * 256 + string.byte(str, i)
    end
    return value
end

-- sextant = { longitude="E"/"W", deg_long, min_long, sec_long, latitude="N"/"S", deg_lat, min_lat, sec_lat }
-- Packs buildingId + sextant into two 24-bit halves instead of one 48-bit value.
-- This engine's Lua numbers round like a 32-bit float (~24-bit mantissa), so any
-- single accumulator built past 2^24 silently drops further small additions -
-- splitting keeps every intermediate value under that ceiling.
local function packGroupA(buildingId, sextant)
    local hi = buildingId or 0                                        -- 7 bits (0-127)
    hi = hi * 2 + ((sextant.longitude == "W") and 1 or 0)              -- 1 bit
    hi = hi * 256 + (sextant.deg_long or 0)                            -- 8 bits (0-255)
    hi = hi * 64 + (sextant.min_long or 0)                             -- 6 bits (0-59)
    local secLong = sextant.sec_long or 0                              -- 6 bits (0-59)
    hi = hi * 4 + math.floor(secLong / 16)                             -- top 2 bits of sec_long

    local lo = secLong % 16                                            -- bottom 4 bits of sec_long
    lo = lo * 2 + ((sextant.latitude == "S") and 1 or 0)                -- 1 bit
    lo = lo * 128 + (sextant.deg_lat or 0)                              -- 7 bits (0-89)
    lo = lo * 64 + (sextant.min_lat or 0)                               -- 6 bits (0-59)
    lo = lo * 64 + (sextant.sec_lat or 0)                               -- 6 bits (0-59)
    return hi, lo
end

local function unpackGroupA(hi, lo)
    local secLat = lo % 64; lo = math.floor(lo / 64)
    local minLat = lo % 64; lo = math.floor(lo / 64)
    local degLat = lo % 128; lo = math.floor(lo / 128)
    local latDir = (lo % 2 == 1) and "S" or "N"; lo = math.floor(lo / 2)
    local secLongLow = lo % 16

    local secLongHigh = hi % 4; hi = math.floor(hi / 4)
    local minLong = hi % 64; hi = math.floor(hi / 64)
    local degLong = hi % 256; hi = math.floor(hi / 256)
    local lonDir = (hi % 2 == 1) and "W" or "E"; hi = math.floor(hi / 2)
    local buildingId = hi % 128

    return buildingId, {
        longitude = lonDir,
        deg_long = degLong,
        min_long = minLong,
        sec_long = secLongHigh * 16 + secLongLow,
        latitude = latDir,
        deg_lat = degLat,
        min_lat = minLat,
        sec_lat = secLat,
    }
end

-- unixtime (digit text or a number) as time text; nil when unusable.
local function toTimeText(unixtime)
    if type(unixtime) == "number" then
        return digits.FromNumber(unixtime)
    end
    return digits.Normalize(unixtime)
end

-- Encodes buildingId + sextant + unixtime as an opaque binary blob, with owner appended as plain text.
-- Not human-readable, but ~25 chars shorter than a delimited text format for typical inputs.
-- unixtime may be time text or a number; text keeps it exact (a number above 2^24 has
-- already been rounded by the engine). Times before EPOCH encode as EPOCH.
function sharecode.Encode(buildingId, sextant, owner, unixtime)
    local hi, lo = packGroupA(buildingId or 0, sextant or {})
    local timeText = toTimeText(unixtime) or EPOCH_TEXT
    local deltaText = digits.Sub(timeText, EPOCH_TEXT) or "0"
    local deltaHiText, deltaLo = digits.DivSmall(deltaText, DELTA_SPLIT)
    -- Two bytes hold the high half; past that (the year 2106) clamp rather than wrap.
    local deltaHi = math.min(tonumber(deltaHiText) or 0, DELTA_SPLIT - 1)
    deltaLo = deltaLo or 0
    local blob = intToBytes(hi, 3) .. intToBytes(lo, 3) .. intToBytes(deltaHi, 2) .. intToBytes(deltaLo, 2)
    return b64encode(blob) .. "|" .. tostring(owner or "")
end

-- Reverses sharecode.Encode. Returns buildingId, sextant (table), owner, unixtime (time
-- text: unix seconds as a digit string). nil for anything that is not a code.
function sharecode.Decode(code)
    if type(code) ~= "string" then
        return nil
    end
    local blobPart, owner = string.match(code, "^(.-)|(.*)$")
    if blobPart == nil then
        return nil
    end
    local blob = b64decode(blobPart)
    if blob == nil or #blob < 10 then
        return nil
    end
    local hi = bytesToInt(string.sub(blob, 1, 3))
    local lo = bytesToInt(string.sub(blob, 4, 6))
    local buildingId, sextant = unpackGroupA(hi, lo)
    local deltaHi = bytesToInt(string.sub(blob, 7, 8))
    local deltaLo = bytesToInt(string.sub(blob, 9, 10))
    -- Built digit-wise: as a number the engine would round it to 128s steps.
    local deltaText = digits.Add(digits.MulSmall(digits.FromNumber(deltaHi), DELTA_SPLIT), digits.FromNumber(deltaLo))
    local unixtime = digits.Add(EPOCH_TEXT, deltaText)
    return buildingId, sextant, owner, unixtime
end

return sharecode

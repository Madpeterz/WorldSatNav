-- Frame-cost benchmark: loads the whole addon against a fake engine and runs the
-- UPDATE loop for a fixed number of frames in a few play scenarios.
--
--   luajit tests/bench/bench.lua [frames] [scenario]
--
-- Reports, per scenario, the Lua time per frame and the engine (widget / api) calls
-- per frame. Engine calls cross into the game client and usually cost far more than
-- the Lua around them, so both numbers matter.
local scriptPath = arg and arg[0] or "tests/bench/bench.lua"
local benchDir = scriptPath:match("^(.*)[\\/][^\\/]*$") or "."
local root = benchDir .. "/../.."
local FRAMES = tonumber(arg and arg[1]) or 6000
local ONLY = arg and arg[2]

-- ---------------------------------------------------------------------------
-- Engine call accounting
-- ---------------------------------------------------------------------------
local calls = {}
local callTotal = 0
local TRACE = os.getenv("BENCH_TRACE")
local traceSites = {}
local function count(name)
    callTotal = callTotal + 1
    calls[name] = (calls[name] or 0) + 1
    if TRACE ~= nil and name:find(TRACE, 1, true) then
        local info = debug.getinfo(4, "Sl")
        local info2 = debug.getinfo(5, "Sl")
        local site = (info and (info.short_src .. ":" .. info.currentline) or "?") .. " <- " .. (info2 and (info2.short_src .. ":" .. info2.currentline) or "?")
        traceSites[site] = (traceSites[site] or 0) + 1
    end
end

local errors = {}

-- ---------------------------------------------------------------------------
-- Fake widgets
-- ---------------------------------------------------------------------------
local Widget = {}
local widgetMeta

local function newWidget(kind, id)
    local w = { __kind = kind or "widget", __id = id, __visible = true, __w = 100, __h = 100, __text = "" }
    return setmetatable(w, widgetMeta)
end

local methods = {
    SetExtent = function(self, w, h) self.__w, self.__h = w or self.__w, h or self.__h end,
    SetWidth = function(self, w) self.__w = w end,
    SetHeight = function(self, h) self.__h = h end,
    GetWidth = function(self) return self.__w end,
    GetHeight = function(self) return self.__h end,
    GetExtent = function(self) return self.__w, self.__h end,
    Show = function(self, v) self.__visible = v ~= false end,
    IsVisible = function(self) return self.__visible end,
    SetText = function(self, t) self.__text = t end,
    GetText = function(self) return self.__text end,
    GetEffectiveOffset = function() return 0, 0 end,
    GetOffset = function() return 0, 0 end,
    GetChecked = function(self) return self.__checked == true end,
    SetChecked = function(self, v) self.__checked = v end,
    GetValue = function() return 0 end,
    GetSelectedIndex = function() return 1 end,
    IsMouseOver = function() return false end,
    GetInfo = function(self) return self.__info end,
    SetHandler = function(self, name, fn) self.__handlers = self.__handlers or {}; self.__handlers[name] = fn end,
}

widgetMeta = {
    __index = function(self, key)
        local m = methods[key]
        if m ~= nil then
            local wrapped = function(...)
                count(key)
                return m(...)
            end
            return wrapped
        end
        if key == "style" then
            local style = newWidget("style")
            rawset(self, "style", style)
            return style
        end
        if type(key) == "string" and key:match("^Create") then
            return function(owner, _, id)
                count(key)
                return newWidget(key, id)
            end
        end
        if type(key) == "string" and key:match("^Get") then
            return function()
                count(key)
                return 0
            end
        end
        if type(key) == "string" and key:match("^Is") then
            return function()
                count(key)
                return false
            end
        end
        if type(key) == "string" and key:match("^[A-Z]") then
            return function()
                count(key)
                return nil
            end
        end
        return nil
    end,
}

-- ---------------------------------------------------------------------------
-- World simulation: the player walks in a circle, the camera trails behind.
-- ---------------------------------------------------------------------------
local sim = { t = 0, moving = true, x = 20000, y = 15000, z = 100, heading = 0 }

local function simStep(dtMs)
    sim.t = sim.t + dtMs
    if sim.moving then
        sim.heading = (sim.t / 20000) * 2 * math.pi
        local speed = 6 * dtMs / 1000
        sim.x = sim.x + math.sin(sim.heading) * speed
        sim.y = sim.y + math.cos(sim.heading) * speed
    end
end

local function playerSextant()
    -- Same scale the addon uses: 1 world unit ~ coordCoef degrees.
    local coef = 0.00097657363894522145695357130138029
    local function split(v)
        local dir = v
        local a = math.abs(v)
        local deg = math.floor(a)
        local minF = (a - deg) * 60
        local min = math.floor(minF)
        local sec = math.floor((minF - min) * 60)
        return dir, deg, min, sec
    end
    local lon = (sim.x - 21000) * coef
    local lat = -(sim.y - 16000) * coef
    local _, dl, ml, sl = split(lon)
    local _, da, ma, sa = split(lat)
    return {
        longitude = lon < 0 and "W" or "E",
        latitude = lat < 0 and "N" or "S",
        deg_long = dl, min_long = ml, sec_long = sl,
        deg_lat = da, min_lat = ma, sec_lat = sa,
    }
end

-- ---------------------------------------------------------------------------
-- Fake bag (150 slots, a handful of treasure maps)
-- ---------------------------------------------------------------------------
local bagFrame = newWidget("bag")
bagFrame.__visible = false
bagFrame.slots = { btns = {} }
for i = 1, 150 do
    local btn = newWidget("slot")
    if i % 15 == 0 then
        btn.__info = {
            name = "Treasure Map with Coordinates",
            longitudeDir = "W", longitudeDeg = 1, longitudeMin = (i % 50), longitudeSec = 10,
            latitudeDir = "N", latitudeDeg = 1, latitudeMin = (i % 40), latitudeSec = 20,
            grade = 1,
        }
    elseif i % 3 == 0 then
        btn.__info = { name = "Some Item " .. i }
    end
    bagFrame.slots.btns[i] = btn
end

-- ---------------------------------------------------------------------------
-- Fake api + globals
-- ---------------------------------------------------------------------------
local function stubTable(name)
    return setmetatable({}, {
        __index = function(_, key)
            return function()
                count(name .. ":" .. key)
                return nil
            end
        end,
    })
end

local updateHandler = nil
local fileCache = {}

local api = {
    baseDir = "mock",
}
api.Log = {
    Info = function() count("Log:Info") end,
    Err = function() count("Log:Err") end,
    WriteEventParameters = function() end,
}
api.On = function(name, fn)
    if name == "UPDATE" then
        updateHandler = fn
    end
end
api.GetSettings = function() return {} end
api.SaveSettings = function() count("SaveSettings") end
api.File = {
    Read = function(_, path)
        count("File:Read")
        if fileCache[path] ~= nil then
            return fileCache[path] or nil
        end
        local rel = path:match("^WorldSatNav/(.+)$")
        local f = rel and io.open(root .. "/" .. rel, "r")
        if f == nil then
            fileCache[path] = false
            return nil
        end
        local text = f:read("*a")
        f:close()
        local chunk = loadstring("return " .. text)
        local ok, value = pcall(chunk)
        fileCache[path] = ok and value or false
        return ok and value or nil
    end,
    Write = function() count("File:Write") end,
}
api.Map = {
    GetPlayerSextants = function() count("Map:GetPlayerSextants"); return playerSextant() end,
    ToggleMapWithPortal = function() count("Map:ToggleMapWithPortal") end,
}
api.Unit = setmetatable({
    UnitWorldPosition = function() count("Unit:UnitWorldPosition"); return sim.x, sim.y, sim.z end,
    UnitName = function() count("Unit:UnitName"); return "Bench" end,
    GetFactionName = function() count("Unit:GetFactionName"); return "Nuia" end,
}, { __index = function(_, k) return function() count("Unit:" .. k) end end })
api.Input = {
    GetMousePos = function() count("Input:GetMousePos"); return 500, 400 end,
    IsShiftKeyDown = function() count("Input:IsShiftKeyDown"); return false end,
    IsControlKeyDown = function() count("Input:IsControlKeyDown"); return false end,
}
api.Time = {
    GetLocalTime = function() count("Time:GetLocalTime"); return tostring(1797000000 + math.floor(sim.t / 1000)) end,
    TimeToDate = function(_, ts)
        count("Time:TimeToDate")
        return os.date("!*t", tonumber(ts))
    end,
}
api.Interface = setmetatable({
    CreateEmptyWindow = function(_, id) count("Interface:CreateEmptyWindow"); return newWidget("window", id) end,
    CreateWidget = function(_, kind, id) count("Interface:CreateWidget"); return newWidget(kind, id) end,
    CreateComboBox = function() count("Interface:CreateComboBox"); return newWidget("combo") end,
    GetScreenWidth = function() return 1920 end,
    GetScreenHeight = function() return 1080 end,
}, { __index = function(_, k) return function() count("Interface:" .. k) end end })
api.Bag = setmetatable({
    GetBagItemInfo = function(_, _, i) count("Bag:GetBagItemInfo"); local b = bagFrame.slots.btns[i]; return b and b.__info end,
    Capacity = function() count("Bag:Capacity"); return 150 end,
}, { __index = function(_, k) return function() count("Bag:" .. k) end end })
api.Cursor = stubTable("Cursor")
api.Chat = stubTable("Chat")
api.Player = stubTable("Player")

-- X2Util: distance from a camera 8m behind and 3m above the player.
X2Util = {
    ConvertWorldToScreen = function(_, x, y, z)
        count("X2Util:ConvertWorldToScreen")
        local cx = sim.x - math.sin(sim.heading) * 8
        local cy = sim.y - math.cos(sim.heading) * 8
        local cz = sim.z + 3
        local dx, dy, dz = x - cx, y - cy, z - cz
        return 960, 540, math.sqrt(dx * dx + dy * dy + dz * dz)
    end,
}

local function defaultTable(value)
    return setmetatable({}, { __index = function() return value end })
end
UIParent = newWidget("UIParent")
FONT_COLOR = defaultTable({ 1, 1, 1, 1 })
ALIGN = defaultTable(0)
ALIGN_LEFT, ALIGN_TOL, ALIGN_CENTER = 0, 0, 0
BUTTON_BASIC = defaultTable({})
BUTTON_LABEL_ON, BUTTON_LABEL_OFF = {}, {}
UIC = defaultTable(1)
W_CTRL = setmetatable({}, { __index = function(_, k) return function(id) count("W_CTRL." .. k); return newWidget(k, id) end end })
ADDON = {
    GetContent = function(_, id)
        count("ADDON:GetContent")
        if id == UIC.BAG then
            return bagFrame
        end
        return nil
    end,
    ShowContent = function() count("ADDON:ShowContent") end,
}
loadstring = loadstring or load
ESCMenu = { queue = {} }
-- Any other engine global function (ApplyTextColor, ...) is a counted no-op.
setmetatable(_G, { __index = function(_, k)
    if type(k) == "string" and k:match("^[A-Z][a-z]") then
        return function() count(k) end
    end
    return nil
end })

-- ---------------------------------------------------------------------------
-- Module loader (same as tests/support/env.lua)
-- ---------------------------------------------------------------------------
package.preload["api"] = function() return api end
local loaders = package.loaders or package.searchers
table.insert(loaders, 2, function(name)
    local relative = name:match("^WorldSatNav/(.+)$")
    if relative == nil then
        return "\n\tnot a WorldSatNav module '" .. name .. "'"
    end
    local path = root .. "/" .. relative .. ".lua"
    local chunk, err = loadfile(path)
    if chunk == nil then
        return "\n\t" .. tostring(err)
    end
    return chunk
end)

local realInfo = api.Log.Info
api.Log.Info = function(_, msg)
    realInfo()
    msg = tostring(msg)
    if msg:find("failed") or msg:find("error") or msg:find("Error") then
        errors[#errors + 1] = msg
    end
end

local main = require("WorldSatNav/main")
main.OnLoad()
assert(updateHandler, "addon did not register UPDATE")

local maprendering = require("WorldSatNav/ui/maprendering")
local eventbus = require("WorldSatNav/core/eventbus")
local TOPICS = require("WorldSatNav/core/eventtopics").topics

local DT = 16
local function frames(n)
    for _ = 1, n do
        simStep(DT)
        updateHandler(DT)
    end
end

local function trackSomething()
    local target = playerSextant()
    target.min_long = (target.min_long + 20) % 60
    target.min_lat = (target.min_lat + 15) % 60
    eventbus.TriggerEvent(TOPICS.tracking.custom, target, "Custom", false, "Bench target")
    frames(2)
end

local function stopTracking()
    eventbus.TriggerEvent(TOPICS.tracking.stop)
    frames(2)
end

local function openMap(mode)
    if not maprendering.MapUI:IsVisible() then
        maprendering.ToggleMap()
    end
    if mode ~= nil then
        maprendering.ForceSelectUIMode(mode)
    end
    frames(5)
end

local function closeMap()
    if maprendering.MapUI:IsVisible() then
        maprendering.ToggleMap()
    end
    frames(5)
end

local scenarios = {
    { "idle (map closed, no target)", function()
        closeMap(); stopTracking(); bagFrame.__visible = false
    end },
    { "tracking target (radar)", function()
        closeMap(); trackSomething()
    end },
    { "map open, maps mode, walking", function()
        stopTracking(); openMap("maps")
    end },
    { "map open, dawns mode + target", function()
        openMap("dawns"); trackSomething()
    end },
    { "map + bag open + target", function()
        openMap("maps"); trackSomething(); bagFrame.__visible = true
    end },
    { "tracking treasure map (tracker)", function()
        closeMap(); bagFrame.__visible = false
        eventbus.TriggerEvent(TOPICS.radar.setEnabled, false)
        local info = bagFrame.slots.btns[15].__info
        eventbus.TriggerEvent(TOPICS.tracking.start, info, "Map", false, "Map (1)")
        frames(2)
    end },
}

-- ---------------------------------------------------------------------------
-- Stress mode: BENCH_STRESS=<steps> runs random state changes instead of the timed
-- scenarios and fails if any update step or event watcher throws.
-- ---------------------------------------------------------------------------
local STRESS = tonumber(os.getenv("BENCH_STRESS"))
if STRESS ~= nil then
    local helpers = require("WorldSatNav/helpers")
    -- Event watcher errors only reach DevLog; surface them.
    helpers.DevLog = function(msg)
        msg = tostring(msg)
        if msg:find("error") or msg:find("failed") then
            errors[#errors + 1] = msg
        end
    end
    math.randomseed(tonumber(os.getenv("BENCH_SEED")) or 12345)
    local modes = { "maps", "ships", "events", "demos", "dawns", "timers" }
    local actions = {
        function() openMap(modes[math.random(#modes)]) end,
        function() closeMap() end,
        function() trackSomething() end,
        function() stopTracking() end,
        function() bagFrame.__visible = not bagFrame.__visible end,
        function() eventbus.TriggerEvent(TOPICS.bag.updated) end,
        function() eventbus.TriggerEvent(TOPICS.bag.itemRemoved) end,
        function() eventbus.TriggerEvent(TOPICS.radar.setEnabled, math.random() < 0.5) end,
        function()
            local slot = bagFrame.slots.btns[15 * math.random(10)]
            eventbus.TriggerEvent(TOPICS.tracking.start, slot.__info, "Map", false, "Map (1)")
        end,
        function()
            -- A treasure map is used up / a new one arrives.
            local slot = bagFrame.slots.btns[math.random(150)]
            if slot.__info and slot.__info.name == "Treasure Map with Coordinates" then
                slot.__info = nil
            else
                slot.__info = { name = "Treasure Map with Coordinates", longitudeDir = "E", longitudeDeg = 2,
                    longitudeMin = math.random(0, 59), longitudeSec = 5, latitudeDir = "S", latitudeDeg = 3,
                    latitudeMin = math.random(0, 59), latitudeSec = 7, grade = "rare" }
            end
            eventbus.TriggerEvent(TOPICS.bag.updated)
        end,
        function() sim.moving = not sim.moving end,
        function() eventbus.TriggerEvent(TOPICS.tracking.nextMap) end,
        function() eventbus.TriggerEvent(TOPICS.alert.show, { title = "Bench", countdownSeconds = math.random(0, 400),
            countUpTo5Minutes = math.random() < 0.3 }) end,
        function() eventbus.TriggerEvent(TOPICS.alert.hide) end,
        function()
            -- Unload, then load fresh module copies, as a UI reload does.
            main.OnUnload()
            for name in pairs(package.loaded) do
                if name:match("^WorldSatNav/") then package.loaded[name] = nil end
            end
            updateHandler = nil
            main = require("WorldSatNav/main")
            main.OnLoad()
            assert(updateHandler, "reload did not register UPDATE")
            maprendering = require("WorldSatNav/ui/maprendering")
            eventbus = require("WorldSatNav/core/eventbus")
            TOPICS = require("WorldSatNav/core/eventtopics").topics
            local h = require("WorldSatNav/helpers")
            h.DevLog = helpers.DevLog
        end,
    }
    local used = {}
    for step = 1, STRESS do
        local i = math.random(#actions)
        used[i] = (used[i] or 0) + 1
        local ok, err = pcall(actions[i])
        if not ok then
            errors[#errors + 1] = "action " .. i .. " at step " .. step .. ": " .. tostring(err)
        end
        frames(math.random(1, 40))
    end
    print(string.format("stress: %d steps, %d frames simulated", STRESS, math.floor(sim.t / DT)))
    local seen, unique = {}, 0
    for _, e in ipairs(errors) do
        if not seen[e] then seen[e] = true; unique = unique + 1; print("  ERROR " .. e) end
    end
    print(unique == 0 and "stress: no errors" or ("stress: " .. unique .. " distinct errors"))
    os.exit(unique == 0 and 0 or 1)
end

local results = {}
local totalTime, totalCalls = 0, 0
for _, sc in ipairs(scenarios) do
    local name, setup = sc[1], sc[2]
    if ONLY == nil or name:find(ONLY, 1, true) then
        setup()
        frames(200) -- warm up
        collectgarbage("collect")
        for k in pairs(calls) do calls[k] = nil end
        callTotal = 0
        local memBefore = collectgarbage("count")
        local t0 = os.clock()
        frames(FRAMES)
        local elapsed = os.clock() - t0
        local usPerFrame = elapsed / FRAMES * 1e6
        local callsPerFrame = callTotal / FRAMES
        totalTime = totalTime + usPerFrame
        totalCalls = totalCalls + callsPerFrame
        local top = {}
        for k, v in pairs(calls) do top[#top + 1] = { k, v } end
        table.sort(top, function(a, b) return a[2] > b[2] end)
        local parts = {}
        for i = 1, math.min(6, #top) do
            parts[#parts + 1] = string.format("%s=%.2f", top[i][1], top[i][2] / FRAMES)
        end
        results[#results + 1] = string.format("%-34s %8.2f us/frame  %7.2f engine calls/frame  (%s)",
            name, usPerFrame, callsPerFrame, table.concat(parts, " "))
    end
end
for _, line in ipairs(results) do print(line) end
if TRACE ~= nil then
    local list = {}
    for k, v in pairs(traceSites) do list[#list + 1] = { k, v } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    for i = 1, math.min(15, #list) do print(string.format("  %8d  %s", list[i][2], list[i][1])) end
end
print(string.format("%-34s %8.2f us/frame  %7.2f engine calls/frame", "SUM", totalTime, totalCalls))
if #errors > 0 then
    print("Errors logged during run:")
    local seen = {}
    for _, e in ipairs(errors) do
        if not seen[e] then seen[e] = true; print("  " .. e) end
    end
end

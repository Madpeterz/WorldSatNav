-- core/playerpos.lua: one engine read of the player's sextant per frame.
-- helpers/datetime.lua: uptime clock that never calls the engine.
return function(t, env)
    local function load()
        local api = env.reset({ now = 1700000000 })
        api._reads = 0
        api._pos = { longitude = "E", deg_long = 1, min_long = 2, sec_long = 3,
            latitude = "N", deg_lat = 4, min_lat = 5, sec_lat = 6 }
        api.Map = {
            GetPlayerSextants = function()
                api._reads = api._reads + 1
                return api._pos
            end,
        }
        return env.require("core/playerpos"), api
    end

    t.test("Get reads the engine once per frame", function()
        local playerpos, api = load()
        playerpos.NextFrame()
        local first = playerpos.Get()
        local second = playerpos.Get()
        t.eq(api._reads, 1)
        t.eq(first, second)
        t.eq(first.deg_long, 1)
    end)

    t.test("NextFrame makes Get read a fresh position", function()
        local playerpos, api = load()
        playerpos.NextFrame()
        playerpos.Get()
        api._pos = { longitude = "W", deg_long = 9, min_long = 0, sec_long = 0,
            latitude = "S", deg_lat = 9, min_lat = 0, sec_lat = 0 }
        playerpos.NextFrame()
        t.eq(playerpos.Get().deg_long, 9)
        t.eq(api._reads, 2)
    end)

    t.test("Get works before the first frame and passes nil through", function()
        local playerpos, api = load()
        api._pos = nil
        t.eq(playerpos.Get(), nil)
        t.eq(api._reads, 1)
    end)

    t.test("uptime advances with frame time and never reads the clock", function()
        local api = env.reset({ now = 1700000000 })
        local datetime = env.require("helpers/datetime")
        local clockReads = 0
        local realGet = api.Time.GetLocalTime
        api.Time.GetLocalTime = function(...)
            clockReads = clockReads + 1
            return realGet(...)
        end
        t.eq(datetime.GetUptimeSeconds(), 0)
        datetime.AdvanceCurrentTimestamp(250)
        datetime.AdvanceCurrentTimestamp(750)
        local readsAfterAdvance = clockReads
        t.near(datetime.GetUptimeSeconds(), 1, 1e-9)
        t.eq(clockReads, readsAfterAdvance, "GetUptimeSeconds read the clock")
        datetime.AdvanceCurrentTimestamp(-5)
        datetime.AdvanceCurrentTimestamp(nil)
        t.near(datetime.GetUptimeSeconds(), 1, 1e-9)
    end)
end

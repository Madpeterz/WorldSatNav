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

    t.test("frame counter wraps and still refreshes every frame", function()
        local playerpos, api = load()
        playerpos.NextFrame()
        playerpos.Get()
        -- Run past several wraps with no Get calls, then make sure a new frame reads again.
        for _ = 1, 2500 do
            playerpos.NextFrame()
        end
        api._pos = { longitude = "W", deg_long = 7, min_long = 0, sec_long = 0,
            latitude = "S", deg_lat = 7, min_lat = 0, sec_lat = 0 }
        t.eq(playerpos.Get().deg_long, 7)
        -- Calling Get on every frame across a wrap reads once per frame.
        local before = api._reads
        for _ = 1, 1200 do
            playerpos.NextFrame()
            playerpos.Get()
            playerpos.Get()
        end
        t.eq(api._reads - before, 1200)
    end)

    t.test("a position cached exactly one wrap ago is not reused", function()
        local playerpos, api = load()
        playerpos.NextFrame()
        playerpos.Get()
        for _ = 1, 1000 do
            playerpos.NextFrame()
        end
        api._pos = { longitude = "E", deg_long = 3, min_long = 0, sec_long = 0,
            latitude = "N", deg_lat = 3, min_lat = 0, sec_lat = 0 }
        t.eq(playerpos.Get().deg_long, 3)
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
        t.eq(datetime.GetUptimeSeconds(), 0, "counts whole seconds only")
        datetime.AdvanceCurrentTimestamp(750)
        local readsAfterAdvance = clockReads
        t.eq(datetime.GetUptimeSeconds(), 1)
        t.eq(clockReads, readsAfterAdvance, "GetUptimeSeconds read the clock")
        datetime.AdvanceCurrentTimestamp(-5)
        datetime.AdvanceCurrentTimestamp(nil)
        t.eq(datetime.GetUptimeSeconds(), 1)
        datetime.AdvanceCurrentTimestamp(2600)
        t.eq(datetime.GetUptimeSeconds(), 3)
    end)

    -- Lua here uses doubles, so this cannot reproduce the engine's float32 rounding;
    -- it checks that the whole-second counter stays exact over a long run.
    t.test("uptime counts whole seconds over two weeks of frames", function()
        env.reset({ now = 1700000000 })
        local datetime = env.require("helpers/datetime")
        for _ = 1, 14 * 86400 do
            datetime.AdvanceCurrentTimestamp(1000)
        end
        t.eq(datetime.GetUptimeSeconds(), 14 * 86400)
        for _ = 1, 125 do
            datetime.AdvanceCurrentTimestamp(16)
        end
        t.eq(datetime.GetUptimeSeconds(), 14 * 86400 + 2)
    end)
end

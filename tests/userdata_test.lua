-- helpers/userdata.lua: player data lives in .data/, older data/ copies move across once.
return function(t, env)
    local NEW = "WorldSatNav/.data/timers.dat"
    local OLD = "WorldSatNav/data/timers.dat"

    local function load()
        local api = env.reset({ now = 1792990123 })
        return env.require("helpers/userdata"), api
    end

    t.test("writes and reads in the .data folder", function()
        local userdata, api = load()
        userdata.Write("timers.dat", { { name = "Farm" } })
        t.eq(api._files[NEW][1].name, "Farm")
        t.isnil(api._files[OLD])
        t.eq(userdata.Read("timers.dat")[1].name, "Farm")
    end)

    t.test("nothing saved anywhere reads as nil", function()
        local userdata = load()
        t.isnil(userdata.Read("timers.dat"))
    end)

    t.test("a file from an older version is moved from data/ to .data/", function()
        local userdata, api = load()
        api._files[OLD] = { { name = "Farm" } }
        t.eq(userdata.Read("timers.dat")[1].name, "Farm")
        t.eq(api._files[NEW][1].name, "Farm", "copied to .data")
        t.isnil(next(api._files[OLD]), "old copy blanked once the new one reads back")
        t.eq(userdata.Read("timers.dat")[1].name, "Farm", "still there on the next load")
    end)

    t.test("moving an old file works without next (missing from the game sandbox)", function()
        local userdata, api = load()
        api._files[OLD] = { { name = "Farm" } }
        local savedNext = next
        next = nil
        local ok, rows = pcall(userdata.Read, "timers.dat")
        next = savedNext
        t.truthy(ok, tostring(rows))
        t.eq(rows[1].name, "Farm")
        t.eq(api._files[NEW][1].name, "Farm")
    end)

    t.test("a failing move still returns the old data and never throws", function()
        local userdata, api = load()
        api._files[OLD] = { { name = "Farm" } }
        api.File.Write = function()
            error("disk on fire")
        end
        local ok, rows = pcall(userdata.Read, "timers.dat")
        t.truthy(ok, tostring(rows))
        t.eq(rows[1].name, "Farm")
        t.eq(api._files[OLD][1].name, "Farm", "old copy kept")
    end)

    t.test(".data wins over an old copy in data/", function()
        local userdata, api = load()
        api._files[NEW] = { { name = "New" } }
        api._files[OLD] = { { name = "Old" } }
        t.eq(userdata.Read("timers.dat")[1].name, "New")
        t.eq(api._files[OLD][1].name, "Old", "old copy left alone")
    end)

    t.test("an emptied .data file does not bring old data back", function()
        local userdata, api = load()
        api._files[OLD] = { { name = "Farm" } }
        userdata.Read("timers.dat")
        userdata.Write("timers.dat", {})
        local rows = userdata.Read("timers.dat")
        t.truthy(rows == nil or next(rows) == nil)
    end)

    t.test("the old copy is kept when .data can't be written", function()
        local userdata, api = load()
        api._files[OLD] = { { name = "Farm" } }
        api.File.Write = function(_, path, tbl)
            if path ~= NEW then
                api._files[path] = tbl
            end
        end
        t.eq(userdata.Read("timers.dat")[1].name, "Farm")
        t.eq(api._files[OLD][1].name, "Farm")
    end)
end

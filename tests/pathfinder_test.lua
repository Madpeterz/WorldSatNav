-- features/pathfinder.lua: "path|||" input parsing and stepping through the points.
return function(t, env)
    local DEG = "\194\176"

    local function load()
        env.reset({})
        local eventbus = env.require("core/eventbus")
        local topics = env.require("core/eventtopics").topics
        local pathfinder = env.require("features/pathfinder")
        pathfinder.OnLoad()
        local tracked = {}
        local stops = 0
        eventbus.WatchEvent(topics.tracking.custom, function(sextant, name, _, displayName)
            table.insert(tracked, { sextant = sextant, name = name, displayName = displayName })
        end, "test")
        eventbus.WatchEvent(topics.tracking.stop, function()
            stops = stops + 1
        end, "test")
        local function flush()
            eventbus.ProcessDeferredEvents(100)
        end
        local function trigger(topic, ...)
            eventbus.TriggerEvent(topic, ...)
            flush()
        end
        return {
            pathfinder = pathfinder,
            topics = topics,
            tracked = tracked,
            trigger = trigger,
            stops = function() return stops end,
        }
    end

    t.test("recognises the path prefix in any case, ignoring leading spaces", function()
        local pathfinder = load().pathfinder
        t.truthy(pathfinder.IsPathInput("path|||1 2 3 N, 4 5 6 E"))
        t.truthy(pathfinder.IsPathInput("  PATH|||"))
        t.truthy(not pathfinder.IsPathInput("33 12 10 N, 120 3 4 E"))
        t.truthy(not pathfinder.IsPathInput(nil))
    end)

    t.test("parses a comma separated list of sextants in degree format", function()
        local pathfinder = load().pathfinder
        local input = "path|||33" .. DEG .. "12'10\" N, 120" .. DEG .. "03'04\" E, 5" .. DEG .. "0'59\" S, 7" .. DEG .. "8'9\" W"
        local points = pathfinder.ParsePath(input)
        t.eq(#points, 2)
        t.eq(points[1].latitude, "N")
        t.eq(points[1].deg_lat, 33)
        t.eq(points[1].min_lat, 12)
        t.eq(points[1].sec_lat, 10)
        t.eq(points[1].longitude, "E")
        t.eq(points[1].deg_long, 120)
        t.eq(points[1].min_long, 3)
        t.eq(points[1].sec_long, 4)
        t.eq(points[2].latitude, "S")
        t.eq(points[2].sec_lat, 59)
        t.eq(points[2].longitude, "W")
        t.eq(points[2].deg_long, 7)
    end)

    t.test("parses plain space separated sextants with lower case directions", function()
        local pathfinder = load().pathfinder
        local points = pathfinder.ParsePath("path|||1 2 3 n 4 5 6 e;10 20 30 s, 40 50 0 w\n7 7 7 N 8 8 8 E")
        t.eq(#points, 3)
        t.eq(points[2].deg_lat, 10)
        t.eq(points[2].latitude, "S")
        t.eq(points[3].sec_long, 8)
    end)

    t.test("input with no sextants yields no points and tracks nothing", function()
        local env2 = load()
        t.eq(#env2.pathfinder.ParsePath("path|||hello"), 0)
        env2.trigger(env2.topics.pathfinder.start, "path|||hello")
        t.eq(#env2.tracked, 0)
        local index, total = env2.pathfinder.GetProgress()
        t.eq(index, 0)
        t.eq(total, 0)
    end)

    t.test("start tracks the first point, next walks the list, last next stops", function()
        local s = load()
        s.trigger(s.topics.pathfinder.start, "path|||1 2 3 N, 4 5 6 E, 7 8 9 S, 10 11 12 W")
        t.eq(#s.tracked, 1)
        t.eq(s.tracked[1].name, "Path")
        t.eq(s.tracked[1].displayName, "Path 1/2")
        t.eq(s.tracked[1].sextant.deg_lat, 1)

        s.trigger(s.topics.tracking.nextPath)
        t.eq(#s.tracked, 2)
        t.eq(s.tracked[2].displayName, "Path 2/2 (last)")
        t.eq(s.tracked[2].sextant.deg_lat, 7)

        s.trigger(s.topics.tracking.nextPath)
        t.eq(#s.tracked, 2)
        t.eq(s.stops(), 1)
        local index, total = s.pathfinder.GetProgress()
        t.eq(total, 0)
        t.eq(index, 0)
    end)

    t.test("tracking something else drops the path", function()
        local s = load()
        s.trigger(s.topics.pathfinder.start, "path|||1 2 3 N, 4 5 6 E, 7 8 9 S, 10 11 12 W")
        s.trigger(s.topics.tracking.start, { deg_lat = 1 }, "Demo", true)
        local _, total = s.pathfinder.GetProgress()
        t.eq(total, 0)
        s.trigger(s.topics.tracking.nextPath)
        t.eq(#s.tracked, 1)
    end)

    t.test("closing the tracker drops the path", function()
        local s = load()
        s.trigger(s.topics.pathfinder.start, "path|||1 2 3 N, 4 5 6 E")
        s.trigger(s.topics.tracking.stop)
        local _, total = s.pathfinder.GetProgress()
        t.eq(total, 0)
    end)
end

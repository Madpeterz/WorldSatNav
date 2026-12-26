-- ui/maplayout.lua: window layouts and what part of the map each zoom level shows.
return function(t, env)
    local function load()
        env.reset({ now = 1700000000 })
        return env.require("ui/maplayout")
    end

    t.test("Pick only returns the wide layout for true", function()
        local maplayout = load()
        t.eq(maplayout.Pick(true), maplayout.wide)
        t.eq(maplayout.Pick(false), maplayout.standard)
        t.eq(maplayout.Pick(nil), maplayout.standard)
    end)

    t.test("views fit their texture and wide views are not stretched", function()
        local maplayout = load()
        for _, layout in ipairs({ maplayout.standard, maplayout.wide }) do
            for index, level in ipairs(layout.levels) do
                t.eq(level.level, index - 1)
                t.eq(level.viewWidth <= level.width and level.viewHeight <= level.height, true)
            end
        end
        for _, level in ipairs(maplayout.wide.levels) do
            local scaleX = maplayout.wide.mapWidth / level.viewWidth
            local scaleY = maplayout.wide.mapHeight / level.viewHeight
            t.eq(math.abs(scaleX / scaleY - 1) < 0.01, true)
        end
    end)

    t.test("wide zoom 1 shows the whole map width", function()
        local level = load().wide.levels[1]
        t.eq(level.viewWidth, level.width)
    end)

    t.test("wide zoom 0 shows the whole map, unstretched and inside the frame", function()
        local maplayout = load()
        local wide = maplayout.wide
        local level = wide.levels[wide.minZoom + 1]
        t.eq(level.level, wide.minZoom)
        t.eq(level.viewWidth, level.width)
        t.eq(level.viewHeight, level.height)
        local scaleX = wide.mapWidth / level.viewWidth
        local scaleY = wide.mapHeight / level.viewHeight
        t.eq(math.abs(scaleX / scaleY - 1) < 0.01, true)
        t.eq(maplayout.standard.levels[maplayout.standard.minZoom + 1].level, 0)
    end)

    t.test("a spot keeps its map fraction between zoom 0 and the other levels", function()
        local maplayout = load()
        local full, first = maplayout.wide.levels[0], maplayout.wide.levels[1]
        local x, y = maplayout.FromNormalized(full, maplayout.ToNormalized(first, 200, 300))
        t.eq(x, 570)
        t.eq(y, 300)
        -- the same shift the icons get from the zero point
        t.eq(full.zeroPointX - first.zeroPointX, x - 200)
        t.eq(maplayout.ToNormalized(full, 0, 0) < 0, true)
    end)

    t.test("wide side panel buttons stay between the map and the window edge", function()
        local wide = load().wide
        local mapRight = wide.mapX + wide.mapWidth + wide.mapFrameBorder
        for index = 1, 6 do
            local x = wide.modeButtonPosition(index)
            t.eq(x > mapRight and x + wide.modeButtonSize[1] < wide.windowWidth, true)
        end
        for level = wide.minZoom, #wide.levels - 1 do
            local x = wide.zoomButtonPosition(level)
            t.eq(x > mapRight and x + wide.zoomButtonSize < wide.windowWidth, true)
        end
        for _, position in pairs(wide.toolButtonPositions(6)) do
            t.eq(position[1] > mapRight and position[1] + wide.toolButtonSize < wide.windowWidth, true)
        end
    end)

    t.test("a full list page with its page buttons fits the map frame", function()
        local wide = load().wide
        local scale = 1.25 -- the default uiDrawScale; list rows are in screen pixels
        -- header, 8 rows (the lists' page size), then a 10px gap and 30px buttons
        local bottom = (wide.listArea.y * scale) + 30 + (8 * wide.listArea.rowHeight) + 10 + 30
        t.eq(bottom <= (wide.mapY + wide.mapHeight) * scale, true)
        t.eq(wide.listArea.x + wide.listArea.width <= wide.mapX + wide.mapWidth, true)
    end)
end

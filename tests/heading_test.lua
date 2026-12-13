-- core/heading.lua: camera heading from screen projection, movement fallback, freelook.
return function(t, env)
    local function load()
        env.reset({ now = 1700000000 })
        return env.require("core/heading")
    end

    -- A camera CAM_BACK metres behind the player at bearing yaw, CAM_UP metres up.
    -- project() returns screenX, screenY, distance like X2Util:ConvertWorldToScreen.
    local CAM_BACK, CAM_UP = 10, 3
    local function camera(state)
        return function(x, y, z)
            local r = math.rad(state.yaw)
            local fx, fy = math.sin(r), math.cos(r)
            local rx, ry = math.cos(r), -math.sin(r)
            local cx, cy, cz = state.px - CAM_BACK * fx, state.py - CAM_BACK * fy, state.pz + CAM_UP
            local dx, dy, dz = x - cx, y - cy, z - cz
            local depth = dx * fx + dy * fy
            if depth <= 0 then
                return 0, 0, -1
            end
            return 960 + 800 * (dx * rx + dy * ry) / depth, 540 + 800 * dz / depth,
                math.sqrt(dx * dx + dy * dy + dz * dz)
        end
    end

    -- Moves the player step metres along bearing deg.
    local function walk(state, deg, step)
        local r = math.rad(deg)
        state.px = state.px + step * math.sin(r)
        state.py = state.py + step * math.cos(r)
    end

    local function newState(yaw)
        return { px = 1000, py = 2000, pz = 50, yaw = yaw }
    end

    t.test("CameraBearing reads the camera yaw at every angle", function()
        local heading = load()
        for _, yaw in ipairs({ 0, 45, 90, 135, 180, 225, 270, 315, 359 }) do
            local state = newState(yaw)
            local b = heading.CameraBearing(camera(state), state.px, state.py, state.pz)
            t.near(heading.SignedDiff(b, yaw), 0, 1, "yaw " .. yaw)
        end
    end)

    t.test("CameraBearing is nil when points are off screen or projection fails", function()
        local heading = load()
        t.isnil(heading.CameraBearing(function() return 0, 0, -1 end, 0, 0, 0))
        t.isnil(heading.CameraBearing(function() error("no X2Util") end, 0, 0, 0))
        t.isnil(heading.CameraBearing(function() return nil end, 0, 0, 0))
        -- Top-down camera: every point the same distance.
        t.isnil(heading.CameraBearing(function() return 1, 1, 20 end, 0, 0, 0))
    end)

    t.test("standing uses the camera", function()
        local heading = load()
        local state = newState(120)
        local tracker = heading.New({ project = camera(state) })
        local h, source = tracker:Update(state.px, state.py, state.pz)
        t.near(h, 120, 1)
        t.eq(source, "camera")
        state.yaw = 200
        h, source = tracker:Update(state.px, state.py, state.pz)
        t.near(h, 200, 1)
        t.eq(source, "camera")
    end)

    t.test("walking forward, strafing and backpedalling keep the camera", function()
        local heading = load()
        local state = newState(90)
        local tracker = heading.New({ project = camera(state) })
        tracker:Update(state.px, state.py, state.pz)
        for _, offset in ipairs({ 0, 90, -90, 180 }) do
            for _ = 1, 4 do
                walk(state, 90 + offset, 2)
                local h, source = tracker:Update(state.px, state.py, state.pz)
                t.eq(source, "camera", "offset " .. offset)
                t.near(h, 90, 1)
            end
        end
    end)

    t.test("freelook while walking falls back to movement", function()
        local heading = load()
        local state = newState(0)
        local tracker = heading.New({ project = camera(state) })
        tracker:Update(state.px, state.py, state.pz)
        -- Walking east while the camera swings about (left-mouse freelook).
        local yaws = { 10, 160, 300, 45, 200, 330 }
        local h, source
        for i = 1, #yaws do
            state.yaw = yaws[i]
            walk(state, 90, 2)
            h, source = tracker:Update(state.px, state.py, state.pz)
        end
        t.eq(source, "movement")
        t.near(h, 90, 1)
        t.truthy(tracker.detached)
    end)

    t.test("camera parked to one side while walking straight falls back to movement", function()
        local heading = load()
        local state = newState(40)
        local tracker = heading.New({ project = camera(state) })
        tracker:Update(state.px, state.py, state.pz)
        local h, source
        for _ = 1, 4 do
            walk(state, 90, 2)
            h, source = tracker:Update(state.px, state.py, state.pz)
        end
        t.eq(source, "movement")
        t.near(h, 90, 1)
    end)

    t.test("after stopping the camera is used again", function()
        local heading = load()
        local state = newState(0)
        local tracker = heading.New({ project = camera(state) })
        tracker:Update(state.px, state.py, state.pz)
        for _, yaw in ipairs({ 10, 160, 300, 45 }) do
            state.yaw = yaw
            walk(state, 90, 2)
            tracker:Update(state.px, state.py, state.pz)
        end
        t.eq(select(2, tracker:Get()), "movement")
        state.yaw = 250
        local h, source
        for _ = 1, 12 do
            h, source = tracker:Update(state.px, state.py, state.pz)
        end
        t.eq(source, "camera")
        t.near(h, 250, 1)
    end)

    t.test("without a camera the movement bearing is used", function()
        local heading = load()
        local tracker = heading.New({ project = function() return nil end })
        local x, y = 0, 0
        t.isnil(tracker:Update(x, y, 0))
        local h, source = tracker:Update(x + 2, y, 0)
        t.near(h, 90, 0.01)
        t.eq(source, "movement")
        -- Short steps below the anchor distance keep the last bearing.
        h = tracker:Update(x + 2, y + 1, 0)
        t.near(h, 90, 0.01)
        h = tracker:Update(x + 2, y + 2, 0)
        t.near(h, 0, 0.01)
    end)

    t.test("a teleport resets the movement bearing", function()
        local heading = load()
        local tracker = heading.New()
        tracker:Update(0, 0, 0)
        t.near(tracker:Update(0, 2, 0), 0, 0.01)
        local h, source = tracker:Update(5000, 5000, 0)
        t.isnil(h)
        t.isnil(source)
    end)

    t.test("Classify groups movement around the camera", function()
        local heading = load()
        t.eq(heading.Classify(5), "ahead")
        t.eq(heading.Classify(-25), "ahead")
        t.eq(heading.Classify(95), "right")
        t.eq(heading.Classify(-80), "left")
        t.eq(heading.Classify(170), "back")
        t.eq(heading.Classify(-165), "back")
        t.eq(heading.Classify(45), "off")
        t.eq(heading.Classify(135), "off")
    end)
end

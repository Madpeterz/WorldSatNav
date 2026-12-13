-- Player heading: camera direction first, movement direction as fallback.
--
-- Camera heading comes from X2Util:ConvertWorldToScreen (x, y, z -> screenX, screenY,
-- distance). Points STEP metres east/west/north/south of the player are projected: the
-- camera sits behind the player, so points ahead are further from it, and the distance
-- differences give the camera's forward direction.
--
-- Movement heading is the bearing from an anchor point once the player is
-- MOVE_MIN metres away from it (as GPS did before).
--
-- Choosing between them:
--   standing             -> camera (movement says nothing new)
--   moving               -> compare each movement bearing with the camera:
--                           ahead / right / left / back within ALIGN_TOL degrees means
--                           the camera is the facing (forward, strafe, backpedal).
--                           If 2 of the last 3 agree on one of those, trust the camera;
--                           otherwise the camera is detached (left-mouse freelook, or
--                           parked to one side) and the movement bearing is used.
--   no camera reading    -> movement (last known)
-- In game tests: right-mouse steering kept the camera within ~30 degrees of movement;
-- left-mouse freelook scattered it at random (mean 94 degrees).
--
-- World axes: x = East, y = North; bearings in degrees, 0 = North, clockwise.

local Heading = {}

local STEP = 2               -- metres: offset of the projected points
local MIN_SPREAD = 0.2       -- metres: smaller distance differences mean a top-down camera
local MOVE_MIN = 1.5         -- metres from the anchor before a movement bearing is taken
local TELEPORT = 500         -- metres: a jump this large resets movement tracking
local ALIGN_TOL = 30         -- degrees around ahead / right / left / back
local WINDOW = 3             -- movement samples compared with the camera
local AGREE = 2              -- samples in WINDOW that must agree to trust the camera
local STOP_UPDATES = 12      -- updates without a movement sample before "standing"

local function atan2(y, x)
	if math.atan2 then
		return math.atan2(y, x)
	end
	if x > 0 then
		return math.atan(y / x)
	elseif x < 0 and y >= 0 then
		return math.atan(y / x) + math.pi
	elseif x < 0 then
		return math.atan(y / x) - math.pi
	elseif y > 0 then
		return math.pi / 2
	elseif y < 0 then
		return -math.pi / 2
	end
	return 0
end

local function bearing(east, north)
	local deg = atan2(east, north) * 180 / math.pi
	return (deg % 360 + 360) % 360
end
Heading.Bearing = bearing

-- Signed difference to - from, in -180..180 (positive = clockwise / to the right).
local function signedDiff(from, to)
	return ((to - from) % 360 + 540) % 360 - 180
end
Heading.SignedDiff = signedDiff

-- "ahead", "right", "left", "back", or "off" for a movement bearing relative to the camera.
local function classify(diff)
	local a = math.abs(diff)
	if a <= ALIGN_TOL then
		return "ahead"
	elseif a >= 180 - ALIGN_TOL then
		return "back"
	elseif math.abs(diff - 90) <= ALIGN_TOL then
		return "right"
	elseif math.abs(diff + 90) <= ALIGN_TOL then
		return "left"
	end
	return "off"
end
Heading.Classify = classify

--[[
	Camera bearing at a world position.
	@param project (function) project(x, y, z) -> screenX, screenY, distance (or nil)
	@returns (number|nil) bearing in degrees, nil when the camera cannot be read
]]
function Heading.CameraBearing(project, x, y, z)
	local function dist(px, py)
		local ok, _, _, d = pcall(project, px, py, z)
		d = ok and tonumber(d) or nil
		if d == nil or d <= 0 then
			return nil
		end
		return d
	end
	local e, w = dist(x + STEP, y), dist(x - STEP, y)
	local n, s = dist(x, y + STEP), dist(x, y - STEP)
	if e == nil or w == nil or n == nil or s == nil then
		return nil
	end
	local fx, fy = e - w, n - s
	if math.abs(fx) + math.abs(fy) < MIN_SPREAD then
		return nil
	end
	return bearing(fx, fy)
end

--[[
	Creates a tracker.
	@param opts (table|nil) { project = function(x, y, z) -> sx, sy, dist } (nil: movement only)
]]
function Heading.New(opts)
	opts = opts or {}
	local self = {
		project = opts.project,
		anchor = nil,
		moveBearing = nil,
		camBearing = nil,
		samples = {},           -- recent classify() results, newest last
		sinceMove = STOP_UPDATES,
		heading = nil,
		source = nil,           -- "camera" | "movement" | nil
		detached = false,       -- camera judged detached from facing while moving
	}

	local function pushSample(class)
		local samples = self.samples
		samples[#samples + 1] = class
		if #samples > WINDOW then
			table.remove(samples, 1)
		end
	end

	-- True when AGREE of the recent samples share one aligned class.
	local function cameraAttached()
		local counts = {}
		for i = 1, #self.samples do
			local c = self.samples[i]
			if c ~= "off" then
				counts[c] = (counts[c] or 0) + 1
				if counts[c] >= AGREE then
					return true
				end
			end
		end
		-- Too few samples to judge: trust the camera unless the only ones are "off".
		if #self.samples < AGREE then
			return #self.samples == 0 or self.samples[#self.samples] ~= "off"
		end
		return false
	end

	--[[
		Feed one position (call regularly, e.g. every ~80 ms).
		@returns (number|nil, string|nil) heading, source
	]]
	function self.Update(_, x, y, z)
		if x == nil or y == nil then
			return self.heading, self.source
		end
		z = z or 0

		-- Movement bearing from the anchor.
		local newMove = nil
		if self.anchor == nil then
			self.anchor = { x = x, y = y }
		else
			local dx, dy = x - self.anchor.x, y - self.anchor.y
			local d2 = dx * dx + dy * dy
			if d2 > TELEPORT * TELEPORT then
				self.anchor = { x = x, y = y }
				self.moveBearing = nil
				self.samples = {}
			elseif d2 >= MOVE_MIN * MOVE_MIN then
				newMove = bearing(dx, dy)
				self.moveBearing = newMove
				self.anchor = { x = x, y = y }
			end
		end

		-- Camera bearing.
		local cam = nil
		if self.project ~= nil then
			cam = Heading.CameraBearing(self.project, x, y, z)
		end
		self.camBearing = cam

		if newMove ~= nil then
			self.sinceMove = 0
			if cam ~= nil then
				pushSample(classify(signedDiff(cam, newMove)))
			end
		else
			self.sinceMove = self.sinceMove + 1
			if self.sinceMove == STOP_UPDATES then
				-- Stopped: the next walk is judged afresh.
				self.samples = {}
			end
		end
		local moving = self.sinceMove < STOP_UPDATES

		if cam ~= nil and not (moving and not cameraAttached()) then
			self.heading, self.source, self.detached = cam, "camera", false
		elseif self.moveBearing ~= nil then
			self.heading, self.source = self.moveBearing, "movement"
			self.detached = cam ~= nil
		else
			self.heading, self.source, self.detached = cam, cam and "camera" or nil, false
		end
		return self.heading, self.source
	end

	function self.Get(_)
		return self.heading, self.source
	end

	function self.Reset(_)
		self.anchor, self.moveBearing, self.camBearing = nil, nil, nil
		self.samples, self.sinceMove = {}, STOP_UPDATES
		self.heading, self.source, self.detached = nil, nil, false
	end

	return self
end

return Heading

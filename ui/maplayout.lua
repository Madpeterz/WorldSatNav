-- Main window layouts: the tall standard window with the button strip hanging off
-- its right edge, and a wide one shaped like the game's own world map with the
-- buttons in a panel inside the window. All sizes are before uiDrawScale.
local coordinates = require("WorldSatNav/core/coordinates")

local maplayout = {}

local BASE = coordinates.BASE_RENDER
local ZOOM3_EXTRA_LEFT = 25

local STANDARD_MAP_WIDTH = 473
local STANDARD_MAP_HEIGHT = 509
local WIDE_MAP_WIDTH = 740
local WIDE_MAP_HEIGHT = 446

-- viewWidth/viewHeight: the part of the texture visible at once at this level.
local function DownscaledLevel(level, texture, width, height, zoomfactor, divisor)
	return {
		level = level, texture = texture, width = width, height = height, zoomfactor = zoomfactor,
		viewWidth = math.floor(width / (zoomfactor + 1)),
		viewHeight = math.floor(height / (zoomfactor + 1)),
		-- Only the downscaled levels (divisor > 1) drop the left strip.
		zeroPointX = (BASE.zeroPointX - (divisor > 1 and ZOOM3_EXTRA_LEFT or 0)) / divisor,
		zeroPointY = BASE.zeroPointY / divisor,
		XCordScale = BASE.XCordScale / divisor,
		YCordScale = BASE.YCordScale / divisor,
	}
end

local standardLevels = {
	DownscaledLevel(0, "ns-zoom-0.png", 473, 507, 0, 8),
	DownscaledLevel(1, "ns-zoom-1.png", 948, 1017, 2, 4),
	DownscaledLevel(2, "ns-zoom-2.png", 1897, 2023, 4, 2),
	DownscaledLevel(3, "ns-zoom-3.png", 3819, 4047, 8, 1),
	-- ns-zoom-4.png is 5092x5429, exactly 4/3 of ns-zoom-3 (divisor 0.75).
	-- Height 5396 = 4/3 * 4047 to match level 3's logical extent. zoomfactor
	-- 11 -> viewWidth 5092/12 = 424 px, the same view width as level 3, so
	-- both show their texture 1:1 and level 4 is 1.33x closer.
	DownscaledLevel(4, "ns-zoom-4.png", 5092, 5396, 11, 0.75),
}

-- The wide view shows more of the map sideways at the same magnification.
local function WidenLevel(level)
	level.viewWidth = math.min(level.width, math.floor(level.viewWidth * WIDE_MAP_WIDTH / STANDARD_MAP_WIDTH))
	level.viewHeight = math.min(level.height, math.floor(level.viewWidth * WIDE_MAP_HEIGHT / WIDE_MAP_WIDTH))
	return level
end

local wideLevels = {
	-- Fully zoomed out the whole map width fills the view (pan up/down for the
	-- rest). ns-zoom-0 would be blurry stretched that far, so use ns-zoom-1.
	WidenLevel(DownscaledLevel(0, "ns-zoom-1.png", 948, 1017, 0, 4)),
	WidenLevel(DownscaledLevel(1, "ns-zoom-1.png", 948, 1017, 2, 4)),
	WidenLevel(DownscaledLevel(2, "ns-zoom-2.png", 1897, 2023, 4, 2)),
	WidenLevel(DownscaledLevel(3, "ns-zoom-3.png", 3819, 4047, 8, 1)),
	WidenLevel(DownscaledLevel(4, "ns-zoom-4.png", 5092, 5396, 11, 0.75)),
}

maplayout.standard = {
	windowWidth = 484,
	windowHeight = 522,
	mapWidth = STANDARD_MAP_WIDTH,
	mapHeight = STANDARD_MAP_HEIGHT,
	mapX = 5,
	mapY = 4,
	levels = standardLevels,
	background = "mainuibackground3.png",
	settingsBackground = "settingsbackground2.png",
	buttonTextures = { active = "button_active.png", ready = "button_ready.png" },
	settingsButtonTextures = { active = "button_active_settings.png", ready = "button_ready_settings.png" },
	modeButtonSize = { 62, 25 },
	modeLabelOffset = { 10, 0 },
	modeLabelColor = { 0, 0, 0 },
	toolButtonSize = 25,
	toolTextures = { settings = "ui/settings.png", myPos = "ui/mypos.png", goto_ = "ui/goto.png" },
	showMenuBackground = true, -- the button strip needs its own background
	-- One column of mode buttons, settings / my location under them, goto below.
	modeButtonPosition = function(index)
		return 470, 128 + (25 * (index - 1))
	end,
	toolButtonPositions = function(modeButtonCount)
		local y = 128 + (25 * modeButtonCount)
		return { settings = { 478, y }, myPos = { 508, y }, goto_ = { 478, y + 30 } }
	end,
}

-- Styled after the game's own map window: torn parchment, checkbox rows with
-- icons, square tool tiles, action buttons and a small zoom row in the side panel.
maplayout.wide = {
	windowWidth = 932,
	windowHeight = 522,
	mapWidth = WIDE_MAP_WIDTH,
	mapHeight = WIDE_MAP_HEIGHT,
	mapX = 18,
	mapY = 34,
	levels = wideLevels,
	background = "mainuibackgroundwide5.png",
	settingsBackground = "mainuibackgroundwide5.png",
	mapFrameTexture = "mapframewide4.png",
	-- Shown in the map's place on the settings page, and behind lists and forms.
	settingsFrameTexture = "settingspanelwide.png",
	pageFrameTexture = "pagepanelwide.png",
	buttonTextures = { active = "check_on2.png", ready = "check_off2.png" },
	settingsButtonTextures = { active = "check_on2.png", ready = "check_off2.png" },
	settingsBackTexture = "back_arrow.png", -- the "back" row is not a tab, so no check box
	modeButtonSize = { 142, 20 }, -- clickable row; the box itself is modeCheckSize
	modeCheckSize = 14,
	modeLabelOffset = { 39, -2 },
	settingsLabelOffset = { 18, -2 }, -- settings tabs have no icon
	modeLabelColor = { 0.40, 0.26, 0.09 },
	toolButtonSize = 26,
	toolTextures = { settings = "panel/tool_settings.png", myPos = "panel/tool_mypos.png", goto_ = "panel/tool_goto.png" },
	showMenuBackground = false,
	-- Bottom of the panel, top down: feature buttons, tools, zoom. The feature row is
	-- empty in some modes, so it goes first and leaves no hole between the others.
	-- Feature buttons (New timer / List timers, Import / List demos) sit side by side
	-- in the panel. Offsets from the window's top left.
	actionButtonPositions = { left = { 776, 410 }, right = { 849, 410 } },
	-- Under the mode list: the Dawns pickers or the Go to / share code box.
	panelSlot = { x = 776, y = 184, width = 138 },
	-- Lists fill the map frame; forms are shifted into the middle of it.
	listArea = { x = 34, y = 40, width = 708, rowHeight = 60 },
	formOffset = { 138, 30 },
	-- Title bar, map frame, panel texts, icons and zoom buttons only exist in this layout.
	hasPanel = true,
	mapFrameBorder = 3,
	titlePosition = { 288, 5 },
	titleWidth = 200,
	panelHeaderPosition = { 776, 20 },
	panelCloseSize = 16,
	panelClosePosition = { 908, 8 },
	modeIconSize = 18,
	modeIconOffset = { 18, 1 }, -- from the mode row's top left
	helpPosition = { 20, 484 },
	zoomLabelPosition = { 786, 475 },
	zoomButtonSize = 15,
	zoomDigitOffset = { 4, -4.5 },
	zoomButtonPosition = function(level)
		return 823 + (16.5 * level), 479.5
	end,
	modeButtonPosition = function(index)
		return 776, 44 + (20 * (index - 1))
	end,
	toolButtonPositions = function()
		return { settings = { 792, 443 }, myPos = { 832, 443 }, goto_ = { 872, 443 } }
	end,
}

function maplayout.Pick(wide)
	return wide == true and maplayout.wide or maplayout.standard
end

return maplayout

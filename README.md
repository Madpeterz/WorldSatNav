# WorldSatNav

Even now im still lost

## With thanks to

### Players
Zelight - Known good locations for sea boxs
Calexandra - Known good locations for sea boxs / Taming locations
TheOnlyKoko — Taming locations
Alicechan - Taming locations
Wasbeerotb - Taming locations
Arch - Taming locations


### Repos
FungusMungus/Treasure Track - for the example of drawing on the bag
michaelqtz/aac-addon-dawnsdrop_map - Dawns locations not set by players
michaelqtz/aac-addon-tier_2_sextant - World events examples
IvanLeviathan/Navigate - example of the tracking arrow for guide mode
Madpeterz/mapocr_aa - Sextent to drawable location

## Using the map / addon

### Zoom

to zoom in CTRL + mouse wheel up/down to zoom in and out, 1 full map plus 4 zoom levels (the deepest is a 2x virtual upscale of the last texture)

### Pan

when not in the full map view click and drag on the map to pan around the world, you can also click on the my location button
from the right hand side menu to goto your current location (looks like a crosshair)

### Wide layout

tick "Wide layout (like the game map)" in settings > Config to swap the tall window for a landscape one shaped like
the in game world map, with a side panel holding the map list, tools and zoom buttons (0 to 5) so you do not need the mouse wheel. zoom 0 shows the whole map at once, zoom 1 fits the full width of the world,
drag up/down to see the rest. untick it to go back, no reload needed

### Map style controls

tick "Map style controls (no Shift / Ctrl)" in settings > Config to work the window like the in game map:

- drag the map to pan around
- drag the title bar to move the window (the tall window has no title bar over its map, hold left shift and drag there)
- mouse wheel over the map to zoom

the shift and CTRL ways keep working too

### Move it around

all on screen elements can be moved by holding left shift and holding left mouse button 


## Features

### Treasure Maps

Placing Treasure maps with coordinates into your back and opening the main UI will label the region they are in
you can then click on the X marker to be guided to its location.

### Lost Sea Boxes

Time to get recover what has been lost, selecting "Ships" from the UI right side menu will give you
a map of ship locations and you can normally find 1 to 3 lost treasure boxs, float them back up
to recover them with recovery pouches

### Events

if enabled world events like 
- swarm of Sunfish
- Perdita Statue Torso
- Leviathan carcass
- Warehouse (unlock and raid)
- mysterious crates being found
- Delphinad Ghostships being destroyed

will show on the map and give an alert allow you to attempt to get a cut of the profit

### Demos

Looking to get some land, then recording land that is due to be destroyed will allow you to get
alerts before it happens and view a table of upcoming demos.
you can also use the share code system to import/export with friends and guild members


### Timers

Need a reminder for crops, a boss respawn or anything else? select "Timers" from the UI right side menu
and click "New timer", give it a name and pick:

- Single: goes off once after X days, X hours, X mins and X secs
  - tick "Restartable" to keep it for reuse: once it has gone off, click "Redo" in "List timers"
    to start the same wait again from now (the wait is shown under the timer's name)
- Repeating: goes off after the first wait, then every X days, X hours and X mins

each timer is pinned to the map where you were standing when you made it, with its own colored orb.
when a timer goes off you get an alert with a Track button to guide you back to it.
repeating timers stay on schedule (they count from when they were due, not when you noticed),
single timers turn grey once done and stay until you delete them from "List timers".

### Pathfinder

Got a route to follow? open the goto box and paste `path|||` followed by a list of sextants, e.g.

`path|||33°12'10" N, 120°03'04" E, 34°01'00" N, 121°00'00" E`

you will be tracked to the first point, click "Next point" on the tracker to move on to the next one.
pressing Next on the last point ends the path. Plain numbers work too (`33 12 10 N, 120 3 4 E`),
and points can be split by commas, semicolons or new lines.

### Dawnsdrop 

Had too much PVP today? then switching to dawnsdrop and selecting a type and target 
will allow to find items from the world like Iron Veins, Trees for logging,
Plants for food and potions, and points of interest for Exploration.

for locations with lots of that type you will get a bigger X

starting with a smaller yellow, then green and finally blue

The MOST location data is a guide not a 100% sextant track, but will get you close

- Exploration
  - Old Jar (missing some but true locations)
  - Old relic Container (missing lots but true locations)

- Points of interest
  - Teleports (true locations, missing alot of east only)

- Taming
  - Tameable monsters by name (colored by difficulty: Easy / Normal / Hard / Party / Raid)
  

### Customize your settings

clicking the cog icon will give you the setting menu

- Tracking mode
  - Guide (will attempt to point the direction of travel you need to move in) up is forwards
  - Compass (will show you the direction to move in based on fixed world direction) up is north

- Demos
  - Show only in the next hour (Demos happening more than 60 mins from now will not be rendered on the map)
  - Enable + for add (the UI when targeting buildings to add a demo will be enabled if checked)
  - Enable alerts (a red alert window will show 5 mins before the demo window starts)
  - Sort demos by type (when viewing the list of demos the ones happening sooner will be at the top)

- Events
  - Track events (world events will be captured for X mins and rendered on the map)
  - Enable alerts for events (a red alert window will open when a world event happens so you can track it)
  - Keep events for [X] mins (How long to keep world events before removing them from the map)
  - Show alerts for (tick the event types that should open an alert: Warehouse, Crates, Ghostship, Leviathan, Perdita, Sunfish)
  - Alert sounds (untick Demos, Events or Timers to keep that alert silent; all on by default)

- Location
  - Output location to file (your sextant coordinates are written to file, letting tools outside the game read your current location — e.g. an external heatmap/wandering tracker.)
  - Open real map on click (When starting tracking by clicking on an icon or clicking the track button from alert the in game map opens and marks the location with a pointer if enabled)
  - Tracking use region name (When you are too far away from a location it will tell you to teleport to a region otherwise it will just give distance)
  - Show target info in chat (When you start tracking it gives the details of where you're going in chat for just you)
  - Enable Show on trackking (when enabled a show button will appear when tracking to allow you to reopen the map)
  - Auto goto next map (after you pickup a map at that location if there are none left then it will auto click next)
  - Filter teleport locations (will not suggest you use a teleport for the other side)
  - Next map behavior (which map "Next" / auto goto picks)
    - In my region (default - only maps in the region you are standing in, closest first)
    - Anywhere (closest map in your bag, ignoring region)
    - Region first (prefer maps in your current region, fall back to the closest anywhere once none are left in region)
  - Show target ring on (Maps / Ships / Events / Demos / Dawns - the ring around the tracked target on the map; untick to hide it for that mode)

- Time
  - Time zone (demo times): the zone demo times are typed and shown in. Pick yours from the list (US, Europe, Asia, Sydney and more; daylight saving is applied automatically), or leave it on Auto to use the game clock as before
  - Under the time zone, "In two hours it will be DD-MM-YYYY at HH:MM" shows the time two hours from now on the picked zone, so you can check it against your own clock
  - The demo add window shows the current time as "UTC:" and "Your time:" so you can check the zone is right before typing a time
  - Saved/shared demo times are unix seconds, so changing this only affects times you type afterwards

### Alert sound

Demo, world event and timer alerts play two game sounds stacked together: `ranking` and `skill_book`. The addon API cannot play a sound directly, so each sound is attached to a hidden window that opens with the alert. To change them edit `alertSounds` in `core/constants.lua` (keys are listed under `SetSounds` in API_DOCUMENTATION.md). Each alert type can be muted under Events > Alert sounds.

### Running the tests

The tests run outside the game on plain LuaJIT/Lua 5.1 (no other dependencies) with a fake `api`:

    luajit tests/run.lua            # everything
    luajit tests/run.lua datetime   # only tests whose file/name contains "datetime"

They cover the clock and DST handling, share codes, coordinates, settings, the event bus, the building catalog and the alert sound slots. UI modules are not covered. The real game's numbers behave like 32-bit floats, which the tests cannot reproduce, so a green run does not prove exact-second behaviour in game.

### I want to help fix the dawnsdrop data 

please create a fork of this repo, empty the addons folder for SatNav and then 
clone to that folder.

then enable dev tools by clicking on the my location repeatedly (about 9 times)
please note your console will get very spammy with this turned on, repeat the action to turn it off
then on the dawnsdrop page you can select "Add" to add a new icon, clicking it again will increase the size
going past stage 3 will remove the entry.

you can also click "Mark here" to create a icon at your current sextent location.

once your done commit your changes and create a pull request to merge the changes to the addon
after its been reviewed.


### I dont have the Suggested titles can I set custom ones?

yes just edit your settings file and view the page
https://aa-classic.com/database/titles

defaults are:

180 - General
531 - Abyssal Archaeologist

## AI usage

Claud - used all over the place to help add new features

co-pilot - Adds itself when i auto gen commit messages (not used for anything worthwhile)
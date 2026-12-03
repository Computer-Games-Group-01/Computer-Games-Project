# Debug mode

As of 03.12.2026 (issue #96). Everything lives in `game/debug/` and runs as the autoload `Debug`. Release builds remove it automatically.

## Keys

- **F3** next level: off → compact → details → tuning → off
- **Shift + F3** off
- **F5** pause / resume (level 1 and up)
- **F6** one frame forward, then pause again (level 1 and up)
- **Alt + click** select a field, enemy, zone or spawn point; on a boid: follow that boid (level 2 and up)

All keys are in the Input Map (`debug_overlay`, `debug_pause`, `debug_step`, `debug_pick`).

## Levels

**1 – Compact:** small box in the top right corner

- FPS and 1 % low (the FPS of the slowest 1 % of frames)
- Status: **Smooth**, **Stutters** or **Too slow**, compared with the target of 60 FPS
- Boid count and how much of each frame the boids take

**2 – Details:** adds

- FPS graph of the last ~5 seconds with a line at the target
- One sentence on what limits the game, e.g. "Limited by: the GPU"
- Bar "Where the frame time goes": boids, other scripts, physics, drawing, free time, and how busy the GPU is
- Bar of the boid simulation: which step costs how much (cleanup, grid, flocking, groups, movement, dead boids, drawing), plus groups, dead boids, zones and the thread settings
- Drops: frames that fall below half the usual FPS, with the most likely cause
- Round, items, render and memory values, system info
- In the world: swarm groups (centre, size, courage, direction), the reach and name of every zone, and a box at the mouse cursor with the nearest boid (speed, courage, neighbours, effects)

**3 – Tuning:** adds the panel for changing values while playing (see below)

## Reading the numbers

- **Smooth** = the average and the slowest frames stay at the target. **Stutters** = the average is fine, but single frames drop. **Too slow** = the average misses the target.
- **1 % low** shows stutter better than the average.
- **Free** time in the bar is time the frame waits, e.g. for VSync. A lot of free time means there is room for more.
- With VSync on, the FPS stop at the screen's refresh rate. The sentence then says how many FPS the game could reach without it. Turn VSync off in the tuning panel to see it directly.
- The editor shows **Boids/Alive**, **Boids/Groups** and **Boids/Share of frame (%)** under Debugger → Monitors, also while the debug mode is off.
- Numbers from a game started in the editor are a bit worse than in an exported build.

## Tuning (level 3)

The panel builds itself from the `@export` variables of the objects, with ranges, suffixes and groups from `@export_range` and `@export_group`. **A new `@export` shows up automatically.**

Sections:

- **Time & frame rate:** pause, one frame, speed, VSync, FPS limit, camera follows the selected boid
- **Swarm (FlockSettings)** and **Fish type: …** (every `BoidType`)
- **Selected:** the object chosen with Alt + click
- **Camera:** e.g. `zoom_enabled` to zoom out
- **Test:** spawn boids at the screen centre, apply a `BoidEffect` from `systems/boids/effects/` to the selected group (Tab). This tests items before they exist.
- **Scaling test:** adds 100 boids every 2 seconds until 3000 boids or until the FPS fall below a third of the target. The result says up to how many boids the game keeps 60 FPS and how many the boid simulation alone would allow. It also shows a chart of FPS over boid count and writes a CSV file to `user://debug` (Windows: `%APPDATA%\Godot\app_userdata\Boids\debug`, button "Open folder").
- **Overlay**, **Measurement settings**, **Debug mode:** options of the debug mode itself, e.g. the target FPS or the level at game start

How to use it:

- Yellow name = changed. Click the name to reset that value.
- **Reset:** all values of the section back to how the game started
- **Save** (click twice): writes the `.tres` file. Only works when the game runs from the editor. The uids stay, so the Git diff only shows the changed values.
- **Copy:** the changed values as text, e.g. for Discord or an issue
- **Apply to all** (fields, enemies, zones): gives the changed values to every instance of the same scene, also to fields placed later. Without changes, new instances get their scene values again.

Changes to `FlockSettings` and `BoidType` apply at once, speed and courage included, because the panel calls `BoidWorld.reload_settings()` afterwards.

## For developers

Changes outside `game/debug/`:

- `project.godot`: autoload `Debug`, actions `debug_pause` (F5), `debug_step` (F6), `debug_pick` (Alt + left click)
- `input_actions.gd`: the three constants
- `player_controller.gd`: the old F3 branch is gone
- `boid_world.gd`:
    - `profile_usec` and `PROFILE_STEPS` (time per step)
    - `reload_settings()`, `types()`, `velocity_of()`, `corpse_count()`, `describe()`
    - `_read_types()` (the values of the boid types are read in one place)
    - a random speed factor per boid (`_speed_roll`), so `reload_settings()` keeps the spread

The debug mode reads the game only through public interfaces:

- the group `uses_boids`: `World` calls `setup(boid_world)` on its members, the debug autoload included
- `Events`
- the public methods of `BoidWorld`

**Show your own values:** any node can have `func debug_info() -> Dictionary`, e.g. an enemy its state. The overlay shows it at the mouse cursor, the panel when the node is selected. Without the debug mode the method is simply unused.

**Removing it:** delete `game/debug/`, the autoload and the three actions. The methods in `BoidWorld` do no harm.

**Godot's own tools add to it:**

- Debugger → Profiler, Visual Profiler, Monitors
- the Game tab (since Godot 4.4): select nodes in the running game
- Debug → Visible Collision Shapes

Boids are not nodes and do not show up there. The overlay and the cursor box cover them.

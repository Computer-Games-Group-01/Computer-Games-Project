class_name DebugMode
extends Node
## Debug mode of the game, autoload "Debug" (Project Settings > Globals > Autoload).
## Everything lives in res://debug/; delete the folder and the autoload to remove it. In release
## builds it removes itself. It reads the game only through public interfaces: the global group
## uses_boids (World hands it the BoidWorld through setup() like every zone), Events and the
## public methods of BoidWorld. See docs/Debug_Mode.md.
##
##   F3            next level: off → compact → detail → tuning → off
##   Shift + F3    off
##   F5            pause and resume (level 1 and up)
##   F6            one frame further, then pause (level 1 and up)
##   Alt + click   select a zone, field or enemy, or follow a boid (level 2 and up)

enum Level {
	OFF,      ## nothing, costs nothing but the editor monitors
	COMPACT,  ## FPS, 1 % low, a status word and the boid count in one small box
	DETAIL,   ## FPS graph, where the frame time goes, drops; overlay and info at the cursor
	TUNING,   ## also the panel to change settings live, test and measure
}

## Level at game start, e.g. TUNING while working on how the swarm feels.
@export var start_level: Level = Level.OFF
## Level 3 shows the performance tables and graphs next to the tuning panel. Off = only the
## compact box, which leaves more of the screen to the game.
@export var tuning_shows_details: bool = true
## How fast the camera moves to the followed boid ("Camera follows boid" in the tuning panel).
@export_range(0.5, 30.0, 0.5, "suffix:1/s") var follow_speed: float = 6.0

var level: Level = Level.OFF
## The simulation. World sets it through setup() whenever a level is loaded.
var boid_world: BoidWorld
## Record of the running round, from Events.round_progressed.
var round_result: RoundResult
## Zone, field, enemy or spawn point selected with Alt + click. null = none.
var picked: Node2D
## Id of the boid followed after Alt + click on it. 0 = none.
var followed_id: int = 0
## The camera follows followed_id.
var follow_camera: bool = false
## Boids added by the debug mode in this round; the round statistics count them as well.
var debug_spawns: int = 0

## Changed values per scene file, applied to every instance of that scene that enters the tree
## ("Apply to all" in the tuning panel).
var _templates: Dictionary[String, Dictionary] = {}
## Frames until the single step pauses again. -1 = not stepping.
var _step_frames: int = -1
## true while picked holds a node, to notice when it is freed (e.g. a field that expired).
var _has_pick: bool = false
var _monitor_ids := PackedStringArray()

@onready var perf: DebugPerf = %Perf
@onready var overlay: DebugWorldOverlay = %WorldOverlay
@onready var perf_panel: DebugPerfPanel = %PerfPanel
@onready var tuning_panel: DebugTuningPanel = %TuningPanel


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	add_to_group(BoidWorld.USERS_GROUP)
	overlay.debug = self
	perf_panel.debug = self
	tuning_panel.debug = self
	perf.stats_updated.connect(perf_panel.refresh)
	perf.scaling_finished.connect(tuning_panel.show_report)
	Events.round_progressed.connect(_on_round_progressed)
	get_tree().node_added.connect(_on_node_added)
	_add_monitors()
	set_level(start_level)


func _exit_tree() -> void:
	for id in _monitor_ids:
		if Performance.has_custom_monitor(id):
			Performance.remove_custom_monitor(id)


## Called by World after loading a level, like on every member of the group uses_boids.
func setup(world: BoidWorld) -> void:
	boid_world = world
	perf.boid_world = world
	picked = null
	_has_pick = false
	followed_id = 0
	debug_spawns = 0
	if level == Level.TUNING:
		tuning_panel.rebuild()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.DEBUG_OVERLAY):
		var modifiers := event as InputEventWithModifiers
		if modifiers != null and modifiers.shift_pressed:
			set_level(Level.OFF)
		else:
			set_level(((level + 1) % Level.size()) as Level)
	elif level == Level.OFF:
		return
	elif event.is_action_pressed(InputActions.DEBUG_PAUSE):
		toggle_pause()
	elif event.is_action_pressed(InputActions.DEBUG_STEP):
		step()
	elif level >= Level.DETAIL and event.is_action_pressed(InputActions.DEBUG_PICK, false, true):
		pick_at(overlay.get_global_mouse_position())
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _has_pick and not is_instance_valid(picked):
		_has_pick = false
		picked = null
		if level == Level.TUNING:
			tuning_panel.rebuild()
	if _step_frames > 0:
		_step_frames -= 1
	elif _step_frames == 0:
		get_tree().paused = true
		_step_frames = -1
	if follow_camera and followed_id != 0 and boid_world != null:
		var index := boid_world.index_of(followed_id)
		var camera := get_viewport().get_camera_2d()
		if index < 0:
			followed_id = 0
		elif camera != null:
			var weight := clampf(follow_speed * maxf(delta, 1.0 / 120.0), 0.0, 1.0)
			var target := boid_world.position_of(index)
			camera.global_position = camera.global_position.lerp(target, weight)


## Shows [param new_level]; see [enum Level].
func set_level(new_level: Level) -> void:
	var opened := new_level == Level.TUNING and level != Level.TUNING
	level = new_level
	update_layout()
	if opened:
		tuning_panel.rebuild()


## Shows and hides the parts for the current level, e.g. after tuning_shows_details changed.
func update_layout() -> void:
	perf.active = level != Level.OFF
	perf_panel.visible = level != Level.OFF
	perf_panel.detailed = level == Level.DETAIL or (level == Level.TUNING and tuning_shows_details)
	overlay.visible = level >= Level.DETAIL
	tuning_panel.visible = level == Level.TUNING
	perf_panel.refresh()


# --------------------------------------------------------------------------
# Time
# --------------------------------------------------------------------------

## Pauses the world (everything below World) or lets it run again.
func toggle_pause() -> void:
	_step_frames = -1
	get_tree().paused = not get_tree().paused
	message("Paused" if get_tree().paused else "Running")


## Lets the world run for exactly one frame, then pauses it.
func step() -> void:
	get_tree().paused = false
	_step_frames = 1


func set_time_scale(time_scale: float) -> void:
	Engine.time_scale = time_scale
	message("Speed %s×" % snappedf(time_scale, 0.01))


# --------------------------------------------------------------------------
# Selection
# --------------------------------------------------------------------------

## Nodes of the group uses_boids with a position: zones, fields, enemies, nets, spawn points.
func zones() -> Array[Node2D]:
	var list: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group(BoidWorld.USERS_GROUP):
		var node_2d := node as Node2D
		if node_2d != null:
			list.append(node_2d)
	return list


## Selects what is at [param world_pos]: a node whose centre is close, else a boid, else the
## smallest zone that reaches there. Nothing there = clears the selection.
func pick_at(world_pos: Vector2) -> void:
	var px := overlay.screen_px()
	var near: Node2D = null
	var near_distance := 40.0 * px
	var around: Node2D = null
	var around_reach := INF
	for zone in zones():
		var distance := zone.global_position.distance_to(world_pos)
		if distance < near_distance:
			near = zone
			near_distance = distance
		var reach := DebugWorldOverlay.reach_of(zone)
		if distance <= reach and reach < around_reach:
			around = zone
			around_reach = reach
	var boid := -1
	if boid_world != null:
		boid = boid_world.nearest(world_pos, overlay.cursor_radius * px)
	picked = null
	followed_id = 0
	if near != null:
		picked = near
	elif boid >= 0:
		followed_id = boid_world.id_of(boid)
	elif around != null:
		picked = around
	_has_pick = picked != null
	if picked != null:
		message("Selected %s" % picked.name)
	elif followed_id != 0:
		message("Selected boid #%d" % followed_id)
	if level == Level.TUNING:
		tuning_panel.rebuild()


## Gives every other instance of [param node]'s scene the [param values], now and when new ones
## enter the tree, e.g. fields the player places. Returns how many existed already.
## No values = new instances keep the values of their scene again.
func apply_to_all_like(node: Node, values: Dictionary) -> int:
	var scene := node.scene_file_path
	if values.is_empty():
		_templates.erase(scene)
		return 0
	if scene.is_empty():
		return 0
	_templates[scene] = values.duplicate()
	var count := 0
	for other in get_tree().get_nodes_in_group(BoidWorld.USERS_GROUP):
		if other != node and other.scene_file_path == scene:
			_apply_values(other, values)
			count += 1
	return count


func _on_node_added(node: Node) -> void:
	if _templates.is_empty() or node.scene_file_path.is_empty():
		return
	if _templates.has(node.scene_file_path):
		_apply_values(node, _templates[node.scene_file_path])


static func _apply_values(node: Node, values: Dictionary) -> void:
	for property: String in values:
		node.set(property, values[property])


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

## Centre of the screen in world coordinates.
func camera_center() -> Vector2:
	var camera := get_viewport().get_camera_2d()
	return camera.get_screen_center_position() if camera != null else Vector2.ZERO


## Short message through the HUD.
func message(text: String) -> void:
	Events.message_posted.emit(text)


func _on_round_progressed(result: RoundResult) -> void:
	round_result = result


## Values for Debugger > Monitors in the editor, also while the debug mode is off.
func _add_monitors() -> void:
	_add_monitor("Boids/Alive", func() -> int:
		return boid_world.boid_count() if boid_world != null else 0)
	_add_monitor("Boids/Groups", func() -> int:
		return boid_world.group_ids().size() if boid_world != null else 0)
	_add_monitor("Boids/Share of frame (%)", _boid_share)


func _add_monitor(id: String, value: Callable) -> void:
	if not Performance.has_custom_monitor(id):
		Performance.add_custom_monitor(id, value)
		_monitor_ids.append(id)


## Percent of the frame time the boid simulation took in the last frame.
func _boid_share() -> float:
	if boid_world == null:
		return 0.0
	var usec := 0
	for step_usec in boid_world.profile_usec:
		usec += step_usec
	return usec * 0.1 * Engine.get_frames_per_second() / 1000.0

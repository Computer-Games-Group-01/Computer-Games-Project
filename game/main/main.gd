extends Node
## Entry point of the game: loads the current level and connects HUD and World.

const LEVEL_TRANSITION: PackedScene = preload("res://ui/level_transition/level_transition.tscn")

@onready var world: World = %World
@onready var hud: Hud = %Hud

## Covers the screen while the next level loads (see [method _change_level]).
var _transition: LevelTransition
## True while the transition runs; keys for restart and next level are ignored then.
var _changing: bool = false


func _ready() -> void:
	hud.split_requested.connect(world.swarm_commands.split_active_swarm)
	hud.merge_requested.connect(world.swarm_commands.merge_nearby_swarms)
	hud.next_swarm_requested.connect(world.swarm_commands.select_next_swarm)
	hud.ability_pressed.connect(world.player_controller.select_ability)
	hud.item_pressed.connect(world.player_controller.use_item)
	_transition = LEVEL_TRANSITION.instantiate() as LevelTransition
	add_child(_transition)
	_load_level(GameState.current())


func _unhandled_input(event: InputEvent) -> void:
	if _changing:
		return
	if event.is_action_pressed(InputActions.ROUND_RESTART):
		_load_level(GameState.current())
	elif event.is_action_pressed(InputActions.LEVEL_NEXT):
		request_next_level()


## Goes on to the next level if there is one and the current level allows it
## ([member LevelInfo.min_rescued_to_advance]). Every trigger (key now, later e.g. a HUD button
## or the goal pipe) goes through here.
func request_next_level() -> void:
	if _changing:
		return
	var missing := world.current_info.min_rescued_to_advance - world.round_rules.rescued_count()
	if missing > 0:
		Events.message_posted.emit("Rescue %d more fish to reach the next level" % missing)
	elif not GameState.has_next():
		Events.message_posted.emit("This is the last level")
	else:
		_change_level()


## Level change with the transition: close the screen, load the next level behind it (the world
## stands still meanwhile, so nothing happens that the player misses), then open it again.
func _change_level() -> void:
	_changing = true
	var rescued := world.round_rules.rescued_count()
	var title := world.current_info.display_name if world.current_info != null else ""
	var figures := LevelSummary.lines(world.round_rules.result(), rescued,
			world.player_controller.field_types)
	var info := GameState.advance(rescued)
	ResourceLoader.load_threaded_request(info.scene_path)
	_transition.boid_color = world.boid_world.group_color(1)
	await _transition.cover(rescued, title, figures)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	while ResourceLoader.load_threaded_get_status(info.scene_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	PixelMapObstacle.build_in_background = true  # the wall maps calculate while the tunnel runs
	_load_level(info)
	PixelMapObstacle.build_in_background = false
	world.snap_camera()
	await _transition.hold()
	while not get_tree().get_nodes_in_group(PixelMapObstacle.BUILDING_GROUP).is_empty():
		await get_tree().process_frame
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	await _transition.reveal()
	_changing = false


func _load_level(info: LevelInfo) -> void:
	world.unload_level()
	var scene := load(info.scene_path) as PackedScene
	world.load_level(scene.instantiate() as LevelRoot, GameState.carried_boids)

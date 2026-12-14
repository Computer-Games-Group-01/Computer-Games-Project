extends Node
## Entry point of the game: loads the current level and connects HUD and World.

@onready var world: World = %World
@onready var hud: Hud = %Hud


func _ready() -> void:
	hud.split_requested.connect(world.swarm_commands.split_active_swarm)
	hud.merge_requested.connect(world.swarm_commands.merge_nearby_swarms)
	hud.next_swarm_requested.connect(world.swarm_commands.select_next_swarm)
	hud.ability_pressed.connect(world.player_controller.select_ability)
	hud.item_pressed.connect(world.player_controller.use_item)
	_load_level(GameState.current())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.ROUND_RESTART):
		_load_level(GameState.current())
	elif event.is_action_pressed(InputActions.LEVEL_NEXT):
		request_next_level()


## Goes on to the next level if there is one and the current level allows it
## ([member LevelInfo.min_rescued_to_advance]). Every trigger (key now, later e.g. a HUD button
## or the goal pipe) goes through here.
func request_next_level() -> void:
	var missing := world.current_info.min_rescued_to_advance - world.round_rules.rescued_count()
	if missing > 0:
		Events.message_posted.emit("Rescue %d more fish to reach the next level" % missing)
	elif not GameState.has_next():
		Events.message_posted.emit("This is the last level")
	else:
		_load_level(GameState.advance(world.round_rules.rescued_count()))


func _load_level(info: LevelInfo) -> void:
	world.unload_level()
	var scene := load(info.scene_path) as PackedScene
	world.load_level(scene.instantiate() as LevelRoot, GameState.carried_boids)

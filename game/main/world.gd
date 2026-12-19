class_name World
extends Node2D
## BoidWorld, PlayerController, SwarmCommands, CameraRig and RoundRules.

## Data of the loaded level. null = no level is loaded.
var current_info: LevelInfo = null

@onready var level_slot: Node2D = %LevelSlot
@onready var player_fields: Node2D = %PlayerFields
@onready var boid_world: BoidWorld = %BoidWorld
@onready var player_controller: PlayerController = %PlayerController
@onready var swarm_commands: SwarmCommands = %SwarmCommands
@onready var camera: CameraRig = %CameraRig
@onready var round_rules: RoundRules = %RoundRules


## Adds a level, hands the simulation to all building blocks and starts the round.
## [param carried_boids] replaces the boid count of the first spawn point; -1 = keep its own.
func load_level(level: LevelRoot, carried_boids: int = -1) -> void:
	level_slot.add_child(level)
	current_info = level.info
	var first_spawn := level.first_spawn()
	if first_spawn != null:
		first_spawn.carried_count = carried_boids  # before setup(), which spawns
	boid_world.world_rect = level.get_swim_area()
	camera.set_bounds(level.get_bounds())
	get_tree().call_group(BoidWorld.USERS_GROUP, &"setup", boid_world)
	camera.focus_on(level.get_start_position())
	player_controller.reset(level.info.field_rules, level.info.start_items)
	round_rules.start(level.info)
	Events.level_started.emit(level.info)


## Puts the camera at the start of the loaded level at once, e.g. behind a closed transition.
func snap_camera() -> void:
	for level: LevelRoot in level_slot.get_children():
		camera.jump_to(level.get_start_position())


## Removes the level, placed fields and all boids.
func unload_level() -> void:
	for level in level_slot.get_children():
		level_slot.remove_child(level)  # out of the tree and its groups right away (E50)
		level.queue_free()
	for field in player_fields.get_children():
		player_fields.remove_child(field)
		field.queue_free()
	boid_world.clear()
	current_info = null

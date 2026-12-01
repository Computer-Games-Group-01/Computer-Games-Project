class_name SwarmCommands
extends Node
## The player's swarm actions: split the active swarm, merge nearby swarms, select the next one.
## Keys come from the Input Map (swarm_split, swarm_merge, swarm_next); the HUD buttons reach
## the same methods through Main.

## The simulation whose swarms are split, merged and selected.
@export var boid_world: BoidWorld
## Moves to the selected swarm.
@export var camera: CameraRig
## Tear fields are added here, next to the fields the player placed.
@export var fields_root: Node2D

@export_group("Swarm split")
## Field that pulls the halves apart. Its size is set in its own scene.
@export var tear_scene: PackedScene
## Distance of the two tear fields from the swarm centre.
@export_range(0.0, 2000.0, 10.0, "or_greater", "suffix:px") var tear_distance: float = 520.0

@export_group("Swarm merge")
## Swarms whose centres are closer than this are merged.
@export_range(0.0, 3000.0, 10.0, "or_greater", "suffix:px") var merge_distance: float = 700.0


func _ready() -> void:
	boid_world.swarm_fragmented.connect(_on_swarm_fragmented)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.SWARM_SPLIT):
		split_active_swarm()
	elif event.is_action_pressed(InputActions.SWARM_MERGE):
		merge_nearby_swarms()
	elif event.is_action_pressed(InputActions.SWARM_NEXT):
		select_next_swarm()


## Selects the next swarm and moves the camera there.
func select_next_swarm() -> void:
	boid_world.select_next_swarm()
	if boid_world.active_swarm != null:
		camera.focus_on(boid_world.active_swarm.centroid())


## Splits the active swarm into two halves. Two short-lived fields
## on opposite sides pull the halves apart.
func split_active_swarm() -> void:
	var swarm := boid_world.active_swarm
	if swarm == null or swarm.size() < boid_world.settings.min_split_size:
		Events.message_posted.emit("Schwarm ist zu klein zum Teilen")
		return
	var center := swarm.centroid()
	var heading := swarm.average_velocity()
	# Cut across the direction of travel, so the halves fly apart sideways.
	var axis := heading.orthogonal().normalized() if heading.length() > 5.0 \
			else Vector2.from_angle(randf() * TAU)
	var halves := boid_world.split_swarm(swarm, axis)
	Events.item_used.emit(ItemIds.SWARM_SPLIT)
	_spawn_tear_field(halves[0], center + axis * tear_distance)
	_spawn_tear_field(halves[1], center - axis * tear_distance)
	Events.message_posted.emit("Schwarm #%d geteilt" % swarm.id)


## Merges every pair of swarms whose centres are closer than [member merge_distance].
func merge_nearby_swarms() -> void:
	var count := boid_world.merge_nearby(merge_distance)
	if count > 0:
		Events.message_posted.emit("%d Schwarm/Schwärme vereint" % count)
		Events.item_used.emit(ItemIds.SWARM_MERGE)
	else:
		Events.message_posted.emit("Kein Schwarm in Reichweite zum Vereinen")


func _on_swarm_fragmented(original: Swarm, new_swarms: Array[Swarm]) -> void:
	Events.message_posted.emit("Schwarm #%d zerfallen in %d Teile" % [original.id, new_swarms.size() + 1])


func _spawn_tear_field(target: Swarm, pos: Vector2) -> void:
	var field := tear_scene.instantiate() as GravityField
	fields_root.add_child(field)
	field.global_position = pos
	field.color = target.color
	field.target_swarm = target  # affects only its own half
	field.setup(boid_world)

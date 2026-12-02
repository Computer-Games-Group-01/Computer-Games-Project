class_name SwarmCommands
extends Node
## The player's swarm actions: split the selected group, pull the nearest group in, select the
## next group. Keys come from the Input Map (swarm_split, swarm_merge, swarm_next); the HUD
## buttons reach the same methods through Main.

## The simulation whose groups are split, pulled together and selected.
@export var boid_world: BoidWorld
## Moves to the selected group.
@export var camera: CameraRig
## Tear fields are added here, next to the fields the player placed.
@export var fields_root: Node2D

@export_group("Swarm split")
## Field that pulls boids towards it. Size and lifetime are set in its own scene.
## Split uses two of them, merge one between the groups.
@export var tear_scene: PackedScene
## Distance of the two tear fields from the group centre.
@export_range(0.0, 2000.0, 10.0, "or_greater", "suffix:px") var tear_distance: float = 520.0

@export_group("Swarm merge")
## A group whose centre is closer than this to the selected group is pulled in.
@export_range(0.0, 3000.0, 10.0, "or_greater", "suffix:px") var merge_distance: float = 700.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.SWARM_SPLIT):
		split_active_swarm()
	elif event.is_action_pressed(InputActions.SWARM_MERGE):
		merge_nearby_swarms()
	elif event.is_action_pressed(InputActions.SWARM_NEXT):
		select_next_swarm()


## Selects the next group and moves the camera there.
func select_next_swarm() -> void:
	boid_world.select_next_group()
	if boid_world.selected_group != 0:
		camera.focus_on(boid_world.group_center(boid_world.selected_group))


## Pulls the selected group apart with two short-lived fields on opposite sides, across its
## direction of travel. The halves become groups of their own once they drift apart.
func split_active_swarm() -> void:
	var group := boid_world.selected_group
	if group == 0 or boid_world.group_size(group) < boid_world.settings.min_split_size:
		Events.message_posted.emit("Schwarm ist zu klein zum Teilen")
		return
	var center := boid_world.group_center(group)
	var heading := boid_world.group_velocity(group)
	var axis := heading.orthogonal().normalized() if heading.length() > 5.0 \
			else Vector2.from_angle(randf() * TAU)
	var color := boid_world.group_color(group)
	Events.item_used.emit(ItemIds.SWARM_SPLIT)
	_spawn_tear_field(center + axis * tear_distance, color)
	_spawn_tear_field(center - axis * tear_distance, color)
	Events.message_posted.emit("Schwarm #%d wird geteilt" % group)


## Pulls the nearest group within [member merge_distance] towards the selected one with a
## short-lived field between them. They merge by themselves once they meet.
func merge_nearby_swarms() -> void:
	var group := boid_world.selected_group
	var other := _nearest_group(group)
	if other == 0:
		Events.message_posted.emit("Kein Schwarm in Reichweite zum Vereinen")
		return
	var middle := (boid_world.group_center(group) + boid_world.group_center(other)) * 0.5
	Events.item_used.emit(ItemIds.SWARM_MERGE)
	_spawn_tear_field(middle, boid_world.group_color(group))
	Events.message_posted.emit("Schwarm #%d und #%d werden zusammengezogen" % [group, other])


## The selectable group nearest to [param group] within [member merge_distance]. 0 = none.
func _nearest_group(group: int) -> int:
	if group == 0:
		return 0
	var center := boid_world.group_center(group)
	var best := 0
	var best_d := merge_distance
	for other: int in boid_world.group_ids():
		if other == group:
			continue
		var d := boid_world.group_center(other).distance_to(center)
		if d <= best_d:
			best_d = d
			best = other
	return best


func _spawn_tear_field(pos: Vector2, color: Color) -> void:
	var field := tear_scene.instantiate() as GravityField
	fields_root.add_child(field)
	field.global_position = pos
	field.color = color
	field.setup(boid_world)

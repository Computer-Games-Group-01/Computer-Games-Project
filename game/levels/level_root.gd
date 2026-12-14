@tool
class_name LevelRoot
extends Node2D
## Root of every level. A level only provides content and data;
## simulation, camera, rules and HUD come from World.

const MAIN_SCENE := "res://main/main.tscn"

## Level data: name, scene, minimum goal.
@export var info: LevelInfo:
	set(v):
		info = v
		update_configuration_warnings()
## Whole level area in world coordinates, sky included: camera limits and area of the
## collision bake. Boids and enemies stay inside it; with [member has_water_surface] on,
## [member water_surface_y] limits them from above instead of the top of this rect.
@export var world_rect: Rect2 = Rect2(0, 0, 6400, 3600):
	set(v):
		world_rect = v
		queue_redraw()
		_redraw_surface_guide()
		update_configuration_warnings()

@export_group("Water Surface")
## If on, boids and enemies stay below [member water_surface_y] (see [method get_swim_area]).
## The camera still shows the whole [member world_rect], e.g. the sky above the water.
## Off = the top of [member world_rect] is the limit.
@export var has_water_surface: bool = false:
	set(v):
		has_water_surface = v
		_redraw_surface_guide()
		update_configuration_warnings()
## Height (y, world coordinates) of the water surface; only used if [member has_water_surface]
## is on. Must lie inside [member world_rect]. Boids are pushed back within
## [member FlockSettings.boundary_margin] below it. Shown as a blue line in the editor.
@export_range(-10000.0, 10000.0, 1.0, "or_greater", "or_less", "suffix:px")
var water_surface_y: float = 0.0:
	set(v):
		water_surface_y = v
		_redraw_surface_guide()
		update_configuration_warnings()

## Editor-only child that draws the water surface above all level content.
## Internal and without owner, so it is hidden in the Scene dock and never saved.
var _surface_guide: Node2D = null


func _ready() -> void:
	if Engine.is_editor_hint():
		_create_surface_guide()
		_watch_required_containers()
		return
	# Started directly with F6: restart through Main so that World and HUD exist.
	if get_tree().current_scene == self:
		GameState.start_at(info)
		get_tree().change_scene_to_file.call_deferred(MAIN_SCENE)


func get_bounds() -> Rect2:
	return world_rect

## Area boids and enemies move in: [member world_rect], cut off at [member water_surface_y]
## if [member has_water_surface] is on.
func get_swim_area() -> Rect2:
	if not has_water_surface:
		return world_rect
	var top: float = clampf(water_surface_y, world_rect.position.y, world_rect.end.y)
	return Rect2(world_rect.position.x, top, world_rect.size.x, world_rect.end.y - top)


## Position of the first spawn point, for the camera at level start.
func get_start_position() -> Vector2:
	var spawns := get_node_or_null(^"Spawns")
	if spawns != null and spawns.get_child_count() > 0:
		return (spawns.get_child(0) as Node2D).global_position
	return world_rect.get_center()

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if info == null:
		warnings.append("Info is empty: give the level its own LevelInfo .tres.")
	elif not scene_file_path.is_empty() and ResourceUID.ensure_path(info.scene_path) != scene_file_path:
		warnings.append("Info points to another scene: set Scene Path in the .tres to this level.")
	if not _has_child_of("Spawns", func(n: Node) -> bool: return n is SpawnZone):
		warnings.append("No SpawnZone under Spawns: the level starts without boids.")
	if not _has_child_of("Goals", func(n: Node) -> bool: return n is RescueZone):
		warnings.append("No RescueZone under Goals: no boid can be rescued.")
	if has_water_surface and (water_surface_y <= world_rect.position.y or water_surface_y >= world_rect.end.y):
		warnings.append("Water Surface Y must lie inside World Rect, otherwise it has no effect or leaves no water.")
	return warnings

## Whether the container [param container] has a child for which [param test] is true.
func _has_child_of(container: String, test: Callable) -> bool:
	var node := get_node_or_null(NodePath(container))
	return node != null and node.get_children().any(test)


## Editor only: refresh the warnings when spawns or goals are added or removed.
func _watch_required_containers() -> void:
	for container: String in ["Spawns", "Goals"]:
		var node := get_node_or_null(NodePath(container))
		if node != null and not node.child_order_changed.is_connected(update_configuration_warnings):
			node.child_order_changed.connect(update_configuration_warnings)


func _create_surface_guide() -> void:
	_surface_guide = Node2D.new()
	_surface_guide.z_as_relative = false
	_surface_guide.z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	_surface_guide.draw.connect(_draw_surface_guide)
	add_child(_surface_guide, false, Node.INTERNAL_MODE_BACK)


func _redraw_surface_guide() -> void:
	if _surface_guide != null:
		_surface_guide.queue_redraw()


func _draw_surface_guide() -> void:
	if not has_water_surface:
		return
	var swim := get_swim_area()
	_surface_guide.draw_line(swim.position, Vector2(swim.end.x, swim.position.y), Color(0.3, 0.8, 1.0, 0.9), 6.0)


## Background and grid.
func _draw() -> void:
	draw_rect(world_rect, Color(0.05, 0.065, 0.12))
	var step := 400.0
	var grid_color := Color(1, 1, 1, 0.04)
	var x := world_rect.position.x + step
	while x < world_rect.end.x:
		draw_line(Vector2(x, world_rect.position.y), Vector2(x, world_rect.end.y), grid_color, 2.0)
		x += step
	var y := world_rect.position.y + step
	while y < world_rect.end.y:
		draw_line(Vector2(world_rect.position.x, y), Vector2(world_rect.end.x, y), grid_color, 2.0)
		y += step
	draw_rect(world_rect, Color(0.35, 0.45, 0.8, 0.7), false, 8.0)

class_name DebugWorldOverlay
extends Node2D
## World part of the debug mode (levels 2 and 3), drawn above the level: the swarm groups, reach
## and name of every node in the group uses_boids, the selected object, the followed boid and a
## box with information at the mouse cursor.
## All options are exports, so the tuning panel shows them under "Overlay".

## BoidWorld's own debug drawing: group centres, courage, direction, perception radius.
@export var show_groups: bool = true
## Reach and name of zones, fields, enemies, nets and spawn points.
@export var show_zones: bool = true
## Box at the cursor: position, zones below it, the nearest boid.
@export var show_cursor_info: bool = true
## Mouse distance in screen pixels within which a boid counts as "at the cursor".
@export_range(4.0, 100.0, 1.0, "suffix:px") var cursor_radius: float = 28.0

@export_group("Colours")
@export var zone_color: Color = Color(0.45, 1.0, 0.6, 0.7)
@export var field_color: Color = Color(0.45, 0.75, 1.0, 0.7)
@export var solid_color: Color = Color(1.0, 0.65, 0.3, 0.8)
@export var enemy_color: Color = Color(1.0, 0.35, 0.35, 0.8)
@export var pick_color: Color = Color(1.0, 0.9, 0.2)

## The debug mode, set by it.
var debug: DebugMode

@onready var _cursor_box: Control = %CursorInfo
@onready var _cursor_text: Label = %CursorText


## How far [param node] reaches: get_reach() of zones, else a radius property, else 0.
static func reach_of(node: Node) -> float:
	if node.has_method(&"get_reach"):
		return float(node.call(&"get_reach"))
	if &"radius" in node:
		return float(node.get(&"radius"))
	return 0.0


## World units per screen pixel at the current zoom.
func screen_px() -> float:
	return 1.0 / maxf(get_canvas_transform().get_scale().x, 0.001)


func _process(_delta: float) -> void:
	var world := debug.boid_world if debug != null else null
	if world == null:
		return
	var groups := visible and show_groups
	if world.debug_draw != groups:
		world.debug_draw = groups
	if visible:
		queue_redraw()
		_update_cursor_info()
	_cursor_box.visible = visible and show_cursor_info


func _draw() -> void:
	var world := debug.boid_world
	if world == null:
		return
	var px := screen_px()
	var font := ThemeDB.fallback_font
	var font_size := int(13.0 * px)
	if show_zones:
		for zone in debug.zones():
			var color := _color_of(zone)
			var p := zone.global_position
			var reach := reach_of(zone)
			if reach > 0.0:
				draw_arc(p, reach, 0.0, TAU, 64, color, 1.5 * px, true)
			draw_circle(p, 3.0 * px, color)
			draw_string(font, p + Vector2(6, -6) * px, zone.name, HORIZONTAL_ALIGNMENT_LEFT, -1,
					font_size, color)
	if is_instance_valid(debug.picked):
		var p := debug.picked.global_position
		var r := maxf(reach_of(debug.picked), 20.0 * px) + 6.0 * px
		draw_arc(p, r, 0.0, TAU, 64, pick_color, 3.0 * px, true)
	_draw_followed(world, px)


## Ring, perception and separation radius and velocity of the boid followed with Alt + click.
func _draw_followed(world: BoidWorld, px: float) -> void:
	if debug.followed_id == 0:
		return
	var index := world.index_of(debug.followed_id)
	if index < 0:
		return
	var p := world.position_of(index)
	draw_arc(p, world.settings.perception_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.4), 1.5 * px, true)
	draw_arc(p, world.settings.separation_radius, 0.0, TAU, 32, Color(1, 0.4, 0.4, 0.6), 1.5 * px,
			true)
	draw_arc(p, 12.0 * px, 0.0, TAU, 24, pick_color, 2.5 * px, true)
	draw_line(p, p + world.velocity_of(index) * 0.5, pick_color, 2.0 * px)


func _color_of(zone: Node2D) -> Color:
	if zone is Enemy:
		return enemy_color
	if zone is GravityField:
		return field_color
	if zone is BoidZone and (zone as BoidZone).solid:
		return solid_color
	return zone_color


func _update_cursor_info() -> void:
	if not show_cursor_info:
		return
	var world := debug.boid_world
	var mouse := get_global_mouse_position()
	var lines := PackedStringArray(["x %d  y %d" % [roundi(mouse.x), roundi(mouse.y)]])
	for zone in debug.zones():
		if zone.global_position.distance_to(mouse) <= maxf(reach_of(zone), 0.0):
			lines.append("%s (r %d)" % [zone.name, roundi(reach_of(zone))])
			_append_debug_info(lines, zone)
	var index := world.nearest(mouse, cursor_radius * screen_px())
	if index >= 0:
		var info := world.describe(index)
		for key: String in info:
			lines.append("%s: %s" % [key, info[key]])
	lines.append("Alt+click: select")
	_cursor_text.text = "\n".join(lines)
	var view := get_viewport_rect().size
	var at := get_viewport().get_mouse_position() + Vector2(18, 18)
	_cursor_box.reset_size()
	var box := _cursor_box.size
	_cursor_box.position = Vector2(minf(at.x, view.x - box.x - 4.0),
			minf(at.y, view.y - box.y - 4.0))


## Lines from an optional debug_info() -> Dictionary of [param node]. Any node can offer it,
## e.g. an enemy its state; nothing depends on the debug mode for that.
static func _append_debug_info(lines: PackedStringArray, node: Node) -> void:
	if not node.has_method(&"debug_info"):
		return
	var info: Dictionary = node.call(&"debug_info")
	for key: Variant in info:
		lines.append("  %s: %s" % [key, info[key]])

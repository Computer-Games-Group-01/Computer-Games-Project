@tool
class_name CurrentStream
extends Path2D
## A current along a path: it takes boids with it and lets them go at the end.
##
## Select the node and draw with the Path2D tools of the editor: the water flows from the first
## point towards the last one. Shape it with points and handles, leave Scale at 1. The pull on
## the boids is the child [CurrentFlow]; the water look is made in code and never saved.

const WATER_SHADER: Shader = preload("res://entities/zones/current_zone/current_water.gdshader")
const MESH_STEP := 16.0

@export_group("Current")
## Off = no pull and no water, e.g. until a switch turns it on.
@export var active: bool = true:
	set(v):
		active = v
		_apply_active()
## Width of the current across the path.
@export_range(40.0, 800.0, 10.0, "or_greater", "suffix:px") var width: float = 200.0:
	set(v):
		width = v
		rebuild()
## Speed of the water. It comes on top of the boids' own swimming.
@export_range(0.0, 1500.0, 10.0, "or_greater", "suffix:px/s") var speed: float = 450.0:
	set(v):
		speed = v
		_apply_look()
## How firmly it holds: 0 = loose, boids drift towards the edges; 1 = tight, in the middle.
@export_range(0.0, 1.0, 0.05) var grip: float = 0.4
## Distance over which the current takes hold at the start and lets go at the end.
@export_range(0.0, 1000.0, 10.0, "suffix:px") var fade: float = 160.0:
	set(v):
		fade = v
		_apply_look()

var _water: MeshInstance2D
var _material := ShaderMaterial.new()
var _watched: Curve2D

@onready var _flow: CurrentFlow = $Flow


func _ready() -> void:
	# A stream that was just dragged into a level gets its own path, ready to be edited.
	if Engine.is_editor_hint() and curve == null and get_tree().edited_scene_root != self:
		curve = _default_curve()
	_material.shader = WATER_SHADER
	_water = MeshInstance2D.new()
	_water.material = _material
	_water.z_as_relative = false
	_water.z_index = 2  # below the boids (3)
	add_child(_water, false, Node.INTERNAL_MODE_BACK)
	_watch_curve()
	_apply_active()


func _process(_delta: float) -> void:
	if curve != _watched:
		_watch_curve()


## Updates water and pull after the path changed. Edits of the curve do this on their own.
func rebuild() -> void:
	if not is_node_ready():
		return
	_water.mesh = _build_mesh()
	_apply_look()
	if not Engine.is_editor_hint():
		_flow.rebuild()
	queue_redraw()


## Length of the path, 0 without one.
func path_length() -> float:
	return 0.0 if curve == null or curve.point_count < 2 else curve.get_baked_length()


## Direction of the water at [param offset] px along the path, in local coordinates.
func direction_at(offset: float) -> Vector2:
	var length := path_length()
	var ahead := curve.sample_baked(minf(offset + 4.0, length), true)
	return curve.sample_baked(maxf(offset - 4.0, 0.0), true).direction_to(ahead)


func _watch_curve() -> void:
	if _watched != null and _watched.changed.is_connected(rebuild):
		_watched.changed.disconnect(rebuild)
	_watched = curve
	if _watched != null:
		_watched.changed.connect(rebuild)
	rebuild()


func _default_curve() -> Curve2D:
	var made := Curve2D.new()
	made.add_point(Vector2.ZERO, Vector2.ZERO, Vector2(200.0, 0.0))
	made.add_point(Vector2(450.0, -150.0), Vector2(-200.0, 0.0), Vector2(200.0, 0.0))
	made.add_point(Vector2(900.0, 0.0), Vector2(-200.0, 0.0), Vector2.ZERO)
	return made


## A strip along the path. UV = (distance along the path, distance from its middle), in px.
func _build_mesh() -> ArrayMesh:
	var length := path_length()
	if length < 1.0:
		return null
	var count := maxi(2, ceili(length / MESH_STEP) + 1)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	var half := width * 0.5
	for i in count:
		var offset := length * i / (count - 1)
		var point := curve.sample_baked(offset, true)
		var side := direction_at(offset).orthogonal() * half
		points.append(point + side)
		points.append(point - side)
		uvs.append(Vector2(offset, half))
		uvs.append(Vector2(offset, -half))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func _apply_look() -> void:
	_material.set_shader_parameter(&"length_px", path_length())
	_material.set_shader_parameter(&"width_px", width)
	_material.set_shader_parameter(&"speed_px", speed + 150.0)  # the boids swim too
	_material.set_shader_parameter(&"fade_px", maxf(fade, 1.0))


func _apply_active() -> void:
	if not is_node_ready():
		return
	_water.visible = active
	if not Engine.is_editor_hint():
		_flow.enabled = active


## Only in the editor: the edges of the current and arrows showing where it flows.
func _draw() -> void:
	var length := path_length()
	if not Engine.is_editor_hint() or length < 1.0:
		return
	var color := Color(0.5, 0.8, 1.0, 0.8)
	var count := maxi(2, ceili(length / 32.0) + 1)
	for edge: float in [-0.5, 0.5]:
		var line := PackedVector2Array()
		for i in count:
			var offset := length * i / (count - 1)
			line.append(curve.sample_baked(offset, true)
					+ direction_at(offset).orthogonal() * width * edge)
		draw_polyline(line, color, 3.0)
	var at := 100.0
	while at < length:
		var tip := curve.sample_baked(at, true)
		var back := -direction_at(at) * 30.0
		draw_polyline(PackedVector2Array([tip + back.rotated(0.6), tip, tip + back.rotated(-0.6)]),
				color, 5.0)
		at += 200.0

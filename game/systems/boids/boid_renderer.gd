class_name BoidRenderer
extends Node2D
## Draws all boids: one MultiMeshInstance2D per BoidType, refilled once per frame.
##
## BoidWorld calls draw_boids() at the end of every frame. The facing (rotation or mirroring)
## goes into the instance transform, the tint into the instance colour, and the sprite-sheet
## frame into the instance custom data, which [code]boid.gdshader[/code] reads.

## Floats per boid in the MultiMesh buffer: 8 transform (2D), 4 colour, 4 custom data.
const STRIDE := 16
## Bounds of every layer, larger than any level. Godot culls a MultiMeshInstance2D against
## the rect of its first draw and keeps that rect while the boids move on, so without this a
## layer vanishes once the camera leaves the spawn area. Fixed bounds also spare Godot
## recomputing them from all instances every frame.
const LAYER_AABB := AABB(Vector3(-1.0e6, -1.0e6, -1.0), Vector3(2.0e6, 2.0e6, 2.0))

## Picks the sprite-sheet frame per boid. Set in boid_world.tscn.
@export var shader: Shader

var _layers: Dictionary[BoidType, MultiMeshInstance2D] = {}


## Draws the first [param n] boids of the BoidWorld rows; rows with alive = 0 are skipped.
## [param type_of] holds an index into [param types] per row.
func draw_boids(types: Array[BoidType], type_of: PackedInt32Array, positions: PackedVector2Array,
		headings: PackedFloat32Array, anim_times: PackedFloat32Array, tints: PackedColorArray,
		alive: PackedByteArray, n: int) -> void:
	var counts := PackedInt32Array()
	counts.resize(types.size())
	for i in n:
		if alive[i] == 1:
			counts[type_of[i]] += 1
	for type: BoidType in _layers:
		if not types.has(type):
			_layers[type].multimesh.visible_instance_count = 0
	for t in types.size():
		var type := types[t]
		var mm := _layer(type).multimesh
		var count := counts[t]
		if mm.instance_count < count:
			mm.instance_count = ceili(count * 1.5)  # room to grow: a new size reallocates the buffer
		var buf := PackedFloat32Array()
		buf.resize(mm.instance_count * STRIDE)
		var frame := frame_size(type)
		var o := 0
		for i in n:
			if alive[i] == 1 and type_of[i] == t:
				write(buf, o, type, frame, positions[i], headings[i], anim_times[i], tints[i])
				o += STRIDE
		mm.buffer = buf
		mm.visible_instance_count = count


## Size of one sprite-sheet frame of [param type] on screen, in px.
static func frame_size(type: BoidType) -> Vector2:
	return type.texture.get_size() / Vector2(type.hframes, type.vframes) * type.size


## Writes one boid into [param buf] at float [param o]: transform, colour, frame.
static func write(buf: PackedFloat32Array, o: int, type: BoidType, frame: Vector2,
		pos: Vector2, heading: float, anim_time: float, color: Color) -> void:
	var angle := 0.0
	var sx := frame.x
	var column := 0
	match type.facing_mode:
		BoidType.FacingMode.ROTATE:
			angle = heading
		BoidType.FacingMode.FLIP:
			if cos(heading) < 0.0:
				sx = -sx
		BoidType.FacingMode.DIRECTIONAL:
			column = posmod(roundi(heading / (TAU / type.hframes)), type.hframes)
	var row := 0
	if type.vframes > 1 and type.animation_fps > 0.0:
		row = int(anim_time * type.animation_fps) % type.vframes
	var c := cos(angle)
	var s := sin(angle)
	# Layout per renderer_rd/storage_rd/mesh_storage.cpp: x.x, y.x, 0, origin.x, x.y, y.y, 0, origin.y.
	buf[o] = c * sx
	buf[o + 1] = -s * frame.y
	buf[o + 2] = 0.0
	buf[o + 3] = pos.x
	buf[o + 4] = s * sx
	buf[o + 5] = c * frame.y
	buf[o + 6] = 0.0
	buf[o + 7] = pos.y
	buf[o + 8] = color.r
	buf[o + 9] = color.g
	buf[o + 10] = color.b
	buf[o + 11] = color.a
	buf[o + 12] = column
	buf[o + 13] = row
	buf[o + 14] = 0.0
	buf[o + 15] = 0.0


## The MultiMeshInstance2D that draws [param type]; created on first use, because the kinds
## of boid in a level are only known when they spawn.
func _layer(type: BoidType) -> MultiMeshInstance2D:
	if _layers.has(type):
		return _layers[type]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.custom_aabb = LAYER_AABB
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"hframes", type.hframes)
	mat.set_shader_parameter(&"vframes", type.vframes)
	var layer := MultiMeshInstance2D.new()
	layer.multimesh = mm
	layer.texture = type.texture
	layer.material = mat
	add_child(layer)
	_layers[type] = layer
	return layer

@tool
class_name PixelMapObstacle
extends Obstacle

## Your drawn PNG map (Transparent = open, Opaque = wall/obstacle)
@export var map_texture: Texture2D:
	set(value):
		map_texture = value
		if is_node_ready():
			_rebuild_sdf(build_in_background and not Engine.is_editor_hint())
		queue_redraw()
		update_configuration_warnings() 

## How many game pixels correspond to one image pixel (e.g. 4.0 for pixel art)
@export var pixel_scale: float = 4.0:
	set(value):
		pixel_scale = maxf(value, 0.1)
		queue_redraw()

## Alpha threshold: above this opacity value, a pixel counts as a wall
@export_range(0.01, 1.0) var alpha_threshold: float = 0.5:
	set(value):
		alpha_threshold = value
		if is_node_ready():
			_rebuild_sdf(build_in_background and not Engine.is_editor_hint())

## Whether the PNG map should also be drawn directly by this node
@export var draw_texture: bool = true:
	set(value):
		draw_texture = value
		queue_redraw()
		
## Background image below the walls. Same pixel size as map_texture,
## scaled and centred the same way.
@export var background_texture: Texture2D:
	set(value):
		background_texture = value
		queue_redraw()

## Group of all obstacles that are still calculating their distance field.
const BUILDING_GROUP := &"level_building"

## While true, a map that is added to the tree calculates its distance field on worker threads
## and the game goes on meanwhile (until it is done there are no walls: [method is_building]).
## Main sets it while a level is loaded behind the level transition and waits for the group.
static var build_in_background: bool = false

var _w: int = 0
var _h: int = 0
var _sdf := PackedFloat32Array() # Stores the distance to the wall in image pixels
var _build_task: int = -1
var _saved_process_mode: ProcessMode = Node.PROCESS_MODE_INHERIT
var _dist_out := PackedFloat32Array()
var _dist_in := PackedFloat32Array()


func _ready() -> void:
	super._ready()
	set_process(false)
	if map_texture != null and _sdf.is_empty():
		_rebuild_sdf(build_in_background and not Engine.is_editor_hint())


func _exit_tree() -> void:
	super._exit_tree()
	_wait_for_build()  # the thread must not outlive the node


func _process(_delta: float) -> void:
	if _build_task != -1 and WorkerThreadPool.is_task_completed(_build_task):
		_wait_for_build()


## True while the distance field is still being calculated in the background.
func is_building() -> bool:
	return _build_task != -1


func bounding_radius() -> float:
	if _w == 0 or _h == 0:
		return 0.0
	# Encloses the entire map (centered around the node position)
	return Vector2(_w, _h).length() * 0.5 * pixel_scale


func surface_distance(world_point: Vector2) -> float:
	if _sdf.is_empty():
		return INF
	var p := _world_to_grid(world_point)
	# Outside the image: distance to the image edge + estimated distance
	if p.x < 0.0 or p.y < 0.0 or p.x >= _w - 1 or p.y >= _h - 1:
		var clamped := p.clamp(Vector2.ZERO, Vector2(_w - 1, _h - 1))
		return (_sample_sdf(clamped) + p.distance_to(clamped)) * pixel_scale
	return _sample_sdf(p) * pixel_scale


func surface_normal(world_point: Vector2) -> Vector2:
	if _sdf.is_empty():
		return Vector2.UP
	var p := _world_to_grid(world_point).clamp(Vector2(1, 1), Vector2(_w - 2, _h - 2))
	# Gradient (slope) of the distance field always points directly away from the wall
	var dx := _sample_sdf(p + Vector2(1.0, 0.0)) - _sample_sdf(p - Vector2(1.0, 0.0))
	var dy := _sample_sdf(p + Vector2(0.0, 1.0)) - _sample_sdf(p - Vector2(0.0, 1.0))
	var grad := Vector2(dx, dy)
	if grad.length_squared() < 0.00001:
		return Vector2.UP
	return global_transform.basis_xform(grad.normalized()).normalized()


# --- Helper functions for coordinates & interpolation ---

func _world_to_grid(world_point: Vector2) -> Vector2:
	var local := to_local(world_point)
	# Grid point (x, y) is the centre of image pixel (x, y), as drawn in _draw(): hence the -0.5.
	return (local / pixel_scale) + Vector2(_w, _h) * 0.5 - Vector2(0.5, 0.5)


func _sample_sdf(p: Vector2) -> float:
	# Bilinear interpolation for smooth transitions between pixels (no stair-stepping)
	var x0 := clampi(int(floor(p.x)), 0, _w - 2)
	var y0 := clampi(int(floor(p.y)), 0, _h - 2)
	var fx := p.x - x0
	var fy := p.y - y0

	var d00 := _sdf[y0 * _w + x0]
	var d10 := _sdf[y0 * _w + x0 + 1]
	var d01 := _sdf[(y0 + 1) * _w + x0]
	var d11 := _sdf[(y0 + 1) * _w + x0 + 1]

	return lerpf(lerpf(d00, d10, fx), lerpf(d01, d11, fx), fy)


func _draw() -> void:
	var size := Vector2(_w, _h) * pixel_scale
	if draw_texture and map_texture != null:
		draw_texture_rect(map_texture, Rect2(-size * 0.5, size), false)


func _get_configuration_warnings() -> PackedStringArray:
	if map_texture == null:
		return PackedStringArray(["map_texture is missing: without a wall image there is no collision."])
	return PackedStringArray()

# --- Signed Distance Field calculation (Chamfer Distance Transform) ---

## Reads the map and calculates the distance field. With [param in_background] the work is done
## by worker threads and the field is taken over a few frames later; otherwise this waits for it.
func _rebuild_sdf(in_background: bool = false) -> void:
	_wait_for_build()
	if map_texture == null:
		_sdf.clear()
		_w = 0
		_h = 0
		return

	var img := map_texture.get_image()
	if img == null:
		return
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)

	_w = img.get_width()
	_h = img.get_height()
	var data := img.get_data()
	var limit := ceili(alpha_threshold * 255.0 - 0.0001)  # smallest alpha byte that is a wall
	_build_task = WorkerThreadPool.add_task(_build_field.bind(data, limit), false, "PixelMapObstacle")
	if in_background:
		add_to_group(BUILDING_GROUP)
		_saved_process_mode = process_mode
		process_mode = Node.PROCESS_MODE_ALWAYS  # also polls while the World stands still
		set_process(true)
	else:
		_wait_for_build()


## Runs on a worker thread: the wall mask and the two distance fields, one of them on a second
## thread. [param rgba] is the image, [param limit] the smallest alpha byte that is a wall.
func _build_field(rgba: PackedByteArray, limit: int) -> void:
	var n := _w * _h
	var solid_mask := PackedByteArray()
	solid_mask.resize(n)
	for i in n:
		solid_mask[i] = 1 if rgba[i * 4 + 3] >= limit else 0
	var inside_task := WorkerThreadPool.add_task(_build_inside.bind(solid_mask))
	var out := _compute_distance_field(solid_mask, false)  # Distance to nearest obstacle
	WorkerThreadPool.wait_for_task_completion(inside_task)
	for i in out.size():
		out[i] -= _dist_in[i]
	_dist_out = out


func _build_inside(solid_mask: PackedByteArray) -> void:
	_dist_in = _compute_distance_field(solid_mask, true)  # Distance outward (if boid is inside)


## Waits for a running calculation and takes over its result.
func _wait_for_build() -> void:
	if _build_task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_build_task)
	_build_task = -1
	_sdf = _dist_out
	_dist_out = PackedFloat32Array()
	_dist_in = PackedFloat32Array()
	if is_in_group(BUILDING_GROUP):
		remove_from_group(BUILDING_GROUP)
		process_mode = _saved_process_mode
	set_process(false)


func _compute_distance_field(mask: PackedByteArray, invert: bool) -> PackedFloat32Array:
	var n := _w * _h
	var d := PackedFloat32Array()
	d.resize(n)
	var inf := float(_w + _h) * 2.0
	var target := 0 if invert else 1

	for i in n:
		d[i] = 0.0 if mask[i] == target else inf

	var diag := 1.41421356
	# Forward pass
	for y in _h:
		for x in _w:
			var idx := y * _w + x
			var v := d[idx]
			if x > 0:
				v = minf(v, d[idx - 1] + 1.0)
			if y > 0:
				v = minf(v, d[idx - _w] + 1.0)
				if x > 0:
					v = minf(v, d[idx - _w - 1] + diag)
				if x < _w - 1:
					v = minf(v, d[idx - _w + 1] + diag)
			d[idx] = v

	# Backward pass
	for y in range(_h - 1, -1, -1):
		for x in range(_w - 1, -1, -1):
			var idx := y * _w + x
			var v := d[idx]
			if x < _w - 1:
				v = minf(v, d[idx + 1] + 1.0)
			if y < _h - 1:
				v = minf(v, d[idx + _w] + 1.0)
				if x < _w - 1:
					v = minf(v, d[idx + _w + 1] + diag)
				if x > 0:
					v = minf(v, d[idx + _w - 1] + diag)
			d[idx] = v

	return d

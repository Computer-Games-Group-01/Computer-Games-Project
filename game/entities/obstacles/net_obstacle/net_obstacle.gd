class_name NetObstacle
extends BoidZone
## Net. Two modes:
##   * box_texture EMPTY: old behaviour. A boid touching a drawn pixel of the sprite is
##     stunned and stays right there.
##   * box_texture SET: one-way trap box. Boids can fly in freely, but once their position
##     is inside the box they can never leave again. They get [member trap_effect]
##     (net_trap.tres: no flocking, no fields, ignored by other boids, slow down softly).
##     Boids that hazards cannot notice ([member BoidEffect.hidden_from] Hazards, e.g. during
##     a speed boost) are not caught, and caught ones are let go.

## In texture pixels (old mode only). > 0 closes small holes, < 0 shrinks the area.
@export_group("Trap box")
## Your drawn collision-box PNG. It is laid over the net sprite: same centre and same
## size as the sprite (any resolution works, it is stretched to the sprite's rectangle).
## Opaque pixels = inside the box.
@export var box_texture: Texture2D
@export_range(0.0, 1.0, 0.05) var box_alpha_threshold: float = 0.1
## true = if the PNG is only an outline, everything enclosed by it counts as inside, too.
## (The outline must be closed, otherwise nothing gets filled.)
@export var fill_enclosed: bool = true
## Effect a caught boid gets. Taken off again when the net lets the boid go.
@export var trap_effect: BoidEffect
## How much speed a boid keeps when it bumps against the inside of the box (0 = none, 1 = all).
@export_range(0.0, 1.0, 0.05) var wall_bounce: float = 1

@onready var _sprite: Sprite2D = $Sprite2D

var _mask: BitMap          # net sprite (old mode)
var _box_mask: BitMap      # collision box (trap mode)
var _size := Vector2i.ZERO      # size of the net sprite texture
var _box_size := Vector2i.ZERO  # size of the box texture
var _reach := 0.0
## Boids caught by this net: boid id -> last position inside the box.
var _caught: Dictionary[int, Vector2] = {}


func _init() -> void:
	solid = true  # BoidWorld calls constrain() after every move


func _ready() -> void:
	super()  # BoidZone: group "uses_boids"
	var tex := _sprite.texture
	if tex != null:
		_size = Vector2i(tex.get_size())

	if box_texture != null:
		var box_img := box_texture.get_image()
		if box_img.is_compressed():
			box_img.decompress()
		_box_size = box_img.get_size()
		_box_mask = BitMap.new()
		_box_mask.create_from_image_alpha(box_img, box_alpha_threshold)
		if fill_enclosed:
			_fill_enclosed(_box_mask, _box_size)
		if _size == Vector2i.ZERO:
			_size = _box_size  # no net sprite: the box texture defines the area


	if _size == Vector2i.ZERO:
		return
	var s := _sprite.global_transform.get_scale()
	_reach = (Vector2(_size).length() * 0.5 + _sprite.offset.length()) * maxf(s.x, s.y)


func get_reach() -> float:
	return _reach


## Lets go of caught boids that hazards no longer notice, then catches boids whose position
## is inside the box.
func _process(_delta: float) -> void:
	if boids == null or _box_mask == null or trap_effect == null:
		return
	_release_unnoticed()
	for i in boids.query_circle(global_position, _reach, BoidEffect.Perceiver.HAZARDS):
		var id := boids.id_of(i)
		var p := boids.position_of(i)
		if not _caught.has(id) and _in_mask(_box_mask, _box_size, p):
			_caught[id] = p
			boids.apply_effect(i, trap_effect)


## Lets go of caught boids that an effect hides from hazards (e.g. speed_boost.tres) and
## forgets boids that died or were rescued.
func _release_unnoticed() -> void:
	for id: int in _caught.keys():
		var i := boids.index_of(id)
		if i == -1:
			_caught.erase(id)
		elif not boids.can_notice(i, BoidEffect.Perceiver.HAZARDS):
			_caught.erase(id)
			boids.remove_effect(i, trap_effect.id)


## Keeps boids caught by THIS box inside it. Free boids are not touched (one-way).
func constrain(boid: Boid) -> void:
	if _box_mask == null or not _caught.has(boid.id):
		return
	var p := boid.position
	if _in_mask(_box_mask, _box_size, p):
		_caught[boid.id] = p
		return

	# The boid crossed the edge: take it back in. Try to keep the part of the move that
	# stays inside (so it slides along the wall), otherwise go back to the last safe spot.
	var last: Vector2 = _caught[boid.id]
	var v := boid.velocity
	var try_x := Vector2(p.x, last.y)
	var try_y := Vector2(last.x, p.y)
	if _in_mask(_box_mask, _box_size, try_x):
		boid.position = try_x
		v.y = -v.y * wall_bounce
	elif _in_mask(_box_mask, _box_size, try_y):
		boid.position = try_y
		v.x = -v.x * wall_bounce
	else:
		boid.position = last
		v = -v * wall_bounce
	boid.velocity = v
	_caught[boid.id] = boid.position


## true, if a drawn pixel of `mask` lies at this world point. The mask is stretched over
## the net sprite's rectangle, so it follows the node's position, rotation and scale.
func _in_mask(mask: BitMap, mask_size: Vector2i, world_point: Vector2) -> bool:
	var local := _sprite.to_local(world_point) - _sprite.offset
	if _sprite.centered:
		local += Vector2(_size) * 0.5
	var px := Vector2i(
		floori(local.x / _size.x * mask_size.x),
		floori(local.y / _size.y * mask_size.y))
	if px.x < 0 or px.y < 0 or px.x >= mask_size.x or px.y >= mask_size.y:
		return false
	return mask.get_bitv(px)


## Marks every pixel as inside that the outline encloses (flood fill from the image border).
func _fill_enclosed(mask: BitMap, size: Vector2i) -> void:
	var w := size.x
	var h := size.y
	var outside := PackedByteArray()
	outside.resize(w * h)
	var stack: Array[Vector2i] = []
	for x in w:
		stack.append(Vector2i(x, 0))
		stack.append(Vector2i(x, h - 1))
	for y in h:
		stack.append(Vector2i(0, y))
		stack.append(Vector2i(w - 1, y))
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		if c.x < 0 or c.y < 0 or c.x >= w or c.y >= h:
			continue
		var idx := c.y * w + c.x
		if outside[idx] == 1 or mask.get_bitv(c):
			continue
		outside[idx] = 1
		stack.append(Vector2i(c.x + 1, c.y))
		stack.append(Vector2i(c.x - 1, c.y))
		stack.append(Vector2i(c.x, c.y + 1))
		stack.append(Vector2i(c.x, c.y - 1))
	for y in h:
		for x in w:
			if outside[y * w + x] == 0:
				mask.set_bit(x, y, true)

class_name PipeOutlet
extends BoidZone
## The water of a [PipeSpawn]: carries fish out of the mouth and keeps everything out of the
## pipe. All settings are on the parent PipeSpawn.

## Extra depth behind the mouth piece that still counts as inside the opening, so waiting fish
## are carried out instead of being pushed through the wall.
const INSIDE_MARGIN := 30.0

var _pipe: PipeSpawn
var _to_local_space := Transform2D.IDENTITY


func _ready() -> void:
	super()
	_pipe = get_parent() as PipeSpawn
	solid = true


func setup(boid_world: BoidWorld) -> void:
	super(boid_world)
	_to_local_space = global_transform.affine_inverse()


func _process(_delta: float) -> void:
	_to_local_space = global_transform.affine_inverse()


func get_reach() -> float:
	return maxf(_pipe.jet_reach, PipeShape.reach(_pipe.length))


func constrain(boid: Boid) -> void:
	var local := _to_local_space * boid.position
	# x = depth into the pipe, which runs towards -x here.
	var inner := Vector2(-local.x, local.y)
	if inner.x >= 0.0 and inner.x <= PipeShape.COLLAR_END + INSIDE_MARGIN \
			and absf(inner.y) < PipeShape.BORE_HALF:
		_eject(boid, 1.0)
		return
	if local.x > 0.0 and local.x < _pipe.jet_reach and _pipe.is_flowing() \
			and absf(local.y) < PipeShape.BORE_HALF + local.x * 0.5:
		_eject(boid, 1.0 - local.x / _pipe.jet_reach)
		return
	var out := PipeShape.keep_out(inner, _pipe.length, 0.0)
	if out != inner:
		var normal := global_transform.basis_xform(Vector2(inner.x - out.x, out.y - inner.y)).normalized()
		boid.position = to_global(Vector2(-out.x, out.y))
		if boid.velocity.dot(normal) < 0.0:
			boid.velocity = boid.velocity.slide(normal)


## Keeps enemies out of the pipe and its mouth.
func push_out(point: Vector2, body_radius: float) -> Vector2:
	var local := _to_local_space * point
	var inner := Vector2(-local.x, local.y)
	var out := PipeShape.keep_out(inner, _pipe.length, body_radius)
	return point if out == inner else to_global(Vector2(-out.x, out.y))


## Moves [param boid] out of the mouth, [param strength] 0 to 1.
func _eject(boid: Boid, strength: float) -> void:
	var delta := minf(get_process_delta_time(), 0.05)
	# A fixed direction per fish within the fan, spread evenly by its id.
	var angle := deg_to_rad(_pipe.spread) * (fposmod(boid.id * 0.618034, 1.0) - 0.5)
	var direction := global_transform.basis_xform(Vector2.RIGHT.rotated(angle)).normalized()
	boid.position += direction * _pipe.eject_speed * strength * delta
	boid.velocity = boid.velocity.lerp(direction * boid.max_speed,
			clampf(strength * 10.0 * delta, 0.0, 1.0))

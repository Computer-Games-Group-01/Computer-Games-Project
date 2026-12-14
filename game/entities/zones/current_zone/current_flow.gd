class_name CurrentFlow
extends BoidZone
## The pull of a [CurrentStream]; all settings are on the parent.
##
## The path is turned into a small grid once (cell -> nearest point of the path), so every boid
## costs the same no matter how long or curvy the path is.

const SAMPLE_STEP := 20.0
const CELL := 20.0

var _stream: CurrentStream
var _points := PackedVector2Array()
var _directions := PackedVector2Array()
var _spacing: float = SAMPLE_STEP
var _length: float = 0.0
var _cells := PackedInt32Array()
var _grid_start := Vector2.ZERO
var _cols: int = 0
var _rows: int = 0
var _reach: float = 0.0
var _delta: float = 0.0
var _to_local_space := Transform2D.IDENTITY


func _ready() -> void:
	super()
	_stream = get_parent() as CurrentStream
	solid = true  # constrain() moves the boids; push_out() stays empty, enemies are not affected


func setup(boid_world: BoidWorld) -> void:
	super(boid_world)
	rebuild()
	enabled = _stream.active


func _process(delta: float) -> void:
	_delta = minf(delta, 0.05)
	_to_local_space = global_transform.affine_inverse()


func get_reach() -> float:
	return _reach


## Reads the path of the parent again.
func rebuild() -> void:
	_points.clear()
	_directions.clear()
	_cells.clear()
	_reach = 0.0
	_to_local_space = global_transform.affine_inverse()
	_length = _stream.path_length()
	if _length < 1.0:
		return
	var count := maxi(2, ceili(_length / SAMPLE_STEP) + 1)
	_spacing = _length / (count - 1)
	var bounds := Rect2(_stream.curve.sample_baked(0.0), Vector2.ZERO)
	for i in count:
		var point := _stream.curve.sample_baked(i * _spacing, true)
		_points.append(point)
		_directions.append(_stream.direction_at(i * _spacing))
		bounds = bounds.expand(point)
		_reach = maxf(_reach, point.length())
	var radius := _stream.width * 0.5 + CELL
	_reach += radius
	bounds = bounds.grow(radius)
	_grid_start = bounds.position
	_cols = ceili(bounds.size.x / CELL)
	_rows = ceili(bounds.size.y / CELL)
	_cells.resize(_cols * _rows)
	_cells.fill(-1)
	var nearest := PackedFloat32Array()
	nearest.resize(_cells.size())
	nearest.fill(radius * radius)
	for i in count:
		var from := Vector2i(((_points[i] - Vector2(radius, radius) - _grid_start) / CELL).floor())
		var to := Vector2i(((_points[i] + Vector2(radius, radius) - _grid_start) / CELL).floor())
		for y in range(maxi(from.y, 0), mini(to.y + 1, _rows)):
			for x in range(maxi(from.x, 0), mini(to.x + 1, _cols)):
				var centre := _grid_start + Vector2(x + 0.5, y + 0.5) * CELL
				var distance := centre.distance_squared_to(_points[i])
				if distance < nearest[y * _cols + x]:
					nearest[y * _cols + x] = distance
					_cells[y * _cols + x] = i


func constrain(boid: Boid) -> void:
	var local := _to_local_space * boid.position
	var x := floori((local.x - _grid_start.x) / CELL)
	var y := floori((local.y - _grid_start.y) / CELL)
	if x < 0 or y < 0 or x >= _cols or y >= _rows:
		return
	var k := _cells[y * _cols + x]
	if k < 0:
		return
	var direction := _directions[k]
	var across := direction.orthogonal()
	var offset := local - _points[k]
	var along := k * _spacing + offset.dot(direction)
	var side := offset.dot(across)
	var half := _stream.width * 0.5
	if along < 0.0 or along > _length or absf(side) >= half:
		return  # before the start, past the end (let go) or beside the current
	var fade := maxf(_stream.fade, 1.0)
	var strength := (1.0 - smoothstep(0.7, 1.0, absf(side) / half)) \
			* clampf(along / fade, 0.3, 1.0) * clampf((_length - along) / fade, 0.2, 1.0)
	var heading := global_transform.basis_xform(direction).normalized()
	boid.position += heading * _stream.speed * strength * _delta
	boid.position -= global_transform.basis_xform(across) * side \
			* minf((0.5 + _stream.grip * 4.0) * strength * _delta, 1.0)
	boid.velocity = boid.velocity.lerp(heading * maxf(boid.velocity.length(), boid.max_speed),
			minf((3.0 + _stream.grip * 9.0) * strength * _delta, 1.0))

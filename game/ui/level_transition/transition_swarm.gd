class_name TransitionSwarm
extends Node2D
## The swarm of the [LevelTransition]: boid sprites that swim to the right in a snaking school
## and start again at the left edge. Only drawn, no simulation, so it costs next to nothing.

const BOID_SCALE := 4.0
const MARGIN := 120.0

var _texture: Texture2D
var _color := Color.WHITE
var _x := PackedFloat32Array()
var _lane := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _wobble := PackedFloat32Array()
var _time: float = 0.0


func _ready() -> void:
	set_process(false)


## Starts [param count] boids with [param texture] in [param color].
func start(count: int, texture: Texture2D, color: Color) -> void:
	_texture = texture
	_color = color
	var width := get_viewport_rect().size.x
	_x.resize(count)
	_lane.resize(count)
	_speed.resize(count)
	_phase.resize(count)
	_wobble.resize(count)
	for i in count:
		_x[i] = randf_range(-MARGIN, width + MARGIN)
		_lane[i] = clampf(randfn(0.0, 0.5), -1.0, 1.0)
		_speed[i] = randf_range(330.0, 450.0)
		_phase[i] = randf() * TAU
		_wobble[i] = randf_range(1.5, 3.0)
	_time = 0.0
	set_process(true)


func stop() -> void:
	set_process(false)
	_x.resize(0)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	var width := get_viewport_rect().size.x
	for i in _x.size():
		_x[i] += _speed[i] * delta
		if _x[i] > width + MARGIN:
			_x[i] -= width + 2.0 * MARGIN
	queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	var view := get_viewport_rect().size
	var half := _texture.get_size() * 0.5
	for i in _x.size():
		var x := _x[i]
		# One slow S-curve for the whole school, plus a little swimming of every fish.
		var arg := x * 0.0035 + _time * 0.9
		var wave := _time * _wobble[i] + _phase[i]
		var y := view.y * 0.45 + _lane[i] * view.y * 0.15 + 70.0 * sin(arg) + 16.0 * sin(wave)
		var climb := 70.0 * cos(arg) * (0.0035 * _speed[i] + 0.9) + 16.0 * _wobble[i] * cos(wave)
		draw_set_transform(Vector2(x, y), atan2(climb, _speed[i]), Vector2(BOID_SCALE, BOID_SCALE))
		draw_texture(_texture, -half, _color)

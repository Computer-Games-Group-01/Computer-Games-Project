@tool
class_name Enemy
extends BoidZone
## Hunter: patrols, chases boids in sight and kills them on contact.

## Boids closer than this die.
@export_range(0.0, 200.0, 1.0, "or_greater", "suffix:px") var kill_radius: float = 40.0:
	set(v):
		kill_radius = v
		queue_redraw()
## Boids closer than this are pushed away.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px") var scare_radius: float = 320.0:
	set(v):
		scare_radius = v
		queue_redraw()
## Push at the enemy's position; it fades to 0 at scare_radius.
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:px/s²") var scare_strength: float = 1200.0
## Speed between the patrol points.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var patrol_speed: float = 120.0
## Must be above the boid speed (about 190 to 230), otherwise it catches nothing.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var chase_speed: float = 260.0
## 0 = does not chase (pure trap or guard).
@export_range(0.0, 2000.0, 1.0, "or_greater", "suffix:px") var sight_range: float = 500.0
## Patrol points relative to the start position. Empty = stands still.
@export var patrol_offsets: Array[Vector2] = []
## Minimum horizontal speed before the fish turns around.
## Prevents flickering while chasing almost vertically.
@export_range(0.0, 200.0, 1.0, "suffix:px/s") var flip_min_speed: float = 20.0

## Position of the previous frame, used to derive the movement direction.
var _last_pos: Vector2
## True while the debug radii are drawn (F3 overlay).
var _debug_drawn: bool = false
## Start position; the patrol points are relative to it.
var _home: Vector2
var _patrol_index: int = 0

## Holds sprite and light so both are mirrored together.
@onready var _visual: Node2D = $Visual


func _ready() -> void:
	super()
	_home = global_position
	_last_pos = global_position


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# Before any early return, so facing updates in every movement state.
	_update_facing(delta)
	# Redraw only when the F3 debug overlay is toggled.
	var dbg := boids != null and boids.debug_draw
	if dbg != _debug_drawn:
		_debug_drawn = dbg
		queue_redraw()
	var prey := _nearest_boid()
	if prey >= 0:
		global_position = global_position.move_toward(boids.position_of(prey), chase_speed * delta)
		return
	if patrol_offsets.is_empty():
		return
	var goal := _home + patrol_offsets[_patrol_index]
	global_position = global_position.move_toward(goal, patrol_speed * delta)
	if global_position.distance_to(goal) < 4.0:
		_patrol_index = (_patrol_index + 1) % patrol_offsets.size()


func _draw() -> void:
	# Debug radii only in the editor or with the F3 overlay.
	if not (Engine.is_editor_hint() or _debug_drawn):
		return
	draw_circle(Vector2.ZERO, scare_radius, Color(1, 0.3, 0.3, 0.05))
	draw_arc(Vector2.ZERO, scare_radius, 0.0, TAU, 48, Color(1, 0.3, 0.3, 0.25), 2.0, true)
	draw_circle(Vector2.ZERO, kill_radius, Color(1, 0.25, 0.25, 0.9))


func get_reach() -> float:
	# kill_radius must never exceed the reach, otherwise nothing is ever killed.
	return maxf(scare_radius, kill_radius)


## BoidWorld calls this only for boids within get_reach().
func get_force_on(boid: Boid) -> Vector2:
	var away := boid.position - global_position
	var d := away.length()
	if d <= kill_radius:
		boid.kill()
		return Vector2.ZERO
	if d >= scare_radius:
		return Vector2.ZERO
	return away / d * scare_strength * (1.0 - d / scare_radius)


## Index of the nearest boid in sight, -1 = none.
func _nearest_boid() -> int:
	if boids == null or sight_range <= 0.0:
		return -1
	var best := -1
	var best_d := INF
	for i in boids.query_circle(global_position, sight_range):
		var d := boids.position_of(i).distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = i
	return best


## Faces the visual in the direction of the last frame's movement.
## The art faces right; moving left mirrors it.
func _update_facing(delta: float) -> void:
	var dx := global_position.x - _last_pos.x
	_last_pos = global_position
	if absf(dx) > flip_min_speed * delta:
		_visual.scale.x = -1.0 if dx < 0.0 else 1.0

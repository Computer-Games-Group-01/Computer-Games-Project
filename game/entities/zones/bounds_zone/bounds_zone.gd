@tool
class_name BoundsZone
extends BoidZone
## A box that keeps the boids inside while it is on, e.g. to hold the swarm in one area at the
## start of a tutorial. Near the edge the boids are pushed back gently, and what still gets
## through (a strong field) is stopped at the edge. A dashed line shows where it is.
##
## The node is the centre of the box; do not rotate or scale it. Switch it off with
## `enabled = false` (e.g. with a [SetEnabledStep]); the line fades out and the boids are free.

## Width and height of the box.
@export var size: Vector2 = Vector2(1000.0, 700.0):
	set(v):
		size = v
		queue_redraw()
## Width of the zone along the edge in which the boids are pushed back gently.
@export_range(0.0, 600.0, 10.0, "suffix:px") var soft_margin: float = 160.0
## Strength of that push, in px/s² right at the edge.
@export_range(0.0, 3000.0, 10.0, "suffix:px/s²") var soft_strength: float = 700.0
## Colour of the dashed line.
@export var line_color: Color = Color(0.55, 0.85, 1.0, 0.55)

var _alpha: float = 0.0


func _ready() -> void:
	super()
	solid = true
	_alpha = 1.0 if Engine.is_editor_hint() else 0.0
	set_process(not Engine.is_editor_hint())


func _process(delta: float) -> void:
	var before := _alpha
	_alpha = move_toward(_alpha, 1.0 if enabled else 0.0, delta * (1.0 if enabled else 2.0))
	if _alpha != before:
		queue_redraw()


func get_reach() -> float:
	return size.length() * 0.5 + 300.0


func get_force_on(boid: Boid) -> Vector2:
	if soft_margin <= 0.0:
		return Vector2.ZERO
	var rect := _rect()
	var push := Vector2(
		clampf(1.0 - (boid.position.x - rect.position.x) / soft_margin, 0.0, 1.0)
		- clampf(1.0 - (rect.end.x - boid.position.x) / soft_margin, 0.0, 1.0),
		clampf(1.0 - (boid.position.y - rect.position.y) / soft_margin, 0.0, 1.0)
		- clampf(1.0 - (rect.end.y - boid.position.y) / soft_margin, 0.0, 1.0))
	return push * soft_strength


func constrain(boid: Boid) -> void:
	var rect := _rect()
	var inside := boid.position.clamp(rect.position, rect.end)
	if inside == boid.position:
		return
	var normal := (inside - boid.position).normalized()  # points into the box
	boid.position = inside
	if boid.velocity.dot(normal) < 0.0:
		boid.velocity = boid.velocity.slide(normal)


func _rect() -> Rect2:
	return Rect2(global_position - size * 0.5, size)


func _draw() -> void:
	if _alpha <= 0.0:
		return
	var color := Color(line_color, line_color.a * _alpha)
	var half := size * 0.5
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], color, 5.0, 36.0)

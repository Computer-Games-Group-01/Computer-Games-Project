class_name Boid
extends RefCounted
## One boid as plain data, without a node of its own. BoidWorld moves it, BoidRenderer draws
## it. Zones read and change position and velocity in get_force_on() and constrain().

signal died(boid: Boid)

## Kind of boid: look and movement.
var type: BoidType
var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
## Gesamtbeschleunigung des letzten Frames (nur zur Info/Debug).
var acceleration: Vector2 = Vector2.ZERO
## Anteil aus den Schwarm-Regeln (bleibt bei steering_stride > 1 zwischen den Updates erhalten).
var flock_accel: Vector2 = Vector2.ZERO
## Id of the group this boid belongs to. Set by BoidWorld, 0 = none yet.
var group: int = 0
## Colour the boid is drawn with: the group colour, mixed by [member BoidType.group_tint].
var tint: Color = Color.WHITE
var max_speed: float = 210.0
var min_speed: float = 80.0
var alive: bool = true
## Smoothed swimming direction in radians. Only for drawing.
var heading: float = 0.0
## Animation clock in seconds. Starts at a random point so boids do not flap in sync.
var anim_time: float = randf() * 10.0

var trapped: bool = false
var trap_zone: BoidZone = null
var trap_inside_position: Vector2 = Vector2.ZERO
var trap_drag: float = 2.0
var trap_stop_speed: float = 6.0


func trap(zone: BoidZone, drag: float, stop_speed: float) -> void:
	if trapped or not alive:
		return
	trapped = true
	trap_zone = zone
	trap_drag = drag
	trap_stop_speed = stop_speed
	trap_inside_position = position


## Boid "stirbt" (schwarzes Loch, Gegner, Falle …). Entfernt wird er
## vom BoidWorld am Anfang des nächsten Frames.
func kill() -> void:
	if not alive:
		return
	alive = false
	died.emit(self)


## Frees a stunned boid, e.g. when the net is cut.
func release() -> void:
	if not trapped:
		return
	trapped = false
	trap_zone = null
	velocity = Vector2.from_angle(randf() * TAU) * min_speed

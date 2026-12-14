@tool
class_name PipeZone
extends RescueZone
## Goal as a drain pipe: a whirlpool pulls boids to the mouth, the current gets faster the
## closer they are, and they disappear inside the pipe. Counts like every [RescueZone].
##
## The node's origin is the centre of the mouth and the pipe runs towards +x; turn or mirror
## the node for other directions. [member RescueZone.radius] is the reach of the whirlpool in
## front of the mouth, the "Pull" settings are the gentle pull around it.
## [br][br]Layers: back of the mouth and whirlpool are behind the boids, pipe and front rim in
## front of them, so the boids really swim into the pipe. The pipe itself is solid.

enum State {
	OPEN,     ## sucks boids in and rescues them
	BLOCKED,  ## grate in front of the mouth: no whirlpool, no pull, nothing gets in
}

# Geometry of the art in world px (art pixels * 5), measured from the centre of the mouth.
const ART_SCALE := 5.0
const COLLAR_END := 70.0   ## where the mouth piece ends and the repeated segments begin
const BORE_HALF := 105.0   ## half height of the opening
const BODY_HALF := 128.0   ## half height of the solid pipe

@export_group("Pipe")
## Open or blocked. May be changed while the game runs, e.g. by a switch.
@export var state: State = State.OPEN:
	set(v):
		state = v
		_apply_state()
## Length of the pipe behind the mouth piece. Make it reach the edge of the level, so that the
## pipe leads out of it.
@export_range(0.0, 6000.0, 10.0, "or_greater", "suffix:px") var length: float = 800.0:
	set(v):
		length = v
		_apply_length()

@export_group("Suction")
## Speed of the current right at the mouth. It comes on top of the boids' own swimming.
@export_range(0.0, 3000.0, 10.0, "or_greater", "suffix:px/s") var suction_speed: float = 900.0
## How the current grows towards the mouth: 1 = evenly, higher = weak far out, strong close by.
@export_range(1.0, 5.0, 0.1) var suction_ramp: float = 2.0
## Spiral of the current. 0 = straight into the mouth.
@export_range(-1.5, 1.5, 0.05) var swirl: float = 0.4
## How deep inside the pipe boids disappear.
@export_range(0.0, 70.0, 1.0, "suffix:px") var capture_depth: float = 60.0
## Boids this close to the point at [member capture_depth] are rescued.
@export_range(5.0, 100.0, 1.0, "suffix:px") var capture_radius: float = 35.0

var _to_local_space := Transform2D.IDENTITY

@onready var _vortex: AnimatedSprite2D = $Vortex
@onready var _body: Sprite2D = $Body
@onready var _grate: Sprite2D = $Grate


func _ready() -> void:
	super()
	solid = true  # constrain() moves the boids and keeps them out of the pipe
	_apply_length()
	_apply_state()


func setup(boid_world: BoidWorld) -> void:
	super(boid_world)
	_to_local_space = global_transform.affine_inverse()


func _process(_delta: float) -> void:
	if boids == null:
		return
	_to_local_space = global_transform.affine_inverse()
	if not _is_sucking():
		return
	var caught := boids.query_circle(to_global(Vector2(capture_depth, 0.0)), capture_radius)
	if not caught.is_empty():
		boids.rescue(caught)


func get_reach() -> float:
	var pipe_reach := Vector2(COLLAR_END + length, BODY_HALF).length()
	return maxf(radius, pipe_reach) if state == State.OPEN else pipe_reach


## Called for every boid within reach after it moved: carries it with the current, or keeps it
## out of the pipe.
func constrain(boid: Boid) -> void:
	var local := _to_local_space * boid.position
	# Early out for most boids: beside the pipe and not in front of an open mouth.
	if absf(local.y) >= BODY_HALF and (local.x >= 0.0 or state != State.OPEN
			or local.length_squared() >= radius * radius):
		return
	var in_mouth := local.x >= 0.0 and local.x <= COLLAR_END and absf(local.y) < BORE_HALF
	if _is_sucking() and (in_mouth or (local.x < 0.0 and local.length_squared() < radius * radius)):
		_suck(boid, local, in_mouth)
	elif state == State.BLOCKED or not in_mouth:
		var out := _out_of_pipe(local, 0.0)
		if out != local:
			var normal := global_transform.basis_xform(out - local).normalized()
			boid.position = to_global(out)
			if boid.velocity.dot(normal) < 0.0:
				boid.velocity = boid.velocity.slide(normal)


## Keeps enemies out of the pipe and its mouth.
func push_out(point: Vector2, body_radius: float) -> Vector2:
	var local := _to_local_space * point
	var out := _out_of_pipe(local, body_radius)
	return point if out == local else to_global(out)


func _is_sucking() -> bool:
	return enabled and state == State.OPEN


## The current: moves the boid towards the mouth, or deeper into the pipe once it is in front
## of the opening. [param local] is the boid position relative to this node.
func _suck(boid: Boid, local: Vector2, in_mouth: bool) -> void:
	var delta := minf(get_process_delta_time(), 0.05)
	var closeness := 1.0 if in_mouth else 1.0 - local.length() / radius
	var speed := suction_speed * pow(closeness, suction_ramp)
	# Far to the side: first to the centre of the opening, otherwise straight inside.
	var lined_up := in_mouth or absf(local.y) < BORE_HALF * 0.8
	var target := Vector2(capture_depth, 0.0) if lined_up else Vector2.ZERO
	var direction := local.direction_to(target)
	direction = (direction + direction.orthogonal() * swirl * (1.0 - closeness)).normalized()
	var step := minf(speed * delta, local.distance_to(target))
	boid.position = to_global(local + direction * step)
	# Turn the boid into the current too, so it looks and swims into the pipe.
	var heading := global_transform.basis_xform(direction).normalized()
	boid.velocity = boid.velocity.lerp(heading * maxf(boid.velocity.length(), speed),
			clampf(closeness * 10.0 * delta, 0.0, 1.0))


## [param local] moved to the nearest side of the solid pipe, for a body of [param body_radius].
## Unchanged if it is not inside.
func _out_of_pipe(local: Vector2, body_radius: float) -> Vector2:
	var left := -body_radius
	var right := COLLAR_END + length + body_radius
	var half := BODY_HALF + body_radius
	if local.x <= left or local.x >= right or absf(local.y) >= half:
		return local
	var to_left := local.x - left
	var to_right := right - local.x
	var to_side := half - absf(local.y)
	if to_side <= to_left and to_side <= to_right:
		return Vector2(local.x, half if local.y >= 0.0 else -half)
	return Vector2(left if to_left <= to_right else right, local.y)


func _apply_state() -> void:
	if not is_node_ready():
		return
	_vortex.visible = state == State.OPEN
	_grate.visible = state == State.BLOCKED
	if not Engine.is_editor_hint():
		var pull := get_node_or_null(^"GoalPull") as GravityField
		if pull != null:
			pull.enabled = pull_enabled and state == State.OPEN


func _apply_length() -> void:
	if is_node_ready():
		_body.region_rect = Rect2(0.0, 0.0, length / ART_SCALE, _body.texture.get_height())


## Only in the editor: reach of the whirlpool and of the gentle pull.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	draw_arc(Vector2.ZERO, radius, PI * 0.5, PI * 1.5, 48, Color(color, 0.8), 4.0, true)
	if pull_enabled:
		draw_arc(Vector2.ZERO, radius * pull_radius_factor, 0.0, TAU, 64, Color(color, 0.35), 2.0, true)

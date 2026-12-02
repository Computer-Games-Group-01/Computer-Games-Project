class_name Boid
extends Sprite2D
## A single boid: state + visual representation. It IS the sprite – the graphic is simply
## swapped in the Inspector (or by replacing the PNG file), with no code changes needed.
## Steering is calculated by BoidWorld.
##
## Sprite conventions (see art/boids/README.md):
##   * Graphic faces RIGHT.
##   * Columns (Hframes) = facing directions, clockwise starting from East (DIRECTIONAL mode only).
##   * Rows (Vframes) = animation frames (play when animation_fps > 0).

signal died(boid: Boid)

enum FacingMode {
	ROTATE,       ## Sprite rotates continuously toward flight direction (default)
	FLIP,         ## No rotation, only flip left/right (side view)
	DIRECTIONAL,  ## Show the matching sprite-sheet column for the flight direction
}

@export var facing_mode: FacingMode = FacingMode.ROTATE
## How strongly the swarm color tints the graphic: 1 = full, 0 = original graphic colors.
@export_range(0.0, 1.0, 0.05) var swarm_tint_strength: float = 1.0
## Animation frames per second (requires Vframes > 1). 0 = no animation.
@export var animation_fps: float = 0.0
## Only used for the vector fallback when no texture is set.
@export var fallback_size: float = 13.0

var velocity: Vector2 = Vector2.ZERO
## Total acceleration from the last frame (for info/debug only).
var acceleration: Vector2 = Vector2.ZERO
## Contribution from the swarm rules (retained between updates when steering_stride > 1).
var flock_accel: Vector2 = Vector2.ZERO
var swarm: Swarm = null
var max_speed: float = 210.0
var min_speed: float = 80.0
var alive: bool = true

var trapped: bool = false
var trap_zone: BoidZone = null
var trap_inside_position: Vector2 = Vector2.ZERO
var trap_drag: float = 2.0
var trap_stop_speed: float = 6.0

## true = only "rotate, no animation": BoidWorld then sets rotation directly
## (fast path, saves one GDScript call per boid per frame).
var simple_visual: bool = true

var _heading: float = 0.0
var _anim_time: float = randf() * 10.0  # random start offset so they don't all flap in lockstep


func _ready() -> void:
	simple_visual = texture == null \
			or (facing_mode == FacingMode.ROTATE and (animation_fps <= 0.0 or vframes <= 1))


## Apply swarm color (called by Swarm.add()).
func apply_swarm_color(color: Color) -> void:
	modulate = Color.WHITE.lerp(color, swarm_tint_strength)


## Immediately set visual representation to current flight direction (e.g. when spawning).
func reset_visual() -> void:
	_heading = velocity.angle()
	update_visual(0.0, 1.0)
	
func trap(zone: BoidZone, drag: float, stop_speed: float) -> void:
	if trapped or not alive:
		return
	trapped = true
	trap_zone = zone
	trap_drag = drag
	trap_stop_speed = stop_speed
	trap_inside_position = position


## Called per frame by BoidWorld. turn_t = rotation smoothing factor (0..1).
func update_visual(delta: float, turn_t: float) -> void:
	_heading = lerp_angle(_heading, velocity.angle(), turn_t)

	if texture == null:  # fallback: vector arrow, always rotates
		rotation = _heading
		return

	var col := 0
	match facing_mode:
		FacingMode.ROTATE:
			rotation = _heading
		FacingMode.FLIP:
			rotation = 0.0
			var c := cos(_heading)
			if c < -0.15:
				flip_h = true
			elif c > 0.15:
				flip_h = false
		FacingMode.DIRECTIONAL:
			rotation = 0.0
			col = posmod(roundi(_heading / (TAU / hframes)), hframes)

	var row := 0
	if vframes > 1 and animation_fps > 0.0:
		_anim_time += delta
		row = int(_anim_time * animation_fps) % vframes
	if col != frame_coords.x or row != frame_coords.y:
		frame_coords = Vector2i(col, row)


func _draw() -> void:
	if texture != null:
		return
	# Fallback without texture: white arrow (swarm color comes via "modulate")
	var s := fallback_size
	draw_colored_polygon(PackedVector2Array([
		Vector2(s, 0.0), Vector2(-s * 0.7, -s * 0.55),
		Vector2(-s * 0.35, 0.0), Vector2(-s * 0.7, s * 0.55),
	]), Color.WHITE)


## Boid "dies" (black hole, enemy, trap, ...). Removed by
## BoidWorld at the end of the frame.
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

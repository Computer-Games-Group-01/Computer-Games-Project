@tool
class_name Enemy
extends BoidZone
## Template for every enemy. Inherit from it (or from a scene that uses it) and set the
## exports; override the virtual hooks at the bottom only for behaviour that differs.
##
## Per frame: tick timers, look for a target, act on boids (kill, effect triggers), pick a
## state, move. States: IDLE, PATROL, CHASE, RETURN (back to the patrol after a chase or stun),
## STUNNED, DEAD.
##
## Needs [BoidWorld.is_lure] and [BoidWorld.field_force_on] (see boid_world_patch.md).
##
## Scene layout: root Node2D with this script and a child Node2D called "Visual" that holds
## sprite and lights (it is mirrored to face the movement direction; the art faces right).

signal state_changed(new_state: State, old_state: State)
signal damaged(amount: float, hp_left: float)
signal died
## Boids this enemy killed in one frame.
signal boids_killed(count: int)

enum State { IDLE, PATROL, CHASE, RETURN, STUNNED, DEAD }
enum MovementMode {
	STATIC,  ## stands still (returns to its spot if pushed away)
	PATH,    ## follows a Path2D drawn in the editor
	POINTS,  ## visits patrol_offsets, relative to the start position
	WANDER,  ## free roaming: random spots around the start position, with pauses
}
enum PathMode {
	LOOP,       ## wraps around (close the curve so the end meets the start)
	PING_PONG,  ## turns around at both ends
}

## Distance at which a goal counts as reached.
const ARRIVE_DISTANCE := 6.0
## A wandering enemy that pushes against a wall for this long (s) gives up its goal.
const WALL_STUCK_TIME := 1.0

@export_group("Health")
## Hit points. Boids cannot hurt enemies; items, hazards or other code call take_damage().
@export_range(1.0, 10000.0, 1.0, "or_greater") var max_hp: float = 1.0
## true = take_damage() does nothing.
@export var invulnerable: bool = true
## Stun after every hit that does not kill.
@export_range(0.0, 5.0, 0.05, "suffix:s") var hurt_stun_time: float = 0.0

@export_group("Movement")
@export var movement_mode: MovementMode = MovementMode.STATIC:
	set(v):
		movement_mode = v
		queue_redraw()
		update_configuration_warnings()
## Speed on patrol and when returning.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var patrol_speed: float = 120.0
## Must be above the boid speed (about 190 to 230), otherwise it catches nothing.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px/s") var chase_speed: float = 260.0
## How fast it changes velocity. 0 = instant (snappy), higher = heavier and smoother.
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:px/s²") var acceleration: float = 0.0
## Minimum horizontal speed before the visual turns around.
## Prevents flickering while chasing almost vertically.
@export_range(0.0, 200.0, 1.0, "suffix:px/s") var flip_min_speed: float = 20.0
## Direction the enemy faces at the start (also decides where a vision cone points while it stands still).
@export var start_facing_left: bool = false:
	set(v):
		start_facing_left = v
		_facing = Vector2.LEFT if v else Vector2.RIGHT
		_side = -1.0 if v else 1.0
		if is_node_ready():
			_apply_facing_visual(v)
		queue_redraw()

@export_subgroup("Path (mode PATH)")
## The Path2D to follow. It can be anywhere in the level; the enemy does not have to be its child.
@export var path: Path2D:
	set(v):
		path = v
		update_configuration_warnings()
@export var path_mode: PathMode = PathMode.LOOP
## Where on the path it starts, 0 to 1.
@export_range(0.0, 1.0, 0.01) var path_start: float = 0.0
@export var path_random_start: bool = false
@export var path_reverse: bool = false

@export_subgroup("Points (mode POINTS)")
## Patrol points relative to the start position.
@export var patrol_offsets: Array[Vector2] = []

@export_subgroup("Wander (mode WANDER)")
@export_range(0.0, 3000.0, 1.0, "or_greater", "suffix:px") var wander_radius: float = 300.0:
	set(v):
		wander_radius = v
		queue_redraw()
@export_range(0.0, 20.0, 0.1, "suffix:s") var wander_pause_min: float = 0.5
@export_range(0.0, 20.0, 0.1, "suffix:s") var wander_pause_max: float = 2.0

@export_group("Vision")
## Distance at which it notices boids. 0 = blind: it never chases (pure trap or guard).
@export_range(0.0, 2000.0, 1.0, "or_greater", "suffix:px") var sight_range: float = 500.0:
	set(v):
		sight_range = v
		queue_redraw()
## Width of the vision cone in front of it. 360 = sees all around. Once it chases,
## it keeps track of its prey in every direction.
@export_range(10.0, 360.0, 1.0, "suffix:°") var sight_angle: float = 360.0:
	set(v):
		sight_angle = v
		queue_redraw()
## How long it keeps hunting the last spot it saw a boid after losing sight.
@export_range(0.0, 10.0, 0.1, "suffix:s") var lose_sight_time: float = 1.5
## Chasing stops this far from the start position. 0 = unlimited.
@export_range(0.0, 3000.0, 1.0, "or_greater", "suffix:px") var leash_radius: float = 0.0:
	set(v):
		leash_radius = v
		queue_redraw()

@export_group("Attack")
## Boids inside kill_radius die.
@export var kills_boids: bool = true:
	set(v):
		kills_boids = v
		queue_redraw()
@export_range(0.0, 200.0, 1.0, "or_greater", "suffix:px") var kill_radius: float = 40.0:
	set(v):
		kill_radius = v
		queue_redraw()
## Centre of the kill circle relative to the enemy, for a fish facing right. Mirrors with the
## visual. E.g. (60, 0) puts it at the nose of a swordfish.
@export var kill_offset: Vector2 = Vector2.ZERO:
	set(v):
		kill_offset = v
		queue_redraw()

@export_group("Effects on boids")
## Stun, slow, ... as BoidEffects with a radius and a trigger. See [EnemyEffectTrigger].
@export var effect_triggers: Array[EnemyEffectTrigger] = []:
	set(v):
		effect_triggers = v
		queue_redraw()

@export_group("Scare field")
## Pushes boids inside scare_radius away, like a force field.
@export var scare_enabled: bool = true:
	set(v):
		scare_enabled = v
		queue_redraw()
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px") var scare_radius: float = 320.0:
	set(v):
		scare_radius = v
		queue_redraw()
## Push at the enemy's position; it fades to 0 at scare_radius.
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:px/s²") var scare_strength: float = 1200.0

@export_group("Gravity fields")
## true = [GravityField]s (and black holes) pull this enemy too.
@export var affected_by_gravity_fields: bool = false
## Share of the field's pull that arrives: 0 = none, 1 = like a boid, 2 = twice as much.
@export_range(0.0, 2.0, 0.05) var gravity_susceptibility: float = 1.0
## How fast a push fades (per second). Low = it drifts long, high = it recovers at once.
@export_range(0.0, 20.0, 0.1, "suffix:1/s") var gravity_drag: float = 2.0
## Top speed of the push alone, on top of its own movement.
@export_range(0.0, 2000.0, 10.0, "or_greater", "suffix:px/s") var max_push_speed: float = 400.0

@export_group("Walls")
## true = solid [Obstacle]s (the tile walls, rocks) block this enemy, it slides along them.
## An enemy on a path stops at a wall the path leads through; draw the path around it.
@export var collide_with_walls: bool = true
## Distance between the enemy's centre and a wall surface at which it stops: its body size.
@export_range(0.0, 300.0, 1.0, "or_greater", "suffix:px") var wall_radius: float = 50.0

## Hit points left.
var hp: float = 1.0
var state: State = State.IDLE

var _home: Vector2
var _vel: Vector2 = Vector2.ZERO
## Velocity from gravity fields, on top of _vel.
var _push: Vector2 = Vector2.ZERO
var _facing: Vector2 = Vector2.RIGHT
## 1 = faces right, -1 = faces left. Mirrors every zone offset.
var _side: float = 1.0
var _last_pos: Vector2
var _stun_left: float = 0.0
var _slow_left: float = 0.0
var _slow_scale: float = 1.0
## Id of the boid being hunted. 0 = none (ids start at 1).
var _target_id: int = 0
var _last_seen: Vector2
var _lost_timer: float = 0.0
var _seeing: bool = false
var _patrol_index: int = 0
var _path_offset: float = 0.0
var _path_dir: float = 1.0
var _wander_goal: Vector2
var _has_wander_goal: bool = false
var _wander_pause: float = 0.0
var _trigger_timers := PackedFloat32Array()
## Per trigger: ids of the boids that were inside at the last check.
var _trigger_inside: Array[Dictionary] = []
## The one Boid view handed to the gravity fields.
var _view := Boid.new()
var _debug_drawn: bool = false
## Solid obstacles of the level, collected in setup().
var _walls: Array[Obstacle] = []
## How long (s) the enemy has been pushed out of a wall without a break.
var _blocked_time: float = 0.0

## Holds sprite and light so both are mirrored together.
@onready var _visual: Node2D = get_node_or_null("Visual")


func _ready() -> void:
	super()
	hp = max_hp
	_facing = Vector2.LEFT if start_facing_left else Vector2.RIGHT
	_apply_facing_visual(start_facing_left)
	if Engine.is_editor_hint():
		return
	_home = global_position
	if movement_mode == MovementMode.PATH and _path_valid():
		_path_dir = -1.0 if path_reverse else 1.0
		var length := path.curve.get_baked_length()
		_path_offset = length * (randf() if path_random_start else path_start)
		global_position = _path_point(_path_offset)
		_home = global_position
	_wander_pause = randf_range(wander_pause_min, maxf(wander_pause_min, wander_pause_max))
	_last_pos = global_position
	_reset_trigger_state()


func setup(boid_world: BoidWorld) -> void:
	super(boid_world)
	# The walls are in the level like the enemy, so both are freed together.
	_walls.clear()
	for node in get_tree().get_nodes_in_group(BoidWorld.USERS_GROUP):
		var wall := node as Obstacle
		if wall != null and wall.solid:
			_walls.append(wall)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# Redraw while the F3 debug overlay is on (the vision cone turns with the enemy).
	var dbg := boids != null and boids.debug_draw
	if dbg or dbg != _debug_drawn:
		_debug_drawn = dbg
		queue_redraw()
	if state == State.DEAD:
		return
	_stun_left = maxf(_stun_left - delta, 0.0)
	_slow_left = maxf(_slow_left - delta, 0.0)
	var stunned := _stun_left > 0.0
	if not stunned:
		_update_target(delta)
		_act_on_boids(delta)
	_update_state(stunned)
	_move(delta, stunned)
	_update_facing(delta)


# --------------------------------------------------------------------------
# Public API: for items, hazards, other scripts
# --------------------------------------------------------------------------

## Does nothing while [member invulnerable].
func take_damage(amount: float, source: Node = null) -> void:
	if state == State.DEAD or invulnerable or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	damaged.emit(amount, hp)
	_on_damaged(amount, source)
	if hp <= 0.0:
		die()
	elif hurt_stun_time > 0.0:
		stun(hurt_stun_time)


func heal(amount: float) -> void:
	if state != State.DEAD:
		hp = minf(hp + amount, max_hp)


## Kills the enemy regardless of [member invulnerable].
func die() -> void:
	if state == State.DEAD:
		return
	_set_state(State.DEAD)
	enabled = false  # the scare field switches off
	_vel = Vector2.ZERO
	died.emit()
	_on_died()


## No moving, hunting or attacking for [param seconds]. Longer stuns win.
func stun(seconds: float) -> void:
	_stun_left = maxf(_stun_left, seconds)


## Multiplies patrol and chase speed by [param factor] for [param seconds].
## The stronger slow wins while one is running.
func slow(factor: float, seconds: float) -> void:
	_slow_scale = factor if _slow_left <= 0.0 else minf(_slow_scale, factor)
	_slow_left = maxf(_slow_left, seconds)


func is_stunned() -> bool:
	return _stun_left > 0.0


## The boid being hunted as an id (see BoidWorld.index_of). 0 = none.
func target_id() -> int:
	return _target_id


# --------------------------------------------------------------------------
# BoidZone interface
# --------------------------------------------------------------------------

func get_reach() -> float:
	return scare_radius if scare_enabled else 0.0


## BoidWorld calls this only for boids within get_reach(). Killing happens in _process().
func get_force_on(boid: Boid) -> Vector2:
	var away := boid.position - global_position
	var d := away.length()
	if d <= kill_radius or d >= scare_radius or d < 0.001:
		return Vector2.ZERO
	return away / d * scare_strength * (1.0 - d / scare_radius)


# --------------------------------------------------------------------------
# Target, attack
# --------------------------------------------------------------------------

func _update_target(delta: float) -> void:
	_seeing = false
	if boids == null or sight_range <= 0.0:
		_target_id = 0
		return
	var found := _find_target(_target_id != 0)
	if found >= 0:
		_target_id = boids.id_of(found)
		_last_seen = boids.position_of(found)
		_lost_timer = lose_sight_time
		_seeing = true
	elif _target_id != 0:
		_lost_timer -= delta
		# Give up when the time is over, the prey is gone or nothing is at the last spot.
		if _lost_timer <= 0.0 or boids.index_of(_target_id) == -1 \
				or global_position.distance_to(_last_seen) <= ARRIVE_DISTANCE:
			_target_id = 0


func _act_on_boids(delta: float) -> void:
	if boids == null:
		return
	if kills_boids and kill_radius > 0.0:
		var hit := boids.query_circle(_zone_pos(kill_offset), kill_radius,
				BoidEffect.Perceiver.ENEMIES)
		if not hit.is_empty():
			boids.kill(hit)
			boids_killed.emit(hit.size())
			_on_boids_killed(hit.size())
	_run_triggers(delta)


func _run_triggers(delta: float) -> void:
	if _trigger_timers.size() != effect_triggers.size():
		_reset_trigger_state()
	for k in effect_triggers.size():
		var t := effect_triggers[k]
		if t == null or t.radius <= 0.0 or (t.effect == null and not t.kills):
			continue
		_trigger_timers[k] -= delta
		if _trigger_timers[k] > 0.0:
			continue
		_trigger_timers[k] = t.interval
		if t.only_when_chasing and state != State.CHASE:
			_trigger_inside[k] = {}
			continue
		var hits := boids.query_circle(_zone_pos(t.offset), t.radius, BoidEffect.Perceiver.ENEMIES)
		var affected := PackedInt32Array()
		if t.kind == EnemyEffectTrigger.Kind.AURA:
			affected = hits
		else:
			var now := {}
			for i in hits:
				var id := boids.id_of(i)
				now[id] = true
				if not _trigger_inside[k].has(id):
					affected.append(i)
			_trigger_inside[k] = now
		_hit_with(t, affected)


## Applies one trigger to boids: chance, then effect and/or death.
func _hit_with(t: EnemyEffectTrigger, indices: PackedInt32Array) -> void:
	var chosen := PackedInt32Array()
	for i in indices:
		if t.chance >= 1.0 or randf() <= t.chance:
			chosen.append(i)
	if chosen.is_empty():
		return
	if t.effect != null:
		for i in chosen:
			var away := (boids.position_of(i) - global_position).normalized()
			var target := Vector2.ZERO
			match t.steer_target:
				EnemyEffectTrigger.SteerTarget.AWAY_FROM_ENEMY:
					target = away
				EnemyEffectTrigger.SteerTarget.TOWARD_ENEMY:
					target = -away
				EnemyEffectTrigger.SteerTarget.POINT_AT_ENEMY:
					target = global_position
			boids.apply_effect(i, t.effect, target)
	if t.kills:
		boids.kill(chosen)
		boids_killed.emit(chosen.size())
		_on_boids_killed(chosen.size())


## World position of a zone offset given for a fish facing right.
func _zone_pos(offset: Vector2) -> Vector2:
	return global_position + Vector2(offset.x * _side, offset.y)


## Same in the enemy's own space, for drawing.
func _zone_local(offset: Vector2) -> Vector2:
	return Vector2(offset.x * _side, offset.y)


func _reset_trigger_state() -> void:
	_trigger_timers.resize(effect_triggers.size())
	_trigger_timers.fill(0.0)
	_trigger_inside.clear()
	for k in effect_triggers.size():
		_trigger_inside.append({})


# --------------------------------------------------------------------------
# State and movement
# --------------------------------------------------------------------------

func _update_state(stunned: bool) -> void:
	var next := state
	if stunned:
		next = State.STUNNED
	elif _target_id != 0:
		next = State.CHASE
	elif state == State.CHASE or state == State.STUNNED:
		next = State.RETURN
	elif state == State.RETURN:
		if global_position.distance_to(_patrol_anchor()) <= ARRIVE_DISTANCE:
			next = _rest_state()
	else:
		next = _rest_state()
	_set_state(next)


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	var old := state
	state = new_state
	state_changed.emit(new_state, old)
	_on_state_changed(new_state, old)


## State when nothing is going on: patrolling if the mode has something to patrol.
func _rest_state() -> State:
	match movement_mode:
		MovementMode.PATH:
			return State.PATROL if _path_valid() else State.IDLE
		MovementMode.POINTS:
			return State.PATROL if not patrol_offsets.is_empty() else State.IDLE
		MovementMode.WANDER:
			return State.PATROL
	return State.IDLE


## Where RETURN and IDLE walk to.
func _patrol_anchor() -> Vector2:
	match movement_mode:
		MovementMode.PATH:
			if _path_valid():
				return _path_point(_path_offset)
		MovementMode.POINTS:
			if not patrol_offsets.is_empty():
				return _home + patrol_offsets[_patrol_index]
		MovementMode.WANDER:
			if _has_wander_goal:
				return _wander_goal
	return _home


func _move(delta: float, stunned: bool) -> void:
	var mult := _slow_scale if _slow_left > 0.0 else 1.0
	var desired := Vector2.ZERO
	if not stunned:
		match state:
			State.CHASE:
				desired = _steer_to(_chase_goal(), chase_speed * mult, delta)
			State.PATROL:
				desired = _patrol_velocity(delta, patrol_speed * mult)
			State.IDLE, State.RETURN:
				desired = _steer_to(_patrol_anchor(), patrol_speed * mult, delta)
	if acceleration > 0.0:
		_vel = _vel.move_toward(desired, acceleration * delta)
	else:
		_vel = desired

	_update_push(delta)
	global_position += (_vel + _push) * delta
	if collide_with_walls:
		_collide_with_walls(delta)
	if boids != null:
		global_position = global_position.clamp(boids.world_rect.position, boids.world_rect.end)


## Pushes the enemy out of every wall closer than [member wall_radius] and removes the part of
## its movement that points into the wall, so it slides along it.
func _collide_with_walls(delta: float) -> void:
	var blocked := false
	for wall in _walls:
		var depth: float = wall_radius - wall.surface_distance(global_position)
		if depth <= 0.0:
			continue
		blocked = true
		var normal: Vector2 = wall.surface_normal(global_position)
		global_position += normal * depth
		_vel -= normal * minf(_vel.dot(normal), 0.0)
		_push -= normal * minf(_push.dot(normal), 0.0)
	_blocked_time = _blocked_time + delta if blocked else 0.0


func _inside_wall(point: Vector2) -> bool:
	for wall in _walls:
		if wall.surface_distance(point) < wall_radius:
			return true
	return false


func _chase_goal() -> Vector2:
	var goal := _last_seen
	if leash_radius > 0.0:
		goal = _home + (goal - _home).limit_length(leash_radius)
	return goal


func _patrol_velocity(delta: float, speed: float) -> Vector2:
	match movement_mode:
		MovementMode.PATH:
			return _path_velocity(delta, speed)
		MovementMode.POINTS:
			if patrol_offsets.is_empty():
				return Vector2.ZERO
			var goal := _home + patrol_offsets[_patrol_index]
			if global_position.distance_to(goal) <= ARRIVE_DISTANCE:
				_patrol_index = (_patrol_index + 1) % patrol_offsets.size()
				goal = _home + patrol_offsets[_patrol_index]
			return _steer_to(goal, speed, delta)
		MovementMode.WANDER:
			return _wander_velocity(delta, speed)
	return Vector2.ZERO


## The enemy follows a "carrot" that runs along the path. Close to it, the enemy sticks to the
## path exactly; if something pushed it away (gravity field), the carrot waits until it is back.
func _path_velocity(delta: float, speed: float) -> Vector2:
	if not _path_valid() or delta <= 0.0:
		return Vector2.ZERO
	var carrot := _path_point(_path_offset)
	if global_position.distance_to(carrot) > ARRIVE_DISTANCE:
		return _steer_to(carrot, speed, delta)
	_advance_path(speed * delta)
	return (_path_point(_path_offset) - global_position) / delta


func _advance_path(distance: float) -> void:
	var length := path.curve.get_baked_length()
	_path_offset += _path_dir * distance
	if path_mode == PathMode.LOOP:
		_path_offset = posmod(_path_offset, length)
	elif _path_offset >= length:
		_path_offset = length
		_path_dir = -1.0
	elif _path_offset <= 0.0:
		_path_offset = 0.0
		_path_dir = 1.0


func _path_valid() -> bool:
	return path != null and path.curve != null and path.curve.point_count >= 2 \
			and path.curve.get_baked_length() > 0.0


func _path_point(offset: float) -> Vector2:
	return path.to_global(path.curve.sample_baked(offset, true))


func _wander_velocity(delta: float, speed: float) -> Vector2:
	if _wander_pause > 0.0:
		_wander_pause -= delta
		return Vector2.ZERO
	if not _has_wander_goal:
		# A few tries, so the goal does not lie inside a wall.
		for _try in 8:
			_wander_goal = _home + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * wander_radius
			if boids != null:
				_wander_goal = _wander_goal.clamp(boids.world_rect.position, boids.world_rect.end)
			if not collide_with_walls or not _inside_wall(_wander_goal):
				break
		_has_wander_goal = true
	var arrived := global_position.distance_to(_wander_goal) <= ARRIVE_DISTANCE
	# Stuck behind a wall: take a break and pick another goal.
	if arrived or _blocked_time > WALL_STUCK_TIME:
		_has_wander_goal = false
		_blocked_time = 0.0
		_wander_pause = randf_range(wander_pause_min, maxf(wander_pause_min, wander_pause_max))
		return Vector2.ZERO
	return _steer_to(_wander_goal, speed, delta)


## Velocity towards [param point] that neither overshoots it nor, with acceleration, arrives too fast.
func _steer_to(point: Vector2, speed: float, delta: float) -> Vector2:
	var offset := point - global_position
	var dist := offset.length()
	if dist < 0.001:
		return Vector2.ZERO
	var cap := minf(speed, dist / maxf(delta, 0.0001))
	if acceleration > 0.0:
		cap = minf(cap, sqrt(2.0 * acceleration * dist))
	return offset / dist * cap


## Gravity fields push, they do not steer: the push fades by itself and the enemy walks back.
func _update_push(delta: float) -> void:
	if not affected_by_gravity_fields or boids == null:
		_push = Vector2.ZERO
		return
	_view.position = global_position
	_view.velocity = _vel + _push
	_view.max_speed = chase_speed
	_push += boids.field_force_on(_view) * gravity_susceptibility * delta
	_push *= exp(-gravity_drag * delta)
	_push = _push.limit_length(max_push_speed)


## Turns the visual and the vision cone in the direction of the last frame's movement.
func _update_facing(delta: float) -> void:
	var moved := global_position - _last_pos
	_last_pos = global_position
	var min_move := flip_min_speed * delta
	if moved.length() > min_move:
		_facing = moved.normalized()
	if absf(moved.x) > min_move:
		_apply_facing_visual(moved.x < 0.0)


## The art faces right; [param left] mirrors it.
func _apply_facing_visual(left: bool) -> void:
	_side = -1.0 if left else 1.0
	if _visual != null:
		_visual.scale.x = _side


# --------------------------------------------------------------------------
# Debug drawing and editor warnings
# --------------------------------------------------------------------------

func _draw() -> void:
	# Debug radii only in the editor or with the F3 overlay.
	if not (Engine.is_editor_hint() or _debug_drawn):
		return
	var px := screen_px()
	var home := to_local(_home) if not Engine.is_editor_hint() else Vector2.ZERO
	if scare_enabled:
		draw_circle(Vector2.ZERO, scare_radius, Color(1, 0.3, 0.3, 0.05))
		draw_arc(Vector2.ZERO, scare_radius, 0.0, TAU, 48, Color(1, 0.3, 0.3, 0.25), 2.0 * px, true)
	if sight_range > 0.0:
		var yellow := Color(1, 0.9, 0.3)
		if sight_angle >= 360.0:
			draw_arc(Vector2.ZERO, sight_range, 0.0, TAU, 64, Color(yellow, 0.3), 1.5 * px, true)
		else:
			var a := _facing.angle()
			var half := deg_to_rad(sight_angle) * 0.5
			draw_arc(Vector2.ZERO, sight_range, a - half, a + half, 32, Color(yellow, 0.5), 2.0 * px, true)
			draw_line(Vector2.ZERO, Vector2.from_angle(a - half) * sight_range, Color(yellow, 0.5), 1.5 * px)
			draw_line(Vector2.ZERO, Vector2.from_angle(a + half) * sight_range, Color(yellow, 0.5), 1.5 * px)
	if leash_radius > 0.0:
		draw_arc(home, leash_radius, 0.0, TAU, 64, Color(1, 1, 1, 0.2), 1.5 * px, true)
	if movement_mode == MovementMode.WANDER and wander_radius > 0.0:
		draw_arc(home, wander_radius, 0.0, TAU, 64, Color(0.5, 1, 0.5, 0.3), 1.5 * px, true)
	for t in effect_triggers:
		if t != null and t.radius > 0.0:
			var c := _zone_local(t.offset)
			if t.kills:
				draw_circle(c, t.radius, Color(1, 0.25, 0.25, 0.6))
			draw_arc(c, t.radius, 0.0, TAU, 48, Color(t.debug_color, 0.6), 2.0 * px, true)
	if kills_boids:
		draw_circle(_zone_local(kill_offset), kill_radius, Color(1, 0.25, 0.25, 0.9))


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if get_node_or_null("Visual") == null:
		warnings.append("Add a Node2D called \"Visual\" that holds the sprite and lights.")
	if movement_mode == MovementMode.PATH and not _path_valid():
		warnings.append("Mode PATH needs a Path2D with a curve of at least two points in the \"Path\" slot.")
	return warnings


# --------------------------------------------------------------------------
# Hooks: override in subclasses
# --------------------------------------------------------------------------

## Index of the boid to hunt (valid this frame only), -1 = none. [param alerted] is true while
## it already hunts something. Default: nearest boid in sight, lures first,
## the vision cone only counts before the hunt starts. Boids hidden from enemies are not seen.
func _find_target(alerted: bool) -> int:
	if sight_angle >= 360.0 or alerted:
		return boids.nearest(global_position, sight_range, BoidEffect.Perceiver.ENEMIES)
	var best := -1
	var best_d := INF
	var best_lure := false
	var half := deg_to_rad(sight_angle) * 0.5
	for i in boids.query_circle(global_position, sight_range, BoidEffect.Perceiver.ENEMIES):
		var offset := boids.position_of(i) - global_position
		if absf(_facing.angle_to(offset)) > half:
			continue
		var lure := boids.is_lure(i)
		if best_lure and not lure:
			continue
		var d := offset.length_squared()
		if d < best_d or (lure and not best_lure):
			best = i
			best_d = d
			best_lure = lure
	return best


func _on_state_changed(_new_state: State, _old_state: State) -> void:
	pass


func _on_damaged(_amount: float, _source: Node) -> void:
	pass


func _on_boids_killed(_count: int) -> void:
	pass


## Default: disappears. Override for an animation, then call queue_free() yourself.
func _on_died() -> void:
	queue_free()

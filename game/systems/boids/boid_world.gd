class_name BoidWorld
extends Node2D
## Simulates all boids. Every boid is a row in the packed arrays below, there is no node or
## object per boid. Zones get a [Boid] view of one row in get_force_on() and constrain().
##
## Per frame:
##   1. remove boids killed or rescued in the last frame, count down effects
##   2. sort the boids into the neighbour grid
##   3. flocking rules for every boid, spread over worker threads
##   4. every group_update_interval seconds: recompute the groups ([BoidGroups])
##   5. per boid on the main thread: courage, zones, steering, move, collide
##   6. let dead boids sink, only while one is still sinking
##   7. draw ([BoidRenderer])
##
## BoidWorld stays at (0, 0), so boid positions are world positions.

## Boids were rescued, e.g. by a RescueZone. They disappear at the start of the next frame.
signal boids_rescued(count: int)
## Boids died, e.g. eaten or swallowed. They leave the simulation at once.
signal boids_died(count: int)

## Global group (Project Settings > Globals > Groups) of everything that needs the simulation.
## World calls setup(boid_world: BoidWorld) on its members after loading a level.
const USERS_GROUP := &"uses_boids"
## Boids per worker-thread task.
const CHUNK := 32
## Steps of _process() measured in profile_usec, in this order. Shown by the debug mode.
const PROFILE_STEPS: Array[String] = [
	"Cleanup", "Grid", "Flocking", "Groups", "Movement", "Dead boids", "Drawing",
]
## Bits in _fx_flags above the Perceiver bits of BoidEffect.hidden_from.
const FLAG_LURE := 1 << 8
const FLAG_FROZEN := 1 << 9

@export var settings: FlockSettings
## Kind of boid for spawn points that set none.
@export var default_type: BoidType
## Colour per group id, repeated when there are more groups than colours.
@export var swarm_colors: Array[Color] = [
	Color("913B65"), Color("8B2E49"), Color("BA3D4B"), Color("114038"),
	Color("#337961"), Color("#48497B"), Color("D36E45")
]

var world_rect: Rect2 = Rect2(0, 0, 6400, 3600)
## Group the player has selected (Tab). 0 = none.
var selected_group: int = 0
var debug_draw: bool = false
## Microseconds each step of the last frame took, by PROFILE_STEPS. Costs a few clock reads
## per frame; read by the debug mode and the Monitors tab of the editor's debugger.
var profile_usec := PackedInt64Array()

# --- One row per boid. Rows are swapped on removal, so an index is only valid within a frame;
# --- the id stays.
var _n: int = 0
var _ids := PackedInt32Array()
## Index into _types.
var _type := PackedInt32Array()
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
## Flocking acceleration in use; kept between updates when steering_stride > 1.
var _flock := PackedVector2Array()
## Flocking acceleration computed this frame by the worker threads.
var _acc := PackedVector2Array()
## Smoothed swimming direction in radians, for drawing.
var _heading := PackedFloat32Array()
var _anim := PackedFloat32Array()
var _max_speed := PackedFloat32Array()
## Random factor of the top speed, rolled at spawn. reload_settings() keeps it.
var _speed_roll := PackedFloat32Array()
var _min_speed := PackedFloat32Array()
var _gid := PackedInt32Array()
## Courage, 0 to BoidType.courage_max.
var _courage := PackedFloat32Array()
## Neighbours the flocking rules counted, for courage.
var _mates := PackedInt32Array()
## 0 = killed or rescued this frame, removed at the start of the next one.
var _alive := PackedByteArray()
## Colour the renderer uses: group tint times effect colour.
var _tint := PackedColorArray()
# --- Effect cache per boid, rebuilt in _refresh_fx() when an effect starts or ends. ---
var _fx_speed := PackedFloat32Array()
var _fx_accel := PackedFloat32Array()
var _fx_flock := PackedFloat32Array()
var _fx_fields := PackedFloat32Array()
var _fx_drag := PackedFloat32Array()
var _fx_steer := PackedInt32Array()
var _fx_steer_strength := PackedFloat32Array()
var _fx_target := PackedVector2Array()
## BoidEffect.Perceiver bits, FLAG_LURE, FLAG_FROZEN.
var _fx_flags := PackedInt32Array()
var _fx_color := PackedColorArray()

# --- Dead boids, one row each. They are not simulated: they sink to their floor and lie still
# --- until clear(). See FlockSettings.corpses_enabled.
var _corpse_type := PackedInt32Array()
var _corpse_pos := PackedVector2Array()
## Swimming direction at death, so the dead boid faces the same side.
var _corpse_heading := PackedFloat32Array()
## Height (y) at which the dead boid comes to rest.
var _corpse_floor := PackedFloat32Array()
## Dead boids still sinking.
var _sinking: int = 0
## true = the renderer draws the dead boids again this frame.
var _corpses_changed: bool = false

## Kinds of boid in this level with their flocking scales and courage rules, by type index.
var _types: Array[BoidType] = []
var _type_sep := PackedFloat32Array()
var _type_ali := PackedFloat32Array()
var _type_coh := PackedFloat32Array()
var _type_field := PackedFloat32Array()
var _type_courage_max := PackedFloat32Array()
var _type_courage_gain := PackedFloat32Array()
var _type_courage_loss := PackedFloat32Array()
var _type_courage_min := PackedInt32Array()
var _type_sink := PackedFloat32Array()

var _next_id: int = 1
var _index_of: Dictionary[int, int] = {}
## Active effects per boid id (only boids that have any).
var _effects: Dictionary[int, Array] = {}
## Rows to remove at the start of the next frame.
var _removed := PackedInt32Array()
var _zones: Array[BoidZone] = []
var _frame: int = 0
var _groups := BoidGroups.new()
## Seconds until the groups are recomputed.
var _group_timer: float = 0.0
## Neighbour grid over _pos, rebuilt every frame.
var _grid := BoidGrid.new()
## The one view zones get.
var _view := Boid.new()

# Copies of the settings for the worker threads.
var _perc2: float = 0.0
var _sep2: float = 0.0
var _inv_sep: float = 1.0
var _sep_gain: float = 0.0
var _ali_gain: float = 0.0
var _coh_gain: float = 0.0
var _max_force: float = 0.0
var _stride: int = 1

@onready var _renderer: BoidRenderer = %Renderer
## Finds the floor below a boid that died. Set mask and length in boid_world.tscn.
@onready var _floor_ray: RayCast2D = %FloorRay


func _ready() -> void:
	transform = Transform2D.IDENTITY
	profile_usec.resize(PROFILE_STEPS.size())
	if settings == null:
		settings = FlockSettings.new()


# --------------------------------------------------------------------------
# Spawn, query, rescue, kill
# --------------------------------------------------------------------------

## Spawns [param count] boids of [param type] as one new group.
## type null = [member default_type].
func spawn(center: Vector2, count: int, spawn_radius: float, type: BoidType = null) -> void:
	if type == null:
		type = default_type
	var t := _type_index(type)
	var group := _groups.new_group(count)
	var heading := randf() * TAU
	var first := _n
	_resize(_n + count)
	for i in range(first, _n):
		var roll := randf_range(1.0 - type.speed_jitter, 1.0 + type.speed_jitter)
		var top := settings.max_speed * type.speed_scale * roll
		var low := settings.min_speed * type.speed_scale
		var v := Vector2.from_angle(heading + randf_range(-0.6, 0.6)) * randf_range(low, top)
		_ids[i] = _next_id
		_index_of[_next_id] = i
		_next_id += 1
		_type[i] = t
		_pos[i] = center + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * spawn_radius
		_vel[i] = v
		_flock[i] = Vector2.ZERO
		_acc[i] = Vector2.ZERO
		_heading[i] = v.angle()
		_anim[i] = randf() * 10.0
		_max_speed[i] = top
		_speed_roll[i] = roll
		_min_speed[i] = low
		_gid[i] = group
		_courage[i] = 0.0
		_mates[i] = 0
		_alive[i] = 1
		_reset_fx(i)
	if selected_group == 0:
		selected_group = group


## Indices of all living boids inside the circle that [param perceiver] can notice
## ([enum BoidEffect.Perceiver], 0 = every boid). Valid only until the BoidWorld's next frame,
## so do not store them; use id_of() for that.
func query_circle(center: Vector2, radius: float, perceiver: int = 0) -> PackedInt32Array:
	var found := PackedInt32Array()
	if _grid.items.is_empty():
		return found
	var cells := _grid.cell_bounds(center, radius)
	var r2 := radius * radius
	for cy in range(cells.position.y, cells.end.y):
		var row := cy * _grid.cols
		for k in range(_grid.cell_start[row + cells.position.x], _grid.cell_start[row + cells.end.x]):
			var j := _grid.items[k]
			if j < _n and _alive[j] == 1 and (_fx_flags[j] & perceiver) == 0 \
					and _pos[j].distance_squared_to(center) <= r2:
				found.append(j)
	return found


## Index of the boid nearest to [param center] within [param radius] that [param perceiver]
## can notice. Boids with a lure effect come before all others. -1 = none.
func nearest(center: Vector2, radius: float, perceiver: int = 0) -> int:
	var best := -1
	var best_d := INF
	var best_lure := false
	for i in query_circle(center, radius, perceiver):
		var lure := (_fx_flags[i] & FLAG_LURE) != 0
		if best_lure and not lure:
			continue
		var d := _pos[i].distance_squared_to(center)
		if d < best_d or (lure and not best_lure):
			best = i
			best_d = d
			best_lure = lure
	return best

## True if boid [param index] carries a lure effect. Enemies prefer these boids.
func is_lure(index: int) -> bool:
	return (_fx_flags[index] & FLAG_LURE) != 0

## True if [param perceiver] ([enum BoidEffect.Perceiver]) can notice boid [param index]:
## no effect on it hides it from them. Same test as the perceiver of [method query_circle].
func can_notice(index: int, perceiver: int) -> bool:
	return (_fx_flags[index] & perceiver) == 0


## Summed acceleration of all enabled [GravityField]s at the position of [param view].
## For things that are not boids but should be pulled like them, e.g. enemies.
func field_force_on(view: Boid) -> Vector2:
	var total := Vector2.ZERO
	for zone in _zones:
		if not zone.enabled or not zone is GravityField:
			continue
		if view.position.distance_squared_to(zone.global_position) > pow(zone.get_reach(), 2.0):
			continue
		total += zone.get_force_on(view)
	return total

## [param point] moved out of every enabled solid zone (walls, rocks; nets let it pass), for a
## body of [param radius]. For things that are not boids, e.g. enemies.
func push_out_of_solid_zones(point: Vector2, radius: float) -> Vector2:
	var p := point
	for zone in _zones:
		if not zone.enabled or not zone.solid:
			continue
		var reach := zone.get_reach() + radius
		if p.distance_squared_to(zone.global_position) > reach * reach:
			continue
		p = zone.push_out(p, radius)
	return p

## Position of a boid returned by query_circle().
func position_of(index: int) -> Vector2:
	return _pos[index]


## Velocity of a boid returned by query_circle().
func velocity_of(index: int) -> Vector2:
	return _vel[index]


## Id of a boid returned by query_circle(). Stays the same as long as the boid lives.
func id_of(index: int) -> int:
	return _ids[index]


## Index of the boid with [param id] in this frame. -1 = it no longer lives.
func index_of(id: int) -> int:
	return _index_of[id] if _index_of.has(id) else -1


## Rescues boids: they disappear and count for the round via [signal boids_rescued].
func rescue(indices: PackedInt32Array) -> void:
	var count := 0
	for i in indices:
		if _mark_removed(i):
			count += 1
	if count > 0:
		boids_rescued.emit(count)


## Kills boids. They count for the round via [signal boids_died] and, with
## [member FlockSettings.corpses_enabled], sink to the floor below them.
func kill(indices: PackedInt32Array) -> void:
	var count := 0
	for i in indices:
		if _mark_removed(i):
			count += 1
			if settings.corpses_enabled:
				_add_corpse(i)
	if count > 0:
		boids_died.emit(count)


## Living boids. Boids killed or rescued this frame no longer count,
## even though they are removed only at the start of the next frame.
func boid_count() -> int:
	return _n - _removed.size()


## Dead boids lying or sinking in the level.
func corpse_count() -> int:
	return _corpse_pos.size()


## Kinds of boid spawned so far in this level.
func types() -> Array[BoidType]:
	var list: Array[BoidType] = []
	list.assign(_types)
	return list


## Reads [member settings] and every spawned [BoidType] again, e.g. after changing them while
## the game runs (debug mode). Living boids get the new speeds and keep their random spread.
func reload_settings() -> void:
	_read_types()
	for i in _n:
		var type := _types[_type[i]]
		_max_speed[i] = settings.max_speed * type.speed_scale * _speed_roll[i]
		_min_speed[i] = settings.min_speed * type.speed_scale
		_update_tint(i)


## Values of one boid for debug views, by label.
func describe(index: int) -> Dictionary:
	var effects := PackedStringArray()
	for active: ActiveEffect in _effects.get(_ids[index], []):
		effects.append(String(active.effect.id))
	var t := _type[index]
	return {
		"Boid": "#%d (%s)" % [_ids[index], _types[t].id],
		"Group": _gid[index],
		"Speed": "%d / %d px/s" % [roundi(_vel[index].length()),
				roundi(_max_speed[index] * _fx_speed[index])],
		"Courage": "%d / %d" % [roundi(_courage[index]), roundi(_type_courage_max[t])],
		"Neighbours": _mates[index],
		"Effects": ", ".join(effects) if not effects.is_empty() else "-",
	}


## Removes all boids, dead boids and groups, e.g. when the level changes.
func clear() -> void:
	_resize(0)
	_corpse_type.clear()
	_corpse_pos.clear()
	_corpse_heading.clear()
	_corpse_floor.clear()
	_sinking = 0
	_corpses_changed = true
	_removed.clear()
	_index_of.clear()
	_effects.clear()
	_types.clear()
	_type_sep.clear()
	_type_ali.clear()
	_type_coh.clear()
	_type_field.clear()
	_type_courage_max.clear()
	_type_courage_gain.clear()
	_type_courage_loss.clear()
	_type_courage_min.clear()
	_type_sink.clear()
	_groups = BoidGroups.new()
	selected_group = 0
	_group_timer = 0.0
	_grid.rebuild(_pos, world_rect, settings.perception_radius)


## Registers a zone. Called by BoidZone.setup(), do not call it directly.
func add_zone(zone: BoidZone) -> void:
	if not _zones.has(zone):
		_zones.append(zone)


## Unregisters a zone. Called by BoidZone._exit_tree().
func remove_zone(zone: BoidZone) -> void:
	_zones.erase(zone)


# --------------------------------------------------------------------------
# Effects
# --------------------------------------------------------------------------

## Puts [param effect] on boid [param index]. [param target] is the direction
## (ALONG_DIRECTION) or point (TO_POINT) for the effect's steering.
## The effect already on the boid: [member BoidEffect.reapply] decides.
func apply_effect(index: int, effect: BoidEffect, target: Vector2 = Vector2.ZERO) -> void:
	if _alive[index] == 0:
		return
	var list: Array = _effects.get_or_add(_ids[index], [])
	for active: ActiveEffect in list:
		if active.effect.id == effect.id:
			match effect.reapply:
				BoidEffect.Reapply.REFRESH:
					active.time_left = effect.duration
					active.target = target
					_refresh_fx(index)
				BoidEffect.Reapply.EXTEND:
					active.time_left += effect.duration
			return
	var added := ActiveEffect.new()
	added.effect = effect
	added.time_left = effect.duration
	added.target = target
	list.append(added)
	_refresh_fx(index)


## Puts [param effect] on every boid of [param group], e.g. for an item.
func apply_effect_to_group(group: int, effect: BoidEffect, target: Vector2 = Vector2.ZERO) -> void:
	for i in _n:
		if _gid[i] == group:
			apply_effect(i, effect, target)


## Removes the effect with [param effect_id] from boid [param index], e.g. when a net is cut.
func remove_effect(index: int, effect_id: StringName) -> void:
	var id := _ids[index]
	if not _effects.has(id):
		return
	var list: Array = _effects[id]
	for k in range(list.size() - 1, -1, -1):
		var active: ActiveEffect = list[k]
		if active.effect.id == effect_id:
			list.remove_at(k)
	if list.is_empty():
		_effects.erase(id)
	_refresh_fx(index)

## Removes the effect with [param effect_id] from every boid that has it, e.g. when the
## time of an item is over.
func remove_effect_from_all(effect_id: StringName) -> void:
	for id: int in _effects.keys():
		remove_effect(_index_of[id], effect_id)


# --------------------------------------------------------------------------
# Groups
# --------------------------------------------------------------------------

## Selects the next group in [method group_ids]. Nothing to select = 0.
func select_next_group() -> void:
	var ids := group_ids()
	if ids.is_empty():
		selected_group = 0
		return
	selected_group = ids[(ids.find(selected_group) + 1) % ids.size()]


## Ids of the groups the player can select (at least
## [member FlockSettings.selectable_min_size] boids), lowest id first.
func group_ids() -> Array[int]:
	var ids: Array[int] = []
	for id: int in _groups.sizes:
		if _groups.sizes[id] >= settings.selectable_min_size:
			ids.append(id)
	ids.sort()
	return ids


## Boids in [param group] at the last group update.
func group_size(group: int) -> int:
	return _groups.sizes[group] if _groups.sizes.has(group) else 0


## Average position of the boids in [param group]. Vector2.ZERO if the group has none.
func group_center(group: int) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for i in _n:
		if _gid[i] == group:
			sum += _pos[i]
			count += 1
	return sum / count if count > 0 else Vector2.ZERO


## Average velocity of the boids in [param group].
func group_velocity(group: int) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for i in _n:
		if _gid[i] == group:
			sum += _vel[i]
			count += 1
	return sum / count if count > 0 else Vector2.ZERO


## Largest distance of a boid in [param group] from the group centre.
func group_radius(group: int) -> float:
	var center := group_center(group)
	var r2 := 0.0
	for i in _n:
		if _gid[i] == group:
			r2 = maxf(r2, _pos[i].distance_squared_to(center))
	return sqrt(r2)


## Average courage of the boids in [param group]. 0 if the group has none.
func group_courage(group: int) -> float:
	var sum := 0.0
	var count := 0
	for i in _n:
		if _gid[i] == group:
			sum += _courage[i]
			count += 1
	return sum / count if count > 0 else 0.0


## Colour of [param group] from [member swarm_colors].
func group_color(group: int) -> Color:
	return swarm_colors[(group - 1) % swarm_colors.size()]


# --------------------------------------------------------------------------
# Frame
# --------------------------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var t := Time.get_ticks_usec()
	_purge_removed()
	_tick_effects(delta)
	_frame += 1
	t = _lap(0, t)
	_grid.rebuild(_pos, world_rect, settings.perception_radius)
	t = _lap(1, t)
	_compute_flock_rules()
	t = _lap(2, t)
	_update_groups(delta)
	t = _lap(3, t)
	_move(delta)
	t = _lap(4, t)
	_sink_corpses(delta)
	t = _lap(5, t)
	_renderer.draw_boids(_types, _type, _pos, _heading, _anim, _tint, _alive, _n)
	if _corpses_changed:
		_corpses_changed = false
		_renderer.draw_corpses(_types, _corpse_type, _corpse_pos, _corpse_heading)
	_lap(6, t)
	queue_redraw()


## Stores the time since [param start] as step [param step] of profile_usec and returns now.
func _lap(step: int, start: int) -> int:
	var now := Time.get_ticks_usec()
	profile_usec[step] = now - start
	return now


## Removes the rows marked in kill() and rescue(), highest index first, by moving the last
## row into the gap.
func _purge_removed() -> void:
	if _removed.is_empty():
		return
	_removed.sort()
	var n := _n
	for k in range(_removed.size() - 1, -1, -1):
		var i := _removed[k]
		var id := _ids[i]
		_index_of.erase(id)
		_effects.erase(id)
		n -= 1
		if i != n:
			_copy_row(n, i)
	_removed.clear()
	_resize(n)


## Counts down the effects and rebuilds the cache of boids whose effects ended.
func _tick_effects(delta: float) -> void:
	for id: int in _effects.keys():
		var list: Array = _effects[id]
		var ended := false
		for k in range(list.size() - 1, -1, -1):
			var active: ActiveEffect = list[k]
			if active.effect.duration <= 0.0:
				continue
			active.time_left -= delta
			if active.time_left <= 0.0:
				list.remove_at(k)
				ended = true
		if list.is_empty():
			_effects.erase(id)
		if ended:
			_refresh_fx(_index_of[id])


func _compute_flock_rules() -> void:
	if _n == 0:
		return
	var s := settings
	_perc2 = s.perception_radius * s.perception_radius
	_sep2 = s.separation_radius * s.separation_radius
	_inv_sep = 1.0 / s.separation_radius
	_sep_gain = s.separation_weight * s.max_force
	_ali_gain = s.alignment_weight * s.steer_gain
	_coh_gain = s.cohesion_weight * s.max_force / s.perception_radius
	_max_force = s.max_force
	_stride = maxi(s.steering_stride, 1)

	var chunks := ceili(float(_n) / CHUNK)
	if s.use_threads and chunks > 1:
		var task := WorkerThreadPool.add_group_task(_compute_chunk, chunks, -1, true, "boid rules")
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for c in chunks:
			_compute_chunk(c)


## May run on a worker thread: reads the arrays and writes only _acc and _mates of its own boids.
func _compute_chunk(chunk: int) -> void:
	var first := chunk * CHUNK
	var last := mini(first + CHUNK, _n)
	for i in range(first, last):
		if _stride == 1 or (i + _frame) % _stride == 0:
			_acc[i] = _flock_rules(i)


## Flocking acceleration of boid [param i]. Also stores its neighbour count in _mates.
func _flock_rules(i: int) -> Vector2:
	var weight := _fx_flock[i]
	if weight <= 0.0 or _alive[i] == 0:
		_mates[i] = 0
		return Vector2.ZERO
	var pos := _pos
	var vel := _vel
	var flags := _fx_flags
	var items := _grid.items
	var starts := _grid.cell_start
	var cols := _grid.cols
	var p: Vector2 = pos[i]
	var cell: int = _grid.boid_cell[i]
	var cx: int = cell % cols
	@warning_ignore("integer_division")
	var cy: int = (cell - cx) / cols
	var x0 := maxi(cx - 1, 0)
	var x1 := mini(cx + 1, cols - 1)
	var y0 := maxi(cy - 1, 0)
	var y1 := mini(cy + 1, _grid.rows - 1)

	var sep := Vector2.ZERO
	var ali := Vector2.ZERO
	var coh := Vector2.ZERO
	var mates := 0
	var perc2 := _perc2
	var sep2 := _sep2
	var inv_sep := _inv_sep
	for ny in range(y0, y1 + 1):
		var row := ny * cols
		for k in range(starts[row + x0], starts[row + x1 + 1]):
			var j: int = items[k]
			if j == i or (flags[j] & BoidEffect.Perceiver.BOIDS) != 0:
				continue
			var off: Vector2 = pos[j] - p
			var d2 := off.length_squared()
			if d2 > perc2:
				continue
			# Separation grows softly from 0 at the edge to 1 at contact.
			if d2 < sep2 and d2 > 0.0001:
				var d := sqrt(d2)
				sep -= off * ((1.0 - d * inv_sep) / d)
			# Alignment and cohesion with every neighbour, so groups that meet merge.
			ali += vel[j]
			coh += pos[j]
			mates += 1

	_mates[i] = mates
	var t := _type[i]
	var accel := sep * (_sep_gain * _type_sep[t])
	if mates > 0:
		var inv := 1.0 / mates
		accel += (ali * inv - vel[i]) * (_ali_gain * _type_ali[t])  # match the neighbours' velocity
		accel += (coh * inv - p) * (_coh_gain * _type_coh[t])       # spring towards their centre
	return accel.limit_length(_max_force) * weight


## Recomputes the groups every [member FlockSettings.group_update_interval] seconds,
## recolours boids that changed group and keeps a group selected.
func _update_groups(delta: float) -> void:
	_group_timer -= delta
	if _group_timer > 0.0:
		return
	_group_timer = settings.group_update_interval
	var link := minf(settings.group_link_radius, settings.perception_radius)
	var labels := _groups.update(_pos, _gid, _grid, link)
	for i in _n:
		if labels[i] != _gid[i]:
			_gid[i] = labels[i]
			_update_tint(i)
	if group_size(selected_group) < settings.selectable_min_size:
		selected_group = _largest_group()


## The selectable group with the most boids. 0 = none.
func _largest_group() -> int:
	var best := 0
	for id: int in group_ids():
		if best == 0 or _groups.sizes[id] > _groups.sizes[best]:
			best = id
	return best


## Zones, steering, speed limits, moving and hard collisions for every living boid.
func _move(delta: float) -> void:
	# Collect the zones once per frame (fields, black holes, obstacles, enemies, nets …).
	var zones: Array[BoidZone] = []
	var zpos := PackedVector2Array()
	var zreach2 := PackedFloat32Array()
	var solids: Array[int] = []
	for zone in _zones:
		if not zone.enabled:
			continue
		var reach := zone.get_reach()
		if reach <= 0.0:
			continue
		zones.append(zone)
		zpos.append(zone.global_position)
		zreach2.append(reach * reach)
		if zone.solid:
			solids.append(zones.size() - 1)

	var s := settings
	var turn_t := 1.0 - exp(-s.turn_smoothing * delta) if s.turn_smoothing > 0.0 else 1.0
	var lo := world_rect.position
	var hi := world_rect.end

	for i in _n:
		if _alive[i] == 0:
			continue
		if _stride == 1 or (i + _frame) % _stride == 0:
			_flock[i] = _acc[i]
		_anim[i] += delta
		var t := _type[i]
		# Courage rises among enough neighbours and sinks otherwise.
		var change := -_type_courage_loss[t]
		if _mates[i] >= _type_courage_min[t]:
			change = _type_courage_gain[t]
		_courage[i] = clampf(_courage[i] + change * delta, 0.0, _type_courage_max[t])
		if (_fx_flags[i] & FLAG_FROZEN) != 0:
			_vel[i] = Vector2.ZERO
			continue
		var p := _pos[i]
		var v := _vel[i]
		var speed_scale := _fx_speed[i]

		var external := Vector2.ZERO
		var fields := _fx_fields[i] * _type_field[t]
		if fields > 0.0:
			var view_filled := false
			for k in zones.size():
				if p.distance_squared_to(zpos[k]) > zreach2[k]:
					continue
				if not view_filled:
					_fill_view(i)
					view_filled = true
				external += zones[k].get_force_on(_view)
			external = (external * fields).limit_length(s.max_external_force)

		var accel := (_flock[i] + _boundary_force(p) + external) * _fx_accel[i] \
				+ _steer_force(i, p, v)
		v += accel * delta

		# Drag slows down softly and lifts the minimum speed (e.g. caught in a net).
		var drag := _fx_drag[i]
		if drag > 0.0:
			v *= exp(-drag * delta)
		var top := _max_speed[i] * speed_scale
		var speed := v.length()
		if speed > top:
			v = v / speed * top
		elif drag <= 0.0:
			var low := _min_speed[i] * speed_scale
			if speed < low:
				v = v / speed * low if speed > 0.001 else Vector2.from_angle(randf() * TAU) * low

		p += v * delta
		# Hard world border as a safety net.
		if p.x < lo.x or p.x > hi.x:
			v.x = -v.x
		if p.y < lo.y or p.y > hi.y:
			v.y = -v.y
		p = p.clamp(lo, hi)

		# Hard collisions (obstacles, nets).
		var collided := false
		for k in solids:
			if p.distance_squared_to(zpos[k]) > zreach2[k]:
				continue
			if not collided:
				_pos[i] = p
				_vel[i] = v
				_fill_view(i)
				collided = true
			zones[k].constrain(_view)
		if collided:
			p = _view.position
			v = _view.velocity

		_pos[i] = p
		_vel[i] = v
		_heading[i] = lerp_angle(_heading[i], v.angle(), turn_t)


## Lets dead boids sink towards their floor. Costs nothing once all of them lie still.
func _sink_corpses(delta: float) -> void:
	if _sinking == 0:
		return
	for k in _corpse_pos.size():
		var p := _corpse_pos[k]
		var rest := _corpse_floor[k]
		if p.y >= rest:
			continue
		p.y = minf(p.y + _type_sink[_corpse_type[k]] * delta, rest)
		_corpse_pos[k] = p
		if p.y >= rest:
			_sinking -= 1
	_corpses_changed = true


## Acceleration from the steering of the boid's newest steering effect.
func _steer_force(i: int, p: Vector2, v: Vector2) -> Vector2:
	match _fx_steer[i]:
		BoidEffect.Steer.KEEP_HEADING:
			return v.normalized() * _fx_steer_strength[i]
		BoidEffect.Steer.ALONG_DIRECTION:
			return _fx_target[i].normalized() * _fx_steer_strength[i]
		BoidEffect.Steer.TO_POINT:
			return p.direction_to(_fx_target[i]) * _fx_steer_strength[i]
	return Vector2.ZERO


func _boundary_force(pos: Vector2) -> Vector2:
	var m := settings.boundary_margin
	var r := world_rect
	var push := Vector2.ZERO
	if pos.x < r.position.x + m:
		push.x = (r.position.x + m - pos.x) / m
	elif pos.x > r.end.x - m:
		push.x = -(pos.x - (r.end.x - m)) / m
	if pos.y < r.position.y + m:
		push.y = (r.position.y + m - pos.y) / m
	elif pos.y > r.end.y - m:
		push.y = -(pos.y - (r.end.y - m)) / m
	return push * settings.boundary_force


# --------------------------------------------------------------------------
# Rows
# --------------------------------------------------------------------------

## Marks a boid for removal at the start of the next frame. false = it was already marked.
func _mark_removed(i: int) -> bool:
	if _alive[i] == 0:
		return false
	_alive[i] = 0
	_removed.append(i)
	return true


## Leaves a dead boid where boid [param i] died. It sinks until it lies on the floor below.
func _add_corpse(i: int) -> void:
	var t := _type[i]
	var p := _pos[i]
	var rest := _floor_below(p) - BoidRenderer.dead_frame_size(_types[t]).y * 0.5
	_corpse_type.append(t)
	_corpse_pos.append(p)
	_corpse_heading.append(_heading[i])
	_corpse_floor.append(maxf(rest, p.y))
	if rest > p.y:
		_sinking += 1
	_corpses_changed = true


## Height of the floor below [param p]: the highest of the FloorRay's first hit (physics
## bodies, e.g. a TileMap) and the solid zones below (e.g. the rocks of a PixelMapObstacle),
## else the bottom of [member world_rect]. Runs once per dead boid, never while it sinks.
func _floor_below(p: Vector2) -> float:
	var y := world_rect.end.y
	_floor_ray.position = p
	_floor_ray.force_raycast_update()
	if _floor_ray.is_colliding():
		y = minf(_floor_ray.get_collision_point().y, y)
	# TODO(tilemap): Temporary. The rocks have no physics bodies yet, so the FloorRay cannot
	# hit them and the solid zones report their own surface instead. Once the TileMap with a
	# physics layer (branch feature/tilemap) is the ground, remove this loop together with
	# BoidZone.floor_below() and Obstacle.floor_below(); the FloorRay alone then finds the
	# floor. Keep them only if levels still use CircleObstacle or RectObstacle as ground.
	for zone in _zones:
		if not zone.enabled or not zone.solid:
			continue
		var reach := zone.get_reach()
		var c := zone.global_position
		if absf(c.x - p.x) > reach or c.y + reach < p.y:
			continue  # the zone does not reach below p
		y = minf(zone.floor_below(p, y), y)
	return y


func _fill_view(i: int) -> void:
	_view.index = i
	_view.id = _ids[i]
	_view.type = _types[_type[i]]
	_view.position = _pos[i]
	_view.velocity = _vel[i]
	_view.max_speed = _max_speed[i] * _fx_speed[i]
	_view.group = _gid[i]
	_view.courage = _courage[i]


## Type index of [param type]; registers it with its flocking scales and courage rules on
## first use.
func _type_index(type: BoidType) -> int:
	var t := _types.find(type)
	if t < 0:
		_types.append(type)
		_read_types()
		t = _types.size() - 1
	return t


## Copies the flocking scales, courage rules and sink speed of every type into the arrays the
## simulation reads.
func _read_types() -> void:
	var count := _types.size()
	_type_sep.resize(count)
	_type_ali.resize(count)
	_type_coh.resize(count)
	_type_field.resize(count)
	_type_courage_max.resize(count)
	_type_courage_gain.resize(count)
	_type_courage_loss.resize(count)
	_type_courage_min.resize(count)
	_type_sink.resize(count)
	for t in count:
		var type := _types[t]
		_type_sep[t] = type.separation_scale
		_type_ali[t] = type.alignment_scale
		_type_coh[t] = type.cohesion_scale
		_type_field[t] = type.field_scale
		_type_courage_max[t] = type.courage_max
		_type_courage_gain[t] = type.courage_gain
		_type_courage_loss[t] = type.courage_loss
		_type_courage_min[t] = type.courage_min_neighbours
		_type_sink[t] = type.sink_speed


func _resize(n: int) -> void:
	_n = n
	_ids.resize(n)
	_type.resize(n)
	_pos.resize(n)
	_vel.resize(n)
	_flock.resize(n)
	_acc.resize(n)
	_heading.resize(n)
	_anim.resize(n)
	_max_speed.resize(n)
	_speed_roll.resize(n)
	_min_speed.resize(n)
	_gid.resize(n)
	_courage.resize(n)
	_mates.resize(n)
	_alive.resize(n)
	_tint.resize(n)
	_fx_speed.resize(n)
	_fx_accel.resize(n)
	_fx_flock.resize(n)
	_fx_fields.resize(n)
	_fx_drag.resize(n)
	_fx_steer.resize(n)
	_fx_steer_strength.resize(n)
	_fx_target.resize(n)
	_fx_flags.resize(n)
	_fx_color.resize(n)


## Copies row [param from] over row [param to].
func _copy_row(from: int, to: int) -> void:
	_ids[to] = _ids[from]
	_index_of[_ids[to]] = to
	_type[to] = _type[from]
	_pos[to] = _pos[from]
	_vel[to] = _vel[from]
	_flock[to] = _flock[from]
	_acc[to] = _acc[from]
	_heading[to] = _heading[from]
	_anim[to] = _anim[from]
	_max_speed[to] = _max_speed[from]
	_speed_roll[to] = _speed_roll[from]
	_min_speed[to] = _min_speed[from]
	_gid[to] = _gid[from]
	_courage[to] = _courage[from]
	_mates[to] = _mates[from]
	_alive[to] = _alive[from]
	_tint[to] = _tint[from]
	_fx_speed[to] = _fx_speed[from]
	_fx_accel[to] = _fx_accel[from]
	_fx_flock[to] = _fx_flock[from]
	_fx_fields[to] = _fx_fields[from]
	_fx_drag[to] = _fx_drag[from]
	_fx_steer[to] = _fx_steer[from]
	_fx_steer_strength[to] = _fx_steer_strength[from]
	_fx_target[to] = _fx_target[from]
	_fx_flags[to] = _fx_flags[from]
	_fx_color[to] = _fx_color[from]


## Effect cache of a boid without effects.
func _reset_fx(i: int) -> void:
	_fx_speed[i] = 1.0
	_fx_accel[i] = 1.0
	_fx_flock[i] = 1.0
	_fx_fields[i] = 1.0
	_fx_drag[i] = 0.0
	_fx_steer[i] = BoidEffect.Steer.NONE
	_fx_steer_strength[i] = 0.0
	_fx_target[i] = Vector2.ZERO
	_fx_flags[i] = 0
	_fx_color[i] = Color.WHITE
	_update_tint(i)


## Combines the active effects of boid [param i] into its cache.
func _refresh_fx(i: int) -> void:
	_reset_fx(i)
	var id := _ids[i]
	if not _effects.has(id):
		return
	var list: Array = _effects[id]
	var top := -(1 << 30)
	for active: ActiveEffect in list:
		top = maxi(top, active.effect.priority)
	var speed := 1.0
	var accel_mul := 1.0
	var flock := 1.0
	var fields := 1.0
	var drag := 0.0
	var flags := 0
	var color := Color.WHITE
	for active: ActiveEffect in list:
		var e := active.effect
		if e.priority == top:
			speed *= e.speed_scale
			accel_mul *= e.accel_scale
		flock *= e.flocking
		fields *= e.fields
		drag = maxf(drag, e.drag)
		if e.steer != BoidEffect.Steer.NONE:  # the newest steering wins
			_fx_steer[i] = e.steer
			_fx_steer_strength[i] = e.steer_strength
			_fx_target[i] = active.target
		flags |= e.hidden_from
		if e.lure:
			flags |= FLAG_LURE
		if not e.can_move:
			flags |= FLAG_FROZEN
		color *= Color(e.tint, e.tint.a * e.alpha)
	_fx_speed[i] = speed
	_fx_accel[i] = accel_mul
	_fx_flock[i] = flock
	_fx_fields[i] = fields
	_fx_drag[i] = drag
	_fx_flags[i] = flags
	_fx_color[i] = color
	_update_tint(i)


## Drawing colour of boid [param i]: group colour mixed by the type's group_tint, times effects.
func _update_tint(i: int) -> void:
	var type := _types[_type[i]]
	_tint[i] = Color.WHITE.lerp(group_color(_gid[i]), type.group_tint) * _fx_color[i]


# --------------------------------------------------------------------------
# Drawing (selected group, debug overlay)
# --------------------------------------------------------------------------

func _draw() -> void:
	var px := 1.0 / maxf(get_canvas_transform().get_scale().x, 0.001)

	if group_size(selected_group) > 0:
		var c := group_center(selected_group)
		var ring_color := Color(group_color(selected_group), 0.55)
		draw_arc(c, group_radius(selected_group) + 45.0, 0.0, TAU, 64, ring_color, 2.5 * px, true)

	if not debug_draw:
		return

	var font := ThemeDB.fallback_font
	for id: int in group_ids():
		var color := group_color(id)
		var c := group_center(id)
		draw_circle(c, 6.0 * px, color)
		var label := "#%d (%d) Mut %d" % [id, group_size(id), roundi(group_courage(id))]
		draw_string(font, c + Vector2(10, -10) * px, label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(18.0 * px), color)
		draw_line(c, c + group_velocity(id), color, 2.0 * px)

	# Perception and separation radius of one boid of the selected group.
	var sample := _gid.find(selected_group)
	if sample >= 0:
		var p := _pos[sample]
		draw_arc(p, settings.perception_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 1.5 * px, true)
		draw_arc(p, settings.separation_radius, 0.0, TAU, 32, Color(1, 0.4, 0.4, 0.5), 1.5 * px, true)


## Every 0.2 s reports group count, boid count and the selected group with its courage
## for the HUD.
func _on_stats_timer_timeout() -> void:
	var active_text := "–"
	if selected_group != 0:
		active_text = "#%d (%d Boids, Mut %d)" % [selected_group, group_size(selected_group),
				roundi(group_courage(selected_group))]
	Events.swarm_stats_changed.emit(group_ids().size(), boid_count(), active_text)


## One effect on one boid.
class ActiveEffect:
	var effect: BoidEffect
	## Seconds left. Not counted down when the effect's duration is 0.
	var time_left: float = 0.0
	## Direction or point for the effect's steering.
	var target: Vector2 = Vector2.ZERO

class_name BoidWorld
extends Node2D
## Simuliert alle Boids.
##
## Pro Frame:
##   1. Boids in ein Raster (Spatial Hash) einsortieren
##   2. für jeden Boid: Separation + Alignment + Cohesion aus den Nachbarn
##   3. + Weltgrenzen + alle "influencers" (Gravitationsfelder usw.)
##   4. alle Boids gemeinsam bewegen
## Every [member FlockSettings.group_update_interval] seconds [BoidGroups] recomputes which
## boids form a group. Groups merge when they meet and split when they drift apart.
##
## Der BoidWorld bleibt bei Position (0,0) – Boid-Positionen sind Weltkoordinaten.

## Boids were rescued, e.g. by a RescueZone. They disappear at the start of the next frame.
signal boids_rescued(count: int)

## Global group (Project Settings > Globals > Groups) of everything that needs the simulation.
## World calls setup(boid_world: BoidWorld) on its members after loading a level.
const USERS_GROUP := &"uses_boids"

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

const CHUNK := 32  # so viele Boids bearbeitet ein Thread-Auftrag am Stück

var _all: Array[Boid] = []
var _dead: Array[Boid] = []
var _zones: Array[BoidZone] = []
var _frame: int = 0
var _trapped := PackedByteArray()
var _groups := BoidGroups.new()
## Seconds until the groups are recomputed.
var _group_timer: float = 0.0

# --- Simulationsdaten als Packed-Arrays (viel schneller als Node-Eigenschaften) ---
var _n: int = 0
var _pos := PackedVector2Array()
var _vel := PackedVector2Array()
## Group id per boid, copied from [member Boid.group] every frame.
var _gid := PackedInt32Array()
var _acc := PackedVector2Array()        # Ergebnis der Schwarm-Regeln dieses Frames
## Neighbour grid over [member _pos], rebuilt every frame in [method _build_arrays].
var _grid := BoidGrid.new()

# Parameter-Kopien (werden von Threads gelesen)
var _perc2: float = 0.0
var _sep_r: float = 1.0
var _sep2: float = 0.0
var _inv_sep: float = 1.0
var _sep_gain: float = 0.0
var _ali_gain: float = 0.0
var _coh_gain: float = 0.0
var _max_force: float = 0.0
var _stride: int = 1

@onready var _renderer: BoidRenderer = %Renderer

func _ready() -> void:
	transform = Transform2D.IDENTITY
	if settings == null:
		settings = FlockSettings.new()


# --------------------------------------------------------------------------
# Boids erzeugen, Gruppen abfragen
# --------------------------------------------------------------------------

## Spawns [param count] boids of [param type] as one new group.
## type null = [member default_type].
func spawn(center: Vector2, count: int, spawn_radius: float, type: BoidType = null) -> void:
	if type == null:
		type = default_type
	var group := _groups.new_group(count)
	var tint := _tint(type, group)
	var heading := randf() * TAU
	for i in count:
		var boid := Boid.new()
		boid.type = type
		boid.position = center + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * spawn_radius
		boid.max_speed = settings.max_speed * type.speed_scale \
				* randf_range(1.0 - type.speed_jitter, 1.0 + type.speed_jitter)
		boid.min_speed = settings.min_speed * type.speed_scale
		boid.velocity = Vector2.from_angle(heading + randf_range(-0.6, 0.6)) \
				* randf_range(boid.min_speed, boid.max_speed)
		boid.heading = boid.velocity.angle()
		boid.died.connect(_on_boid_died)
		boid.group = group
		boid.tint = tint
		_all.append(boid)
	if selected_group == 0:
		selected_group = group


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


## Colour of [param group] from [member swarm_colors].
func group_color(group: int) -> Color:
	return swarm_colors[(group - 1) % swarm_colors.size()]


## Colour a boid of [param type] in [param group] is drawn with.
func _tint(type: BoidType, group: int) -> Color:
	return Color.WHITE.lerp(group_color(group), type.group_tint)


## Indices of all living boids inside the circle.
## Valid only until the BoidWorld's next frame, so do not store them.
func query_circle(center: Vector2, radius: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	if _n == 0:
		return found
	var cells := _grid.cell_bounds(center, radius)
	var r2 := radius * radius
	for cy in range(cells.position.y, cells.end.y):
		var row := cy * _grid.cols
		for k in range(_grid.cell_start[row + cells.position.x], _grid.cell_start[row + cells.end.x]):
			var j := _grid.items[k]
			if j < _all.size() and _pos[j].distance_squared_to(center) <= r2 and _all[j].alive:
				found.append(j)
	return found


## Position of a boid returned by query_circle().
func position_of(index: int) -> Vector2:
	return _all[index].position


## Rescues boids: they disappear and count for the round via [signal boids_rescued].
func rescue(indices: PackedInt32Array) -> void:
	var count := 0
	for i in indices:
		if _all[i].alive:
			_all[i].kill()
			count += 1
	if count > 0:
		boids_rescued.emit(count)


## Kills boids without counting them as rescued.
func kill(indices: PackedInt32Array) -> void:
	for i in indices:
		_all[i].kill()


## Removes all boids and groups, e.g. when the level changes.
func clear() -> void:
	_all.clear()
	_dead.clear()
	_groups = BoidGroups.new()
	selected_group = 0
	_group_timer = 0.0
	_n = 0

## Living boids. Boids killed or rescued this frame no longer count,
## even though they are removed only at the start of the next frame.
func boid_count() -> int:
	return _all.size() - _dead.size()

## Registers a zone. Called by BoidZone.setup(), do not call it directly.
func add_zone(zone: BoidZone) -> void:
	if not _zones.has(zone):
		_zones.append(zone)


## Unregisters a zone. Called by BoidZone._exit_tree().
func remove_zone(zone: BoidZone) -> void:
	_zones.erase(zone)


func _on_boid_died(boid: Boid) -> void:
	_dead.append(boid)


# --------------------------------------------------------------------------
# Simulation
# --------------------------------------------------------------------------
# Ablauf pro Frame:
#   1. Daten in Packed-Arrays kopieren + Raster bauen
#   2. Schwarm-Regeln (Separation/Alignment/Cohesion) für alle Boids – ggf. auf mehreren Threads
#   3. Gruppen neu bestimmen, wenn das Intervall abgelaufen ist
#   4. Pro Boid auf dem Hauptthread: Felder/Hindernisse/Gegner + Weltgrenze, bewegen, kollidieren

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_purge_dead()
	_frame += 1
	_build_arrays()
	_compute_flock_rules()
	_update_groups(delta)
	_apply_forces_and_move(delta)
	_renderer.draw_boids(_all)
	queue_redraw()


func _purge_dead() -> void:
	if _dead.is_empty():
		return
	for boid in _dead:
		_all.erase(boid)
	_dead.clear()


func _build_arrays() -> void:
	_n = _all.size()
	_pos.resize(_n)
	_vel.resize(_n)
	_gid.resize(_n)
	_acc.resize(_n)
	_trapped.resize(_n)
	for i in _n:
		var b := _all[i]
		_pos[i] = b.position
		_vel[i] = b.velocity
		_gid[i] = b.group
		_trapped[i] = 1 if b.trapped else 0
	_grid.rebuild(_pos, world_rect, settings.perception_radius)


func _compute_flock_rules() -> void:
	if _n == 0:
		return
	var s := settings
	_perc2 = s.perception_radius * s.perception_radius
	_sep_r = s.separation_radius
	_sep2 = _sep_r * _sep_r
	_inv_sep = 1.0 / _sep_r
	_sep_gain = s.separation_weight * s.max_force
	_ali_gain = s.alignment_weight * s.steer_gain
	_coh_gain = s.cohesion_weight * s.max_force / s.perception_radius
	_max_force = s.max_force
	_stride = maxi(s.steering_stride, 1)

	var chunks := ceili(float(_n) / CHUNK)
	if s.use_threads and chunks > 1:
		var group := WorkerThreadPool.add_group_task(_compute_chunk, chunks, -1, true, "boid rules")
		WorkerThreadPool.wait_for_group_task_completion(group)
	else:
		for c in chunks:
			_compute_chunk(c)


## Läuft ggf. auf einem Worker-Thread: liest nur Arrays und schreibt nur _acc[i] des eigenen Boids.
func _compute_chunk(chunk: int) -> void:
	var first := chunk * CHUNK
	var last := mini(first + CHUNK, _n)
	for i in range(first, last):
		if _stride == 1 or (i + _frame) % _stride == 0:
			_acc[i] = _flock_rules(i)


func _flock_rules(i: int) -> Vector2:
	var pos := _pos
	var vel := _vel
	var items := _grid.items
	var starts := _grid.cell_start
	var cols := _grid.cols
	var trapped := _trapped
	if trapped[i] == 1:
		return Vector2.ZERO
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
			if j == i or trapped[j] == 1:
				continue
			var off: Vector2 = pos[j] - p
			var d2 := off.length_squared()
			if d2 > perc2:
				continue
			# Separation: Gewicht wächst weich von 0 am Rand auf 1 bei Berührung.
			if d2 < sep2 and d2 > 0.0001:
				var d := sqrt(d2)
				sep -= off * ((1.0 - d * inv_sep) / d)
			# Alignment and cohesion with every neighbour, so groups that meet merge.
			ali += vel[j]
			coh += pos[j]
			mates += 1

	var accel := sep * _sep_gain
	if mates > 0:
		var inv := 1.0 / mates
		accel += (ali * inv - vel[i]) * _ali_gain   # an mittlere Geschwindigkeit angleichen
		accel += (coh * inv - p) * _coh_gain        # Feder zum Schwerpunkt
	return accel.limit_length(_max_force)


## Recomputes the groups every [member FlockSettings.group_update_interval] seconds,
## passes their ids to the boids, recolours boids that changed group and keeps a group selected.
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
			_all[i].group = labels[i]
			_all[i].tint = _tint(_all[i].type, labels[i])
	if group_size(selected_group) < settings.selectable_min_size:
		selected_group = _largest_group()


## The selectable group with the most boids. 0 = none.
func _largest_group() -> int:
	var best := 0
	for id: int in group_ids():
		if best == 0 or _groups.sizes[id] > _groups.sizes[best]:
			best = id
	return best


func _apply_forces_and_move(delta: float) -> void:
	# BoidZone einmal pro Frame einsammeln (Felder, schwarze Löcher, Hindernisse, Gegner …)
	var infs: Array[BoidZone] = []
	var ipos := PackedVector2Array()
	var ireach2 := PackedFloat32Array()
	var solids: Array[int] = []
	for inf in _zones:
		if not inf.enabled:
			continue
		var reach := inf.get_reach()
		if reach <= 0.0:
			continue
		infs.append(inf)
		ipos.append(inf.global_position)
		ireach2.append(reach * reach)
		if inf.solid:
			solids.append(infs.size() - 1)

	var s := settings
	var turn_t := 1.0 - exp(-s.turn_smoothing * delta) if s.turn_smoothing > 0.0 else 1.0

	for i in _n:
		var boid := _all[i]
		if not boid.alive:
			continue
		if _stride == 1 or (i + _frame) % _stride == 0:
			boid.flock_accel = _acc[i]
		var pos := boid.position

		var external := Vector2.ZERO
		for k in infs.size():
			if pos.distance_squared_to(ipos[k]) > ireach2[k]:
				continue
			external += infs[k].get_force_on(boid)

		if boid.trapped:
			var tv := boid.velocity * exp(-boid.trap_drag * delta)
			if tv.length() < boid.trap_stop_speed:
				tv = Vector2.ZERO
			boid.velocity = tv
			boid.acceleration = Vector2.ZERO
			if tv != Vector2.ZERO:
				boid.position = pos + tv * delta
				for k in solids:
					if boid.position.distance_squared_to(ipos[k]) <= ireach2[k]:
						infs[k].constrain(boid)
					boid.heading = lerp_angle(boid.heading, boid.velocity.angle(), turn_t)
					boid.anim_time += delta
				continue

		boid.acceleration = boid.flock_accel + _boundary_force(pos) \
				+ external.limit_length(s.max_external_force)

		# Bewegen
		var v := boid.velocity + boid.acceleration * delta
		var speed := v.length()
		if speed > boid.max_speed:
			v = v / speed * boid.max_speed
		elif speed < boid.min_speed:
			v = v / speed * boid.min_speed if speed > 0.001 \
					else Vector2.from_angle(randf() * TAU) * boid.min_speed
		boid.velocity = v

		var p := pos + v * delta
		# harte Weltgrenze als Sicherheitsnetz
		if p.x < world_rect.position.x or p.x > world_rect.end.x:
			boid.velocity.x = -boid.velocity.x
		if p.y < world_rect.position.y or p.y > world_rect.end.y:
			boid.velocity.y = -boid.velocity.y
		boid.position = p.clamp(world_rect.position, world_rect.end)

		# Harte Kollisionen (Hindernisse)
		for k in solids:
			if boid.position.distance_squared_to(ipos[k]) <= ireach2[k]:
				infs[k].constrain(boid)

		boid.heading = lerp_angle(boid.heading, boid.velocity.angle(), turn_t)
		boid.anim_time += delta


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
# Visualisierung (ausgewählte Gruppe, Debug-Overlay)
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
		draw_string(font, c + Vector2(10, -10) * px, "#%d (%d)" % [id, group_size(id)],
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(18.0 * px), color)
		draw_line(c, c + group_velocity(id), color, 2.0 * px)

	# Wahrnehmungs- und Separationsradius eines Beispiel-Boids
	var sample := _gid.find(selected_group)
	if sample >= 0:
		var p := _pos[sample]
		draw_arc(p, settings.perception_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 1.5 * px, true)
		draw_arc(p, settings.separation_radius, 0.0, TAU, 32, Color(1, 0.4, 0.4, 0.5), 1.5 * px, true)


## Every 0.2 s reports group count, boid count and the selected group for the HUD.
func _on_stats_timer_timeout() -> void:
	var active_text := "–"
	if selected_group != 0:
		active_text = "#%d (%d Boids)" % [selected_group, group_size(selected_group)]
	Events.swarm_stats_changed.emit(group_ids().size(), boid_count(), active_text)

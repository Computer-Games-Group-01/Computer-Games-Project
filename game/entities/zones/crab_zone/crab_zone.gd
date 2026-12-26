@tool
class_name CrabZone
extends BoidZone
## A crab that clears the way for a price. When the swarm swims up to it, the crab offers a
## deal in a speech bubble: [member cost] fish for opening everything in [member targets]
## (e.g. a blocked [PipeZone]). The player accepts with the key of [member interact_action].
## While waiting for a decision, nearby fish are held firmly in place and can only be pulled
## away by a gravity field.
##
## Scene layout: root with this script, a child Node2D "Visual" that holds the art (optional
## child AnimatedSprite2D named "CrabSprite" with "idle" / "deal" animations), and the speech
## bubble "Bubble" with a Label "BubbleLabel". Place it in the level's Obstacles container,
## so the boids swim in front of it.

enum State {
	WAITING,  ## nobody is in contact range, the crab waits
	OFFER,    ## boids are in contact range, the crab offers the deal
	DONE,     ## the deal was made, the targets are open
}

## Seconds between two looks for boids in contact range. The deal itself is checked live
## when the key is pressed.
const POLL_INTERVAL: float = 0.1

@export_group("Deal")
## How many boids the crab takes, the ones nearest to it. They are killed and count as died.
@export_range(1, 100, 1, "or_greater") var cost: int = 5
## Everything the crab opens when the deal is made. Each node needs an open() method, e.g. a
## [PipeZone]. Empty = the crab opens nothing (configuration warning).
@export var targets: Array[Node] = []:
	set(value):
		targets = value
		update_configuration_warnings()
## Input Map action that accepts the deal.
@export var interact_action: StringName = InputActions.INTERACT

@export_group("Contact")
## Boids closer to the crab than this count as in contact: they get the offer, can pay, and
## are held firmly until the deal is made or a gravity field pulls them out.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px") var contact_radius: float = 220.0:
	set(value):
		contact_radius = value
		queue_redraw()
## Damping inside the contact area (keep below ~30 for stability). 0 = hold completely off.
@export_range(0.0, 30.0, 0.1, "or_greater", "suffix:1/s") var hold_strength: float = 12.0
## Width of the inner-facing rim inside [member contact_radius]. Inside the core, velocity is
## zeroed; inside the rim, outward motion is blocked and [member edge_pull] pulls back in.
@export_range(0.0, 200.0, 1.0, "suffix:px") var rim_width: float = 35.0:
	set(value):
		rim_width = value
		queue_redraw()
## Inward pull inside the rim (px/s²), so flocking cannot push a fish over the outer border.
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:px/s²") var edge_pull: float = 1500.0

@export_group("Speech bubble")
## Text of the offer. {cost} = price, {key} = key of [member interact_action].
@export_multiline var offer_text: String = "Give me {cost} fish and I clear the way! [{key}]"
## Text while fewer than [member cost] boids are in contact. {cost} = price, {have} = boids
## in contact.
@export_multiline var missing_text: String = "I want {cost} fish. You only brought {have}."
## Bottom centre of the bubble, relative to the crab.
@export var bubble_offset: Vector2 = Vector2(0.0, -120.0)

@export_group("Trash & Animation")
## Müll-Nodes im Level (z. B. Flaschen, Reifen, Tüten), die die Krabbe beim Deal wegräumt.
@export var trash_items: Array[Node2D] = []
## Wohin die Krabbe nach dem Wegräumen läuft (relativ zur Startposition von "Visual"),
## damit der Weg frei aussieht. Vector2.ZERO = zurück zum Startplatz.
@export var move_aside_offset: Vector2 = Vector2(90.0, 0.0)
## Richtung, in die der Müll weggeschleudert wird (wird automatisch normalisiert).
@export var throw_direction: Vector2 = Vector2(1.0, -0.6)
## Wie weit der Müll wegfliegt (px).
@export_range(20.0, 500.0, 5.0, "suffix:px") var throw_distance: float = 140.0
## Laufgeschwindigkeit der Krabbe zwischen den Müllteilen (px/s).
@export_range(100.0, 1200.0, 10.0, "suffix:px/s") var scuttle_speed: float = 420.0
## Optional: kleiner Partikel-Puff (z. B. Blasen/Staub) pro weggeräumtem Müllstück.
@export var puff_particles: CPUParticles2D

## Where the crab is in its deal. Read only: changed by the crab itself.
var state: State = State.WAITING

var _nearby: int = 0
var _poll_left: float = 0.0
var _gravity_zones: Array[BoidZone] = []

@onready var _visual: Node2D = %Visual
@onready var _bubble: PanelContainer = %Bubble
@onready var _label: Label = %BubbleLabel


func _ready() -> void:
	super()
	solid = true


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or boids == null or state == State.DONE:
		return
	_refresh_gravity_zones()


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or boids == null or state == State.DONE:
		return
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left = POLL_INTERVAL
	_nearby = boids.query_circle(global_position, contact_radius).size()
	state = State.OFFER if _nearby > 0 else State.WAITING
	_update_bubble()


func _unhandled_input(event: InputEvent) -> void:
	if boids != null and state != State.DONE and event.is_action_pressed(interact_action):
		_try_deal()


## Zero while nothing is held: BoidWorld skips zones without reach.
func get_reach() -> float:
	return contact_radius if hold_strength > 0.0 and state != State.DONE else 0.0


## Damping inside the core plus inward rim pull (px/s²), skipped inside gravity fields.
func get_force_on(boid: Boid) -> Vector2:
	if state == State.DONE or hold_strength <= 0.0 or _is_in_gravity_field(boid.position):
		return Vector2.ZERO
	var to_crab := global_position - boid.position
	var dist_sq := to_crab.length_squared()
	var inner_radius := maxf(0.0, contact_radius - rim_width)
	if dist_sq <= inner_radius * inner_radius:
		return boid.velocity * -hold_strength
	if dist_sq <= contact_radius * contact_radius:
		var dir := to_crab / sqrt(dist_sq)
		return dir * edge_pull + boid.velocity * -hold_strength
	return Vector2.ZERO


## Hard hold: zeroes velocity in the core and strips outward velocity in the rim, unless a
## gravity field reaches the boid.
func constrain(boid: Boid) -> void:
	if state == State.DONE or hold_strength <= 0.0 or _is_in_gravity_field(boid.position):
		return
	var offset := boid.position - global_position
	var dist_sq := offset.length_squared()
	if dist_sq > contact_radius * contact_radius:
		return
	var inner_radius := maxf(0.0, contact_radius - rim_width)
	if dist_sq <= inner_radius * inner_radius:
		boid.velocity = Vector2.ZERO
		return
	var normal := offset / sqrt(dist_sq)
	var outward := boid.velocity.dot(normal)
	if outward > 0.0:
		boid.velocity -= normal * outward


func _refresh_gravity_zones() -> void:
	_gravity_zones.clear()
	for node in get_tree().get_nodes_in_group(&"uses_boids"):
		if node != self and node is GravityField:
			_gravity_zones.append(node as BoidZone)


func _is_in_gravity_field(world_pos: Vector2) -> bool:
	for zone in _gravity_zones:
		if not is_instance_valid(zone):
			continue
		var r := zone.get_reach()
		if r > 0.0 and world_pos.distance_squared_to(zone.global_position) <= r * r:
			return true
	return false


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if targets.is_empty():
		warnings.append("Targets is empty: the crab has nothing to open.")
	for target in targets:
		if target == null:
			warnings.append("Targets has an empty entry.")
		elif not target.has_method(&"open"):
			warnings.append("%s has no open() method." % target.name)
	return warnings


## Checks live whether enough boids are in contact; if so, takes the price and starts the
## clearing animation before opening targets.
func _try_deal() -> void:
	var near := boids.query_circle(global_position, contact_radius)
	if near.size() < cost:
		return
	boids.kill(_nearest(near, cost))
	state = State.DONE
	_update_bubble()
	_play_clearing_sequence()


## The [param count] boids of [param indices] that are nearest to the crab.
func _nearest(indices: PackedInt32Array, count: int) -> PackedInt32Array:
	var sorted: Array[int] = []
	sorted.assign(indices)
	sorted.sort_custom(_is_closer)
	return PackedInt32Array(sorted.slice(0, count))


func _is_closer(a: int, b: int) -> bool:
	return boids.position_of(a).distance_squared_to(global_position) < boids.position_of(b).distance_squared_to(global_position)


func _update_bubble() -> void:
	_bubble.visible = state == State.OFFER
	if state != State.OFFER:
		return
	var key := InputActions.key_label(interact_action)
	var template := offer_text if _nearby >= cost else missing_text
	var text := template.format({"cost": cost, "have": _nearby, "key": key if key != "" else "?"})
	if _label.text == text:
		return
	_label.text = text
	_place_bubble.call_deferred()


## Deferred, because a Label learns its wrapped height only after the text was set.
func _place_bubble() -> void:
	_bubble.reset_size()
	_bubble.position = bubble_offset - Vector2(_bubble.size.x * 0.5, _bubble.size.y)


func _play_clearing_sequence() -> void:
	var base_pos := _visual.position
	var base_rot := _visual.rotation
	var base_scale := _visual.scale

	var sprite := _visual.get_node_or_null("CrabSprite") as AnimatedSprite2D
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"deal"):
		sprite.play(&"deal")

	# 1. Kurzes Ausholen (Anticipation)
	var prep := create_tween().set_parallel(true)
	prep.tween_property(_visual, "scale", base_scale * Vector2(1.18, 0.82), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	prep.tween_property(_visual, "rotation", base_rot - 0.1, 0.1)
	await prep.finished
	if not is_inside_tree():
		return

	# 2. Müllstücke nacheinander (immer das nächste zuerst) anlaufen und wegräumen
	var remaining: Array[Node2D] = []
	for item in trash_items:
		if is_instance_valid(item):
			remaining.append(item)

	var index := 0
	while not remaining.is_empty():
		var best_i := 0
		var best_dist := INF
		for i in remaining.size():
			var d := remaining[i].global_position.distance_squared_to(_visual.global_position)
			if d < best_dist:
				best_dist = d
				best_i = i
		var item := remaining[best_i]
		remaining.remove_at(best_i)

		if not is_instance_valid(item):
			continue
		await _scuttle_to(to_local(item.global_position), base_rot, base_scale)
		if not is_inside_tree():
			return
		if is_instance_valid(item):
			await _toss_trash(item, base_scale, base_rot, index)
			if not is_inside_tree():
				return
		index += 1

	# 3. Zur Seite laufen (Weg frei) + kleiner Hüpfer
	await _scuttle_to(base_pos + move_aside_offset, base_rot, base_scale)
	if not is_inside_tree():
		return

	var hop := create_tween()
	hop.tween_property(_visual, "scale", base_scale * Vector2(1.25, 0.8), 0.08)
	hop.tween_property(_visual, "scale", base_scale * Vector2(0.92, 1.15), 0.1)
	hop.tween_property(_visual, "scale", base_scale, 0.12)
	await hop.finished
	if not is_inside_tree():
		return

	if is_instance_valid(sprite) and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(&"idle"):
		sprite.play(&"idle")

	# 4. Erst jetzt die Ziele (z. B. PipeZone) öffnen
	for target in targets:
		if is_instance_valid(target) and target.has_method(&"open"):
			target.call(&"open")


func _scuttle_to(target_local: Vector2, base_rot: float, base_scale: Vector2) -> void:
	var dist := _visual.position.distance_to(target_local)
	var duration := clampf(dist / maxf(scuttle_speed, 1.0), 0.12, 0.65)
	var steps := maxi(2, int(round(duration / 0.08)))
	var step_time := duration / float(steps)

	var move := create_tween()
	move.tween_property(_visual, "position", target_local, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var wobble := create_tween()
	for s in steps:
		var tilt := 0.18 if s % 2 == 0 else -0.18
		var stretch := Vector2(1.12, 0.88) if s % 2 == 0 else Vector2(0.92, 1.1)
		wobble.tween_property(_visual, "rotation", base_rot + tilt, step_time)
		wobble.parallel().tween_property(_visual, "scale", base_scale * stretch, step_time)
	wobble.tween_property(_visual, "rotation", base_rot, 0.06)
	wobble.parallel().tween_property(_visual, "scale", base_scale, 0.06)

	await wobble.finished


func _toss_trash(item: Node2D, base_scale: Vector2, base_rot: float, index: int) -> void:
	var push_dir := throw_direction.normalized() if throw_direction.length_squared() > 0.001 else Vector2.UP
	var spread := (float(index % 3) - 1.0) * 0.25
	push_dir = push_dir.rotated(spread)

	var grab := create_tween()
	grab.tween_property(_visual, "scale", base_scale * Vector2(1.22, 0.8), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	grab.parallel().tween_property(_visual, "rotation", base_rot + signf(push_dir.x) * 0.2, 0.07)
	grab.tween_property(_visual, "scale", base_scale, 0.09)
	grab.parallel().tween_property(_visual, "rotation", base_rot, 0.09)

	if puff_particles != null and is_instance_valid(puff_particles):
		puff_particles.global_position = item.global_position
		puff_particles.restart()
		puff_particles.emitting = true

	var fly_target := item.global_position + push_dir * throw_distance
	var spin := 1.0 if index % 2 == 0 else -1.0
	var toss := item.create_tween().set_parallel(true)
	toss.tween_property(item, "global_position", fly_target, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	toss.tween_property(item, "rotation", item.rotation + TAU * 0.9 * spin, 0.45)
	toss.tween_property(item, "scale", Vector2.ZERO, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	toss.tween_property(item, "modulate:a", 0.0, 0.42)
	toss.chain().tween_callback(item.queue_free)

	await grab.finished


## Only in the editor: outer contact radius (cyan) and inner hard-hold core (orange).
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	draw_arc(Vector2.ZERO, contact_radius, 0.0, TAU, 64, Color(0.4, 0.9, 1.0, 0.6), 2.0, true)
	var inner_radius := maxf(0.0, contact_radius - rim_width)
	if inner_radius > 0.0 and rim_width > 0.0:
		draw_arc(Vector2.ZERO, inner_radius, 0.0, TAU, 64, Color(1.0, 0.65, 0.25, 0.55), 1.5, true)

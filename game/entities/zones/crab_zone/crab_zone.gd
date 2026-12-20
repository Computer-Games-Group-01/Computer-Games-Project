@tool
class_name CrabZone
extends BoidZone
## A crab that clears the way for a price. When the swarm swims up to it, the crab offers a
## deal in a speech bubble: [member cost] fish for opening everything in [member targets]
## (e.g. a blocked [PipeZone]). The player accepts with the key of [member interact_action].
## Swimming away again is "no": the crab goes back to waiting and the fish stay alive.
##
## The crab and its targets are placed in the level independently of each other and linked
## through [member targets]; a target only needs an open() method. The fish paid are killed,
## so they count as died in the round result.
##
## Scene layout: root with this script, a child Node2D "Visual" that holds the art, and the
## speech bubble "Bubble" with a Label "BubbleLabel". Place it in the level's Obstacles
## container, so the boids swim in front of it.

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
## are slowed down by [member hold_strength].
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px") var contact_radius: float = 220.0:
	set(value):
		contact_radius = value
		queue_redraw()
## How strongly boids in contact are slowed down, so there is time to decide. Only a soft
## brake: they can still swim away. 0 = off. Ends when the deal is made.
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:1/s") var hold_strength: float = 2.0

@export_group("Speech bubble")
## Text of the offer. {cost} = price, {key} = key of [member interact_action].
@export_multiline var offer_text: String = "Give me {cost} fish and I clear the way! [{key}]"
## Text while fewer than [member cost] boids are in contact. {cost} = price, {have} = boids
## in contact.
@export_multiline var missing_text: String = "I want {cost} fish. You only brought {have}."
## Bottom centre of the bubble, relative to the crab.
@export var bubble_offset: Vector2 = Vector2(0.0, -120.0)

## Where the crab is in its deal. Read only: changed by the crab itself.
var state: State = State.WAITING

var _nearby: int = 0
var _poll_left: float = 0.0

@onready var _visual: Node2D = %Visual
@onready var _bubble: PanelContainer = %Bubble
@onready var _label: Label = %BubbleLabel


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


## The soft brake: a pull against the boid's own velocity (px/s²).
func get_force_on(boid: Boid) -> Vector2:
	return boid.velocity * -hold_strength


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


## Checks live whether enough boids are in contact; if so, takes the price and opens the
## targets.
func _try_deal() -> void:
	var near := boids.query_circle(global_position, contact_radius)
	if near.size() < cost:
		return
	boids.kill(_nearest(near, cost))
	state = State.DONE
	for target in targets:
		if target != null and target.has_method(&"open"):
			target.call(&"open")
	_update_bubble()
	_play_deal_animation()


## The [param count] boids of [param indices] that are nearest to the crab.
func _nearest(indices: PackedInt32Array, count: int) -> PackedInt32Array:
	var sorted: Array[int] = []
	sorted.assign(indices)
	sorted.sort_custom(_is_closer)
	return PackedInt32Array(sorted.slice(0, count))


func _is_closer(a: int, b: int) -> bool:
	return boids.position_of(a).distance_squared_to(global_position) \
			< boids.position_of(b).distance_squared_to(global_position)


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


## Placeholder until the art team animates the crab: a short pulse of "Visual".
func _play_deal_animation() -> void:
	var tween := create_tween()
	tween.tween_property(_visual, "scale", Vector2.ONE * 1.3, 0.12)
	tween.tween_property(_visual, "scale", Vector2.ONE, 0.2)


## Only in the editor: the contact range.
func _draw() -> void:
	if Engine.is_editor_hint():
		draw_arc(Vector2.ZERO, contact_radius, 0.0, TAU, 64, Color(0.4, 0.9, 1.0, 0.6), 2.0, true)

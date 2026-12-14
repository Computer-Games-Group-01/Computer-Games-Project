class_name RoundRules
extends Node
## Keeps the record of a round (rescued boids, play time, used items and actions)
## and decides between win and loss.
## Reports everything through Events; knows neither the HUD nor the level.

## The simulation, assigned in world.tscn.
@export var boid_world: BoidWorld
## Prints the result to the output when the round ends, e.g. for playtests.
@export var print_result: bool = true

var _result := RoundResult.new()
var _required_reached := false


func _ready() -> void:
	Events.item_used.connect(_on_item_used)
	boid_world.boids_rescued.connect(_on_boids_rescued)
	boid_world.boids_died.connect(_on_boids_died)
	set_process(false)


## Starts counting. World calls this after the spawn points have created their swarms.
func start(info: LevelInfo) -> void:
	_result = RoundResult.new()
	_result.level_info = info
	_result.total = boid_world.boid_count()
	_result.remaining = _result.total
	_result.required = ceili(_result.total * info.required_rescue_ratio)
	_required_reached = false
	set_process(true)
	Events.round_progressed.emit(_result)


## Boids rescued in this round so far. Stops counting when the round has ended.
func rescued_count() -> int:
	return _result.rescued


## Ends the round early: success if the minimum goal has been reached.
func finish_round() -> void:
	if not _result.finished:
		_finish(_result.rescued >= _result.required)


func _process(delta: float) -> void:
	_result.duration += delta
	# Rescued and killed boids leave boid_count() at once, so one check per frame sees them all.
	if boid_world.boid_count() != _result.remaining:
		_check()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(InputActions.ROUND_FINISH):
		finish_round()


func _on_boids_rescued(count: int) -> void:
	# The result is final once the round has ended.
	if _result.finished:
		return
	_result.rescued += count


func _on_boids_died(count: int) -> void:
	if _result.finished:
		return
	_result.died += count


func _on_item_used(item_id: StringName) -> void:
	if _result.finished:
		return
	if item_id == &"":
		push_warning("Events.item_used was sent without an id, it is not counted.")
		return
	_result.item_usage[item_id] = _result.uses_of(item_id) + 1

func _check() -> void:
	if _result.finished:
		return
	_result.remaining = boid_world.boid_count()
	Events.round_progressed.emit(_result)
	if _result.remaining == 0:
		_finish(_result.rescued >= _result.required)
	elif _result.rescued >= _result.required:
		if not _required_reached:
			_required_reached = true
			Events.message_posted.emit("Minimum count reached! Save more or end the round (Enter).")
	elif _result.rescued + _result.remaining < _result.required:
		_finish(false)


func _finish(success: bool) -> void:
	_result.finished = true
	_result.success = success
	set_process(false)
	if print_result:
		print(_result)
	Events.round_progressed.emit(_result)
	if success:
		Events.level_won.emit(_result)
	else:
		Events.level_lost.emit(_result)

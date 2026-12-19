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
## All boids rescued since the level started, also after the round has ended.
var _rescued_total: int = 0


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
	_rescued_total = 0
	set_process(true)
	Events.rescued_total_changed.emit(_rescued_total)
	Events.round_progressed.emit(_result)


## The record of the current round, also after it has ended.
func result() -> RoundResult:
	return _result


## Boids rescued in this level so far. Unlike [member RoundResult.rescued] it keeps counting
## after the round has ended, until the next level is loaded.
func rescued_count() -> int:
	return _rescued_total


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
	_rescued_total += count
	Events.rescued_total_changed.emit(_rescued_total)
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

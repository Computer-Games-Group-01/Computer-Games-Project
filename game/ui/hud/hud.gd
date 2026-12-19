class_name Hud
extends Control
## Display and buttons. Does not know the game logic: listens to Events and emits its own signals.

signal split_requested
signal merge_requested
signal next_swarm_requested
## The player clicked ability slot [param index].
signal ability_pressed(index: int)
## The player clicked item slot [param index].
signal item_pressed(index: int)

@onready var _info: Label = %InfoLabel
@onready var _message: Label = %MessageLabel

var _flash_tween: Tween
var _swarm_count: int = 0
var _boid_count: int = 0
var _active_text: String = "–"
var _result := RoundResult.new()
var _rescued: int = 0


func _ready() -> void:
	(%AbilityBar as SlotBar).slot_pressed.connect(ability_pressed.emit)
	(%ItemBar as SlotBar).slot_pressed.connect(item_pressed.emit)
	_message.modulate.a = 0.0
	Events.swarm_stats_changed.connect(_on_swarm_stats_changed)
	Events.round_progressed.connect(_on_round_progress)
	Events.rescued_total_changed.connect(_on_rescued_total_changed)
	Events.message_posted.connect(flash)
	Events.level_won.connect(_on_level_won)
	Events.level_lost.connect(_on_level_lost)


## Short message that fades out by itself.
func flash(text: String) -> void:
	_message.text = text
	if _flash_tween != null:
		_flash_tween.kill()
	_message.modulate.a = 1.0
	_flash_tween = create_tween()
	_flash_tween.tween_interval(1.2)
	_flash_tween.tween_property(_message, "modulate:a", 0.0, 0.6)


func _on_swarm_stats_changed(swarm_count: int, boid_count: int, active_text: String) -> void:
	_swarm_count = swarm_count
	_boid_count = boid_count
	_active_text = active_text
	_update_info()


func _on_round_progress(result: RoundResult) -> void:
	_result = result
	_update_info()


func _on_rescued_total_changed(count: int) -> void:
	_rescued = count
	_update_info()


func _update_info() -> void:
	_info.text = "Swarms: %d  ·  Boids: %d  ·  FPS: %d\nActive Swarm: %s\nSaved: %d / %d  (Goal: %d)" % [
			_swarm_count, _boid_count, Engine.get_frames_per_second(), _active_text,
			_rescued, _result.total, _result.required]


func _on_level_won(result: RoundResult) -> void:
	flash("Level complete! %d / %d Saved fish (N = Next Level, R = Restart)" % [result.rescued, result.total])


func _on_level_lost(result: RoundResult) -> void:
	flash("You didn't save enough fish (%d / %d) – R = Restart" % [result.rescued, result.required])

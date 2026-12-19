class_name DialogBox
extends CanvasLayer
## A text box at the bottom of the screen that shows lines one after the other: the text is typed
## out, stays for a reading time (or as long as the recording lasts) and then the next line
## comes. Space or Enter skips: the first press shows the whole text, the next one the next line.
## While a line is shown these two keys do nothing else, so Space does not split the swarm.
##
## Usage: [method show_lines], then ask [method is_showing] or wait for [signal finished].

## All lines have been shown and the box is hidden again.
signal finished

## Speed of the typing.
@export_range(10.0, 200.0, 1.0, "suffix:chars/s") var typing_speed: float = 45.0
## Reading time of a line without a minimum time: this much plus [member seconds_per_char].
@export_range(0.0, 10.0, 0.1, "suffix:s") var base_reading_time: float = 5.0
## Reading time per character of the text.
@export_range(0.0, 0.2, 0.005, "suffix:s") var seconds_per_char: float = 0.035
## Time to fade in and out.
@export_range(0.0, 2.0, 0.05, "suffix:s") var fade_time: float = 0.25
## Action that skips. The built-in ui_accept is Space and Enter.
@export var skip_action: StringName = &"ui_accept"

enum State { IDLE, SHOWING, HINT, CLOSING }

var _state: State = State.IDLE
var _lines: Array[DialogLine] = []
var _index: int = -1
var _typed: float = 0.0
var _elapsed: float = 0.0
var _reading_time: float = 0.0
var _fade: Tween

@onready var _panel: PanelContainer = %Panel
@onready var _text: Label = %Text
@onready var _hint: Label = %Hint
@onready var _voice: AudioStreamPlayer = %Voice


func _ready() -> void:
	_panel.visible = false
	set_process(false)


## True from [method show_lines] until the last line has faded out. A hint does not count.
func is_showing() -> bool:
	return _state == State.SHOWING or _state == State.CLOSING


## Shows [param lines] one after the other. Does not wait; see [signal finished].
## A call while a dialog is running replaces it.
func show_lines(lines: Array[DialogLine]) -> void:
	if lines.is_empty():
		return
	_lines = lines.duplicate()
	_index = -1
	_state = State.SHOWING
	_panel.visible = true
	_fade_to(1.0)
	set_process(true)
	_next_line()


## Shows [param text] and leaves it there until [method clear_hint] or [method show_lines].
## The player cannot skip it. Steps that wait for the player use it for what is expected.
func show_hint(text: String) -> void:
	_lines.clear()
	_voice.stop()
	_state = State.HINT
	_text.text = text
	_text.visible_characters = -1
	_hint.modulate.a = 0.0
	_panel.visible = true
	_fade_to(1.0)
	set_process(false)


## Fades out a hint. Does nothing while lines are showing.
func clear_hint() -> void:
	if _state == State.HINT:
		_close()


func _next_line() -> void:
	_index += 1
	if _index >= _lines.size():
		_close()
		return
	var line := _lines[_index]
	_text.text = line.text
	_text.visible_characters = 0
	_hint.modulate.a = 0.0
	_typed = 0.0
	_elapsed = 0.0
	_reading_time = maxf(line.min_time, base_reading_time + seconds_per_char * line.text.length())
	_voice.stop()
	if line.voice != null:
		_voice.stream = line.voice
		_voice.play()


func _close() -> void:
	_state = State.CLOSING
	_voice.stop()
	_fade_to(0.0)
	_fade.finished.connect(_on_closed, CONNECT_ONE_SHOT)


func _on_closed() -> void:
	_panel.visible = false
	_state = State.IDLE
	set_process(false)
	finished.emit()


func _fade_to(alpha: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_panel, "modulate:a", alpha, fade_time)


func _process(delta: float) -> void:
	if _state != State.SHOWING:
		return
	_elapsed += delta
	var total := _text.get_total_character_count()
	_typed = minf(_typed + typing_speed * delta, total)
	_text.visible_characters = int(_typed)
	var typed_all := _typed >= total
	_hint.modulate.a = 0.6 if typed_all else 0.0
	if typed_all and _elapsed >= _reading_time and not _voice.playing:
		_next_line()


func _input(event: InputEvent) -> void:
	if _state != State.SHOWING or not event.is_action_pressed(skip_action):
		return
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return
	if _typed < _text.get_total_character_count():
		_typed = _text.get_total_character_count()  # first press: the whole text at once
	else:
		_next_line()

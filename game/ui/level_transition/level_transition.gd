class_name LevelTransition
extends CanvasLayer
## Full-screen transition between two levels: the screen turns into a dark pipe, a swarm swims
## through it and the figures of the finished level appear, while the next level loads behind.
##
## Main calls [method cover], loads the level, then [method hold] and [method reveal]. The
## figures come as [StatLine]s (see [LevelSummary]); more lines need no change here.

## Fish sprite of the swarm.
@export var boid_texture: Texture2D
## Colour of the fish, e.g. the colour of the first swarm.
@export var boid_color: Color = Color(0.85, 0.2, 0.35)
## Most fish that are shown; more would not look different.
@export_range(1, 300) var max_boids: int = 80
## Time of the fade in and fade out.
@export_range(0.1, 3.0, 0.05, "suffix:s") var fade_time: float = 0.5
## Shortest time the screen stays closed after [method cover], so the figures can be read.
@export_range(0.0, 15.0, 0.5, "suffix:s") var min_hold: float = 3.0
## Speed of the pipe walls and the streaks.
@export_range(0.0, 2000.0, 10.0, "suffix:px/s") var scroll_speed: float = 420.0

const WALL_ART_PIXEL := 5.0

var _scroll: float = 0.0
var _closed_at_msec: int = 0
var _fade: Tween
var _rows_tween: Tween

@onready var _content: Control = %Content
@onready var _backdrop: ColorRect = %Backdrop
@onready var _ceiling: Sprite2D = %Ceiling
@onready var _floor: Sprite2D = %Floor
@onready var _swarm: TransitionSwarm = %Swarm
@onready var _title: Label = %Title
@onready var _rows: GridContainer = %Rows


func _ready() -> void:
	_content.visible = false
	set_process(false)


## True from [method cover] until [method reveal] has finished.
func is_active() -> bool:
	return _content.visible


## Closes the screen. Waits until it is closed; the fish swim in on the way.
## [param boid_count] fish are shown, [param title] and [param lines] are the figures.
func cover(boid_count: int, title: String, lines: Array[StatLine]) -> void:
	_fill_figures(title, lines)
	_swarm.start(mini(boid_count, max_boids), boid_texture, boid_color)
	_content.modulate.a = 0.0
	_content.visible = true
	set_process(true)
	_fade_to(1.0)
	await _fade.finished
	_closed_at_msec = Time.get_ticks_msec()
	_show_figures()


## Waits until the screen has been closed for [member min_hold] seconds.
func hold() -> void:
	var left := min_hold - (Time.get_ticks_msec() - _closed_at_msec) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left).timeout


## Opens the screen again. Waits until it is gone.
func reveal() -> void:
	_fade_to(0.0)
	await _fade.finished
	_content.visible = false
	_swarm.stop()
	set_process(false)


func _process(delta: float) -> void:
	_scroll += scroll_speed * delta
	var size := _content.size
	var backdrop := _backdrop.material as ShaderMaterial
	backdrop.set_shader_parameter(&"size_px", size)
	backdrop.set_shader_parameter(&"scroll", _scroll)
	# Pipe walls: the dark underside of the pipe art as ceiling, the lit top as floor.
	var wall_height := 20.0
	var width := size.x / WALL_ART_PIXEL + 1.0
	var offset := fposmod(_scroll / WALL_ART_PIXEL, 64.0)
	_ceiling.region_rect = Rect2(offset, 28.0, width, wall_height)
	_ceiling.position = Vector2.ZERO
	_floor.region_rect = Rect2(offset, 0.0, width, wall_height)
	_floor.position = Vector2(0.0, size.y - wall_height * WALL_ART_PIXEL)


func _fade_to(alpha: float) -> void:
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_content, "modulate:a", alpha, fade_time)


func _fill_figures(title: String, lines: Array[StatLine]) -> void:
	_title.text = title
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for line in lines:
		_add_cell(line.label, 26, 0.7, HORIZONTAL_ALIGNMENT_LEFT)
		_add_cell(line.value, 34, 1.0, HORIZONTAL_ALIGNMENT_RIGHT)


func _add_cell(text: String, font_size: int, brightness: float, align: HorizontalAlignment) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", Color(1.0, 1.0, 1.0, brightness))
	label.modulate.a = 0.0
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_child(label)


## The lines appear one after the other.
func _show_figures() -> void:
	if _rows_tween != null:
		_rows_tween.kill()
	_rows_tween = create_tween()
	var cells := _rows.get_children()
	for i in range(0, cells.size(), 2):
		_rows_tween.tween_property(cells[i], "modulate:a", 1.0, 0.2)
		_rows_tween.parallel().tween_property(cells[i + 1], "modulate:a", 1.0, 0.2)
		_rows_tween.tween_interval(0.25)

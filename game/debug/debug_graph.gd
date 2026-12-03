class_name DebugGraph
extends Control
## Small chart of the debug mode: a line over time, a bar split into shares, or points.
## Gets its data from show_series(), show_shares() or show_points() and draws nothing else.

enum Mode {
	LINES,   ## one line per series over time, e.g. the FPS of the last frames
	BAR,     ## one horizontal bar split into shares, e.g. where the frame time goes
	POINTS,  ## x/y points joined by a line, e.g. FPS over boid count
}

@export var mode: Mode = Mode.LINES
## Lowest top of the y axis, e.g. a bit above the target FPS, so the target line stays visible.
@export_range(0.0, 1000.0, 1.0, "or_greater") var min_top: float = 1.0
## Unit of the y axis, shown at its top.
@export var unit: String = "FPS"
## Label of the x axis (POINTS only).
@export var x_unit: String = ""
@export var background: Color = Color(1, 1, 1, 0.05)
## Colour of the dashed marks, e.g. the target FPS.
@export var mark_color: Color = Color(1, 1, 1, 0.45)
@export_range(6, 24) var font_size: int = 11

var _series: Array[PackedFloat32Array] = []
var _colors := PackedColorArray()
var _marks := PackedFloat32Array()
var _shares := PackedFloat32Array()
var _points := PackedVector2Array()


## Shows [param series] (oldest value first) in [param colors]. [param marks] are dashed
## horizontal lines, e.g. the target FPS.
func show_series(series: Array[PackedFloat32Array], colors: PackedColorArray,
		marks := PackedFloat32Array()) -> void:
	_series = series
	_colors = colors
	_marks = marks
	queue_redraw()


## Shows [param shares] side by side in one bar, each as wide as its share of the sum.
func show_shares(shares: PackedFloat32Array, colors: PackedColorArray) -> void:
	_shares = shares
	_colors = colors
	queue_redraw()


## Shows [param points] (x ascending) as dots joined by a line.
func show_points(points: PackedVector2Array, color: Color, marks := PackedFloat32Array()) -> void:
	_points = points
	_colors = PackedColorArray([color])
	_marks = marks
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), background)
	if mode == Mode.BAR:
		_draw_bar()
		return
	var top := maxf(_peak() * 1.1, min_top)
	if top <= 0.0:
		return
	if mode == Mode.LINES:
		_draw_lines(top)
	else:
		_draw_points(top)
	var font := get_theme_default_font()
	for mark in _marks:
		if mark <= top:
			var y := _y(mark, top)
			draw_dashed_line(Vector2(0, y), Vector2(size.x, y), mark_color, 1.0, 4.0)
			draw_string(font, Vector2(size.x - 82, y - 2), "%d %s" % [roundi(mark), unit],
					HORIZONTAL_ALIGNMENT_RIGHT, 80, font_size, mark_color)
	draw_string(font, Vector2(3, font_size + 1), "%d %s" % [roundi(top), unit],
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.6))


## Largest value to show.
func _peak() -> float:
	var peak := 0.0
	if mode == Mode.POINTS:
		for p in _points:
			peak = maxf(peak, p.y)
	else:
		for s in _series:
			for v in s:
				peak = maxf(peak, v)
	return peak


func _y(value: float, top: float) -> float:
	return size.y - clampf(value / top, 0.0, 1.0) * size.y


func _draw_lines(top: float) -> void:
	for k in _series.size():
		var s := _series[k]
		if s.size() < 2:
			continue
		var step := size.x / (s.size() - 1)
		var line := PackedVector2Array()
		line.resize(s.size())
		for i in s.size():
			line[i] = Vector2(i * step, _y(s[i], top))
		draw_polyline(line, _colors[k % _colors.size()], 1.0)


func _draw_bar() -> void:
	var total := 0.0
	for share in _shares:
		total += maxf(share, 0.0)
	if total <= 0.0:
		return
	var x := 0.0
	for k in _shares.size():
		var width := maxf(_shares[k], 0.0) / total * size.x
		if width > 0.0:
			draw_rect(Rect2(x, 0.0, width, size.y), _colors[k % _colors.size()])
		x += width


func _draw_points(top: float) -> void:
	if _points.is_empty():
		return
	var right := _points[_points.size() - 1].x * 1.05
	if right <= 0.0:
		return
	var line := PackedVector2Array()
	for p in _points:
		line.append(Vector2(p.x / right * size.x, _y(p.y, top)))
	if line.size() > 1:
		draw_polyline(line, _colors[0], 1.5)
	for p in line:
		draw_circle(p, 2.5, _colors[0])
	draw_string(get_theme_default_font(), Vector2(size.x - 102, size.y - 3),
			"%d %s" % [roundi(right), x_unit], HORIZONTAL_ALIGNMENT_RIGHT, 100, font_size,
			Color(1, 1, 1, 0.6))

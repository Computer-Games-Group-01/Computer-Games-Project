class_name DebugInspector
extends VBoxContainer
## Edits the exported properties of any object while the game runs. Builds one row per @export
## from get_property_list(), with range, step and suffix from @export_range and headings from
## @export_group, so a new @export shows up here without any debug code.
## Changed values are highlighted; clicking a name resets it to its value at game start.

## Colour of the names of changed values.
const CHANGED_COLOR := Color(1.0, 0.8, 0.3)
## Width of the name column.
const NAME_WIDTH := 170.0

## Values at the first inspection of each object, by instance id. Resets go back to them, also
## after the panel was rebuilt or the level restarted (resources stay loaded).
static var _start_values: Dictionary[int, Dictionary] = {}

## The inspected object.
var target: Object
## Called after every change, e.g. BoidWorld.reload_settings.
var on_change: Callable

var _initial: Dictionary = {}
## Property name -> Callable that shows the current value again.
var _refreshers: Dictionary[String, Callable] = {}
var _names: Dictionary[String, Button] = {}
## true while a widget is set from code, so its signal is not taken as an edit.
var _syncing: bool = false


## Builds the rows for the exported properties of [param object].
func inspect(object: Object, change_callback: Callable = Callable()) -> void:
	target = object
	on_change = change_callback
	var id := object.get_instance_id()
	if not _start_values.has(id):
		_start_values[id] = {}
	_initial = _start_values[id]
	var heading := ""
	for p: Dictionary in object.get_property_list():
		var usage: int = p["usage"]
		if usage & PROPERTY_USAGE_CATEGORY:
			heading = ""
		elif usage & (PROPERTY_USAGE_GROUP | PROPERTY_USAGE_SUBGROUP):
			heading = str(p["name"])
		elif usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_EDITOR:
			if not heading.is_empty():
				_add_heading(heading)
				heading = ""
			_add_row(p)


## Shows the current values again, e.g. after the game changed them.
func refresh() -> void:
	if not is_instance_valid(target):
		return
	for property in _refreshers:
		_refreshers[property].call()
		_mark(property)


## Name -> current value of every changed property.
func changed_values() -> Dictionary:
	var values := {}
	if is_instance_valid(target):
		for property in _names:
			if is_changed(property):
				values[property] = target.get(property)
	return values


## The changes as text, one line per property, e.g. for Discord or an issue.
func changes_text() -> String:
	var lines := PackedStringArray()
	for property: String in changed_values():
		lines.append("%s: %s -> %s" % [property, _initial[property], target.get(property)])
	return "\n".join(lines)


func is_changed(property: String) -> bool:
	return is_instance_valid(target) and _initial.has(property) \
			and _differs(_initial[property], target.get(property))


## Sets every property back to its start value.
func reset_all() -> void:
	for property in _names:
		if is_changed(property):
			_reset(property)


## Takes the current values as new start values, e.g. after saving.
func accept_current() -> void:
	for property in _names:
		_initial[property] = target.get(property)
		_mark(property)


func _add_heading(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.modulate = Color(1, 1, 1, 0.55)
	add_child(label)


func _add_row(p: Dictionary) -> void:
	var property := str(p["name"])
	var value: Variant = target.get(property)
	if not _initial.has(property):
		_initial[property] = value
	var row := HBoxContainer.new()
	var name_button := Button.new()
	name_button.text = property.capitalize()
	name_button.flat = true
	name_button.focus_mode = Control.FOCUS_NONE
	name_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_button.clip_text = true
	name_button.custom_minimum_size.x = NAME_WIDTH
	name_button.tooltip_text = "%s\nClick: reset to %s" % [property, _initial[property]]
	name_button.pressed.connect(_reset.bind(property))
	_names[property] = name_button
	row.add_child(name_button)
	var editor := _make_editor(property, p["type"], p["hint"], str(p["hint_string"]), value)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(editor)
	add_child(row)
	_mark(property)


func _make_editor(property: String, type: int, hint: int, hint_string: String,
		value: Variant) -> Control:
	if type == TYPE_BOOL:
		var check := CheckBox.new()
		check.focus_mode = Control.FOCUS_NONE
		check.button_pressed = value
		check.toggled.connect(func(on: bool) -> void: _apply(property, on))
		_refreshers[property] = func() -> void: check.set_pressed_no_signal(target.get(property))
		return check
	if type == TYPE_COLOR:
		var picker := ColorPickerButton.new()
		picker.focus_mode = Control.FOCUS_NONE
		picker.color = value
		picker.color_changed.connect(func(color: Color) -> void: _apply(property, color))
		_refreshers[property] = func() -> void: picker.color = target.get(property)
		return picker
	if type == TYPE_INT and hint == PROPERTY_HINT_ENUM:
		return _make_enum(property, hint_string, value)
	if type == TYPE_INT and hint == PROPERTY_HINT_FLAGS:
		return _make_flags(property, hint_string, value)
	if type == TYPE_INT or type == TYPE_FLOAT:
		return _make_number(property, type == TYPE_INT, hint, hint_string, value)
	# Everything else (textures, arrays, ids …) is shown, not edited.
	var label := Label.new()
	label.text = _short(value)
	label.modulate = Color(1, 1, 1, 0.6)
	label.clip_text = true
	_refreshers[property] = func() -> void: label.text = _short(target.get(property))
	return label


func _make_enum(property: String, hint_string: String, value: Variant) -> Control:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	var next := 0
	for item in hint_string.split(","):
		var parts := item.split(":")
		var id := parts[1].to_int() if parts.size() > 1 else next
		option.add_item(parts[0].strip_edges(), id)
		next = id + 1
	option.select(option.get_item_index(value))
	option.item_selected.connect(func(index: int) -> void:
		_apply(property, option.get_item_id(index)))
	_refreshers[property] = func() -> void:
		option.select(option.get_item_index(target.get(property)))
	return option


func _make_flags(property: String, hint_string: String, value: Variant) -> Control:
	var box := HBoxContainer.new()
	var checks: Array[CheckBox] = []
	var flags := PackedInt32Array()
	var bit := 1
	for item in hint_string.split(","):
		var parts := item.split(":")
		var flag := parts[1].to_int() if parts.size() > 1 else bit
		bit = flag << 1
		var check := CheckBox.new()
		check.text = parts[0].strip_edges()
		check.focus_mode = Control.FOCUS_NONE
		check.button_pressed = (int(value) & flag) != 0
		check.toggled.connect(func(on: bool) -> void:
			var bits := int(target.get(property))
			_apply(property, bits | flag if on else bits & ~flag))
		box.add_child(check)
		checks.append(check)
		flags.append(flag)
	_refreshers[property] = func() -> void:
		var bits := int(target.get(property))
		for k in checks.size():
			checks[k].set_pressed_no_signal((bits & flags[k]) != 0)
	return box


## Slider for dragging plus number field for typing, both with the property's range.
func _make_number(property: String, is_int: bool, hint: int, hint_string: String,
		value: Variant) -> Control:
	var r := _range(hint, hint_string, float(value), is_int)
	var box := HBoxContainer.new()
	var slider := HSlider.new()
	var spin := SpinBox.new()
	for control: Range in [slider, spin]:
		control.min_value = r["min"]
		control.max_value = r["max"]
		control.step = r["step"]
		control.allow_greater = r["greater"]
		control.allow_lesser = r["lesser"]
		control.value = float(value)
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size.x = 70.0
	spin.suffix = r["suffix"]
	spin.custom_minimum_size.x = 104.0
	spin.select_all_on_focus = true
	var line := spin.get_line_edit()
	line.text_submitted.connect(func(_text: String) -> void: line.release_focus())
	slider.value_changed.connect(func(v: float) -> void: _number_changed(property, v, is_int, spin))
	spin.value_changed.connect(func(v: float) -> void: _number_changed(property, v, is_int, slider))
	_refreshers[property] = func() -> void:
		var current := float(target.get(property))
		_set_quietly(slider, current)
		if not line.has_focus():
			_set_quietly(spin, current)
	box.add_child(slider)
	box.add_child(spin)
	return box


func _number_changed(property: String, v: float, is_int: bool, other: Range) -> void:
	if _syncing:
		return
	_set_quietly(other, v)
	if is_int:
		_apply(property, roundi(v))
	else:
		_apply(property, v)


func _set_quietly(control: Range, v: float) -> void:
	_syncing = true
	control.value = v
	_syncing = false


## min, max, step, greater, lesser and suffix for a number. Without @export_range the range
## grows with the value: 0 to four times its size.
static func _range(hint: int, hint_string: String, value: float, is_int: bool) -> Dictionary:
	var magnitude := maxf(absf(value), 1.0)
	var r := {
		"min": -magnitude * 4.0 if value < 0.0 else 0.0,
		"max": magnitude * 4.0,
		"step": 1.0 if is_int else pow(10.0, floorf(log(magnitude) / log(10.0)) - 2.0),
		"greater": true,
		"lesser": value < 0.0,
		"suffix": "",
	}
	if hint != PROPERTY_HINT_RANGE:
		return r
	var parts := hint_string.split(",")
	for k in parts.size():
		parts[k] = parts[k].strip_edges()
	r["min"] = parts[0].to_float()
	if parts.size() > 1:
		r["max"] = parts[1].to_float()
	r["step"] = 1.0 if is_int else 0.001
	if parts.size() > 2 and parts[2].is_valid_float():
		r["step"] = parts[2].to_float()
	r["greater"] = parts.has("or_greater")
	r["lesser"] = parts.has("or_less")
	for part in parts:
		if part.begins_with("suffix:"):
			r["suffix"] = part.substr(7)
	return r


func _apply(property: String, value: Variant) -> void:
	if not is_instance_valid(target):
		return
	target.set(property, value)
	_mark(property)
	if on_change.is_valid():
		on_change.call()


func _reset(property: String) -> void:
	if not _initial.has(property) or not is_instance_valid(target):
		return
	_apply(property, _initial[property])
	if _refreshers.has(property):
		_refreshers[property].call()


func _mark(property: String) -> void:
	if _names.has(property):
		_names[property].modulate = CHANGED_COLOR if is_changed(property) else Color.WHITE


static func _differs(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_FLOAT and typeof(b) == TYPE_FLOAT:
		return not is_equal_approx(a, b)
	if typeof(a) == TYPE_COLOR and typeof(b) == TYPE_COLOR:
		var color: Color = a
		return not color.is_equal_approx(b)
	return a != b


static func _short(value: Variant) -> String:
	if value is Resource:
		var resource: Resource = value
		return resource.resource_path.get_file() if not resource.resource_path.is_empty() \
				else resource.get_class()
	var text := str(value)
	return text if text.length() <= 40 else text.left(37) + "..."

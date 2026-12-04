class_name DebugTuningPanel
extends PanelContainer
## Level 3 of the debug mode: change the swarm while playing. Sections for time and frame rate,
## the FlockSettings, every BoidType, the object selected with Alt + click and the camera (all
## edited live through DebugInspector), test actions, the scaling test and the debug mode's own
## options. Resources can be saved back to their .tres file when the game runs from the editor.

## BoidEffect files for the test section.
@export_dir var effects_dir: String = "res://systems/boids/effects"
## BoidType files for the test section, besides the types already in the level.
@export_dir var types_dir: String = "res://systems/boids/types"
## Seconds between two refreshes of the shown values (e.g. a field resized with Q/E).
@export_range(0.05, 2.0, 0.05, "suffix:s") var refresh_interval: float = 0.25
## Time scales offered in the time section.
@export var time_scales: PackedFloat32Array = PackedFloat32Array([0.1, 0.25, 0.5, 1.0, 2.0, 4.0])

## The debug mode, set by it.
var debug: DebugMode

var _inspectors: Array[DebugInspector] = []
## Section title -> open. Kept across rebuilds.
var _open: Dictionary[String, bool] = {}
var _refresh_timer: float = 0.0
var _spawn_count: int = 50
var _spawn_type: BoidType
var _effect: BoidEffect
var _report: String = "Adds boids step by step and shows how the FPS react."
var _report_label: Label
var _scaling_button: Button
var _scaling_graph: DebugGraph
var _selected_info: Label

@onready var _sections: VBoxContainer = %Sections


func _process(delta: float) -> void:
	if not visible or debug == null:
		return
	_refresh_timer -= delta if delta > 0.0 else 0.016
	if _refresh_timer > 0.0:
		return
	_refresh_timer = refresh_interval
	for inspector in _inspectors:
		inspector.refresh()
	var perf := debug.perf
	if is_instance_valid(_scaling_button):
		_scaling_button.text = "Stop" if perf.scaling else "Start"
	if is_instance_valid(_scaling_graph):
		_scaling_graph.visible = not perf.scaling_points.is_empty()
		_scaling_graph.min_top = perf.target_fps * 1.25
		_scaling_graph.show_points(perf.scaling_points, Color("ffd866"),
				PackedFloat32Array([perf.target_fps]))
	if is_instance_valid(_selected_info) and is_instance_valid(debug.picked):
		_selected_info.text = _debug_info_text(debug.picked)


## A click outside the panel takes the keyboard focus from its number fields, so keys go to
## the game again.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if visible and click != null and click.pressed \
			and not get_global_rect().has_point(click.position):
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and is_ancestor_of(focus):
			focus.release_focus()


## Builds all sections again, e.g. after a new level or a new selection.
func rebuild() -> void:
	if debug == null:
		return
	for child in _sections.get_children():
		_sections.remove_child(child)
		child.queue_free()
	_inspectors.clear()
	_selected_info = null
	var hint := Label.new()
	hint.text = "Changes apply at once. Yellow = changed,\nclick a name to reset it."
	hint.modulate = Color(1, 1, 1, 0.6)
	_sections.add_child(hint)
	_time_section()
	var world := debug.boid_world
	if world != null:
		_inspector_section("Swarm (FlockSettings)", world.settings, world.reload_settings, true)
		for resource in _known_types():
			var type := resource as BoidType
			_inspector_section("Fish type: %s" % type.id, type, world.reload_settings)
	if is_instance_valid(debug.picked):
		_inspector_section("Selected: %s" % debug.picked.name, debug.picked, Callable(), true,
				"Selected")
	var camera := get_viewport().get_camera_2d()
	if camera != null and camera.get_script() != null:
		_inspector_section("Camera", camera)
	_test_section()
	_scaling_section()
	_inspector_section("Overlay", debug.overlay)
	_inspector_section("Measurement settings", debug.perf)
	_inspector_section("Debug mode", debug, debug.update_layout)
	_refresh_timer = 0.0


## Shows [param text] under the scaling test. Connected to DebugPerf.scaling_finished.
func show_report(text: String, path: String) -> void:
	_report = text
	if not path.is_empty():
		_report += "\n" + ProjectSettings.globalize_path(path)
	if is_instance_valid(_report_label):
		_report_label.text = _report


# --------------------------------------------------------------------------
# Sections
# --------------------------------------------------------------------------

## Adds a header that opens and closes the returned box. [param key] keeps the state across
## rebuilds; empty = the title.
func _section(title: String, open_by_default: bool = false, key: String = "") -> VBoxContainer:
	if key.is_empty():
		key = title
	var header := Button.new()
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.focus_mode = Control.FOCUS_NONE
	header.clip_text = true
	var body := VBoxContainer.new()
	body.visible = _open.get(key, open_by_default)
	header.text = ("▼ " if body.visible else "► ") + title
	header.pressed.connect(_toggle_section.bind(header, body, title, key))
	_sections.add_child(header)
	_sections.add_child(body)
	return body


## Section with a DebugInspector for [param target] and buttons to reset, save, copy and, for
## scene instances, to apply the changes to every instance of the same scene.
func _inspector_section(title: String, target: Object, on_change: Callable = Callable(),
		open_by_default: bool = false, key: String = "") -> void:
	if target == null:
		return
	var body := _section(title, open_by_default, key)
	var inspector := DebugInspector.new()
	var buttons := HBoxContainer.new()
	var reset := _button("Reset", func() -> void: inspector.reset_all())
	reset.tooltip_text = "Back to the values the game started with"
	buttons.add_child(reset)
	var resource := target as Resource
	if resource != null and _can_save(resource):
		var save := _button("Save", Callable())
		save.tooltip_text = "Writes %s (click twice)" % resource.resource_path
		save.pressed.connect(_save.bind(resource, inspector, save))
		buttons.add_child(save)
	var copy := _button("Copy", _copy_changes.bind(inspector))
	copy.tooltip_text = "Copies the changed values as text"
	buttons.add_child(copy)
	var node := target as Node
	if node != null and not node.scene_file_path.is_empty() \
			and node.is_in_group(BoidWorld.USERS_GROUP):
		var all := _button("Apply to all", _apply_to_all.bind(node, inspector))
		all.tooltip_text = "Every %s, also ones placed later" % node.scene_file_path.get_file()
		buttons.add_child(all)
		if node.has_method(&"debug_info"):
			_selected_info = Label.new()
			body.add_child(_selected_info)
	body.add_child(buttons)
	if resource != null and not resource.resource_path.is_empty():
		var path := Label.new()
		path.text = resource.resource_path
		path.modulate = Color(1, 1, 1, 0.5)
		path.clip_text = true
		body.add_child(path)
	inspector.inspect(target, on_change)
	body.add_child(inspector)
	_inspectors.append(inspector)


func _time_section() -> void:
	var body := _section("Time & frame rate", true)
	var row := HBoxContainer.new()
	row.add_child(_button("Pause [F5]", debug.toggle_pause))
	row.add_child(_button("One frame [F6]", debug.step))
	body.add_child(row)
	var scales := HBoxContainer.new()
	var group := ButtonGroup.new()
	for time_scale in time_scales:
		var button := _button("%s×" % snappedf(time_scale, 0.01),
				debug.set_time_scale.bind(time_scale))
		button.toggle_mode = true
		button.button_group = group
		button.button_pressed = is_equal_approx(Engine.time_scale, time_scale)
		scales.add_child(button)
	body.add_child(scales)
	var engine := HBoxContainer.new()
	var vsync := CheckBox.new()
	vsync.text = "VSync"
	vsync.focus_mode = Control.FOCUS_NONE
	vsync.button_pressed = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	vsync.toggled.connect(func(on: bool) -> void:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on
				else DisplayServer.VSYNC_DISABLED))
	vsync.tooltip_text = "VSync caps the FPS at the screen's refresh rate.\n" \
			+ "Turn it off to see how fast the game could run."
	engine.add_child(vsync)
	var fps := OptionButton.new()
	fps.focus_mode = Control.FOCUS_NONE
	for limit: int in [0, 30, 60, 120, 144, 240]:
		fps.add_item("No FPS limit" if limit == 0 else "Limit %d FPS" % limit, limit)
	fps.select(maxi(fps.get_item_index(Engine.max_fps), 0))
	fps.item_selected.connect(func(index: int) -> void: Engine.max_fps = fps.get_item_id(index))
	engine.add_child(fps)
	var follow := CheckBox.new()
	follow.text = "Camera follows boid"
	follow.tooltip_text = "Select a boid with Alt+click first"
	follow.focus_mode = Control.FOCUS_NONE
	follow.button_pressed = debug.follow_camera
	follow.toggled.connect(func(on: bool) -> void: debug.follow_camera = on)
	engine.add_child(follow)
	body.add_child(engine)


func _test_section() -> void:
	var body := _section("Test")
	var world := debug.boid_world
	if world == null:
		return
	var spawn_row := HBoxContainer.new()
	var count := SpinBox.new()
	count.min_value = 1
	count.max_value = 5000
	count.value = _spawn_count
	count.suffix = "boids"
	count.value_changed.connect(func(v: float) -> void: _spawn_count = roundi(v))
	spawn_row.add_child(count)
	var types := _known_types()
	if _spawn_type == null and not types.is_empty():
		_spawn_type = types[0] as BoidType
	spawn_row.add_child(_resource_picker(types, _spawn_type,
			func(r: Resource) -> void: _spawn_type = r as BoidType))
	spawn_row.add_child(_button("Spawn", _spawn))
	body.add_child(spawn_row)
	var effects: Array[Resource] = []
	for resource in _load_dir(effects_dir):
		if resource is BoidEffect:
			effects.append(resource)
	if effects.is_empty():
		return
	if _effect == null:
		_effect = effects[0] as BoidEffect
	var effect_row := HBoxContainer.new()
	effect_row.add_child(_resource_picker(effects, _effect,
			func(r: Resource) -> void: _effect = r as BoidEffect))
	effect_row.add_child(_button("Apply to selected group", _apply_effect))
	body.add_child(effect_row)


func _scaling_section() -> void:
	var body := _section("Scaling test")
	var row := HBoxContainer.new()
	_scaling_button = _button("Start", _toggle_scaling)
	_scaling_button.tooltip_text = "Adds boids at the screen centre until the FPS drop"
	row.add_child(_scaling_button)
	row.add_child(_button("Open folder", _open_output_dir))
	body.add_child(row)
	_scaling_graph = DebugGraph.new()
	_scaling_graph.mode = DebugGraph.Mode.POINTS
	_scaling_graph.x_unit = "boids"
	_scaling_graph.custom_minimum_size = Vector2(0, 90)
	_scaling_graph.visible = false
	body.add_child(_scaling_graph)
	_report_label = Label.new()
	_report_label.text = _report
	_report_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_report_label.custom_minimum_size.x = 300.0
	body.add_child(_report_label)


# --------------------------------------------------------------------------
# Actions
# --------------------------------------------------------------------------

func _toggle_section(header: Button, body: Control, title: String, key: String) -> void:
	body.visible = not body.visible
	_open[key] = body.visible
	header.text = ("▼ " if body.visible else "► ") + title


func _copy_changes(inspector: DebugInspector) -> void:
	DisplayServer.clipboard_set(inspector.changes_text())
	debug.message("Changed values copied")


func _apply_to_all(node: Node, inspector: DebugInspector) -> void:
	var values := inspector.changed_values()
	var count := debug.apply_to_all_like(node, values)
	if values.is_empty():
		debug.message("New %s keep their scene values again" % node.scene_file_path.get_file())
	else:
		debug.message("Applied to %d more, and to new ones" % count)


func _spawn() -> void:
	if debug.boid_world == null:
		return
	debug.boid_world.spawn(debug.camera_center(), _spawn_count, 160.0, _spawn_type)
	debug.debug_spawns += _spawn_count
	debug.message("Spawned %d boids at the screen centre" % _spawn_count)


func _apply_effect() -> void:
	var world := debug.boid_world
	if world == null or _effect == null:
		return
	world.apply_effect_to_group(world.selected_group, _effect, debug.camera_center())
	debug.message("%s applied to group #%d" % [_effect.id, world.selected_group])


func _toggle_scaling() -> void:
	var perf := debug.perf
	if perf.scaling:
		perf.stop_scaling()
	elif debug.boid_world != null:
		perf.start_scaling(debug.camera_center(), _spawn_type)
		debug.message("Scaling test: +%d boids every %s s" % [perf.scaling_step,
				snappedf(perf.scaling_interval, 0.1)])


func _open_output_dir() -> void:
	DirAccess.make_dir_recursive_absolute(debug.perf.output_dir)
	OS.shell_open(ProjectSettings.globalize_path(debug.perf.output_dir))


func _unarm(button: Button) -> void:
	if is_instance_valid(button):
		button.text = "Save"


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		button.pressed.connect(action)
	return button


## OptionButton over [param resources], named by file; calls [param on_pick] with the choice.
func _resource_picker(resources: Array[Resource], current: Resource,
		on_pick: Callable) -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.clip_text = true
	for k in resources.size():
		var resource := resources[k]
		option.add_item(resource.resource_path.get_file().get_basename()
				if not resource.resource_path.is_empty() else resource.get_class())
		if resource == current:
			option.select(k)
	option.item_selected.connect(func(index: int) -> void: on_pick.call(resources[index]))
	return option


## BoidTypes of the level, its default type and the files in [member types_dir], each once.
func _known_types() -> Array[Resource]:
	var types: Array[Resource] = []
	var world := debug.boid_world
	if world != null:
		types.append_array(world.types())
		if world.default_type != null and not types.has(world.default_type):
			types.append(world.default_type)
	for resource in _load_dir(types_dir):
		if resource is BoidType and not types.has(resource):
			types.append(resource)
	return types


static func _load_dir(dir: String) -> Array[Resource]:
	var list: Array[Resource] = []
	if not DirAccess.dir_exists_absolute(dir):
		return list
	for file in DirAccess.get_files_at(dir):
		var file_name := file.trim_suffix(".remap")
		if file_name.ends_with(".tres") or file_name.ends_with(".res"):
			var resource := load(dir.path_join(file_name))
			if resource != null:
				list.append(resource)
	return list


## Resources can be written back when the game runs from the editor and has its own file.
static func _can_save(resource: Resource) -> bool:
	var path := resource.resource_path
	return OS.has_feature("editor") and path.begins_with("res://") and not path.contains("::")


## First click asks, second click within three seconds writes the .tres file.
func _save(resource: Resource, inspector: DebugInspector, button: Button) -> void:
	if button.text != "Sure?":
		button.text = "Sure?"
		get_tree().create_timer(3.0).timeout.connect(_unarm.bind(button))
		return
	button.text = "Save"
	var error := _save_resource(resource)
	if error == OK:
		inspector.accept_current()
		debug.message("Saved %s" % resource.resource_path)
	else:
		debug.message("Saving failed: %s" % error_string(error))


## Saves [param resource] to its file. A save outside the editor drops the uids, so this puts
## them back: the file then differs from an editor save only in the changed values.
static func _save_resource(resource: Resource) -> Error:
	var path := resource.resource_path
	var uid := ResourceLoader.get_resource_uid(path)
	var old_text := FileAccess.get_file_as_string(path)
	var error := ResourceSaver.save(resource)
	if error != OK:
		return error
	if uid != ResourceUID.INVALID_ID:
		ResourceSaver.set_uid(path, uid)
	var uids := {}
	var pattern := RegEx.create_from_string("uid=\"(uid://[^\"]+)\" path=\"([^\"]+)\"")
	for found in pattern.search_all(old_text):
		uids[found.get_string(2)] = found.get_string(1)
	if uids.is_empty():
		return OK
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for k in lines.size():
		var line := lines[k]
		if not line.begins_with("[ext_resource") or line.contains(" uid="):
			continue
		for resource_path: String in uids:
			if line.contains(" path=\"%s\"" % resource_path):
				lines[k] = line.replace(" path=\"", " uid=\"%s\" path=\"" % uids[resource_path])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string("\n".join(lines))
	return OK


static func _debug_info_text(node: Node) -> String:
	var info: Dictionary = node.call(&"debug_info")
	var lines := PackedStringArray()
	for key: Variant in info:
		lines.append("%s: %s" % [key, info[key]])
	return "\n".join(lines)

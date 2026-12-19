class_name CameraRig
extends Camera2D
## Player camera: pans with WASD inside the level bounds, moves smoothly to a point with
## [method focus_on] and optionally zooms with the mouse wheel. The start zoom is the
## [member Camera2D.zoom] of this scene.

## Pan speed in screen pixels per second.
@export_range(0.0, 4000.0, 10.0, "suffix:px/s") var pan_speed: float = 1100.0
@export var zoom_enabled: bool = false
@export var zoom_step: float = 1.15
@export var min_zoom: float = 0.25
@export var max_zoom: float = 2.0

var _world_rect: Rect2 = Rect2(0, 0, 6400, 3600)
## Running move of focus_on(). Panning or a new focus_on() ends it.
var _focus_tween: Tween


func _process(delta: float) -> void:
	var dir := Input.get_vector(InputActions.CAMERA_PAN_LEFT, InputActions.CAMERA_PAN_RIGHT,
		InputActions.CAMERA_PAN_UP, InputActions.CAMERA_PAN_DOWN)
	if dir != Vector2.ZERO:
		if _focus_tween != null:
			_focus_tween.kill()  # the player takes over at once
		global_position = _clamp_to_view(global_position + dir * pan_speed * delta / zoom.x)


func _unhandled_input(event: InputEvent) -> void:
	if not zoom_enabled:
		return
	# exact_match = true: Shift + mouse wheel switches the ability and does not zoom.
	if event.is_action_pressed(InputActions.CAMERA_ZOOM_IN, false, true):
		_zoom_at_mouse(zoom_step)
	elif event.is_action_pressed(InputActions.CAMERA_ZOOM_OUT, false, true):
		_zoom_at_mouse(1.0 / zoom_step)


## Limits camera and panning to [param rect], the level bounds in world coordinates.
func set_bounds(rect: Rect2) -> void:
	_world_rect = rect
	limit_left = int(rect.position.x)
	limit_top = int(rect.position.y)
	limit_right = int(rect.end.x)
	limit_bottom = int(rect.end.y)


## Moves the camera smoothly to [param world_pos]. Panning cancels the move.
func focus_on(world_pos: Vector2, duration: float = 0.4) -> void:
	if _focus_tween != null:
		_focus_tween.kill()
	_focus_tween = create_tween()
	_focus_tween.tween_property(self, "global_position", _clamp_to_view(world_pos), duration) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Puts the camera at [param world_pos] at once (clamped to the level), without moving there.
func jump_to(world_pos: Vector2) -> void:
	if _focus_tween != null:
		_focus_tween.kill()
	global_position = _clamp_to_view(world_pos)


func _zoom_at_mouse(factor: float) -> void:
	var view := get_viewport_rect().size
	# Smallest useful zoom: the level fills the screen, nothing outside it is ever visible.
	var lowest := maxf(min_zoom, maxf(view.x / _world_rect.size.x, view.y / _world_rect.size.y))
	var new_zoom := clampf(zoom.x * factor, lowest, max_zoom)
	if is_equal_approx(new_zoom, zoom.x):
		return
	# The world point under the mouse stays under the mouse.
	var mouse_offset := get_viewport().get_mouse_position() - view * 0.5
	var world_under_mouse := get_screen_center_position() + mouse_offset / zoom.x
	zoom = Vector2(new_zoom, new_zoom)
	global_position = _clamp_to_view(world_under_mouse - mouse_offset / new_zoom)


## Keeps the camera centre where the whole view still fits inside the level bounds. Camera2D
## limits only move the picture, not the node, so without this the node could drift up to half
## a screen past the edge and panning back would first have to undo that ("dead zone").
func _clamp_to_view(point: Vector2) -> Vector2:
	var half := get_viewport_rect().size * 0.5 / zoom
	var low := _world_rect.position + half
	var high := (_world_rect.end - half).max(low)
	return point.clamp(low, high)

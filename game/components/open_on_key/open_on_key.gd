class_name OpenOnKey
extends Node
## Calls open() on its parent when the key of [member action] is pressed, e.g. to unblock a
## [PipeZone]. A stand-in until the game has a real way to open it (switch, item …): that only
## has to call the same open() method, then this node can go.

## Input Map action that opens the parent.
@export var action: StringName = InputActions.PIPE_OPEN


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(action):
		get_parent().call(&"open")

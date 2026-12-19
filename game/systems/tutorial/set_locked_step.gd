@tool
class_name SetLockedStep
extends TutorialStep
## Locks or unlocks keys of the level while the tutorial runs, e.g. to let the player use
## Space (split the swarm) only after it has been explained. Needs an [InputLock] in the level.
## Then the next step begins at once.

## The InputLock node, as a path from the level root.
@export var target: NodePath = ^"InputLock"
## What to lock or unlock (tick the keys).
@export var actions: int = 0
## On = lock these keys, off = let them work.
@export var locked: bool = false


func _validate_property(property: Dictionary) -> void:
	if property.name == "actions":
		property.hint = PROPERTY_HINT_FLAGS
		property.hint_string = InputLock.FLAGS_HINT


func start(runner: TutorialRunner) -> void:
	var node := runner.get_level_node(target) as InputLock
	if node == null:
		push_warning("Tutorial: there is no InputLock at '%s'." % target)
		return
	if locked:
		node.lock(actions)
	else:
		node.unlock(actions)

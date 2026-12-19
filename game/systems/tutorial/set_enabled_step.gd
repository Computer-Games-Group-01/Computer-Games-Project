class_name SetEnabledStep
extends TutorialStep
## Switches a property of a node of the level on or off, e.g. the [BoundsZone] that keeps the
## swarm in one area, or the key that opens a pipe. Then the next step begins at once.

## The node, as a path from the level root (e.g. "Bounds"). Empty = the level root itself.
@export var target: NodePath = ^""
## The property to set. Most things that can be switched have "enabled".
@export var property: StringName = &"enabled"
## The value it gets.
@export var value: bool = true


func start(runner: TutorialRunner) -> void:
	var node := runner.get_level_node(target)
	if node != null:
		node.set(property, value)

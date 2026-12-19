class_name WaitActionStep
extends WaitStep
## Waits until the player presses a key, e.g. Tab, which the game does not report otherwise.
## Use it after a [SetLockedStep] that unlocked the key, or the press does not count.

## Name of the action in the Input Map (Project Settings > Input Map), for example
## swarm_next (Tab), swarm_split (Space), swarm_merge (M), ability_next (F), pipe_open (O).
@export var action: StringName = &""


func is_done(_runner: TutorialRunner) -> bool:
	if not InputMap.has_action(action):
		push_warning("Tutorial: the Input Map has no action '%s'." % action)
		return true  # a wrong name must not block the tutorial forever
	return Input.is_action_just_pressed(action)

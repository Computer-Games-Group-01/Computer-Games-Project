class_name WaitPipeOpenStep
extends TutorialStep
## Waits until a [PipeZone] is open, however it was opened.

## The pipe, as a path from the level root (e.g. "PipeZone").
@export var target: NodePath = ^"PipeZone"


func is_done(runner: TutorialRunner) -> bool:
	var pipe := runner.get_level_node(target) as PipeZone
	return pipe == null or pipe.state == PipeZone.State.OPEN

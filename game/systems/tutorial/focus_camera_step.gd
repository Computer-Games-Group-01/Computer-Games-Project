class_name FocusCameraStep
extends TutorialStep
## Moves the camera smoothly to a node, or to the middle of the swarm. The player can take
## over at any time by moving the camera. The next step begins when the camera has arrived.

## The node, as a path from the level root (e.g. "PipeZone"). Empty = the middle of the swarm.
@export var target: NodePath = ^""
## Time of the move.
@export_range(0.0, 5.0, 0.1, "suffix:s") var duration: float = 1.2


func start(runner: TutorialRunner) -> void:
	var camera := runner.get_viewport().get_camera_2d() as CameraRig
	if camera == null:
		return
	var node := runner.get_level_node(target) as Node2D
	camera.focus_on(node.global_position if node != null else runner.swarm_center(), duration)


func is_done(runner: TutorialRunner) -> bool:
	return runner.step_time >= duration

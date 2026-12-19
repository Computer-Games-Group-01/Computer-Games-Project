class_name WaitBoidsNearStep
extends TutorialStep
## Waits until enough boids are close to a node of the level, e.g. to the pipe.

## The node, as a path from the level root (e.g. "PipeZone").
@export var target: NodePath = ^""
## How close the boids have to be.
@export_range(50.0, 3000.0, 10.0, "suffix:px") var radius: float = 600.0
## The share of all living boids that has to be this close.
@export_range(0.05, 1.0, 0.05) var min_share: float = 0.5


func is_done(runner: TutorialRunner) -> bool:
	var node := runner.get_level_node(target) as Node2D
	if node == null or runner.boid_world == null:
		return true  # a wrong path must not block the tutorial forever
	var total := runner.boid_world.boid_count()
	var near := runner.boid_world.query_circle(node.global_position, radius).size()
	return total > 0 and near >= ceili(total * min_share)

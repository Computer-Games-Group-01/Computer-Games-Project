@tool
class_name SpawnZone
extends Marker2D
## Start point of a swarm. Spawns the swarm as soon as World calls setup().
## The scene is in the global group uses_boids (Node dock > Groups).

## Area in which the boids of this swarm appear.
@export_range(0.0, 1000.0, 1.0, "or_greater", "suffix:px") var radius: float = 160.0:
	set(v):
		radius = v
		queue_redraw()
## Number of boids in this swarm.
@export_range(1, 500, 1, "or_greater") var boid_count: int = 60
## Kind of boid. Empty = the BoidWorld's default type.
@export var boid_type: BoidType


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(0.5, 0.8, 1.0, 0.08))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(0.5, 0.8, 1.0, 0.5), 3.0, true)


## Called by World through the group after loading the level.
func setup(boid_world: BoidWorld) -> void:
	boid_world.spawn(global_position, boid_count, radius, boid_type)

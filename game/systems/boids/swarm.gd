class_name Swarm
extends RefCounted
## A group of related boids. Alignment and cohesion only apply
## within a swarm, whereas separation applies between all boids.
## Splitting/merging simply means: boids switch swarms.

var id: int = 0
var color: Color = Color.WHITE
var boids: Array[Boid] = []
## Index in BoidWorld.swarms (reassigned per frame for fast array access).
var slot: int = 0
## How long the swarm has been split into multiple parts (for automatic splitting).
var frag_time: float = 0.0


func add(boid: Boid) -> void:
	if boid.swarm != null and boid.swarm != self:
		boid.swarm.boids.erase(boid)
	boid.swarm = self
	boid.apply_swarm_color(color)
	boids.append(boid)


func size() -> int:
	return boids.size()


func is_empty() -> bool:
	return boids.is_empty()


func centroid() -> Vector2:
	if boids.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for b in boids:
		sum += b.position
	return sum / boids.size()


func average_velocity() -> Vector2:
	if boids.is_empty():
		return Vector2.ZERO
	var sum := Vector2.ZERO
	for b in boids:
		sum += b.velocity
	return sum / boids.size()


## Greatest distance of any boid from the centroid.
func radius() -> float:
	var c := centroid()
	var r2 := 0.0
	for b in boids:
		r2 = maxf(r2, b.position.distance_squared_to(c))
	return sqrt(r2)

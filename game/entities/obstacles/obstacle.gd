@tool
class_name Obstacle
extends BoidZone
## Base class for obstacles. Boids steer away smoothly (force within `margin`)
## and can additionally never enter inside (hard correction as a safety net).
##
## A new shape = only override these three functions:
##   surface_distance(p)  distance to the surface (negative = inside)
##   surface_normal(p)    direction away from the surface
##   bounding_radius()    radius of a circle around the position enclosing the shape
## (Please keep the node's scale at (1, 1) – set size via the exports.)

## Boids start steering away at this distance from the surface.
@export var margin: float = 110.0
@export var strength: float = 2200.0
@export var fill_color: Color = Color(0.17, 0.2, 0.3)
@export var edge_color: Color = Color(0.45, 0.55, 0.8)


func _init() -> void:
	solid = true


func surface_distance(_world_point: Vector2) -> float:
	return INF


func surface_normal(_world_point: Vector2) -> Vector2:
	return Vector2.UP


func bounding_radius() -> float:
	return 0.0


func get_reach() -> float:
	return bounding_radius() + margin


func get_force_on(boid: Boid) -> Vector2:
	var p := boid.position
	var d := surface_distance(p)
	if d >= margin:
		return Vector2.ZERO
	var n := surface_normal(p)
	var t := 1.0 - clampf(d / margin, 0.0, 1.0)
	t *= t  # smooth ramp-up, full strength at the edge of the shape
	# Also push along the surface so boids flow around instead of bouncing off.
	var along := boid.velocity - n * boid.velocity.dot(n)
	var slide := along.normalized() if along.length_squared() > 1.0 else n.orthogonal()
	return (n + slide * 0.6) * strength * t


## Steps straight down by the distance to the surface (sphere tracing), so open water takes
## only a few steps. A start inside the shape counts as lying on it.
## TODO(tilemap): Temporary, remove with the TileMap; see BoidWorld._floor_below().
func floor_below(from: Vector2, max_y: float) -> float:
	var p := from
	while p.y < max_y:
		var d := surface_distance(p)
		if d <= 0.0:
			return p.y + d
		p.y += maxf(d, 2.0)  # at least 2 px, so sinking along a wall stays cheap
	return max_y


func constrain(boid: Boid) -> void:
	var p := boid.position
	var d := surface_distance(p)
	if d >= 0.0:
		return
	var n := surface_normal(p)
	boid.position = p + n * (-d + 1.0)
	var into := boid.velocity.dot(n)
	if into < 0.0:
		boid.velocity -= n * into

func push_out(point: Vector2, radius: float) -> Vector2:
	var d := surface_distance(point)
	if d >= radius:
		return point
	return point + surface_normal(point) * (radius - d)

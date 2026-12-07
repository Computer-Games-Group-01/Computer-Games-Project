@tool
class_name BoidZone
extends Node2D
## Base class for everything that affects boids: fields, obstacles, enemies, goals.
##
## The zone registers with the BoidWorld in setup(). The BoidWorld then calls
## get_force_on() every frame for boids within reach, and constrain() as well
## for solid zones. Subclasses override get_force_on() and get_reach().

## Switches the zone on and off, e.g. from switches in puzzles.
var enabled: bool = true
## true = the BoidWorld calls constrain() after every move (hard collision).
var solid: bool = false
## The simulation, set by setup(). null = not registered yet.
var boids: BoidWorld = null


func _ready() -> void:
	add_to_group(BoidWorld.USERS_GROUP)


## Called by World after loading the level, and by the PlayerController for placed fields.
func setup(boid_world: BoidWorld) -> void:
	boids = boid_world
	boid_world.add_zone(self)


func _exit_tree() -> void:
	if boids != null:
		boids.remove_zone(self)
		boids = null


## Acceleration (px/s²) that this BoidZone applies to the boid.
func get_force_on(_boid: Boid) -> Vector2:
	return Vector2.ZERO


## Only for solid BoidZones: adjust boid position/velocity after movement
## (e.g. push out of an obstacle).
func constrain(_boid: Boid) -> void:
	pass

## Only for solid BoidZones: [param point] moved out of this zone, for things with a body of
## [param radius] that are not boids, e.g. enemies. Default: unchanged (passable, like nets).
func push_out(point: Vector2, _radius: float) -> Vector2:
	return point


## Maximum distance at which this BoidZone takes effect (fast pre-check).
func get_reach() -> float:
	return 0.0


## Height (y) of this zone's surface straight below [param from], or [param max_y] if there is
## none above it. BoidWorld asks solid zones once per dead boid, to find where it comes to rest.
## TODO(tilemap): Temporary, remove with the TileMap; see BoidWorld._floor_below().
func floor_below(_from: Vector2, max_y: float) -> float:
	return max_y


## World units per screen pixel (for zoom-independent line widths).
func screen_px() -> float:
	return 1.0 / maxf(get_canvas_transform().get_scale().x, 0.001)

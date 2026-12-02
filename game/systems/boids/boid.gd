class_name Boid
extends RefCounted
## Read and write access to one boid of the BoidWorld, for zones in get_force_on() and
## constrain(). BoidWorld reuses one Boid for every boid and fills it before each call, then
## takes back position and velocity. Keep no reference to it and do not store its index.

## Row of the boid in the BoidWorld; valid during the current call only.
var index: int = -1
## Number of the boid. It stays the same as long as the boid lives.
var id: int = 0
var type: BoidType
var position: Vector2 = Vector2.ZERO
var velocity: Vector2 = Vector2.ZERO
## Top speed right now, effects included.
var max_speed: float = 0.0
var group: int = 0
## Courage, 0 to type.courage_max. Read only: BoidWorld does not take it back.
var courage: float = 0.0


## true if the boid's type carries [param tag], e.g. &"electric".
func has_tag(tag: StringName) -> bool:
	return type != null and type.tags.has(tag)

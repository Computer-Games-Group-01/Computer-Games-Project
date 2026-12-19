@tool
class_name PipeSpawn
extends SpawnZone
## A spawn point at the end of a pipe: its fish wait inside the pipe and are spat out one after
## the other. Because it is a [SpawnZone], fish carried over from the previous level come out
## here if it is the level's first one (see [method LevelRoot.first_spawn]).
##
## The node's origin is the centre of the mouth, the pipe runs towards -x and the fish come out
## towards +x; turn or mirror the node for other directions. The pipe is solid and nothing gets
## in (child [PipeOutlet]). [member SpawnZone.radius] is how far apart the fish wait inside.

## Keeps a waiting fish still, unseen and out of the flocking until it is let go.
const HOLD_EFFECT: BoidEffect = preload("res://systems/boids/effects/in_pipe.tres")
## How deep inside the pipe the fish wait.
const HOLD_DEPTH := 50.0

@export_group("Pipe")
## Length of the pipe behind the mouth piece. Make it reach the edge of the level, so that the
## pipe leads into it.
@export_range(0.0, 6000.0, 10.0, "or_greater", "suffix:px") var length: float = 600.0:
	set(v):
		length = v
		_apply_length()

@export_group("Eject")
## Time after the level start before the first fish comes out.
@export_range(0.0, 10.0, 0.1, "suffix:s") var start_delay: float = 0.8
## How many fish come out per second.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:/s") var boids_per_second: float = 40.0
## Speed of the water at the mouth. It comes on top of the fish's own swimming.
@export_range(0.0, 3000.0, 10.0, "or_greater", "suffix:px/s") var eject_speed: float = 650.0
## How far in front of the mouth the water still pushes.
@export_range(10.0, 2000.0, 10.0, "or_greater", "suffix:px") var jet_reach: float = 350.0
## Opening angle of the fan the fish come out in.
@export_range(0.0, 90.0, 1.0, "suffix:°") var spread: float = 35.0
## The water keeps flowing this long after the last fish.
@export_range(0.0, 10.0, 0.1, "suffix:s") var linger: float = 1.0

var _boids: BoidWorld
## Ids of the fish of this pipe; those from index _next on are still inside.
var _held := PackedInt32Array()
var _next: int = 0
var _delay_left: float = 0.0
var _linger_left: float = 0.0
## Fish that are due; fractions add up over the frames.
var _due: float = 0.0

@onready var _body: Sprite2D = $Body
@onready var _jet: AnimatedSprite2D = $Jet


func _ready() -> void:
	_apply_length()
	_jet.visible = Engine.is_editor_hint()


## Called by World after loading the level: creates the fish inside the pipe.
func setup(boid_world: BoidWorld) -> void:
	_boids = boid_world
	_held.clear()
	_next = 0
	_due = 0.0
	_delay_left = start_delay
	_linger_left = 0.0
	var count := boid_count if carried_count < 0 else carried_count
	if count <= 0:
		return
	# All at once, so the round counts them from the start; new boids are appended at the end.
	var first := boid_world.boid_count()
	boid_world.spawn(to_global(Vector2(-HOLD_DEPTH, 0.0)), count, radius, boid_type)
	for i in range(first, first + count):
		_held.append(boid_world.id_of(i))
		boid_world.apply_effect(i, HOLD_EFFECT)


## Fish still inside the pipe.
func waiting_count() -> int:
	return _held.size() - _next


## Whether water comes out of the pipe right now.
func is_flowing() -> bool:
	return waiting_count() > 0 or _linger_left > 0.0


func _process(delta: float) -> void:
	if _boids == null:
		return
	_jet.visible = is_flowing()
	if waiting_count() == 0:
		_linger_left = maxf(_linger_left - delta, 0.0)
		return
	if _delay_left > 0.0:
		_delay_left -= delta
		return
	_due += boids_per_second * delta
	while _due >= 1.0 and waiting_count() > 0:
		var index := _boids.index_of(_held[_next])
		_next += 1
		if index != -1:
			_boids.remove_effect(index, HOLD_EFFECT.id)
			_due -= 1.0
	if waiting_count() == 0:
		_linger_left = linger


func _apply_length() -> void:
	if is_node_ready():
		_body.region_rect = Rect2(0.0, 0.0, length / PipeShape.ART_SCALE, _body.texture.get_height())


## Only in the editor: the fan the fish come out in.
func _draw() -> void:
	if not Engine.is_editor_hint():
		return
	var half := deg_to_rad(spread) * 0.5
	var color := Color(0.5, 0.8, 1.0, 0.8)
	for angle: float in [-half, half]:
		draw_line(Vector2.ZERO, Vector2.RIGHT.rotated(angle) * jet_reach, color, 3.0)
	draw_arc(Vector2.ZERO, jet_reach, -half, half, 24, color, 3.0, true)

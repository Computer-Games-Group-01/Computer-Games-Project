class_name TutorialRunner
extends Node
## Plays a [TutorialSequence] in a level. Put tutorial_runner.tscn into the level as a child of
## the level root and give it the sequence. It starts when the level begins (after a level
## transition, when the world runs again) and plays the steps one after the other.
## Other levels simply do not have the node.
##
## The runner brings its own [DialogBox], so a level needs nothing else for the texts.

## The steps.
@export var sequence: TutorialSequence

## The text box. Steps show their texts with it.
@onready var dialog: DialogBox = $DialogBox

## The level this runner is in. Paths of steps start here.
var level: LevelRoot
## The simulation, set when the level begins.
var boid_world: BoidWorld
## Seconds the current step has been running.
var step_time: float = 0.0
## Memory for the steps while they run, one entry per step (the step itself is the key).
var data: Dictionary = {}

var _index: int = -1
var _uses: Dictionary[StringName, int] = {}


func _ready() -> void:
	level = get_parent() as LevelRoot
	set_process(false)
	if Engine.is_editor_hint():
		return
	add_to_group(BoidWorld.USERS_GROUP)  # gets setup() when the level begins, like the zones
	Events.item_used.connect(_on_item_used)


## Called by World after loading the level. The first step begins as soon as the world runs.
func setup(boid_world_in: BoidWorld) -> void:
	boid_world = boid_world_in
	_index = -1
	_uses.clear()
	data.clear()
	set_process(sequence != null and not sequence.steps.is_empty())


## The node at [param path], counted from the level. An empty path is the level itself.
func get_level_node(path: NodePath) -> Node:
	if level == null:
		return null
	if path.is_empty():
		return level
	var node := level.get_node_or_null(path)
	if node == null:
		push_warning("Tutorial: there is no node '%s' in the level." % path)
	return node


## How often the player used the field or item [param id] since the level began.
func uses_of(id: StringName) -> int:
	return _uses.get(id, 0)


## The middle of all living boids; the level centre if there are none.
func swarm_center() -> Vector2:
	var centre := level.get_bounds().get_center() if level != null else Vector2.ZERO
	if boid_world == null:
		return centre
	var alive := boid_world.query_circle(centre, 1.0e6)
	if alive.is_empty():
		return centre
	var sum := Vector2.ZERO
	for i in alive:
		sum += boid_world.position_of(i)
	return sum / alive.size()


func _process(delta: float) -> void:
	var steps := sequence.steps
	step_time += delta
	while _index < steps.size():
		if _index >= 0:
			if not steps[_index].is_done(self):
				return
			steps[_index].finish(self)
		_index += 1
		step_time = 0.0
		if _index < steps.size():
			steps[_index].start(self)
	set_process(false)


func _on_item_used(item_id: StringName) -> void:
	_uses[item_id] = uses_of(item_id) + 1

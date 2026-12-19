@tool
class_name InputLock
extends Node
## Switches keys and mouse buttons of the game off for as long as the level is loaded, e.g. to
## introduce them one level at a time. Put it into a level as a child (named InputLock) and tick
## what should NOT work in [member locked]. A level without this node locks nothing.
##
## It works through the Input Map: the events of a locked action are taken out while it is
## locked and put back when it is unlocked or when the level is removed. So it holds for every
## script that reads the action, for presses as well as for polling (camera, Q/E), and no other
## script has to know about it. A tutorial can unlock something later with a [SetLockedStep].
##
## Several InputLocks can lock the same action; it works again when the last one lets go.
## Only the keys are locked. The key hints in the HUD still list them.

## What can be locked, for the checkboxes in the Inspector. The numbers are the flags of Lock.
const FLAGS_HINT := "Swarm split (Space):1,Swarm merge (M):2,Switch swarm (Tab):4,Remove field (right mouse):8,Field size (Q/E):16,Switch field (F):32,Ability slots (1, 2 ..):64,Item slots (X, C, V):128,Finish round (Enter):256,Next level (N):512,Restart (R):1024,Open pipe (O):2048,Camera pan (WASD):4096,Camera zoom:8192,Place field (left mouse):16384"

enum Lock {
	SWARM_SPLIT = 1,
	SWARM_MERGE = 2,
	SWARM_NEXT = 4,
	FIELD_REMOVE = 8,
	FIELD_SIZE = 16,
	ABILITY_SWITCH = 32,
	ABILITY_SLOTS = 64,
	ITEM_SLOTS = 128,
	ROUND_FINISH = 256,
	LEVEL_NEXT = 512,
	ROUND_RESTART = 1024,
	PIPE_OPEN = 2048,
	CAMERA_PAN = 4096,
	CAMERA_ZOOM = 8192,
	FIELD_PLACE = 16384,
}

## Locked from the moment the level is loaded.
@export var locked: int = 0

# Per action: how many InputLocks hold it, and the events to give back.
static var _holders: Dictionary[StringName, int] = {}
static var _saved_events: Dictionary[StringName, Array] = {}
static var _saved_deadzone: Dictionary[StringName, float] = {}

## The flags this node holds right now.
var _held: int = 0


func _validate_property(property: Dictionary) -> void:
	if property.name == "locked":
		property.hint = PROPERTY_HINT_FLAGS
		property.hint_string = FLAGS_HINT


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	lock(locked)


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		unlock(_held)


## Locks the actions of [param flags] (values of [enum Lock] added together).
func lock(flags: int) -> void:
	var added := flags & ~_held
	for action in _actions_of(added):
		_acquire(action)
	_held |= added


## Lets the actions of [param flags] work again.
func unlock(flags: int) -> void:
	var removed := flags & _held
	for action in _actions_of(removed):
		_release(action)
	_held &= ~removed


## Whether this node holds the lock of [param flag] (one value of [enum Lock]).
func is_locked(flag: int) -> bool:
	return _held & flag != 0


static func _acquire(action: StringName) -> void:
	if not InputMap.has_action(action):
		return
	_holders[action] = _holders.get(action, 0) + 1
	if _holders[action] == 1:
		_saved_events[action] = InputMap.action_get_events(action)
		_saved_deadzone[action] = InputMap.action_get_deadzone(action)
		InputMap.action_erase_events(action)


static func _release(action: StringName) -> void:
	if not _holders.has(action):
		return
	_holders[action] -= 1
	if _holders[action] > 0:
		return
	_holders.erase(action)
	for event: InputEvent in _saved_events.get(action, []):
		InputMap.action_add_event(action, event)
	_saved_events.erase(action)
	_saved_deadzone.erase(action)


static func _actions_of(flags: int) -> Array[StringName]:
	var actions: Array[StringName] = []
	if flags & Lock.SWARM_SPLIT: actions.append(InputActions.SWARM_SPLIT)
	if flags & Lock.SWARM_MERGE: actions.append(InputActions.SWARM_MERGE)
	if flags & Lock.SWARM_NEXT: actions.append(InputActions.SWARM_NEXT)
	if flags & Lock.FIELD_REMOVE: actions.append(InputActions.FIELD_REMOVE)
	if flags & Lock.FIELD_SIZE:
		actions.append_array([InputActions.FIELD_GROW, InputActions.FIELD_SHRINK])
	if flags & Lock.ABILITY_SWITCH:
		actions.append_array([InputActions.ABILITY_NEXT, InputActions.ABILITY_PREVIOUS])
	if flags & Lock.ABILITY_SLOTS:
		for i in 10:
			actions.append(InputActions.ability_slot(i))
	if flags & Lock.ITEM_SLOTS:
		for i in 10:
			actions.append(InputActions.item_slot(i))
	if flags & Lock.ROUND_FINISH: actions.append(InputActions.ROUND_FINISH)
	if flags & Lock.LEVEL_NEXT: actions.append(InputActions.LEVEL_NEXT)
	if flags & Lock.ROUND_RESTART: actions.append(InputActions.ROUND_RESTART)
	if flags & Lock.PIPE_OPEN: actions.append(InputActions.PIPE_OPEN)
	if flags & Lock.CAMERA_PAN:
		actions.append_array([InputActions.CAMERA_PAN_UP, InputActions.CAMERA_PAN_DOWN,
				InputActions.CAMERA_PAN_LEFT, InputActions.CAMERA_PAN_RIGHT])
	if flags & Lock.CAMERA_ZOOM:
		actions.append_array([InputActions.CAMERA_ZOOM_IN, InputActions.CAMERA_ZOOM_OUT])
	if flags & Lock.FIELD_PLACE: actions.append(InputActions.FIELD_PLACE)
	return actions

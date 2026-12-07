class_name ItemEffects
extends Node
## Gives boids the effect of a [BoidEffectItem] while the item runs.
##
## When such an item is used, its [member BoidEffectItem.effect] goes onto every boid of the
## swarm selected with Tab at that moment; boids that join the swarm later do not get it.
## When the item's [member ItemType.duration] is over, the effect comes off all boids again.
## So the item's Duration is the only time that counts; the effect itself has Duration 0.
##
## Limit: if two slots hold the same item (more than [member ItemType.max_stack] collected)
## and both run, the first one to end removes the effect from both swarms.

var _boids: BoidWorld


func _ready() -> void:
	add_to_group(BoidWorld.USERS_GROUP)
	Events.item_activated.connect(_on_item_activated)
	Events.item_expired.connect(_on_item_expired)


## Called by World after a level is loaded (group [constant BoidWorld.USERS_GROUP]).
func setup(boid_world: BoidWorld) -> void:
	_boids = boid_world


func _on_item_activated(_slot: int, type: ItemType, _lifetime: Lifetime) -> void:
	var item := type as BoidEffectItem
	if item == null or _boids == null or not _is_valid(item):
		return
	var group := _boids.selected_group
	if group == 0:
		Events.message_posted.emit("No swarm selected")
		return
	_boids.apply_effect_to_group(group, item.effect)


func _on_item_expired(_slot: int, type: ItemType) -> void:
	var item := type as BoidEffectItem
	if item == null or item.effect == null or _boids == null:
		return
	_boids.remove_effect_from_all(item.effect.id)


## Only the item's Duration may count (see [member BoidEffectItem.effect]).
func _is_valid(item: BoidEffectItem) -> bool:
	if item.effect == null:
		push_warning("%s has no effect." % item.resource_path)
		return false
	if item.duration <= 0.0 or item.effect.duration > 0.0:
		push_warning("%s: give the item a Duration above 0 and its effect Duration 0."
				% item.resource_path)
		return false
	return true

class_name BoidEffectItem
extends ItemType
## An item that puts a [BoidEffect] on the swarm selected with Tab while the item runs.
##
## [ItemEffects] applies the effect when the item is used and removes it when
## [member ItemType.duration] is over. A new item of this kind needs only a new .tres file.

## Goes onto every boid of the selected swarm while the item runs.
## Only the item's Duration counts: give this effect Duration 0 ("until removed").
## Otherwise ItemEffects ignores the item and prints a warning.
@export var effect: BoidEffect

class_name WaitItemsUsedStep
extends TutorialStep
## Waits until the player has used each of the given fields or items at least once since
## this step began. The ids are those of the [FieldType] and [ItemType] resources
## (e.g. "gravity", "black_hole").

## Every id in this list has to be used once.
@export var item_ids: Array[StringName] = []


func start(runner: TutorialRunner) -> void:
	var before := {}
	for id in item_ids:
		before[id] = runner.uses_of(id)
	runner.data[self] = before


func is_done(runner: TutorialRunner) -> bool:
	var before: Dictionary = runner.data.get(self, {})
	for id in item_ids:
		if runner.uses_of(id) <= before.get(id, 0):
			return false
	return true

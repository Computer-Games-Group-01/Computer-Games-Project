class_name WaitItemsUsedStep
extends WaitStep
## Waits until the player has used each of the given fields or items at least once. The ids are
## those of the [FieldType] and [ItemType] resources (e.g. "gravity", "black_hole").
## By default everything since the level began counts, so a field the player placed while a text
## was still showing is not asked for again.

## Every id in this list has to be used once.
@export var item_ids: Array[StringName] = []
## On = only uses after this step began count.
@export var only_after_start: bool = false


func start(runner: TutorialRunner) -> void:
	super(runner)
	var before := {}
	if only_after_start:
		for id in item_ids:
			before[id] = runner.uses_of(id)
	runner.data[self] = before


func is_done(runner: TutorialRunner) -> bool:
	var before: Dictionary = runner.data.get(self, {})
	for id in item_ids:
		if runner.uses_of(id) <= before.get(id, 0):
			return false
	return true

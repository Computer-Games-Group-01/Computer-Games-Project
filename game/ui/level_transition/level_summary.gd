class_name LevelSummary
extends RefCounted
## Collects the figures of a finished level for the [LevelTransition]. To show another figure,
## add one line to [method lines]: everything it needs is in the [RoundResult].


## The figures of the round in [param result]. [param rescued] is the number of boids rescued
## so far (it keeps counting after the round ended, see [method RoundRules.rescued_count]);
## [param field_types] are the field types the player could place.
static func lines(result: RoundResult, rescued: int, field_types: Array[FieldType]) -> Array[StatLine]:
	var fields := 0
	for type in field_types:
		fields += result.uses_of(type.id)
	var seconds := roundi(result.duration)
	return [
		StatLine.make("Rescued", "%d / %d" % [rescued, result.total]),
		StatLine.make("Time", "%d:%02d" % [seconds / 60, seconds % 60]),
		StatLine.make("Fields placed", str(fields)),
	]

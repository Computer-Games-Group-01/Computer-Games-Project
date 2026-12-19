class_name DialogStep
extends TutorialStep
## Shows lines of text one after the other, then the next step begins.

## The lines. Several short ones are easier to read than one long one.
@export var lines: Array[DialogLine] = []


func start(runner: TutorialRunner) -> void:
	runner.dialog.show_lines(lines)


func is_done(runner: TutorialRunner) -> bool:
	return not runner.dialog.is_showing()

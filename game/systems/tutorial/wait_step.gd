class_name WaitStep
extends TutorialStep
## Base of the steps that wait for something the player does. While such a step waits, its
## [member hint] stays on the screen, so the player always knows what is expected.

## Text that stays at the bottom of the screen while this step waits. Empty = none.
@export_multiline var hint: String = ""


func start(runner: TutorialRunner) -> void:
	if not hint.is_empty():
		runner.dialog.show_hint(hint)


func finish(runner: TutorialRunner) -> void:
	if not hint.is_empty():
		runner.dialog.clear_hint()

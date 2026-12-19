class_name WaitSecondsStep
extends TutorialStep
## Does nothing for a while, e.g. so that the player can look around before the first text.

## How long this step lasts.
@export_range(0.0, 60.0, 0.1, "suffix:s") var seconds: float = 1.0


func is_done(runner: TutorialRunner) -> bool:
	return runner.step_time >= seconds

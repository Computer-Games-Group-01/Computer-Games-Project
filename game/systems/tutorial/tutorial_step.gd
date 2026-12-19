class_name TutorialStep
extends Resource
## One step of a [TutorialSequence]: show text, wait for something the player does, switch
## something on or off. The [TutorialRunner] plays the steps one after the other. A new kind of
## step is a new script that extends this one and overrides the three methods.
##
## A step keeps nothing in its own variables (the same resource is used again after a restart).
## What it needs to remember during the run goes into [member TutorialRunner.data].


## Called once when the step begins.
func start(_runner: TutorialRunner) -> void:
	pass


## Called every frame while the step runs. true = the step is over, the next one begins.
func is_done(_runner: TutorialRunner) -> bool:
	return true


## Called when the step is over, or when the level ends before it was.
func finish(_runner: TutorialRunner) -> void:
	pass

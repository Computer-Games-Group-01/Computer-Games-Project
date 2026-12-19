class_name TutorialSequence
extends Resource
## The steps of a tutorial in order. Save it as a .tres next to the level and give it to the
## [TutorialRunner] of the level. Click a step to edit it: texts, targets and times are all
## settings in the Inspector.

## Played from top to bottom.
@export var steps: Array[TutorialStep] = []

class_name DialogLine
extends Resource
## One line of a dialog: the text and, later, a recording of it.

## The text. One or two short sentences fit well.
@export_multiline var text: String = ""
## The spoken line. If it is set, the line stays at least until the recording has ended.
@export var voice: AudioStream
## The line stays at least this long. 0 = reading time from the length of the text.
@export_range(0.0, 30.0, 0.1, "suffix:s") var min_time: float = 0.0

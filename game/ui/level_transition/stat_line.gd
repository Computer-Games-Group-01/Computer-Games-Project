class_name StatLine
extends RefCounted
## One line of the figures the [LevelTransition] shows, e.g. "Time" and "1:23".

var label: String = ""
var value: String = ""


static func make(line_label: String, line_value: String) -> StatLine:
	var line := StatLine.new()
	line.label = line_label
	line.value = line_value
	return line

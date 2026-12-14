class_name PipeShape
extends RefCounted
## Geometry of the pipe art in world px (art pixels * 5), shared by the goal pipe ([PipeZone])
## and the outlet pipe ([PipeSpawn]). Coordinates are relative to the centre of the mouth,
## x = depth into the pipe, y = across it.

const ART_SCALE := 5.0
const COLLAR_END := 70.0   ## where the mouth piece ends and the repeated segments begin
const BORE_HALF := 105.0   ## half height of the opening
const BODY_HALF := 128.0   ## half height of the solid pipe


## [param point] moved to the nearest side of a solid pipe with [param length] behind the mouth
## piece, for a body of [param body_radius]. Unchanged if it is not inside.
static func keep_out(point: Vector2, length: float, body_radius: float) -> Vector2:
	var left := -body_radius
	var right := COLLAR_END + length + body_radius
	var half := BODY_HALF + body_radius
	if point.x <= left or point.x >= right or absf(point.y) >= half:
		return point
	var to_left := point.x - left
	var to_right := right - point.x
	var to_side := half - absf(point.y)
	if to_side <= to_left and to_side <= to_right:
		return Vector2(point.x, half if point.y >= 0.0 else -half)
	return Vector2(left if to_left <= to_right else right, point.y)


## Distance from the mouth to the farthest corner of the pipe.
static func reach(length: float) -> float:
	return Vector2(COLLAR_END + length, BODY_HALF).length()

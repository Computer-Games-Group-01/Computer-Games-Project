class_name BoidType
extends Resource
## What a boid is: look, movement and rules shared by every boid of this kind, e.g. fish.tres.
## A new kind of boid is a new .tres file, no new script.
##
## Sprite sheet: the picture faces right. Columns (hframes) are facing directions, clockwise
## from east (DIRECTIONAL only). Rows (vframes) are animation frames, played when
## animation_fps > 0.

enum FacingMode {
	ROTATE,       ## turns smoothly in the swimming direction
	FLIP,         ## no rotation, only mirrored left/right (side view)
	DIRECTIONAL,  ## shows the column of the sprite sheet that matches the swimming direction
}

## Unique id, e.g. for statistics. Do not change it once levels rely on it.
@export var id: StringName = &"fish"

@export_group("Look")
## Sprite sheet of this kind of boid.
@export var texture: Texture2D
## Columns of the sprite sheet (facing directions, DIRECTIONAL only).
@export_range(1, 16) var hframes: int = 1
## Rows of the sprite sheet (animation frames).
@export_range(1, 16) var vframes: int = 1
@export var facing_mode: FacingMode = FacingMode.ROTATE
## Animation frames per second (needs vframes > 1). 0 = no animation.
@export_range(0.0, 30.0, 0.5, "suffix:fps") var animation_fps: float = 0.0
## Drawing scale of one sprite-sheet frame.
@export_range(0.1, 10.0, 0.05, "suffix:×") var size: float = 1.0
## How strongly the group colour tints the picture. 1 = fully, 0 = original colours.
@export_range(0.0, 1.0, 0.05) var group_tint: float = 1.0

@export_group("Movement")
## Multiplies FlockSettings.min_speed and max_speed.
@export_range(0.1, 5.0, 0.05, "suffix:×") var speed_scale: float = 1.0
## Random spread of the top speed, rolled once per boid at spawn: 0.1 = ±10 %.
@export_range(0.0, 0.5, 0.01) var speed_jitter: float = 0.1

@export_group("Flocking")
## Multiplies FlockSettings.separation_weight for this kind.
@export_range(0.0, 5.0, 0.05, "suffix:×") var separation_scale: float = 1.0
## Multiplies FlockSettings.alignment_weight for this kind.
@export_range(0.0, 5.0, 0.05, "suffix:×") var alignment_scale: float = 1.0
## Multiplies FlockSettings.cohesion_weight for this kind.
@export_range(0.0, 5.0, 0.05, "suffix:×") var cohesion_scale: float = 1.0
## How strongly fields and zones move this kind, e.g. lower for a heavy fish.
@export_range(0.0, 2.0, 0.05, "suffix:×") var field_scale: float = 1.0

@export_group("Rules")
## Free labels other systems check with Boid.has_tag(), e.g. &"electric" for a power barrier.
@export var tags: Array[StringName] = []

@export_group("Courage")
## Highest courage a boid of this kind can reach.
@export_range(1.0, 1000.0, 1.0, "or_greater") var courage_max: float = 100.0
## Courage gained per second while the boid has at least courage_min_neighbours neighbours.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:/s") var courage_gain: float = 10.0
## Courage lost per second while it has fewer.
@export_range(0.0, 100.0, 0.5, "or_greater", "suffix:/s") var courage_loss: float = 5.0
## Neighbours within FlockSettings.perception_radius the boid needs to gain courage.
@export_range(0, 20) var courage_min_neighbours: int = 3

@export_group("Dead")
## Picture of a dead boid, one frame. Empty = frame 0 of texture, drawn upside down.
@export var dead_texture: Texture2D
## Colour a dead boid is drawn with.
@export var dead_tint: Color = Color(0.55, 0.55, 0.6)
## How fast a dead boid sinks to the floor.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:px/s") var sink_speed: float = 60.0

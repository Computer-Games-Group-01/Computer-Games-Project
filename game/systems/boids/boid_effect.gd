class_name BoidEffect
extends Resource
## A temporary change on a boid, e.g. ghost.tres, oil.tres or the trap of a net.
## A boid can carry several effects at once. BoidWorld combines them into a few numbers per
## boid whenever an effect starts or ends, so the simulation never reads the effects
## themselves and a new effect needs no new code.

enum Reapply {
	REFRESH,  ## starts the duration again
	EXTEND,   ## adds the duration to the time left
	IGNORE,   ## keeps the running effect as it is
}

enum Steer {
	NONE,             ## no steering of its own
	KEEP_HEADING,     ## pushes on in the current swimming direction
	ALONG_DIRECTION,  ## pushes along the direction passed to apply_effect()
	TO_POINT,         ## pushes towards the point passed to apply_effect()
}

## Who can no longer notice a boid. Same bits as [member hidden_from].
enum Perceiver {
	ENEMIES = 1,
	HAZARDS = 2,
	BOIDS = 4,
}

## Unique id. Applying an effect with the same id again follows [member reapply].
@export var id: StringName = &""
## Seconds. 0 = until removed, e.g. while caught in a net or while a [BoidEffectItem] runs
## (then only the item's Duration counts).
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var duration: float = 5.0
@export var reapply: Reapply = Reapply.REFRESH
## Only the speed_scale of the effects with the highest priority counts.
## Effects with equal priority multiply.
@export var priority: int = 0

@export_group("Movement")
## Multiplies the boid's minimum and maximum speed.
@export_range(0.0, 5.0, 0.05, "suffix:×") var speed_scale: float = 1.0
## Multiplies the accelerations from flocking, fields and the world border, so a faster boid
## still turns as tightly. speed_scale² keeps the paths the same, only faster.
## Same priority rule as [member speed_scale]. [member steer_strength] is not scaled.
@export_range(0.0, 25.0, 0.05, "or_greater", "suffix:×") var accel_scale: float = 1.0
## Share of the flocking rules that stays active. 0 = ignores its neighbours.
@export_range(0.0, 1.0, 0.05) var flocking: float = 1.0
## Share of fields and zones that stays active. 0 = fields do not move the boid.
@export_range(0.0, 1.0, 0.05) var fields: float = 1.0
## Slows the boid down softly, per second, and lifts its minimum speed. 0 = off.
@export_range(0.0, 20.0, 0.1, "or_greater", "suffix:1/s") var drag: float = 0.0
@export var steer: Steer = Steer.NONE
@export_range(0.0, 5000.0, 10.0, "or_greater", "suffix:px/s²") var steer_strength: float = 0.0
## false = the boid stops at once and stays where it is.
@export var can_move: bool = true

@export_group("Perception")
## Who no longer notices this boid.
## Enemies: do not see, chase or eat it. Hazards: nets do not catch it and let it go if
## caught. Boids: other boids ignore it when flocking.
@export_flags("Enemies", "Hazards", "Boids") var hidden_from: int = 0
## Enemies prefer this boid over all others.
@export var lure: bool = false

@export_group("Look")
@export_range(0.0, 1.0, 0.05) var alpha: float = 1.0
@export var tint: Color = Color.WHITE

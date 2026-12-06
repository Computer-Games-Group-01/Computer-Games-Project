class_name EnemyEffectTrigger
extends Resource
## One zone of an [Enemy] that acts on boids: applies a BoidEffect, kills, or both.
## Add several to Enemy.effect_triggers, e.g. a slowing aura plus a deadly tail.
## The zone can sit anywhere on the body (offset), so no script is needed for body parts.
## Only boids the enemy can notice are affected (ghosts are skipped).
## Runtime state (timers, who is inside) lives in the Enemy, so one resource can be shared.

enum Kind {
	AURA,      ## Applied to every boid inside the radius, every interval.
	ON_ENTER,  ## Applied once when a boid enters the radius (impact / touch).
}

## Where the effect's steering points, for effects with Steer != NONE.
enum SteerTarget {
	NONE,             ## no direction passed
	AWAY_FROM_ENEMY,  ## direction (for ALONG_DIRECTION): from the enemy towards the boid
	TOWARD_ENEMY,     ## direction (for ALONG_DIRECTION): from the boid towards the enemy
	POINT_AT_ENEMY,   ## the enemy's position (for TO_POINT)
}

## Applied to boids in the zone. Empty = no effect (use with Kills).
@export var effect: BoidEffect
## Boids in the zone die.
@export var kills: bool = false
@export var kind: Kind = Kind.AURA
## Centre of the zone relative to the enemy, for a fish facing right. Mirrors with the visual.
@export var offset: Vector2 = Vector2.ZERO
@export_range(0.0, 2000.0, 1.0, "or_greater", "suffix:px") var radius: float = 120.0
## Seconds between checks. For an AURA with REFRESH, give the effect a duration of at least
## twice this, so it does not flicker.
@export_range(0.02, 10.0, 0.01, "or_greater", "suffix:s") var interval: float = 0.2
## Chance per boid and check.
@export_range(0.0, 1.0, 0.05) var chance: float = 1.0
@export var steer_target: SteerTarget = SteerTarget.NONE
## Only active while the enemy is chasing (e.g. a lure that only works when hunting).
@export var only_when_chasing: bool = false
## Colour of the radius in the debug overlay and the editor.
@export var debug_color: Color = Color(0.4, 0.8, 1.0)

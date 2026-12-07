class_name FlockSettings
extends Resource
## All swarm behavior tuning parameters in one place.
## Can be saved as a .tres file—so you can later create presets like
## "fast_boids.tres" or "slow_boids.tres" and swap them per swarm or level.

@export_group("Movement")
@export var min_speed: float = 80.0
@export var max_speed: float = 210.0
## Max acceleration from the three core swarm rules (px/s²).
@export var max_force: float = 600.0
## Max acceleration from fields, etc. (can be higher so fields "win").
@export var max_external_force: float = 2200.0
## How fast the VISUAL representation turns toward the flight direction (higher = more direct, 0 = instant).
@export var turn_smoothing: float = 14.0

@export_group("Perception")
@export var perception_radius: float = 110.0
@export var separation_radius: float = 34.0

@export_group("Weights")
## Repulsion from boids that are too close (grows smoothly with proximity).
@export var separation_weight: float = 0.8
## Aligning flight direction/speed with swarm neighbors.
@export var alignment_weight: float = 1.0
## Pull toward the center of mass of swarm neighbors (like a spring: 0 at the center).
@export var cohesion_weight: float = 0.35
## How strongly alignment responds (1/s).
@export var steer_gain: float = 3.0

@export_group("World Boundaries")
@export var boundary_margin: float = 300.0
@export var boundary_force: float = 700.0

@export_group("Performance")
## Distribute swarm rules across multiple CPU cores (WorkerThreadPool).
@export var use_threads: bool = true
## 1 = every boid calculates the rules every frame.
## 2 or 3 = only every 2nd/3rd boid per frame (round-robin) – saves CPU time accordingly.
@export_range(1, 6) var steering_stride: int = 1

@export_group("Splitting")
## Smallest swarm the player can split in two (Space). Smaller swarms stay together.
@export_range(2, 100, 1) var min_split_size: int = 4

@export_group("Groups")
## Boids closer than this belong to the same group. Capped at perception_radius.
@export_range(1.0, 500.0, 1.0, "or_greater", "suffix:px") var group_link_radius: float = 80.0
## Smallest group the player can select with Tab and that keeps its own ring and HUD entry.
## 1 = every boid counts, also a single bait.
@export_range(1, 100, 1, "or_greater") var selectable_min_size: int = 8
## How often the groups are recomputed. Lower = splits and merges show up sooner, costs more.
@export_range(0.05, 2.0, 0.05, "suffix:s") var group_update_interval: float = 0.2

@export_group("Dead Boids")
## Dead boids sink to the floor and lie there until the level ends.
## Off = they disappear at once, as before.
@export var corpses_enabled: bool = true

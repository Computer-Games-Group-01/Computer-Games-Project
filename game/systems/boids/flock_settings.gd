class_name FlockSettings
extends Resource
## All swarm behavior tuning parameters in one place.
## Can be saved as a .tres resource—making it easy to create presets like
## "fast_boids.tres" or "slow_boids.tres" and swap them per swarm or level.

@export_group("Movement")
@export var min_speed: float = 80.0
@export var max_speed: float = 210.0
## Max acceleration from the three core swarm rules (px/s²).
@export var max_force: float = 600.0
## Max acceleration from fields and other external forces (can be higher so fields "win").
@export var max_external_force: float = 2200.0
## How fast the visual representation turns toward the flight direction (higher = snappier, 0 = instant).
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
## Weak bond to the boid's own swarm: boids farther than `swarm_bond_radius`
## from the swarm centroid are pulled back (fields easily override this).
@export var swarm_bond_weight: float = 0.4
@export var swarm_bond_radius: float = 220.0

@export_group("World Boundaries")
@export var boundary_margin: float = 300.0
@export var boundary_force: float = 700.0

@export_group("Performance")
## Distribute swarm rule calculations across multiple CPU cores (WorkerThreadPool).
@export var use_threads: bool = true
## 1 = every boid computes the rules every frame.
## 2 or 3 = only every 2nd/3rd boid per frame (round-robin) – saves CPU time accordingly.
@export_range(1, 6) var steering_stride: int = 1
@export_group("Splitting")
## Smallest swarm the player can split in two (Space). Smaller swarms stay together.
@export_range(2, 100, 1) var min_split_size: int = 4

@export_group("Automatic Splitting")
## If a swarm stays split into multiple larger parts (e.g. due to an obstacle or two fields),
## each part becomes its own swarm.
@export var auto_split: bool = true
## Boids in the same swarm are considered connected if they are closer than this distance
## (clamped to perception_radius).
@export var fragment_link_radius: float = 80.0
## Fragments with fewer boids do not count as their own swarm and join the nearest fragment instead.
@export var fragment_min_size: int = 8
## How long (in seconds) fragments must stay separated before splitting
## (briefly flowing around an obstacle does not count).
@export var fragment_delay: float = 1.2

extends PointLight2D
## Makes the anglerfish lure light pulse slowly.
## The base brightness is the light's own Energy in the inspector.

## Pulse amplitude relative to Energy (0.25 = ±25 %).
@export_range(0.0, 1.0, 0.05) var pulse_amount: float = 0.25
## Duration of one full pulse in seconds.
@export_range(0.1, 10.0, 0.1, "suffix:s") var pulse_period: float = 3.0
## Start each light at a random point of the pulse,
## so several anglerfish don't pulse in sync.
@export var random_phase: bool = true


func _ready() -> void:
	# Endless sine wave between dim and bright, around the Energy set in the inspector.
	var dim := energy * (1.0 - pulse_amount)
	var bright := energy * (1.0 + pulse_amount)
	var tween := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "energy", bright, pulse_period * 0.5).from(dim)
	tween.tween_property(self, "energy", dim, pulse_period * 0.5)
	if random_phase:
		tween.custom_step(randf() * pulse_period)

class_name NetObstacle
extends BoidZone
## Netz: Boids, die einen gezeichneten (nicht transparenten) Pixel des Sprites berühren,
## werden betäubt und bleiben dort stecken. Funktioniert mit jeder Form.

## Ab diesem Alpha-Wert zählt ein Pixel als "Netz".
@export_range(0.0, 1.0, 0.05) var alpha_threshold: float = 0.1
## In Textur-Pixeln. > 0 schließt kleine Löcher (Boids werden leichter gefangen),
## < 0 schrumpft die Fläche (Boids müssen tiefer ins Netz, bevor sie hängen bleiben).
@export var catch_margin_px: int = 0

@onready var _sprite: Sprite2D = $Sprite2D

var _mask: BitMap
var _size := Vector2i.ZERO
var _reach := 0.0


func _ready() -> void:
	super()  # BoidZone: Gruppe "uses_boids"
	var tex := _sprite.texture
	if tex == null:
		return
	var img := tex.get_image()
	_size = img.get_size()
	_mask = BitMap.new()
	_mask.create_from_image_alpha(img, alpha_threshold)
	if catch_margin_px != 0:
		_mask.grow_mask(catch_margin_px, Rect2i(Vector2i.ZERO, _size))
	var s := _sprite.global_transform.get_scale()
	_reach = (Vector2(_size).length() * 0.5 + _sprite.offset.length()) * maxf(s.x, s.y)


func get_reach() -> float:
	return _reach


func get_force_on(boid: Boid) -> Vector2:
	if _mask != null and _is_net_at(boid.global_position):
		boid.stun()
	return Vector2.ZERO


## true, wenn an diesem Weltpunkt ein gezeichneter Pixel des Sprites liegt.
func _is_net_at(world_point: Vector2) -> bool:
	var local := _sprite.to_local(world_point) - _sprite.offset
	if _sprite.centered:
		local += Vector2(_size) * 0.5
	var px := Vector2i(floori(local.x), floori(local.y))
	if px.x < 0 or px.y < 0 or px.x >= _size.x or px.y >= _size.y:
		return false
	return _mask.get_bitv(px)

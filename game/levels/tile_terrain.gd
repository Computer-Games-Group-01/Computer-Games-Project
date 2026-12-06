class_name TileTerrain
extends Node2D
## Terrain of a level, built with TileMapLayers.
## Walls: every painted cell is solid. Background: optional picture behind everything.
## At runtime the Walls layer is baked into an alpha image and handed to the
## PixelMapObstacle, so the boids' collision stays exactly as before.

## Collision image pixels per tile edge. With the 32 px tiles of terrain_tileset.tres, 8 gives
## 4 world px per image pixel. Higher = finer collision, but a slower bake at every level start.
@export_range(1, 32, 1) var pixels_per_tile: int = 8

@onready var walls: TileMapLayer = $Walls
@onready var collision: PixelMapObstacle = $WallCollision


func _ready() -> void:
	# F6: LevelRoot restarts through Main, so skip the first (wasted) bake.
	if get_tree().current_scene == get_parent():
		return
	_bake()


func _bake() -> void:
	var cells := walls.get_used_cells()
	if cells.is_empty():
		# Old-style level (PNG obstacle of its own): this one is not needed.
		remove_child(collision)  # leave uses_boids now, as in World.unload_level()
		collision.queue_free()
		return

	var level := get_parent() as LevelRoot
	var rect := level.world_rect if level != null else Rect2(0, 0, 6400, 3600)

	var tile := Vector2(walls.tile_set.tile_size)
	var px_size := tile.x / pixels_per_tile          # world units per image pixel
	var img_size := Vector2i((rect.size / px_size).ceil())
	var img := Image.create_empty(img_size.x, img_size.y, false, Image.FORMAT_RGBA8)

	var block := Vector2i(pixels_per_tile, roundi(tile.y / px_size))
	for cell in cells:
		var top_left := walls.to_global(walls.map_to_local(cell) - tile * 0.5)
		var px := Vector2i(((top_left - rect.position) / px_size).round())
		img.fill_rect(Rect2i(px, block), Color.WHITE)

	collision.pixel_scale = px_size
	collision.draw_texture = false      # the Walls layer draws itself
	collision.background_texture = null
	# Image centre, not rect centre: the image is rounded up to whole pixels from rect.position.
	collision.global_position = rect.position + Vector2(img_size) * px_size * 0.5
	collision.map_texture = ImageTexture.create_from_image(img)   # triggers the SDF rebuild

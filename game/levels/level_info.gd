class_name LevelInfo
extends Resource
## Data of one level. One .tres per level, in the level's folder.

## Name shown in menus and on the level end screen.
@export var display_name: String = ""
## The level scene, e.g. res://levels/level_01/level_01.tscn
@export_file("*.tscn") var scene_path: String = ""
## Minimum share of boids that must be rescued.
@export_range(0.1, 1.0, 0.05) var required_rescue_ratio: float = 0.5
## Rescued boids needed before the "next level" key works. 0 = it always works.
## Independent of [member required_rescue_ratio], which only decides between win and loss.
@export_range(0, 500, 1, "or_greater") var min_rescued_to_advance: int = 0
## Rules for fields placed in this level. Empty = [member PlayerController.default_rules].
@export var field_rules: FieldRules
## Items in the item bar at the start of the level, with their amount, in this order.
## What does not fit ([member ItemInventory.capacity], [member ItemType.max_stack]) is
## left out with a warning.
@export var start_items: Dictionary[ItemType, int] = {}

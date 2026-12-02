class_name BoidGrid
extends RefCounted
## Spatial hash for neighbour searches over the boid positions.
##
## Built with a counting sort: the boids of one cell lie next to each other in [member items],
## and the cells of one grid row lie next to each other as well, so the 3 × 3 cells around a
## boid are three ranges of [member items]. BoidWorld rebuilds it once per frame; worker
## threads only read it.

## Start of each cell's range in [member items]. One entry more than there are cells:
## the boids of cell c are items[cell_start[c]] to items[cell_start[c + 1] - 1].
var cell_start := PackedInt32Array()
## Boid indices, sorted by cell.
var items := PackedInt32Array()
## Cell of each boid, by boid index.
var boid_cell := PackedInt32Array()
## Number of cell columns. Cell index = row * cols + column.
var cols: int = 1
## Number of cell rows.
var rows: int = 1

var _fill := PackedInt32Array()
var _inv_cell: float = 1.0
var _origin := Vector2.ZERO


## Sorts [param positions] into square cells of [param cell_size] that cover [param bounds].
## Positions outside [param bounds] count to the nearest edge cell.
func rebuild(positions: PackedVector2Array, bounds: Rect2, cell_size: float) -> void:
	var n := positions.size()
	boid_cell.resize(n)
	items.resize(n)
	_inv_cell = 1.0 / cell_size
	_origin = bounds.position
	cols = int(ceil(bounds.size.x / cell_size)) + 1
	rows = int(ceil(bounds.size.y / cell_size)) + 1
	var cells := cols * rows
	if cell_start.size() != cells + 1:
		cell_start.resize(cells + 1)
		_fill.resize(cells)
	cell_start.fill(0)
	for i in n:
		var p := positions[i]
		var cx := clampi(floori((p.x - _origin.x) * _inv_cell), 0, cols - 1)
		var cy := clampi(floori((p.y - _origin.y) * _inv_cell), 0, rows - 1)
		var c := cy * cols + cx
		boid_cell[i] = c
		cell_start[c + 1] += 1
	for c in cells:
		cell_start[c + 1] += cell_start[c]
		_fill[c] = cell_start[c]
	for i in n:
		var c := boid_cell[i]
		items[_fill[c]] = i
		_fill[c] += 1


## Cells that the square around a circle touches. position = first cell (x = column,
## y = row), end = one past the last cell. The boids of row r in that range are
## items[cell_start[r * cols + position.x]] to items[cell_start[r * cols + end.x] - 1].
func cell_bounds(center: Vector2, radius: float) -> Rect2i:
	var x0 := clampi(floori((center.x - radius - _origin.x) * _inv_cell), 0, cols - 1)
	var x1 := clampi(floori((center.x + radius - _origin.x) * _inv_cell), 0, cols - 1)
	var y0 := clampi(floori((center.y - radius - _origin.y) * _inv_cell), 0, rows - 1)
	var y1 := clampi(floori((center.y + radius - _origin.y) * _inv_cell), 0, rows - 1)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

class_name BoidGroups
extends RefCounted
## Finds the groups of boids that belong together and keeps their ids stable.
##
## Two boids are linked when they are closer than the link radius, and a group is every boid
## reachable through such links. After an update a group keeps the id of the earlier group
## most of its boids came from, so selection and colour survive splits and merges: the larger
## part keeps the id, a part that breaks off gets a new one. BoidWorld owns one instance and
## calls update() a few times per second.

## Boids per group id at the last update (or since new_group()).
var sizes: Dictionary[int, int] = {}

var _next_id: int = 1
var _uf := PackedInt32Array()


## Reserves a new group id for [param count] boids that are spawned together.
func new_group(count: int) -> int:
	var id := _next_id
	_next_id += 1
	sizes[id] = count
	return id


## Groups the boids at [param positions]. [param previous] holds each boid's group id so far,
## by boid index; [param grid] must be built from the same positions with a cell size of at
## least [param link_radius]. Returns the new group id per boid index and updates [member sizes].
func update(positions: PackedVector2Array, previous: PackedInt32Array, grid: BoidGrid,
		link_radius: float) -> PackedInt32Array:
	var n := positions.size()
	_uf.resize(n)
	for i in n:
		_uf[i] = i
	var link2 := link_radius * link_radius
	for i in n:
		var p := positions[i]
		var cells := grid.cell_bounds(p, link_radius)
		for cy in range(cells.position.y, cells.end.y):
			var row := cy * grid.cols
			for k in range(grid.cell_start[row + cells.position.x], grid.cell_start[row + cells.end.x]):
				var j := grid.items[k]
				if j > i and positions[j].distance_squared_to(p) <= link2:
					_union(i, j)

	# How many boids of each earlier group ended up in each new part (key: part root, old id).
	var overlap: Dictionary[Vector2i, int] = {}
	for i in n:
		var key := Vector2i(_find(i), previous[i])
		overlap[key] = overlap.get(key, 0) + 1
	# Largest overlaps first: an old id goes to the part that holds most of its boids.
	var claims: Array[Vector3i] = []
	for key: Vector2i in overlap:
		if key.y > 0:
			claims.append(Vector3i(overlap[key], key.x, key.y))
	claims.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.x > b.x)
	var id_of_root: Dictionary[int, int] = {}
	var taken: Dictionary[int, bool] = {}
	for claim: Vector3i in claims:
		if id_of_root.has(claim.y) or taken.has(claim.z):
			continue
		id_of_root[claim.y] = claim.z
		taken[claim.z] = true

	var labels := PackedInt32Array()
	labels.resize(n)
	sizes.clear()
	for i in n:
		var root := _find(i)
		if not id_of_root.has(root):
			id_of_root[root] = _next_id
			_next_id += 1
		var id: int = id_of_root[root]
		labels[i] = id
		sizes[id] = sizes.get(id, 0) + 1
	return labels


func _find(x: int) -> int:
	while _uf[x] != x:
		_uf[x] = _uf[_uf[x]]
		x = _uf[x]
	return x


func _union(a: int, b: int) -> void:
	var ra := _find(a)
	var rb := _find(b)
	if ra != rb:
		_uf[rb] = ra

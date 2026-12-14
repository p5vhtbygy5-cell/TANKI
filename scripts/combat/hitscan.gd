class_name Hitscan
extends RefCounted
## Grid DDA. The first solid tile along the segment wins. No tunnelling.


static func raycast(map: WorldMap, origin: Vector3, direction: Vector3, max_distance: float) -> Dictionary:
	var miss := {"hit": false, "tile": Vector3i.ZERO, "normal": Vector3i.ZERO, "distance": max_distance}
	if direction.length_squared() < 0.000001 or max_distance <= 0.0:
		return miss
	var dir := direction.normalized()
	var scale := WorldMap.TILE_SIZE
	var tile := Vector3i(floori(origin.x / scale), floori(origin.y / scale), floori(origin.z / scale))
	var step := Vector3i(_sign_nonzero(dir.x), _sign_nonzero(dir.y), _sign_nonzero(dir.z))
	var delta := Vector3(
		1e30 if dir.x == 0.0 else absf(scale / dir.x),
		1e30 if dir.y == 0.0 else absf(scale / dir.y),
		1e30 if dir.z == 0.0 else absf(scale / dir.z),
	)
	var side := Vector3.ZERO
	side.x = _side_dist(origin.x, tile.x, scale, dir.x, step.x)
	side.y = _side_dist(origin.y, tile.y, scale, dir.y, step.y)
	side.z = _side_dist(origin.z, tile.z, scale, dir.z, step.z)
	var normal := Vector3i.ZERO
	var travelled := 0.0
	if map.blocks_shot(tile):
		return {"hit": true, "tile": tile, "normal": Vector3i.ZERO, "distance": 0.0}
	for _i in 900:
		if side.x <= side.y and side.x <= side.z:
			travelled = side.x
			if travelled > max_distance:
				return miss
			tile.x += step.x
			side.x += delta.x
			normal = Vector3i(-step.x, 0, 0)
		elif side.y <= side.z:
			travelled = side.y
			if travelled > max_distance:
				return miss
			tile.y += step.y
			side.y += delta.y
			normal = Vector3i(0, -step.y, 0)
		else:
			travelled = side.z
			if travelled > max_distance:
				return miss
			tile.z += step.z
			side.z += delta.z
			normal = Vector3i(0, 0, -step.z)
		if map.blocks_shot(tile):
			return {"hit": true, "tile": tile, "normal": normal, "distance": travelled}
	return miss


static func _sign_nonzero(value: float) -> int:
	if value > 0.0:
		return 1
	if value < 0.0:
		return -1
	return 0


static func _side_dist(origin: float, tile: int, scale: float, dir: float, step: int) -> float:
	if dir == 0.0:
		return 1e30
	var boundary := (float(tile) + (1.0 if step > 0 else 0.0)) * scale
	return maxf((boundary - origin) / dir, 0.0)

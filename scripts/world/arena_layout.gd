class_name ArenaLayout
extends RefCounted
## 252 m test arena. 1 tile = 1 m, 1 block = 3 m.
## Two wall lines leave a gap of about 100 m. Heights run 3–9 blocks (9–27 m)
## and thickness 2–5 blocks (6–15 m), with gaps and a crenellated top.

const SPAWN_TILE := Vector3i(126, 0, 90)


static func paint(map: WorldMap) -> void:
	_rampart(map, 6, 78, 8, 13, true)
	_rampart(map, 10, 74, 47, 51, false)
	_spine(map, 4, 8, 18, 36)
	_spine(map, 72, 76, 20, 34)
	_scenery(map)
	_bush(map, Vector3i(36, 1, 18), Vector3i(2, 2, 2))
	_bush(map, Vector3i(50, 1, 20), Vector3i(2, 1, 2))
	_bush(map, Vector3i(58, 1, 34), Vector3i(2, 2, 2))


static func spawn_position() -> Vector3:
	return Vector3(SPAWN_TILE.x * WorldMap.TILE_SIZE, WorldMap.FLOOR_TOP * WorldMap.TILE_SIZE, SPAWN_TILE.z * WorldMap.TILE_SIZE)


static func dummy_posts() -> Array[Vector3]:
	var y := WorldMap.FLOOR_TOP * WorldMap.TILE_SIZE
	return [
		Vector3(146.0, y, 72.0),
		Vector3(104.0, y, 64.0),
		Vector3(158.0, y, 80.0),
	]


static func _rampart(map: WorldMap, x0: int, x1: int, z0: int, z1: int, face_spawn: bool) -> void:
	for x in range(x0, x1):
		if _gap(x):
			continue
		var height := _height(x)
		var type := _material(x)
		var z_start := z0
		var z_end := z1
		var span := z1 - z0
		if span > 3 and (posmod(x, 7) == 0 or posmod(x, 7) == 1):
			if face_spawn:
				z_start = z0 + 1
			else:
				z_end = z1 - 1
		if span > 4 and posmod(x, 11) == 0:
			z_end = z_start + 2
		for z in range(z_start, z_end):
			for level in height:
				map.set_shaped_block(Vector3i(x, 1 + level, z), type, _shape_for(x, z, level, height))


static func _spine(map: WorldMap, x0: int, x1: int, z0: int, z1: int) -> void:
	for z in range(z0, z1):
		var height := clampi(4 + posmod(z * 3, 5), 3, 8)
		if posmod(z, 4) == 0:
			height = maxi(3, height - 1)
		var type := WorldMap.Type.STONE if posmod(z, 9) < 3 else WorldMap.Type.BRICK
		for x in range(x0, x1):
			for level in height:
				map.set_shaped_block(Vector3i(x, 1 + level, z), type, _shape_for(x, z, level, height))


static func _bush(map: WorldMap, origin: Vector3i, size: Vector3i) -> void:
	for x in size.x:
		for y in size.y:
			for z in size.z:
				map.set_full_block(origin + Vector3i(x, y, z), WorldMap.Type.BUSH)


static func _scenery(map: WorldMap) -> void:
	map.set_shaped_block(Vector3i(18, 1, 28), WorldMap.Type.WATER, BlockCatalog.Shape.FULL)
	map.set_shaped_block(Vector3i(19, 1, 28), WorldMap.Type.WATER, BlockCatalog.Shape.FULL)
	map.set_shaped_block(Vector3i(18, 1, 29), WorldMap.Type.ICE, BlockCatalog.Shape.FULL)
	map.set_shaped_block(Vector3i(22, 1, 32), WorldMap.Type.EAGLE, BlockCatalog.Shape.FULL)
	map.set_shaped_block(Vector3i(22, 2, 32), WorldMap.Type.EAGLE, BlockCatalog.Shape.PILLAR)


static func _shape_for(x: int, z: int, level: int, height: int) -> int:
	if x >= 40 and x <= 45 and level < height - 1:
		return BlockCatalog.Shape.FULL
	if level == height - 1:
		match posmod(x * 3 + z, 5):
			0:
				return BlockCatalog.Shape.STAIRS
			1:
				return BlockCatalog.Shape.HALF_TOP
			2:
				return BlockCatalog.Shape.PILLAR
			3:
				return BlockCatalog.Shape.CORNER
			_:
				return BlockCatalog.Shape.FULL
	match posmod(x + z * 2 + level, 9):
		0:
			return BlockCatalog.Shape.DAMAGED
		1:
			return BlockCatalog.Shape.CRACKED
		2:
			return BlockCatalog.Shape.HALF_LEFT
		3:
			return BlockCatalog.Shape.HALF_RIGHT
		_:
			return BlockCatalog.Shape.FULL


static func _gap(x: int) -> bool:
	return (x >= 24 and x <= 27) or (x >= 58 and x <= 61)


static func _height(x: int) -> int:
	var height := 3 + posmod(x * 5 + 2, 7)
	if posmod(x, 5) == 0:
		height = maxi(3, height - 2)
	elif posmod(x, 5) == 1:
		height = mini(9, height + 1)
	return clampi(height, 3, 9)


static func _material(x: int) -> int:
	if x >= 34 and x <= 41:
		return WorldMap.Type.STONE
	if x >= 48 and x <= 52:
		return WorldMap.Type.STEEL
	return WorldMap.Type.BRICK

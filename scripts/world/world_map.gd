class_name WorldMap
extends RefCounted
## Chunk-friendly block map. Each block slot is 3×3×3 tiles.
## Occupancy is a 27-bit mask. Each occupied tile also has its own type, so a
## damaged brick slot can hold rubble without a second grid. Stage 2 shapes are
## other masks on the same slot (slabs, corners, …), including masks that span
## neighbouring slots for multi-cell beams.

const TILE_SIZE := 1.0
const TILES_PER_BLOCK := 3
const FULL_MASK := (1 << 27) - 1
const FLOOR_TOP := 3
const ARENA_BLOCKS := 84
const TILE_MAX := ARENA_BLOCKS * TILES_PER_BLOCK - 1
const HEIGHT_MAX := 12 * TILES_PER_BLOCK - 1
const CHUNK_TILES := 24
## Visual height of a rubble tile, as a fraction of TILE_SIZE. Heaps stay low.
const RUBBLE_HEIGHT := 0.22
## Stored tile byte for a rubble cube of a material: RUBBLE_MARK + material.
const RUBBLE_MARK := 16
const HOLE_DEPTH := 3

enum Type { EMPTY = 0, BRICK = 1, STEEL = 2, FLOOR = 3, RUBBLE = 4, STONE = 5, BUSH = 6, WATER = 7, ICE = 8, EAGLE = 9 }

const DEBRIS_BUDGET := 72


class Slot:
	var mask: int = 0
	var tiles: PackedByteArray = PackedByteArray()

	func _init() -> void:
		tiles.resize(27)

	func duplicate_slot() -> Slot:
		var copy := Slot.new()
		copy.mask = mask
		copy.tiles = tiles.duplicate()
		return copy


var _blocks: Dictionary = {}
var rubble_count: int = 0
## Highest tile written in each chunk column. The implicit floor is the default.
var _column_top: Dictionary = {}
## Tiles already reserved as rubble whose mesh waits until the cosmetic flight ends.
var _concealed: Dictionary = {}


static func idiv(a: int, b: int) -> int:
	return int(floor(float(a) / float(b)))


static func block_of(tile: Vector3i) -> Vector3i:
	return Vector3i(idiv(tile.x, TILES_PER_BLOCK), idiv(tile.y, TILES_PER_BLOCK), idiv(tile.z, TILES_PER_BLOCK))


static func local_of(tile: Vector3i) -> Vector3i:
	return Vector3i(posmod(tile.x, TILES_PER_BLOCK), posmod(tile.y, TILES_PER_BLOCK), posmod(tile.z, TILES_PER_BLOCK))


static func bit_of(tile: Vector3i) -> int:
	var local := local_of(tile)
	return local.x + local.y * TILES_PER_BLOCK + local.z * TILES_PER_BLOCK * TILES_PER_BLOCK


static func tile_center(tile: Vector3i) -> Vector3:
	return (Vector3(tile) + Vector3(0.5, 0.5, 0.5)) * TILE_SIZE


static func hash4(a: int, b: int, c: int, d: int) -> int:
	var x := a * 374761393 + b * 668265263 + c * 2146121005 + d * 1103515245
	x = (x ^ (x >> 13)) * 1274126177
	x = x ^ (x >> 16)
	return absi(x)


func duplicate_map() -> WorldMap:
	var copy := WorldMap.new()
	for key in _blocks.keys():
		copy._blocks[key] = (_blocks[key] as Slot).duplicate_slot()
	copy.rubble_count = rubble_count
	copy._concealed = _concealed.duplicate()
	return copy


func set_full_block(block: Vector3i, type: int) -> void:
	var slot := Slot.new()
	slot.mask = FULL_MASK
	slot.tiles.fill(type)
	_blocks[block] = slot
	_note_height(Vector3i(block.x * TILES_PER_BLOCK + 2, block.y * TILES_PER_BLOCK + 2, block.z * TILES_PER_BLOCK + 2))


func set_shaped_block(block: Vector3i, type: int, shape: int) -> void:
	var bits := BlockCatalog.mask(shape)
	if bits == 0:
		return
	var slot := Slot.new()
	slot.mask = bits
	var top_y := block.y * TILES_PER_BLOCK
	for z in TILES_PER_BLOCK:
		for y in TILES_PER_BLOCK:
			for x in TILES_PER_BLOCK:
				var bit := x + y * TILES_PER_BLOCK + z * TILES_PER_BLOCK * TILES_PER_BLOCK
				if (bits & (1 << bit)) == 0:
					continue
				slot.tiles[bit] = type
				top_y = maxi(top_y, block.y * TILES_PER_BLOCK + y)
	_blocks[block] = slot
	_note_height(Vector3i(block.x * TILES_PER_BLOCK, top_y, block.z * TILES_PER_BLOCK))


## Writes a catalog shape, then drops any tile that does not sit on the floor
## or on a solid tile. Floating halves and caps never enter the map.
func set_resting_block(block: Vector3i, type: int, shape: int) -> void:
	var bits := BlockCatalog.mask(shape)
	var kept := 0
	var below: Slot = _blocks.get(block + Vector3i(0, -1, 0))
	for y in TILES_PER_BLOCK:
		for z in TILES_PER_BLOCK:
			for x in TILES_PER_BLOCK:
				var bit := x + y * TILES_PER_BLOCK + z * TILES_PER_BLOCK * TILES_PER_BLOCK
				if (bits & (1 << bit)) == 0:
					continue
				var supported := false
				if y > 0:
					supported = (kept & (1 << (bit - TILES_PER_BLOCK))) != 0
				elif block.y * TILES_PER_BLOCK <= FLOOR_TOP:
					supported = true
				else:
					var below_bit := x + 2 * TILES_PER_BLOCK + z * TILES_PER_BLOCK * TILES_PER_BLOCK
					supported = below != null and (below.mask & (1 << below_bit)) != 0 and not _is_rubble_byte(int(below.tiles[below_bit]))
				if supported:
					kept |= 1 << bit
	if kept == 0:
		return
	var slot := Slot.new()
	slot.mask = kept
	var top_y := block.y * TILES_PER_BLOCK
	for z in TILES_PER_BLOCK:
		for y in TILES_PER_BLOCK:
			for x in TILES_PER_BLOCK:
				var bit := x + y * TILES_PER_BLOCK + z * TILES_PER_BLOCK * TILES_PER_BLOCK
				if (kept & (1 << bit)) == 0:
					continue
				slot.tiles[bit] = type
				top_y = maxi(top_y, block.y * TILES_PER_BLOCK + y)
	_blocks[block] = slot
	_note_height(Vector3i(block.x * TILES_PER_BLOCK, top_y, block.z * TILES_PER_BLOCK))


func set_tile(tile: Vector3i, type: int) -> void:
	_write_tile(tile, type)


func stored_type(tile: Vector3i) -> int:
	if not _in_bounds(tile):
		return Type.EMPTY
	if tile.y < FLOOR_TOP:
		return Type.FLOOR
	var slot: Slot = _blocks.get(block_of(tile))
	if slot == null:
		return Type.EMPTY
	var bit := bit_of(tile)
	if (slot.mask & (1 << bit)) == 0:
		return Type.EMPTY
	var raw := int(slot.tiles[bit])
	if _is_rubble_byte(raw):
		return Type.RUBBLE
	return raw


func mesh_sample(tile: Vector3i) -> int:
	if _concealed.has(tile):
		return Type.EMPTY
	if not _in_bounds(tile):
		return Type.EMPTY
	if tile.y < FLOOR_TOP:
		return Type.FLOOR
	var slot: Slot = _blocks.get(block_of(tile))
	if slot == null:
		return Type.EMPTY
	var bit := bit_of(tile)
	if (slot.mask & (1 << bit)) == 0:
		return Type.EMPTY
	return int(slot.tiles[bit])


func tile_type(tile: Vector3i) -> int:
	if _concealed.has(tile):
		return Type.EMPTY
	return stored_type(tile)


func is_solid(tile: Vector3i) -> bool:
	return stored_type(tile) != Type.EMPTY


func blocks_shot(tile: Vector3i) -> bool:
	var kind := stored_type(tile)
	return kind != Type.EMPTY and kind != Type.WATER and kind != Type.BUSH


func blocks_tank(tile: Vector3i) -> bool:
	var kind := stored_type(tile)
	return (
		kind == Type.BRICK or kind == Type.STEEL or kind == Type.STONE
		or kind == Type.WATER or kind == Type.ICE or kind == Type.EAGLE
	)


func chunk_column_top(cx: int, cz: int) -> int:
	return int(_column_top.get(Vector2i(cx, cz), FLOOR_TOP - 1))


func rubble_surface_height(x: float, z: float) -> float:
	var tx := floori(x / TILE_SIZE)
	var tz := floori(z / TILE_SIZE)
	var layers := 0
	while layers < 24 and stored_type(Vector3i(tx, FLOOR_TOP + layers, tz)) == Type.RUBBLE:
		layers += 1
	return float(FLOOR_TOP) + float(layers) * RUBBLE_HEIGHT


static func penetrates(kind: int, level: int) -> bool:
	if kind == Type.BRICK or kind == Type.RUBBLE or kind == Type.ICE:
		return true
	if kind == Type.STONE:
		return level >= 2
	if kind == Type.STEEL:
		return level >= 3
	return false


static func hole_size(kind: int, level: int) -> int:
	if kind == Type.WATER:
		return 3
	return 3 * clampi(level, 1, 3)


func conceal_rubble(tile: Vector3i, material: int = Type.BRICK) -> void:
	write_rubble(tile, material)
	_concealed[tile] = true


func reveal_rubble(tile: Vector3i) -> bool:
	if not _concealed.has(tile):
		return false
	_concealed.erase(tile)
	return stored_type(tile) == Type.RUBBLE


func occupancy_mask(block: Vector3i) -> int:
	var slot: Slot = _blocks.get(block)
	if slot == null:
		return 0
	return slot.mask


func clear_tile(tile: Vector3i) -> void:
	_write_tile(tile, Type.EMPTY)


func write_rubble(tile: Vector3i, material: int = Type.BRICK) -> void:
	var kind := material
	if kind < Type.BRICK or kind == Type.FLOOR or kind == Type.RUBBLE or kind >= RUBBLE_MARK:
		kind = Type.BRICK
	_write_tile(tile, RUBBLE_MARK + kind)


func plan_shot(hit: Vector3i, open_normal: Vector3i = Vector3i.ZERO, level: int = 1) -> Dictionary:
	var kind := stored_type(hit)
	var result := {
		"kind": kind,
		"cleared": [] as Array[Vector3i],
		"rubble": [] as Array[Vector3i],
	}
	if not penetrates(kind, level):
		return result
	var normal := open_normal
	if normal == Vector3i.ZERO:
		normal = Vector3i(0, 0, 1)
	var size := hole_size(kind, level)
	var cleared := _carve(hit, normal, size, kind, level)
	if cleared.is_empty():
		return result
	cleared.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		if a.z != b.z:
			return a.z < b.z
		return a.x < b.x
	)
	var sim := duplicate_map()
	var mats: Dictionary = {}
	for tile in cleared:
		mats[tile] = sim.stored_material(tile)
		sim.clear_tile(tile)
	var seeds: Array[Vector3i] = []
	seeds.append_array(cleared)
	var fallen := _drop_unsupported(sim, seeds)
	var fall_tiles: Array = fallen.keys()
	fall_tiles.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		if a.z != b.z:
			return a.z < b.z
		return a.x < b.x
	)
	for tile in fall_tiles:
		var fallen_tile: Vector3i = tile
		cleared.append(fallen_tile)
		mats[fallen_tile] = int(fallen[fallen_tile])
	var debris_materials: Array[int] = []
	for tile in cleared:
		debris_materials.append(int(mats.get(tile, Type.BRICK)))
	var heap := _plan_heap(sim, hit, debris_materials)
	var rubble: Array[Vector3i] = heap["tiles"]
	var rubble_mat: Dictionary = heap["materials"]
	result["cleared"] = cleared
	result["rubble"] = rubble
	result["rubble_mat"] = rubble_mat
	return result


## Low rubble around a point. Used when a tank shatters. Never stacks, never
## replaces a solid wall tile.
func plan_ground_rubble(origin: Vector3i, count: int, open_normal: Vector3i = Vector3i(0, 0, 1)) -> Array[Vector3i]:
	var sim := duplicate_map()
	var materials: Array[int] = []
	materials.resize(count)
	materials.fill(Type.BRICK)
	return _plan_heap(sim, origin, materials)["tiles"]


func _plan_heap(sim: WorldMap, origin: Vector3i, materials: Array[int]) -> Dictionary:
	var candidates: Array[Vector2i] = []
	var radius := 1
	while radius < 5 and (radius * 2 + 1) * (radius * 2 + 1) * 6 < materials.size():
		radius += 1
	for x in range(-radius, radius + 1):
		for z in range(-radius, radius + 1):
			candidates.append(Vector2i(origin.x + x, origin.z + z))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var adx := a.x - origin.x
		var adz := a.y - origin.z
		var bdx := b.x - origin.x
		var bdz := b.y - origin.z
		var da := adx * adx + adz * adz
		var db := bdx * bdx + bdz * bdz
		if da != db:
			return da < db
		return a.x < b.x if a.x != b.x else a.y < b.y
	)
	var heights: Dictionary = {}
	for column in candidates:
		var existing := 0
		while existing < 24 and sim.stored_type(Vector3i(column.x, FLOOR_TOP + existing, column.y)) == Type.RUBBLE:
			existing += 1
		heights[column] = existing
	var placed: Array[Vector3i] = []
	var by_cell: Dictionary = {}
	for i in materials.size():
		var best := Vector2i(-1, -1)
		var best_score := 0x7fffffff
		for column in candidates:
			var height := int(heights.get(column, 0))
			var cell := Vector3i(column.x, FLOOR_TOP + height, column.y)
			if not _in_bounds(cell) or sim.stored_type(cell) != Type.EMPTY:
				continue
			var dx := column.x - origin.x
			var dz := column.y - origin.z
			var score := height * 100 + (dx * dx + dz * dz) * 120 + hash4(column.x, 0, column.y, i) % 3
			if score < best_score:
				best_score = score
				best = column
		if best.x < 0:
			continue
		var stack := int(heights.get(best, 0))
		var rest := Vector3i(best.x, FLOOR_TOP + stack, best.y)
		var material := materials[i]
		sim.write_rubble(rest, material)
		heights[best] = stack + 1
		placed.append(rest)
		by_cell[rest] = material
	return {"tiles": placed, "materials": by_cell}


func apply_plan(plan: Dictionary) -> void:
	for tile in plan["cleared"]:
		clear_tile(tile)
	var mats: Dictionary = plan.get("rubble_mat", {})
	for tile in plan["rubble"]:
		var cell: Vector3i = tile
		if cell.y < 0:
			continue
		write_rubble(cell, int(mats.get(cell, Type.BRICK)))


func commit_rubble_tile(tile: Vector3i) -> void:
	write_rubble(tile)


func _write_tile(tile: Vector3i, type: int) -> void:
	if not _in_bounds(tile):
		return
	_concealed.erase(tile)
	var block := block_of(tile)
	var bit := bit_of(tile)
	var flag := 1 << bit
	var slot: Slot = _blocks.get(block)
	var previous := Type.EMPTY
	if slot != null and (slot.mask & flag) != 0:
		previous = int(slot.tiles[bit])
	if _is_rubble_byte(previous):
		rubble_count -= 1
	if type == Type.EMPTY:
		if slot == null:
			return
		slot.mask &= ~flag
		slot.tiles[bit] = Type.EMPTY
		if slot.mask == 0:
			_blocks.erase(block)
		return
	if slot == null:
		slot = Slot.new()
		_blocks[block] = slot
	slot.mask |= flag
	slot.tiles[bit] = type
	if _is_rubble_byte(type):
		rubble_count += 1
	if type != Type.EMPTY:
		_note_height(tile)


func _note_height(tile: Vector3i) -> void:
	var key := Vector2i(idiv(tile.x, CHUNK_TILES), idiv(tile.z, CHUNK_TILES))
	var prev := int(_column_top.get(key, FLOOR_TOP - 1))
	if tile.y > prev:
		_column_top[key] = tile.y


func _in_bounds(tile: Vector3i) -> bool:
	return (
		tile.x >= 0 and tile.x <= TILE_MAX
		and tile.z >= 0 and tile.z <= TILE_MAX
		and tile.y >= 0 and tile.y <= HEIGHT_MAX
	)


func _carve(hit: Vector3i, normal: Vector3i, size: int, kind: int, level: int) -> Array[Vector3i]:
	var axis := _dominant_axis(normal)
	var u_axis := (axis + 1) % 3
	var v_axis := (axis + 2) % 3
	var into := -normal
	var start := -idiv(size, 2)
	var chipped_corner := hash4(hit.x, hit.y, hit.z, level) % 4
	var chipped_u := size - 1 if (chipped_corner & 1) != 0 else 0
	var chipped_v := size - 1 if (chipped_corner & 2) != 0 else 0
	var cleared: Array[Vector3i] = []
	for u in size:
		for v in size:
			var radial_x := float(start + u)
			var radial_y := float(start + v)
			var radius := float(size) * 0.5
			var rim_noise := float(hash4(hit.x + u, hit.y + v, hit.z, level * 37) % 7) * 0.08 - 0.24
			for depth in HOLE_DEPTH:
				var depth_radius := radius * (1.0 - float(depth) * 0.2)
				if Vector2(radial_x, radial_y).length() > depth_radius + rim_noise:
					continue
				if depth == 0 and u == chipped_u and v == chipped_v:
					continue
				var tile := hit
				tile[u_axis] += start + u
				tile[v_axis] += start + v
				tile[axis] += into[axis] * depth
				if not _in_hole(tile, kind, level):
					continue
				cleared.append(tile)
	return cleared


func _in_hole(tile: Vector3i, kind: int, level: int) -> bool:
	var there := stored_type(tile)
	if there == Type.EMPTY or there == Type.FLOOR:
		return false
	if there == Type.BUSH:
		return false
	return penetrates(there, level)


func stored_material(tile: Vector3i) -> int:
	if not _in_bounds(tile) or tile.y < FLOOR_TOP:
		return Type.BRICK
	var slot: Slot = _blocks.get(block_of(tile))
	if slot == null:
		return Type.BRICK
	var bit := bit_of(tile)
	if (slot.mask & (1 << bit)) == 0:
		return Type.BRICK
	var raw := int(slot.tiles[bit])
	if raw >= RUBBLE_MARK:
		return raw - RUBBLE_MARK
	if raw == Type.RUBBLE or raw == Type.EMPTY:
		return Type.BRICK
	return raw


func _is_rubble_byte(raw: int) -> bool:
	return raw == Type.RUBBLE or raw >= RUBBLE_MARK


func _drop_unsupported(sim: WorldMap, seeds: Array[Vector3i]) -> Dictionary:
	var dropped: Dictionary = {}
	var seen: Dictionary = {}
	var pending: Array[Vector3i] = []
	for tile in seeds:
		pending.append(tile + Vector3i(0, 1, 0))
	var cursor := 0
	while cursor < pending.size():
		var tile: Vector3i = pending[cursor]
		cursor += 1
		if seen.has(tile):
			continue
		seen[tile] = true
		if not sim._in_bounds(tile) or tile.y <= FLOOR_TOP:
			continue
		var kind := sim.stored_type(tile)
		if kind == Type.EMPTY or kind == Type.FLOOR or kind == Type.RUBBLE:
			continue
		var under := sim.stored_type(tile + Vector3i(0, -1, 0))
		if under != Type.EMPTY and under != Type.RUBBLE:
			continue
		dropped[tile] = sim.stored_material(tile)
		sim.clear_tile(tile)
		pending.append(tile + Vector3i(0, 1, 0))
	return dropped


func _dominant_axis(normal: Vector3i) -> int:
	if absi(normal.x) >= absi(normal.y) and absi(normal.x) >= absi(normal.z):
		return 0
	if absi(normal.y) >= absi(normal.z):
		return 1
	return 2

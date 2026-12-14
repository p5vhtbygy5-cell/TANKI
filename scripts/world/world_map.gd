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
	return int(slot.tiles[bit])


func tile_type(tile: Vector3i) -> int:
	if _concealed.has(tile):
		return Type.EMPTY
	return stored_type(tile)


func is_solid(tile: Vector3i) -> bool:
	return stored_type(tile) != Type.EMPTY


func blocks_shot(tile: Vector3i) -> bool:
	var kind := stored_type(tile)
	return kind != Type.EMPTY and kind != Type.WATER


func blocks_tank(tile: Vector3i) -> bool:
	var kind := stored_type(tile)
	return (
		kind == Type.BRICK or kind == Type.STEEL or kind == Type.STONE
		or kind == Type.BUSH or kind == Type.WATER or kind == Type.ICE or kind == Type.EAGLE
	)


func chunk_column_top(cx: int, cz: int) -> int:
	return int(_column_top.get(Vector2i(cx, cz), FLOOR_TOP - 1))


static func penetrates(kind: int, level: int) -> bool:
	if kind == Type.BRICK or kind == Type.RUBBLE or kind == Type.ICE:
		return true
	if kind == Type.STONE:
		return level >= 2
	if kind == Type.STEEL:
		return level >= 3
	if kind == Type.BUSH:
		return true
	return false


static func hole_size(kind: int, level: int) -> int:
	if kind == Type.BUSH or kind == Type.WATER:
		return 3
	return 3 * clampi(level, 1, 3)


func conceal_rubble(tile: Vector3i) -> void:
	write_rubble(tile)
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


func write_rubble(tile: Vector3i) -> void:
	_write_tile(tile, Type.RUBBLE)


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
	var lo := cleared[0]
	var hi := cleared[0]
	for tile in cleared:
		lo = lo.min(tile)
		hi = hi.max(tile)
	var sim := duplicate_map()
	for tile in cleared:
		sim.clear_tile(tile)
	var rubble: Array[Vector3i] = []
	for _i in cleared.size():
		var rest := _find_ground(sim, hit, normal, lo, hi)
		if rest.y < 0:
			break
		sim.write_rubble(rest)
		rubble.append(rest)
	result["cleared"] = cleared
	result["rubble"] = rubble
	return result


## Low rubble around a point. Used when a tank shatters. Never stacks, never
## replaces a solid wall tile.
func plan_ground_rubble(origin: Vector3i, count: int, open_normal: Vector3i = Vector3i(0, 0, 1)) -> Array[Vector3i]:
	var sim := duplicate_map()
	var out: Array[Vector3i] = []
	var lo := Vector3i(999999, 999999, 999999)
	var hi := Vector3i(-999999, -999999, -999999)
	var normal := open_normal if open_normal != Vector3i.ZERO else Vector3i(0, 0, 1)
	for _i in count:
		var rest := _find_ground(sim, origin, normal, lo, hi)
		if rest.y < 0:
			break
		sim.write_rubble(rest)
		out.append(rest)
	return out


func apply_plan(plan: Dictionary) -> void:
	for tile in plan["cleared"]:
		clear_tile(tile)
	for tile in plan["rubble"]:
		var cell: Vector3i = tile
		if cell.y < 0:
			continue
		write_rubble(cell)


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
	if previous == Type.RUBBLE:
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
	if type == Type.RUBBLE:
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
	var cleared: Array[Vector3i] = []
	for u in size:
		for v in size:
			for depth in HOLE_DEPTH:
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
	if kind == Type.BUSH:
		return there == Type.BUSH
	if there == Type.BUSH:
		return false
	return penetrates(there, level)


func _find_ground(sim: WorldMap, hit: Vector3i, normal: Vector3i, lo: Vector3i, hi: Vector3i) -> Vector3i:
	var fwd := Vector3i(signi(normal.x), 0, signi(normal.z))
	if fwd == Vector3i.ZERO:
		fwd = Vector3i(0, 0, 1)
	var side := Vector3i(-fwd.z, 0, fwd.x)
	for ring in range(1, 40):
		for s in range(-ring, ring + 1):
			var cell := Vector3i(
				hit.x + fwd.x * ring + side.x * s,
				FLOOR_TOP,
				hit.z + fwd.z * ring + side.z * s,
			)
			if not _in_bounds(cell):
				continue
			if _inside(cell, lo, hi):
				continue
			if sim.is_solid(cell):
				continue
			return cell
	return Vector3i(-1, -1, -1)


func _inside(cell: Vector3i, lo: Vector3i, hi: Vector3i) -> bool:
	return (
		cell.x >= lo.x and cell.x <= hi.x
		and cell.y >= lo.y and cell.y <= hi.y
		and cell.z >= lo.z and cell.z <= hi.z
	)


func _dominant_axis(normal: Vector3i) -> int:
	if absi(normal.x) >= absi(normal.y) and absi(normal.x) >= absi(normal.z):
		return 0
	if absi(normal.y) >= absi(normal.z):
		return 1
	return 2

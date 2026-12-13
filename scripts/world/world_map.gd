class_name WorldMap
extends RefCounted
## Chunk-friendly block map. Each block slot is 3×3×3 tiles.
## Occupancy is a 27-bit mask. Each occupied tile also has its own type, so a
## damaged brick slot can hold rubble without a second grid. Stage 2 shapes are
## other masks on the same slot (slabs, corners, …), including masks that span
## neighbouring slots for multi-cell beams.

const TILE_SIZE := 0.5
const TILES_PER_BLOCK := 3
const FULL_MASK := (1 << 27) - 1
const FLOOR_TOP := 3
const ARENA_BLOCKS := 13
const TILE_MAX := ARENA_BLOCKS * TILES_PER_BLOCK - 1
const HEIGHT_MAX := 8 * TILES_PER_BLOCK - 1

enum Type { EMPTY = 0, BRICK = 1, STEEL = 2, FLOOR = 3, RUBBLE = 4 }

const BLAST_RADIUS := 1
const DEBRIS_BUDGET := 40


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


func stored_type(tile: Vector3i) -> int:
	if not _in_bounds(tile):
		return Type.EMPTY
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


func is_breakable(tile: Vector3i) -> bool:
	var kind := stored_type(tile)
	return kind == Type.BRICK or kind == Type.RUBBLE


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


func plan_shot(hit: Vector3i, open_normal: Vector3i = Vector3i.ZERO) -> Dictionary:
	var kind := tile_type(hit)
	var result := {
		"kind": kind,
		"cleared": [] as Array[Vector3i],
		"rubble": [] as Array[Vector3i],
	}
	if kind != Type.BRICK and kind != Type.RUBBLE:
		return result
	var cleared: Array[Vector3i] = []
	for x in range(hit.x - BLAST_RADIUS, hit.x + BLAST_RADIUS + 1):
		for y in range(hit.y - BLAST_RADIUS, hit.y + BLAST_RADIUS + 1):
			for z in range(hit.z - BLAST_RADIUS, hit.z + BLAST_RADIUS + 1):
				var tile := Vector3i(x, y, z)
				var dx := absi(x - hit.x)
				var dy := absi(y - hit.y)
				var dz := absi(z - hit.z)
				if maxi(dx, maxi(dy, dz)) > BLAST_RADIUS:
					continue
				if is_breakable(tile):
					cleared.append(tile)
	cleared.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		if a.y != b.y:
			return a.y < b.y
		if a.z != b.z:
			return a.z < b.z
		return a.x < b.x
	)
	var sim := duplicate_map()
	for tile in cleared:
		sim.clear_tile(tile)
	var rubble: Array[Vector3i] = []
	for i in cleared.size():
		var rest := _resting_tile(sim, cleared[i], hit, i, open_normal)
		sim.write_rubble(rest)
		rubble.append(rest)
	result["cleared"] = cleared
	result["rubble"] = rubble
	return result


func apply_plan(plan: Dictionary) -> void:
	for tile in plan["cleared"]:
		clear_tile(tile)
	for tile in plan["rubble"]:
		write_rubble(tile)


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


func _in_bounds(tile: Vector3i) -> bool:
	return (
		tile.x >= 0 and tile.x <= TILE_MAX
		and tile.z >= 0 and tile.z <= TILE_MAX
		and tile.y >= 0 and tile.y <= HEIGHT_MAX
	)


func _resting_tile(sim: WorldMap, origin: Vector3i, hit: Vector3i, seq: int, open_normal: Vector3i = Vector3i.ZERO) -> Vector3i:
	var sx := signi(origin.x - hit.x)
	var sz := signi(origin.z - hit.z)
	if open_normal.x != 0 and sx != open_normal.x:
		sx = open_normal.x
	if open_normal.z != 0 and sz != open_normal.z:
		sz = open_normal.z
	if sx == 0 and sz == 0:
		var ring: Array[Vector2i] = [
			Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1),
		]
		var dir: Vector2i = ring[seq % ring.size()]
		sx = dir.x
		sz = dir.y
	var hop := 1 + (hash4(origin.x, origin.y, origin.z, seq) % 2)
	var fallback := Vector3i(origin.x, FLOOR_TOP, origin.z)
	for step in 4:
		var x := clampi(origin.x + sx * (hop + step), 0, TILE_MAX)
		var z := clampi(origin.z + sz * (hop + step), 0, TILE_MAX)
		var y := _stack_y(sim, x, z)
		var placed := Vector3i(x, y, z)
		fallback = placed
		if not sim.is_solid(Vector3i(x, FLOOR_TOP, z)):
			return placed
	return fallback


func _stack_y(sim: WorldMap, x: int, z: int) -> int:
	var y := FLOOR_TOP
	while y <= HEIGHT_MAX and sim.is_solid(Vector3i(x, y, z)):
		y += 1
	return mini(y, HEIGHT_MAX)

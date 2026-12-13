class_name ArenaLayout
extends RefCounted
## Hand-authored 13×13 test arena. Digits are brick height in blocks.
## "s" is a steel pillar two blocks tall. "." is open air above the floor.

const SPAWN_GRID := Vector3i(19, 0, 36)

const ROWS: PackedStringArray = [
	"3.2.1s1.2.3.2",
	".s.........s.",
	"2..11...11..2",
	"..2...3...2..",
	"1...2...2...1",
	".2....s....2.",
	"..1..2.2..1..",
	"2...11111...2",
	"..3.......3..",
	".123.221.3s..",
	".............",
	".3..2...2..3.",
	"2.1..3.3..1.2",
]


static func paint(map: WorldMap) -> void:
	for x in WorldMap.ARENA_BLOCKS:
		for z in WorldMap.ARENA_BLOCKS:
			map.set_full_block(Vector3i(x, 0, z), WorldMap.Type.FLOOR)
	for z in ROWS.size():
		var row := ROWS[z]
		for x in row.length():
			var height := _height(row[x])
			if height == 0:
				continue
			var type := WorldMap.Type.STEEL if row[x] == "s" else WorldMap.Type.BRICK
			for level in height:
				map.set_full_block(Vector3i(x, 1 + level, z), type)


static func spawn_position() -> Vector3:
	var tile := WorldMap.TILE_SIZE
	return Vector3(SPAWN_GRID.x * tile, WorldMap.FLOOR_TOP * tile, SPAWN_GRID.z * tile)


static func _height(cell: String) -> int:
	if cell == "s":
		return 2
	if cell == "1" or cell == "2" or cell == "3":
		return int(cell)
	return 0

class_name BlockCatalog
extends RefCounted
## Masks on the 3×3×3 slot. A "half" is two of the three tile layers,
## because 3 does not split in half on the tile grid.

enum Shape {
	FULL,
	HALF_TOP,
	HALF_BOTTOM,
	HALF_LEFT,
	HALF_RIGHT,
	CORNER,
	PILLAR,
	STAIRS,
	DAMAGED,
	CRACKED,
}


static func mask(shape: int) -> int:
	var bits := 0
	for z in 3:
		for y in 3:
			for x in 3:
				if not _filled(shape, x, y, z):
					continue
				bits |= 1 << (x + y * 3 + z * 9)
	return bits


static func _filled(shape: int, x: int, y: int, z: int) -> bool:
	match shape:
		Shape.HALF_TOP:
			return y >= 1
		Shape.HALF_BOTTOM:
			return y <= 1
		Shape.HALF_LEFT:
			return x <= 1
		Shape.HALF_RIGHT:
			return x >= 1
		Shape.CORNER:
			return x <= 1 and z <= 1
		Shape.PILLAR:
			return x == 1 and z == 1
		Shape.STAIRS:
			return y <= x
		Shape.DAMAGED:
			return not (y == 2 and ((x == 2 and z == 2) or (x == 0 and z == 0) or (x == 2 and z == 0)))
		Shape.CRACKED:
			return not (y == 2 and posmod(x + z, 2) == 0)
		_:
			return true

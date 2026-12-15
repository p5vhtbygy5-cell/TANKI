class_name ChunkMesher
extends RefCounted
## Greedy-meshed faces with per-vertex ambient occlusion.
## `build` samples a callable once into a padded volume, then the hot loop
## reads that volume. Callers that already have a volume use `build_from_volume`.

static func volume_index(dims: Vector3i, x: int, y: int, z: int) -> int:
	return x + dims.x * (y + dims.y * z)


static func build(sample: Callable, origin: Vector3i, size: Vector3i, type_id: int, tile_size: float) -> ArrayMesh:
	var dims := size + Vector3i(2, 2, 2)
	var volume := PackedByteArray()
	volume.resize(dims.x * dims.y * dims.z)
	for z in dims.z:
		for y in dims.y:
			for x in dims.x:
				var world: Vector3i = origin + Vector3i(x - 1, y - 1, z - 1)
				volume[volume_index(dims, x, y, z)] = int(sample.call(world))
	return build_from_volume(volume, dims, origin, size, type_id, tile_size)


static func build_from_volume(
	volume: PackedByteArray,
	dims: Vector3i,
	origin: Vector3i,
	size: Vector3i,
	type_id: int,
	tile_size: float,
) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var directions: Array[Vector3i] = [
		Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
		Vector3i(0, 1, 0), Vector3i(0, -1, 0),
		Vector3i(0, 0, 1), Vector3i(0, 0, -1),
	]
	var volume_origin := origin - Vector3i.ONE
	for normal in directions:
		_mesh_direction(volume, dims, volume_origin, size, type_id, tile_size, normal, verts, normals, colors, uvs, indices)
	if indices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _mesh_direction(
	volume: PackedByteArray,
	dims: Vector3i,
	volume_origin: Vector3i,
	size: Vector3i,
	type_id: int,
	tile_size: float,
	normal: Vector3i,
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
) -> void:
	var axis := _axis(normal)
	var u_axis := (axis + 1) % 3
	var v_axis := (axis + 2) % 3
	var u_size: int = size[u_axis]
	var v_size: int = size[v_axis]
	for slice in size[axis]:
		var mask := PackedByteArray()
		mask.resize(u_size * v_size)
		for u in u_size:
			for v in v_size:
				var cell := _compose(axis, slice + 1, u_axis, u + 1, v_axis, v + 1)
				var raw := _at(volume, dims, cell)
				var kind := _kind_of(raw)
				if kind != type_id:
					continue
				var rubble := _is_rubble_raw(raw)
				var adjacent := _at(volume, dims, cell + normal)
				var adjacent_solid := adjacent != WorldMap.Type.EMPTY
				var adjacent_rubble := _is_rubble_raw(adjacent)
				# Both wall voxels and settled rubble occlude their shared face.
				# Keep the interface visible when a normal wall meets the smaller
				# rubble cubes, so their scale remains readable.
				if adjacent_solid and rubble == adjacent_rubble:
					continue
				if type_id == WorldMap.Type.FLOOR and not rubble:
					if adjacent_solid and not adjacent_rubble:
						continue
				mask[u * v_size + v] = 2 if rubble else 1
		var used := PackedByteArray()
		used.resize(u_size * v_size)
		for u in u_size:
			for v in v_size:
				var start := u * v_size + v
				if mask[start] == 0 or used[start] != 0:
					continue
				var width := 1
				var height := 1
				if type_id == WorldMap.Type.FLOOR:
					while v + width < v_size and mask[u * v_size + v + width] == 1 and used[u * v_size + v + width] == 0:
						width += 1
					while u + height < u_size:
						var row_ok := true
						for k in width:
							var idx := (u + height) * v_size + v + k
							if mask[idx] != 1 or used[idx] != 0:
								row_ok = false
								break
						if not row_ok:
							break
						height += 1
				for uu in height:
					for vv in width:
						used[(u + uu) * v_size + v + vv] = 1
				_emit_quad(volume, dims, volume_origin, axis, slice, u_axis, v_axis, u, v, height, width, normal, tile_size, type_id, mask[start] == 2, verts, normals, colors, uvs, indices)


static func _emit_quad(
	volume: PackedByteArray,
	dims: Vector3i,
	volume_origin: Vector3i,
	axis: int,
	slice: int,
	u_axis: int,
	v_axis: int,
	u: int,
	v: int,
	u_len: int,
	v_len: int,
	normal: Vector3i,
	tile_size: float,
	type_id: int,
	rubble_quad: bool,
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
) -> void:
	var outward := slice + 1 + (1 if normal[axis] > 0 else 0)
	var c0 := _compose(axis, outward, u_axis, u + 1, v_axis, v + 1)
	var c1 := _compose(axis, outward, u_axis, u + 1, v_axis, v + 1 + v_len)
	var c2 := _compose(axis, outward, u_axis, u + 1 + u_len, v_axis, v + 1 + v_len)
	var c3 := _compose(axis, outward, u_axis, u + 1 + u_len, v_axis, v + 1)
	var corners: Array[Vector3i] = [c0, c1, c2, c3]
	var world_n := Vector3(normal)
	var p0 := Vector3(volume_origin + c0) * tile_size
	var p1 := Vector3(volume_origin + c1) * tile_size
	var p2 := Vector3(volume_origin + c2) * tile_size
	var p3 := Vector3(volume_origin + c3) * tile_size
	# Godot front faces are clockwise when seen from outside. A positive
	# cross points the opposite way, so that order is flipped.
	if (p1 - p0).cross(p2 - p0).dot(world_n) > 0.0:
		corners = [c0, c3, c2, c1]
	var points: Array[Vector3] = []
	for corner in corners:
		var grid: Vector3i = volume_origin + corner
		var pos := Vector3(grid) * tile_size
		if rubble_quad:
			pos = _rubble_pos(grid, world_n, tile_size)
		elif type_id != WorldMap.Type.FLOOR:
			pos = _inset_pos(grid, world_n, tile_size)
		points.append(pos)
	p0 = points[0]
	p1 = points[1]
	p2 = points[2]
	p3 = points[3]
	var qmin := corners[0]
	var qmax := corners[0]
	for corner in corners:
		qmin = qmin.min(corner)
		qmax = qmax.max(corner)
	var cell := _compose(axis, slice, u_axis, u, v_axis, v)
	var world_cell := (volume_origin + Vector3i.ONE) + cell
	var ao_values := PackedFloat32Array()
	for i in 4:
		ao_values.append(_vertex_ao(volume, dims, corners[i], normal, qmin, qmax))
	var base := verts.size()
	var seed := WorldMap.hash4(world_cell.x, world_cell.y, world_cell.z, type_id * 31 + _salt(normal))
	var tint := 0.9 + float(seed % 21) / 100.0
	var atlas_uv := _atlas_uv(type_id, normal, seed)
	if rubble_quad:
		_emit_rubble_voxels(points, world_n, tile_size, tint, verts, normals, colors, uvs, indices)
		return
	for i in 4:
		var shade: float = (0.45 + 0.55 * (ao_values[i] / 3.0)) * tint
		verts.append(points[i])
		normals.append(world_n)
		colors.append(Color(shade, shade, shade))
		uvs.append(atlas_uv[i])
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


static func _emit_rubble_voxels(
	points: Array[Vector3],
	normal: Vector3,
	tile_size: float,
	tint: float,
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
) -> void:
	# A map rubble entry occupies a 1 m kafelek. Render it as a 3x3 layer of
	# chunky, nearly 0.3 m cubes; this gives the tank a continuous-enough heap
	# while preserving the original deterministic coarse-grid placement.
	var span := points[0].distance_to(points[1])
	var across := 3 if span > 0.7 else 1
	var vertical := 3 if points[0].distance_to(points[3]) > 0.7 else 1
	var side_a := points[1] - points[0]
	var side_b := points[3] - points[0]
	var inset := 0.008 * tile_size
	for a in across:
		for b in vertical:
			var a0 := float(a) / across + inset / maxf(side_a.length(), 0.001)
			var a1 := float(a + 1) / across - inset / maxf(side_a.length(), 0.001)
			var b0 := float(b) / vertical + inset / maxf(side_b.length(), 0.001)
			var b1 := float(b + 1) / vertical - inset / maxf(side_b.length(), 0.001)
			var p0 := points[0] + side_a * a0 + side_b * b0
			var p1 := points[0] + side_a * a1 + side_b * b0
			var p2 := points[0] + side_a * a1 + side_b * b1
			var p3 := points[0] + side_a * a0 + side_b * b1
			if side_a.cross(side_b).dot(normal) < 0.0:
				var swap := p1
				p1 = p3
				p3 = swap
			var base := verts.size()
			for p in [p0, p1, p2, p3]:
				verts.append(p)
				normals.append(normal)
				var shade := (0.45 + 0.55 * (float(a % 2 + b % 2 + 1) / 3.0)) * tint
				colors.append(Color(shade, shade, shade))
				uvs.append(Vector2.ZERO)
			indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


static func _atlas_uv(type_id: int, _normal: Vector3i, _seed: int) -> Array[Vector2]:
	if type_id == WorldMap.Type.BRICK or type_id == WorldMap.Type.STONE or type_id == WorldMap.Type.STEEL:
		# Fragment shader divides a kafelek face into a 4×4 field of atlas plates.
		return [Vector2.ZERO, Vector2(0.0, 1.0), Vector2.ONE, Vector2(1.0, 0.0)]
	return [Vector2.ZERO, Vector2.DOWN, Vector2.ONE, Vector2.RIGHT]


static func _kind_of(raw: int) -> int:
	if raw >= WorldMap.RUBBLE_MARK:
		return raw - WorldMap.RUBBLE_MARK
	return raw


static func _is_rubble_raw(raw: int) -> bool:
	return raw >= WorldMap.RUBBLE_MARK


static func _rubble_pos(grid: Vector3i, normal: Vector3, tile_size: float) -> Vector3:
	var g := Vector3(grid)
	var solid := g - normal * 0.5
	var tile := Vector3(floorf(solid.x), floorf(solid.y), floorf(solid.z))
	var h := WorldMap.hash4(int(tile.x), int(tile.y), int(tile.z), 19)
	var span := 0.94
	var ox := float(WorldMap.idiv(h, 5) % 7) / 7.0 * (1.0 - span)
	var oz := float(WorldMap.idiv(h, 35) % 7) / 7.0 * (1.0 - span)
	var local := g - tile
	var out := Vector3(
		tile.x + ox + local.x * span,
		WorldMap.FLOOR_TOP + 0.02 + (tile.y - WorldMap.FLOOR_TOP + local.y) * WorldMap.RUBBLE_HEIGHT,
		tile.z + oz + local.z * span,
	)
	return out * tile_size


static func _inset_pos(grid: Vector3i, normal: Vector3, tile_size: float) -> Vector3:
	var g := Vector3(grid)
	var solid := g - normal * 0.5
	var tile := Vector3(floorf(solid.x), floorf(solid.y), floorf(solid.z))
	var out := g - normal * 0.05
	if absf(normal.x) < 0.5:
		out.x = tile.x + (0.07 if g.x <= tile.x + 0.01 else 0.93)
	if absf(normal.y) < 0.5:
		out.y = tile.y + (0.07 if g.y <= tile.y + 0.01 else 0.93)
	if absf(normal.z) < 0.5:
		out.z = tile.z + (0.07 if g.z <= tile.z + 0.01 else 0.93)
	return out * tile_size


static func _vertex_ao(
	volume: PackedByteArray,
	dims: Vector3i,
	vertex: Vector3i,
	normal: Vector3i,
	qmin: Vector3i,
	qmax: Vector3i,
) -> float:
	var axis := _axis(normal)
	var u_axis := (axis + 1) % 3
	var v_axis := (axis + 2) % 3
	var du := 0 if vertex[u_axis] == qmax[u_axis] and qmax[u_axis] != qmin[u_axis] else -1
	var dv := 0 if vertex[v_axis] == qmax[v_axis] and qmax[v_axis] != qmin[v_axis] else -1
	var side_u := _solid(volume, dims, _occluder(vertex, normal, u_axis, du, v_axis, 0))
	var side_v := _solid(volume, dims, _occluder(vertex, normal, u_axis, 0, v_axis, dv))
	var corner := _solid(volume, dims, _occluder(vertex, normal, u_axis, du, v_axis, dv))
	if side_u and side_v:
		return 0.0
	return float(3 - int(side_u) - int(side_v) - int(corner))


static func _occluder(vertex: Vector3i, normal: Vector3i, u_axis: int, du: int, v_axis: int, dv: int) -> Vector3i:
	var cell := vertex
	var axis := _axis(normal)
	cell[axis] = vertex[axis] if normal[axis] > 0 else vertex[axis] - 1
	cell[u_axis] = vertex[u_axis] + du
	cell[v_axis] = vertex[v_axis] + dv
	return cell


static func _solid(volume: PackedByteArray, dims: Vector3i, cell: Vector3i) -> bool:
	return _at(volume, dims, cell) != WorldMap.Type.EMPTY


static func _at(volume: PackedByteArray, dims: Vector3i, cell: Vector3i) -> int:
	if cell.x < 0 or cell.y < 0 or cell.z < 0:
		return 0
	if cell.x >= dims.x or cell.y >= dims.y or cell.z >= dims.z:
		return 0
	return int(volume[volume_index(dims, cell.x, cell.y, cell.z)])


static func _salt(normal: Vector3i) -> int:
	return normal.x + normal.y * 3 + normal.z * 5 + 7


static func _axis(normal: Vector3i) -> int:
	if normal.x != 0:
		return 0
	if normal.y != 0:
		return 1
	return 2


static func _compose(axis: int, slice: int, u_axis: int, u: int, v_axis: int, v: int) -> Vector3i:
	var cell := Vector3i.ZERO
	cell[axis] = slice
	cell[u_axis] = u
	cell[v_axis] = v
	return cell

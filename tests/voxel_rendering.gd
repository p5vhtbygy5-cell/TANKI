extends SceneTree
## Checks hidden-face removal and the dimensions of settled rubble cube geometry.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var failures: PackedStringArray = []
	var dims := Vector3i(4, 4, 4)
	var volume := PackedByteArray()
	volume.resize(dims.x * dims.y * dims.z)
	volume[ChunkMesher.volume_index(dims, 1, 1, 1)] = WorldMap.Type.BRICK
	volume[ChunkMesher.volume_index(dims, 2, 1, 1)] = WorldMap.Type.BRICK
	var pair_mesh := ChunkMesher.build_from_volume(volume, dims, Vector3i.ZERO, Vector3i(2, 1, 1), WorldMap.Type.BRICK, WorldMap.TILE_SIZE)
	var pair_vertices: PackedVector3Array = pair_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if pair_vertices.size() != 40:
		failures.append("two adjacent solid voxels emitted %d vertices; expected 40 (10 exposed faces)" % pair_vertices.size())

	var rubble_dims := Vector3i(3, 3, 3)
	var rubble_volume := PackedByteArray()
	rubble_volume.resize(rubble_dims.x * rubble_dims.y * rubble_dims.z)
	rubble_volume[ChunkMesher.volume_index(rubble_dims, 1, 1, 1)] = WorldMap.RUBBLE_MARK + WorldMap.Type.BRICK
	var rubble_mesh := ChunkMesher.build_from_volume(rubble_volume, rubble_dims, Vector3i(0, WorldMap.FLOOR_TOP, 0), Vector3i.ONE, WorldMap.Type.BRICK, WorldMap.TILE_SIZE)
	var rubble_vertices: PackedVector3Array = rubble_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if rubble_vertices.size() <= 24:
		failures.append("settled rubble has only %d vertices; expected subdivided cube faces" % rubble_vertices.size())
	var low_y := INF
	var high_y := -INF
	for vertex in rubble_vertices:
		low_y = minf(low_y, vertex.y)
		high_y = maxf(high_y, vertex.y)
	if high_y - low_y < 0.27 or high_y - low_y > 0.30:
		failures.append("settled rubble thickness %.3f m is not chunky (~0.28 m)" % (high_y - low_y))

	if failures.is_empty():
		print("VOXEL_RENDERING_OK")
		quit(0)
		return
	for failure in failures:
		push_error("VOXEL_RENDERING FAIL: " + failure)
	quit(1)

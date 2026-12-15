extends SceneTree
## Deterministic crater and local chunk rebuild regressions.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var failures: PackedStringArray = []
	for power in [1, 2, 3]:
		var map := WorldMap.new()
		for x in range(2, 14):
			for y in range(WorldMap.FLOOR_TOP, 16):
				for z in range(5, 8):
					map.set_tile(Vector3i(x, y, z), WorldMap.Type.BRICK)
		var hit := Vector3i(8, 7, 7)
		var cleared: Array[Vector3i] = map._carve(hit, Vector3i(0, 0, 1), 3 * power, WorldMap.Type.BRICK, power)
		var face: Dictionary = {}
		var min_x := 999
		var max_x := -999
		var min_y := 999
		var max_y := -999
		for cell in cleared:
			if cell.z == hit.z and absi(cell.x - hit.x) <= power + 1 and absi(cell.y - hit.y) <= power + 1:
				face[Vector2i(cell.x, cell.y)] = true
				min_x = mini(min_x, cell.x)
				max_x = maxi(max_x, cell.x)
				min_y = mini(min_y, cell.y)
				max_y = maxi(max_y, cell.y)
		var span: int = 3 * power
		if face.is_empty() or face.size() >= span * span:
			failures.append("power %d crater rim is not irregular (%d face cells)" % [power, face.size()])
		if face.size() < span * span * 0.6:
			failures.append("power %d crater lost too many face cells (%d of %d)" % [power, face.size(), span * span])
		if max_x - min_x + 1 < span - 1 or max_y - min_y + 1 < span - 1:
			failures.append("power %d crater face is undersized (%dx%d, expected about %dx%d)" % [power, max_x - min_x + 1, max_y - min_y + 1, span, span])
	var debris_map := WorldMap.new()
	debris_map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	var hit := Vector3i(7, 4, 8)
	var debris_plan := debris_map.plan_shot(hit, Vector3i(0, 0, 1), 1)
	var rests: Array = debris_plan["rubble"]
	var has_neighbor := false
	var top := WorldMap.FLOOR_TOP
	var center_layers := 0
	var tallest_neighbor := 0
	var column_heights: Dictionary = {}
	for rest: Vector3i in rests:
		has_neighbor = has_neighbor or rest.x != hit.x or rest.z != hit.z
		top = maxi(top, rest.y)
		var column := Vector2i(rest.x, rest.z)
		column_heights[column] = int(column_heights.get(column, 0)) + 1
	center_layers = int(column_heights.get(Vector2i(hit.x, hit.z), 0))
	for column in column_heights:
		if column != Vector2i(hit.x, hit.z):
			tallest_neighbor = maxi(tallest_neighbor, int(column_heights[column]))
	if rests.is_empty() or not has_neighbor:
		failures.append("ejected debris did not land on neighboring tiles")
	if top <= WorldMap.FLOOR_TOP:
		failures.append("debris heap did not rise above its base layer")
	if center_layers <= tallest_neighbor:
		failures.append("debris heap is not higher in the middle")
	var map := WorldMap.new()
	map.set_tile(Vector3i(30, 4, 30), WorldMap.Type.BRICK)
	var chunks := ChunkWorld.new()
	chunks.map = map
	root.add_child(chunks)
	chunks.rebuild_tiles([Vector3i(30, 4, 30)])
	await process_frame
	if chunks.last_rebuilt.size() != 1 or chunks.last_rebuilt[0] != Vector3i(1, 0, 1):
		failures.append("single tile edit rebuilt nonlocal chunks: %s" % chunks.last_rebuilt)
	chunks.queue_free()
	await _check_tank_heap(failures)
	if failures.is_empty():
		print("VOXEL_WALLS_OK")
		quit(0)
		return
	for failure in failures:
		push_error("VOXEL_WALLS FAIL: " + failure)
	quit(1)


func _check_tank_heap(failures: PackedStringArray) -> void:
	var arena := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(arena)
	await process_frame
	await physics_frame
	var tank: Node3D = arena.get_node("Tank")
	var map: WorldMap = arena.map
	var cx := 120
	for x in range(cx - 3, cx + 4):
		for z in range(68, 84):
			for y in range(WorldMap.FLOOR_TOP, WorldMap.FLOOR_TOP + 8):
				map.clear_tile(Vector3i(x, y, z))
	var block := Vector3i(40, 1, 25)
	map.set_full_block(block, WorldMap.Type.BRICK)
	var hit := Vector3i(cx + 1, 4, 77)
	var expected_plan := map.plan_shot(hit, Vector3i(0, 0, 1), 1)
	arena._on_projectile_finished({"hit": true, "tile": hit, "normal": Vector3i(0, 0, 1), "power": 1}, WorldMap.tile_center(hit))
	if arena._active_debris_count == 0:
		failures.append("shell impact did not launch physical debris")
	for _frame in 110:
		await physics_frame
		await process_frame
	if arena._active_debris_count != 0:
		failures.append("debris did not settle into the static map")
	if arena._debris_pool.is_empty():
		failures.append("settled debris bodies were not returned to the pool")
	var heap_tiles: Array = expected_plan["rubble"]
	var chunk_world: ChunkWorld = arena.get_node("Chunks")
	for cell: Vector3i in heap_tiles:
		if map.stored_type(cell) != WorldMap.Type.RUBBLE or map.mesh_sample(cell) < WorldMap.RUBBLE_MARK:
			failures.append("settled heap tile did not persist at %s" % cell)
			break
	var chunk_index := Vector3i(WorldMap.idiv(cx + 1, WorldMap.CHUNK_TILES), 0, WorldMap.idiv(77, WorldMap.CHUNK_TILES))
	var has_static_collider := false
	var target_chunk_nodes: Array = chunk_world._chunks.get(chunk_index, [])
	for node in target_chunk_nodes:
		if node is StaticBody3D:
			for child in (node as StaticBody3D).get_children():
				if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
					has_static_collider = true
	if not has_static_collider:
		failures.append("settled rubble chunk has no merged static collider")
	var drive_tiles: Array[Vector3i] = []
	for x in range(cx - 3, cx + 4):
		for z in range(68, 84):
			for y in range(WorldMap.FLOOR_TOP, WorldMap.FLOOR_TOP + 8):
				var cell := Vector3i(x, y, z)
				map.clear_tile(cell)
				drive_tiles.append(cell)
	for x in range(cx, cx + 3):
		for z in range(74, 77):
			var height := 5 if x == cx + 1 and z == 75 else (2 if absi(x - (cx + 1)) + absi(z - 75) == 1 else 1)
			for layer in height:
				var cell := Vector3i(x, WorldMap.FLOOR_TOP + layer, z)
				map.write_rubble(cell)
				drive_tiles.append(cell)
	chunk_world.rebuild_tiles(drive_tiles)
	await process_frame
	tank.global_position = Vector3(cx + 1.5, WorldMap.FLOOR_TOP, 82.0)
	tank.facing = Vector3(0, 0, -1)
	tank._heading = 0
	tank.rotation = Vector3.ZERO
	await process_frame
	var peak_y := tank.global_position.y
	var peak_tilt := 0.0
	Input.action_press("move_forward")
	for _frame in 55:
		await physics_frame
		peak_y = maxf(peak_y, tank.global_position.y)
		peak_tilt = maxf(peak_tilt, absf(tank.rotation.x))
	Input.action_release("move_forward")
	if peak_y < WorldMap.FLOOR_TOP + 0.35:
		failures.append("real tank did not climb the rubble heap (peak y %.2f)" % peak_y)
	if peak_tilt < 0.08:
		failures.append("real tank did not tilt over the heap (peak %.3f rad)" % peak_tilt)
	if 82.0 - tank.global_position.z < 4.0:
		failures.append("real tank got stuck on the rubble heap")
	arena.free()

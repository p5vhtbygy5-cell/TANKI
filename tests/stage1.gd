extends SceneTree
## Headless rules for the stage-1 arena.
## Run: godot --headless --path . --script res://tests/stage1.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures: PackedStringArray = []
	_check_mask(failures)
	_check_shot(failures)
	_check_layout(failures)
	_check_hitscan(failures)
	_check_mesh(failures)
	_check_open_side(failures)
	if not failures.is_empty():
		_fail(failures)
		return
	await _check_drive(failures)
	if not failures.is_empty():
		_fail(failures)
		return
	await _check_play(failures)
	if failures.is_empty():
		print("STAGE1_OK")
		quit(0)
		return
	_fail(failures)


func _fail(failures: PackedStringArray) -> void:
	for failure in failures:
		push_error("STAGE1 FAIL: " + failure)
	quit(1)


func _check_play(failures: PackedStringArray) -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var arena := packed.instantiate()
	root.add_child(arena)
	var front := Vector3i(19, 4, 29)
	if arena.map.stored_type(front) != WorldMap.Type.BRICK:
		failures.append("playable arena is not facing a brick tile")
		arena.free()
		return
	var before: int = arena.map.occupancy_mask(WorldMap.block_of(front))
	arena.get_node("Tank").try_fire()
	for _frame in 50:
		await physics_frame
	if arena.map.stored_type(front) == WorldMap.Type.BRICK and arena.map.occupancy_mask(WorldMap.block_of(front)) == before:
		failures.append("a shot at the front wall did not remove brick")
	if arena.map.rubble_count < 1:
		failures.append("a shot did not leave a rubble tile")
	arena.free()


func _check_drive(failures: PackedStringArray) -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	var arena := packed.instantiate()
	root.add_child(arena)
	var tank := arena.get_node("Tank")
	var origin: Vector3 = tank.global_position
	Input.action_press("move_forward")
	for _frame in 8:
		await physics_frame
	Input.action_release("move_forward")
	if tank.facing.z > -0.9:
		failures.append("forward turned the tank; facing %s" % tank.facing)
	if tank.global_position.z >= origin.z - 0.05:
		failures.append("forward did not drive along the heading")
	var after_forward: Vector3 = tank.global_position
	Input.action_press("move_back")
	for _frame in 8:
		await physics_frame
	Input.action_release("move_back")
	if tank.facing.z > -0.9:
		failures.append("reverse turned the tank; facing %s" % tank.facing)
	if tank.global_position.z <= after_forward.z + 0.05:
		failures.append("reverse did not drive straight back")
	var parked: Vector3 = tank.global_position
	Input.action_press("move_left")
	await physics_frame
	Input.action_release("move_left")
	for _frame in 20:
		await physics_frame
	if tank.facing.x > -0.9:
		failures.append("a left tap did not yaw 90°; facing %s" % tank.facing)
	if tank.global_position.distance_to(parked) > 0.08:
		failures.append("a turn in place moved the tank")
	if _action_has_key("move_forward", KEY_UP) or _action_has_key("move_back", KEY_DOWN):
		failures.append("arrow keys still drive the tank")
	if _action_has_key("move_left", KEY_LEFT) or _action_has_key("move_right", KEY_RIGHT):
		failures.append("side arrows still turn the tank")
	if not _action_has_key("pitch_up", KEY_UP) or not _action_has_key("pitch_down", KEY_DOWN):
		failures.append("Arrow Up/Down are not bound to the barrel")
	if not _action_has_key("move_forward", KEY_W) or not _action_has_key("move_back", KEY_S):
		failures.append("WASD no longer drives")
	for stale in [KEY_Q, KEY_E, KEY_R, KEY_F]:
		if _action_has_key("pitch_up", stale) or _action_has_key("pitch_down", stale):
			failures.append("Q/E/R/F still pitch the barrel")
	var barrel: Node3D = tank.get_node("Turret/BarrelPivot")
	var before_pitch := barrel.rotation.x
	var pitched: Vector3 = tank.global_position
	Input.action_press("pitch_up")
	for _frame in 8:
		await physics_frame
	Input.action_release("pitch_up")
	if barrel.rotation.x >= before_pitch - 0.04:
		failures.append("holding raise-barrel did not pitch the gun up")
	if tank.global_position.distance_to(pitched) > 0.08:
		failures.append("raising the barrel drove the tank")
	arena.free()


func _check_mask(failures: PackedStringArray) -> void:
	var map := WorldMap.new()
	var block := Vector3i(4, 1, 4)
	map.set_full_block(block, WorldMap.Type.BRICK)
	if map.occupancy_mask(block) != WorldMap.FULL_MASK:
		failures.append("full block mask is not 27 bits")
	var tile := Vector3i(12, 3, 12)
	if WorldMap.block_of(tile) != block:
		failures.append("tile (12,3,12) is not block (4,1,4)")
	map.clear_tile(tile)
	var bit := WorldMap.bit_of(tile)
	if map.occupancy_mask(block) != (WorldMap.FULL_MASK ^ (1 << bit)):
		failures.append("clearing one tile did not drop a single mask bit")
	if map.stored_type(tile) != WorldMap.Type.EMPTY:
		failures.append("cleared tile is still stored")


func _check_shot(failures: PackedStringArray) -> void:
	var first := _target_map()
	var second := _target_map()
	var hit := Vector3i(7, 4, 8)
	var before := first.occupancy_mask(Vector3i(2, 1, 2))
	var plan_a := first.plan_shot(hit)
	if first.occupancy_mask(Vector3i(2, 1, 2)) != before:
		failures.append("plan_shot mutated the map")
	var plan_b := second.plan_shot(hit)
	if not _same(plan_a["cleared"], plan_b["cleared"]) or not _same(plan_a["rubble"], plan_b["rubble"]):
		failures.append("two maps did not plan the same rubble")
		return
	var cleared: Array = plan_a["cleared"]
	if cleared.is_empty() or not _contains(cleared, hit):
		failures.append("face hit did not clear the struck tile")
		return
	if cleared.size() < 2:
		failures.append("blast cleared a single tile; radius is missing")
	if _contains(cleared, Vector3i(7, 4, 6)):
		failures.append("blast reached the opposite face of the block")
	if _contains(cleared, Vector3i(8, 4, 9)):
		failures.append("blast cleared a steel tile")
	first.apply_plan(plan_a)
	second.apply_plan(plan_b)
	for cell in cleared:
		if first.stored_type(cell) == WorldMap.Type.BRICK or second.stored_type(cell) == WorldMap.Type.BRICK:
			failures.append("cleared tile stayed brick at %s" % cell)
			return
		if first.stored_type(cell) != second.stored_type(cell):
			failures.append("maps diverged on cleared tile %s" % cell)
			return
	var rubble: Array = plan_a["rubble"]
	var unique: Dictionary = {}
	for cell in rubble:
		unique[cell] = true
		if first.stored_type(cell) != WorldMap.Type.RUBBLE or second.stored_type(cell) != WorldMap.Type.RUBBLE:
			failures.append("rubble tile missing at %s" % cell)
			return
	if unique.size() != rubble.size():
		failures.append("rubble rests overlap (%d unique of %d)" % [unique.size(), rubble.size()])
	if first.rubble_count != rubble.size():
		failures.append("rubble count %d != rests %d" % [first.rubble_count, rubble.size()])
	if first.stored_type(Vector3i(8, 4, 9)) != WorldMap.Type.STEEL:
		failures.append("steel tile changed")
	if first.stored_type(Vector3i(7, 4, 6)) != WorldMap.Type.BRICK:
		failures.append("far brick tile was removed")
	var floor_hit := first.plan_shot(Vector3i(5, 1, 5))
	if not (floor_hit["cleared"] as Array).is_empty():
		failures.append("floor accepted a blast")
	var steel_plan := first.plan_shot(Vector3i(8, 4, 9))
	if not (steel_plan["cleared"] as Array).is_empty():
		failures.append("steel accepted a blast")


func _check_layout(failures: PackedStringArray) -> void:
	if ArenaLayout.ROWS.size() != WorldMap.ARENA_BLOCKS:
		failures.append("arena row count is not 13")
	for row in ArenaLayout.ROWS:
		if row.length() != WorldMap.ARENA_BLOCKS:
			failures.append("arena row \"%s\" is not 13 wide" % row)
	var map := WorldMap.new()
	ArenaLayout.paint(map)
	for x in [18, 19]:
		for z in [35, 36]:
			for y in [3, 4]:
				if map.is_solid(Vector3i(x, y, z)):
					failures.append("spawn footprint is blocked at %s" % Vector3i(x, y, z))
	if map.stored_type(Vector3i(19, 4, 29)) != WorldMap.Type.BRICK:
		failures.append("the wall in front of the spawn is not brick")
	var spawn := ArenaLayout.spawn_position()
	if not is_equal_approx(spawn.x, 19.0 * WorldMap.TILE_SIZE):
		failures.append("spawn is off the tile grid")


func _check_open_side(failures: PackedStringArray) -> void:
	var map := WorldMap.new()
	map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	var hit := Vector3i(7, 4, 8)
	var plan := map.plan_shot(hit, Vector3i(0, 0, 1))
	var rubble: Array = plan["rubble"]
	var toward := 0
	for cell in rubble:
		if cell.z > hit.z:
			toward += 1
	if rubble.is_empty() or toward * 2 < rubble.size():
		failures.append("rubble did not settle on the open side of the wall")


func _check_hitscan(failures: PackedStringArray) -> void:
	var map := WorldMap.new()
	map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	var origin := Vector3(3.75, 2.25, 6.0)
	var hit := Hitscan.raycast(map, origin, Vector3(0, 0, -1), 8.0)
	if not bool(hit["hit"]) or hit["tile"] != Vector3i(7, 4, 8):
		failures.append("ray did not strike tile (7,4,8), got %s" % hit["tile"])


func _check_mesh(failures: PackedStringArray) -> void:
	var alone := {Vector3i(0, 3, 0): WorldMap.Type.BRICK}
	var one := _mesh(alone)
	if _index_count(one) != 36:
		failures.append("one tile meshed %d indices, expected 36" % _index_count(one))
	if not _faces_out(one):
		failures.append("one tile has an inward face")
	var stacked := {
		Vector3i(0, 3, 0): WorldMap.Type.BRICK,
		Vector3i(0, 4, 0): WorldMap.Type.BRICK,
	}
	var pair := _mesh(stacked)
	if _index_count(pair) != 36:
		failures.append("stacked tiles meshed %d indices, expected 36 after greedy cull" % _index_count(pair))
	if not _faces_out(pair):
		failures.append("stacked tiles have an inward face")
	var gapped := {
		Vector3i(0, 3, 0): WorldMap.Type.BRICK,
		Vector3i(0, 5, 0): WorldMap.Type.BRICK,
	}
	if _index_count(_mesh(gapped)) != 72:
		failures.append("separated tiles meshed %d indices, expected 72" % _index_count(_mesh(gapped)))


func _target_map() -> WorldMap:
	var map := WorldMap.new()
	map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	map.set_full_block(Vector3i(2, 1, 3), WorldMap.Type.STEEL)
	map.set_full_block(Vector3i(1, 0, 1), WorldMap.Type.FLOOR)
	return map


func _mesh(solid: Dictionary) -> ArrayMesh:
	return ChunkMesher.build(func(tile: Vector3i) -> int:
		return int(solid.get(tile, 0))
	, Vector3i.ZERO, Vector3i(4, 8, 4), WorldMap.Type.BRICK, WorldMap.TILE_SIZE)


func _index_count(mesh: ArrayMesh) -> int:
	if mesh == null:
		return -1
	var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	return indices.size()


func _faces_out(mesh: ArrayMesh) -> bool:
	if mesh == null:
		return false
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var cursor := 0
	while cursor < indices.size():
		var a := verts[indices[cursor]]
		var b := verts[indices[cursor + 1]]
		var c := verts[indices[cursor + 2]]
		if (b - a).cross(c - a).dot(normals[indices[cursor]]) <= 0.00001:
			return false
		cursor += 3
	return true


func _same(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		if a[i] != b[i]:
			return false
	return true


func _contains(cells: Array, tile: Vector3i) -> bool:
	for cell in cells:
		if cell == tile:
			return true
	return false


func _action_has_key(action: String, key: Key) -> bool:
	if not InputMap.has_action(action):
		return false
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (event as InputEventKey).physical_keycode == key:
			return true
	return false

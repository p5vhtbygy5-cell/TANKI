extends SceneTree
## Headless rules for the stage-1 arena.
## Run: godot --headless --path . --script res://tests/stage1.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures: PackedStringArray = []
	_check_mask(failures)
	_check_catalog(failures)
	_check_shot(failures)
	_check_penetration(failures)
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
	var tank := arena.get_node("Tank")
	if tank.get_node_or_null("Turret/BarrelPivot/Aim") == null:
		failures.append("barrel has no aiming line")
	if tank.get_node("Turret/BarrelPivot/Aim").get_child_count() < 4:
		failures.append("aiming line is shorter than a few metres")
	if arena.get_tree().get_nodes_in_group("target_tank").size() < 2:
		failures.append("arena is missing dummy tanks")
	var muzzle: Node3D = tank.get_node("Turret/BarrelPivot/Muzzle")
	var direction: Vector3 = (-tank.get_node("Turret/BarrelPivot").global_transform.basis.z).normalized()
	var sight := Hitscan.raycast(arena.map, muzzle.global_position, direction, Tuning.PROJECTILE_RANGE)
	if not bool(sight["hit"]) or arena.map.stored_type(sight["tile"]) != WorldMap.Type.BRICK:
		failures.append("the barrel is not aimed at brick, hit %s" % sight)
		arena.free()
		return
	var front: Vector3i = sight["tile"]
	var region := _region_count(arena.map, front, sight["normal"], 1)
	tank.try_fire()
	for _frame in 80:
		await physics_frame
	if arena.map.stored_type(front) == WorldMap.Type.BRICK:
		failures.append("a shot at the front wall did not remove the struck brick")
	if arena.map.rubble_count < 1:
		failures.append("a shot did not leave a rubble tile")
	if _region_count(arena.map, front, sight["normal"], 1) > region:
		failures.append("the shot increased the solid count in the destroyed region")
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
	Input.action_press("move_right")
	await physics_frame
	Input.action_release("move_right")
	for _frame in 20:
		await physics_frame
	if tank.facing.z > -0.9:
		failures.append("a right tap did not return the tank to -Z; facing %s" % tank.facing)
	var heap_from: Vector3 = tank.global_position
	var hx := floori(heap_from.x / WorldMap.TILE_SIZE)
	var hz := floori(heap_from.z / WorldMap.TILE_SIZE)
	for i in 8:
		for side in [-1, 0, 1]:
			arena.map.write_rubble(Vector3i(hx + side, WorldMap.FLOOR_TOP, hz - 3 - i))
	var scatter: Array[Vector3i] = arena.map.plan_ground_rubble(Vector3i(hx, WorldMap.FLOOR_TOP, hz - 4), 12, Vector3i(0, 0, -1))
	for cell in scatter:
		arena.map.write_rubble(cell)
		if cell.y < WorldMap.FLOOR_TOP:
			failures.append("shatter rubble fell below the ground at %s" % cell)
	Input.action_press("move_forward")
	for _frame in 40:
		await physics_frame
	Input.action_release("move_forward")
	if heap_from.z - tank.global_position.z < 4.0:
		failures.append("tank got stuck on rubble; moved %.2f m" % (heap_from.z - tank.global_position.z))
	var stopped: Vector3 = tank.global_position
	var bx := floori(stopped.x / WorldMap.TILE_SIZE)
	var bz := floori(stopped.z / WorldMap.TILE_SIZE)
	for side in [-1, 0, 1]:
		for y in [WorldMap.FLOOR_TOP, WorldMap.FLOOR_TOP + 1]:
			arena.map.set_tile(Vector3i(bx + side, y, bz - 4), WorldMap.Type.BRICK)
	Input.action_press("move_forward")
	for _frame in 20:
		await physics_frame
	Input.action_release("move_forward")
	if stopped.z - tank.global_position.z > 2.4:
		failures.append("a brick wall did not stop the tank")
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
	var before_aim: Vector3 = (-barrel.global_transform.basis.z).normalized()
	var pitched: Vector3 = tank.global_position
	Input.action_press("pitch_up")
	for _frame in 8:
		await physics_frame
	Input.action_release("pitch_up")
	var after_aim: Vector3 = (-barrel.global_transform.basis.z).normalized()
	if after_aim.y <= before_aim.y + 0.02:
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


func _check_catalog(failures: PackedStringArray) -> void:
	if BlockCatalog.mask(BlockCatalog.Shape.FULL) != WorldMap.FULL_MASK:
		failures.append("full shape is not 27 tiles")
	if _bit_count(BlockCatalog.mask(BlockCatalog.Shape.PILLAR)) != 3:
		failures.append("pillar is not a 3-tile column")
	if BlockCatalog.mask(BlockCatalog.Shape.STAIRS) == WorldMap.FULL_MASK:
		failures.append("stairs filled the whole block")
	if BlockCatalog.mask(BlockCatalog.Shape.CORNER) == WorldMap.FULL_MASK:
		failures.append("corner filled the whole block")
	if BlockCatalog.mask(BlockCatalog.Shape.DAMAGED) == WorldMap.FULL_MASK:
		failures.append("damaged shape is still a full block")
	var map := WorldMap.new()
	map.set_shaped_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK, BlockCatalog.Shape.PILLAR)
	if map.stored_type(Vector3i(7, 4, 7)) != WorldMap.Type.BRICK:
		failures.append("pillar missed its center tile")
	if map.stored_type(Vector3i(6, 4, 7)) != WorldMap.Type.EMPTY:
		failures.append("pillar filled a side tile")


func _check_shot(failures: PackedStringArray) -> void:
	var first := _target_map()
	var second := _target_map()
	first.set_tile(Vector3i(7, 4, 5), WorldMap.Type.BRICK)
	second.set_tile(Vector3i(7, 4, 5), WorldMap.Type.BRICK)
	var hit := Vector3i(7, 4, 8)
	var normal := Vector3i(0, 0, 1)
	var before := first.occupancy_mask(Vector3i(2, 1, 2))
	var before_solids := _count_box(first, Vector3i(6, 3, 5), Vector3i(8, 5, 8))
	var plan_a := first.plan_shot(hit, normal, 1)
	if first.occupancy_mask(Vector3i(2, 1, 2)) != before:
		failures.append("plan_shot mutated the map")
	var plan_b := second.plan_shot(hit, normal, 1)
	if not _same(plan_a["cleared"], plan_b["cleared"]) or not _same(plan_a["rubble"], plan_b["rubble"]):
		failures.append("two maps did not plan the same rubble")
		return
	var cleared: Array = plan_a["cleared"]
	if cleared.is_empty() or not _contains(cleared, hit):
		failures.append("face hit did not clear the struck tile")
		return
	if cleared.size() < 5:
		failures.append("level 1 crater is smaller than its chipped 3 m rim")
	if _contains(cleared, Vector3i(7, 4, 5)):
		failures.append("blast dug deeper than 3 m")
	if _contains(cleared, Vector3i(8, 4, 9)):
		failures.append("blast cleared a steel tile")
	first.apply_plan(plan_a)
	second.apply_plan(plan_b)
	var rubble: Array = plan_a["rubble"]
	for cell in cleared:
		var kind := first.stored_type(cell)
		if _contains(rubble, cell):
			if kind != WorldMap.Type.RUBBLE:
				failures.append("rubble heap missing at %s" % cell)
				return
		elif kind != WorldMap.Type.EMPTY or second.stored_type(cell) != WorldMap.Type.EMPTY:
			failures.append("destroyed tile was refilled at %s" % cell)
			return
	if _count_box(first, Vector3i(6, 3, 5), Vector3i(8, 5, 8)) > before_solids:
		failures.append("destroying a wall section increased the solid-tile count")
	var unique: Dictionary = {}
	for cell in rubble:
		unique[cell] = true
		if cell.y < WorldMap.FLOOR_TOP:
			failures.append("rubble stacked below the floor at %s" % cell)
			return
		if first.stored_type(cell) != WorldMap.Type.RUBBLE or second.stored_type(cell) != WorldMap.Type.RUBBLE:
			failures.append("rubble tile missing at %s" % cell)
			return
	if unique.size() != rubble.size():
		failures.append("rubble rests overlap (%d unique of %d)" % [unique.size(), rubble.size()])
	if first.rubble_count != rubble.size():
		failures.append("rubble count %d != rests %d" % [first.rubble_count, rubble.size()])
	if first.stored_type(Vector3i(8, 4, 9)) != WorldMap.Type.STEEL:
		failures.append("steel tile changed")
	if first.stored_type(Vector3i(7, 4, 5)) != WorldMap.Type.BRICK:
		failures.append("brick beyond the 3 m depth was removed")
	var floor_hit := first.plan_shot(Vector3i(5, 1, 5), normal, 3)
	if not (floor_hit["cleared"] as Array).is_empty():
		failures.append("floor accepted a blast")
	var steel_plan := first.plan_shot(Vector3i(8, 4, 9), normal, 1)
	if not (steel_plan["cleared"] as Array).is_empty():
		failures.append("level 1 steel accepted a blast")
	var again := first.plan_ground_rubble(Vector3i(7, WorldMap.FLOOR_TOP, 12), 6, normal)
	var twin := second.plan_ground_rubble(Vector3i(7, WorldMap.FLOOR_TOP, 12), 6, normal)
	if not _same(again, twin):
		failures.append("tank-scatter rubble was not deterministic")
	var stack := WorldMap.new()
	stack.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	stack.set_full_block(Vector3i(2, 2, 2), WorldMap.Type.BRICK)
	var dropped := stack.plan_shot(Vector3i(7, 4, 8), Vector3i(0, 0, 1), 1)
	if not _contains(dropped["cleared"], Vector3i(7, 6, 7)):
		failures.append("a block left without support did not fall")
	stack.apply_plan(dropped)
	if stack.stored_type(Vector3i(7, 6, 7)) == WorldMap.Type.BRICK:
		failures.append("fallen block remained solid in its old air cell")
	if stack.stored_type(Vector3i(7, 3, 7)) != WorldMap.Type.RUBBLE:
		failures.append("fallen block did not become ground rubble")


func _check_penetration(failures: PackedStringArray) -> void:
	var map := WorldMap.new()
	map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.STONE)
	var hit := Vector3i(7, 4, 8)
	var normal := Vector3i(0, 0, 1)
	if not (map.plan_shot(hit, normal, 1)["cleared"] as Array).is_empty():
		failures.append("level 1 broke stone")
	var stone := map.plan_shot(hit, normal, 2)
	if (stone["cleared"] as Array).is_empty() or not _contains(stone["cleared"], hit):
		failures.append("level 2 did not break stone")
	for x in range(3, 7):
		map.set_full_block(Vector3i(x, 1, 2), WorldMap.Type.STEEL)
	var steel_hit := Vector3i(13, 4, 8)
	if not (map.plan_shot(steel_hit, normal, 2)["cleared"] as Array).is_empty():
		failures.append("level 2 broke steel")
	var steel := map.plan_shot(steel_hit, normal, 3)
	var steel_cleared: Array = steel["cleared"]
	if steel_cleared.is_empty():
		failures.append("level 3 did not break steel")
	var x_span := 0
	for cell in steel_cleared:
		x_span = maxi(x_span, absi(cell.x - steel_hit.x))
	if x_span < 4:
		failures.append("level 3 hole is smaller than 9 m across the face")
	for x in range(1, 5):
		map.set_full_block(Vector3i(x, 1, 4), WorldMap.Type.BUSH)
	var bush_hit := Vector3i(7, 4, 14)
	var bush := map.plan_shot(bush_hit, normal, 3)
	var bush_cleared: Array = bush["cleared"]
	if not bush_cleared.is_empty():
		failures.append("a shell plan cleared bush tiles")
	if map.stored_type(bush_hit) != WorldMap.Type.BUSH:
		failures.append("shot planning changed the bush tile")


func _check_layout(failures: PackedStringArray) -> void:
	var bush_map := WorldMap.new()
	bush_map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BUSH)
	if bush_map.blocks_tank(Vector3i(7, 4, 7)):
		failures.append("bush blocked a tank")
	if not is_equal_approx(WorldMap.TILE_SIZE, 1.0):
		failures.append("tile size is not 1 m")
	if WorldMap.TILE_MAX + 1 < 250:
		failures.append("arena is shorter than 250 m")
	var map := WorldMap.new()
	ArenaLayout.paint(map)
	var spawn := ArenaLayout.SPAWN_TILE
	for x in range(spawn.x - 2, spawn.x + 3):
		for z in range(spawn.z - 8, spawn.z + 4):
			for y in [3, 4, 5]:
				if map.blocks_tank(Vector3i(x, y, z)):
					failures.append("spawn lane is blocked at %s" % Vector3i(x, y, z))
	var saw := {"brick": false, "stone": false, "steel": false, "bush": false, "water": false, "ice": false, "eagle": false}
	var tall := 0
	for x in WorldMap.ARENA_BLOCKS:
		for z in WorldMap.ARENA_BLOCKS:
			for level in 10:
				var sample := Vector3i(x * 3 + 1, WorldMap.FLOOR_TOP + level * 3, z * 3 + 1)
				var kind := map.stored_type(sample)
				if kind == WorldMap.Type.BRICK:
					saw["brick"] = true
				elif kind == WorldMap.Type.STONE:
					saw["stone"] = true
				elif kind == WorldMap.Type.STEEL:
					saw["steel"] = true
				elif kind == WorldMap.Type.BUSH:
					saw["bush"] = true
				elif kind == WorldMap.Type.WATER:
					saw["water"] = true
				elif kind == WorldMap.Type.ICE:
					saw["ice"] = true
				elif kind == WorldMap.Type.EAGLE:
					saw["eagle"] = true
				if kind != WorldMap.Type.EMPTY and kind != WorldMap.Type.FLOOR and level >= 8:
					tall += 1
	for name in ["brick", "stone", "steel", "bush", "water", "ice", "eagle"]:
		if not bool(saw[name]):
			failures.append("arena is missing %s" % name)
	if tall < 1:
		failures.append("no wall reaches about 27 m")
	_assert_supported(map, failures)
	var front := spawn.z
	while front > 0 and not map.blocks_tank(Vector3i(spawn.x, 4, front)):
		front -= 1
	var back := spawn.z
	while back < WorldMap.TILE_MAX and not map.blocks_tank(Vector3i(spawn.x, 4, back)):
		back += 1
	if back - front < 100:
		failures.append("open stretch is %d m, wanted about 100" % (back - front))
	var at := ArenaLayout.spawn_position()
	if not is_equal_approx(at.x, float(spawn.x) * WorldMap.TILE_SIZE):
		failures.append("spawn is off the tile grid")


func _check_open_side(failures: PackedStringArray) -> void:
	var map := WorldMap.new()
	map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	var hit := Vector3i(7, 4, 8)
	var plan := map.plan_shot(hit, Vector3i(0, 0, 1))
	var rubble: Array = plan["rubble"]
	var cleared: Array = plan["cleared"]
	var footprint: Dictionary = {}
	for cell in cleared:
		footprint[Vector2i(cell.x, cell.z)] = true
	if rubble.is_empty():
		failures.append("the hole left no rubble heap")
		return
	for cell in rubble:
		if absi(cell.x - hit.x) > 5 or absi(cell.z - hit.z) > 5 or cell.y < WorldMap.FLOOR_TOP:
			failures.append("rubble heap spread outside its crater area at %s" % cell)
			return
	var neighbors := 0
	var peak := WorldMap.FLOOR_TOP
	for cell in rubble:
		if cell.x != hit.x or cell.z != hit.z:
			neighbors += 1
		peak = maxi(peak, cell.y)
	if neighbors == 0 or peak == WorldMap.FLOOR_TOP:
		failures.append("rubble heap did not spread and rise above neighboring tiles")


func _check_hitscan(failures: PackedStringArray) -> void:
	var map := WorldMap.new()
	map.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.BRICK)
	var origin := Vector3(7.5, 4.5, 12.0)
	var hit := Hitscan.raycast(map, origin, Vector3(0, 0, -1), 8.0)
	if not bool(hit["hit"]) or hit["tile"] != Vector3i(7, 4, 8):
		failures.append("ray did not strike tile (7,4,8), got %s" % hit["tile"])
	var water := WorldMap.new()
	water.set_full_block(Vector3i(2, 1, 2), WorldMap.Type.WATER)
	water.set_full_block(Vector3i(2, 1, 1), WorldMap.Type.EAGLE)
	var through := Hitscan.raycast(water, origin, Vector3(0, 0, -1), 8.0)
	if not bool(through["hit"]) or through["tile"] != Vector3i(7, 4, 5):
		failures.append("shell did not fly through water onto the eagle, got %s" % through["tile"])


func _check_mesh(failures: PackedStringArray) -> void:
	var alone := {Vector3i(0, 3, 0): WorldMap.Type.BRICK}
	var one := _mesh(alone)
	if _index_count(one) != 36:
		failures.append("one atlas-mapped tile meshed %d indices, expected 36" % _index_count(one))
	if not _faces_out(one):
		failures.append("one tile has an inward face")
	var stacked := {
		Vector3i(0, 3, 0): WorldMap.Type.BRICK,
		Vector3i(0, 4, 0): WorldMap.Type.BRICK,
	}
	var pair := _mesh(stacked)
	if _index_count(pair) != 60:
		failures.append("stacked atlas-mapped tiles meshed %d indices, expected 60 after shared-face culling" % _index_count(pair))
	var inset := false
	var tile_verts: PackedVector3Array = one.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for vert in tile_verts:
		if vert.x > 0.02 and vert.x < WorldMap.TILE_SIZE * 0.2:
			inset = true
	if not inset:
		failures.append("tile cube has no gap inset")
	if not _faces_out(pair):
		failures.append("stacked tiles have an inward face")
	var gapped := {
		Vector3i(0, 3, 0): WorldMap.Type.BRICK,
		Vector3i(0, 5, 0): WorldMap.Type.BRICK,
	}
	if _index_count(_mesh(gapped)) != 72:
		failures.append("separated atlas-mapped tiles meshed %d indices, expected 72" % _index_count(_mesh(gapped)))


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
		# Clockwise from outside: the triangle normal points inward, the stored normal outward.
		if (b - a).cross(c - a).dot(normals[indices[cursor]]) >= -0.00001:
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


func _bit_count(bits: int) -> int:
	var count := 0
	var rest := bits
	while rest != 0:
		count += rest & 1
		rest >>= 1
	return count


func _assert_supported(map: WorldMap, failures: PackedStringArray) -> void:
	for x in WorldMap.ARENA_BLOCKS:
		for z in WorldMap.ARENA_BLOCKS:
			for y in 12:
				var block := Vector3i(x, y, z)
				var bits := map.occupancy_mask(block)
				if bits == 0:
					continue
				for bit in 27:
					if (bits & (1 << bit)) == 0:
						continue
					var tile := Vector3i(
						x * 3 + bit % 3,
						y * 3 + WorldMap.idiv(bit, 3) % 3,
						z * 3 + WorldMap.idiv(bit, 9),
					)
					if tile.y <= WorldMap.FLOOR_TOP:
						continue
					if map.stored_type(tile) == WorldMap.Type.RUBBLE:
						continue
					var under := map.stored_type(tile + Vector3i(0, -1, 0))
					if under == WorldMap.Type.EMPTY or under == WorldMap.Type.RUBBLE:
						failures.append("unsupported tile at %s" % tile)
						return


func _count_box(map: WorldMap, lo: Vector3i, hi: Vector3i) -> int:
	var count := 0
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				if map.is_solid(Vector3i(x, y, z)):
					count += 1
	return count


func _region_count(map: WorldMap, hit: Vector3i, normal: Vector3i, level: int) -> int:
	var size := WorldMap.hole_size(WorldMap.Type.BRICK, level)
	var axis := 0
	if absi(normal.y) >= absi(normal.x) and absi(normal.y) >= absi(normal.z):
		axis = 1
	elif absi(normal.z) > absi(normal.x):
		axis = 2
	var u_axis := (axis + 1) % 3
	var v_axis := (axis + 2) % 3
	var start := -int(size / 2)
	var count := 0
	for u in size:
		for v in size:
			for depth in WorldMap.HOLE_DEPTH:
				var tile := hit
				tile[u_axis] += start + u
				tile[v_axis] += start + v
				tile[axis] += -normal[axis] * depth
				if map.is_solid(tile):
					count += 1
	return count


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

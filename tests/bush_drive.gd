extends SceneTree
## Runtime regressions for driving through and shooting through arena bushes.
## Run: godot --headless --path . --script res://tests/bush_drive.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures: PackedStringArray = []
	var packed := load("res://scenes/main.tscn") as PackedScene
	var arena := packed.instantiate()
	root.add_child(arena)
	await process_frame
	await physics_frame
	var tank := arena.get_node("Tank")
	# The west edge of the first real arena bush cluster. Move north through it.
	tank.global_position = Vector3(110.0, WorldMap.FLOOR_TOP, 66.0)
	tank.facing = Vector3(0, 0, -1)
	tank._heading = 0
	tank.rotation.y = 0.0
	var bush_before := 0
	for x in range(108, 114):
		for y in range(WorldMap.FLOOR_TOP, WorldMap.FLOOR_TOP + 6):
			for z in range(54, 60):
				if arena.map.stored_type(Vector3i(x, y, z)) == WorldMap.Type.BUSH:
					bush_before += 1
	if bush_before == 0:
		failures.append("real arena bush fixture is empty")
	Input.action_press("move_forward")
	for _frame in 240:
		await physics_frame
	Input.action_release("move_forward")
	if tank.global_position.z >= 54.0:
		failures.append("real tank stopped at bush; z %.2f (start 66.00)" % tank.global_position.z)
	# Fire along a bush row with a brick tile behind it. This uses Arena's spawn path.
	var wall_tile := Vector3i(110, 4, 50)
	arena.map.set_tile(wall_tile, WorldMap.Type.BRICK)
	var origin := Vector3(110.5, 4.5, 63.5)
	var projectile: Node3D = arena.spawn_projectile(origin, Vector3(0, 0, -1))
	for _frame in 100:
		await physics_frame
	var bush_after := 0
	for x in range(108, 114):
		for y in range(WorldMap.FLOOR_TOP, WorldMap.FLOOR_TOP + 6):
			for z in range(54, 60):
				if arena.map.stored_type(Vector3i(x, y, z)) == WorldMap.Type.BUSH:
					bush_after += 1
	if bush_after != bush_before:
		failures.append("shell changed bush occupancy: before %d after %d" % [bush_before, bush_after])
	if arena.map.stored_type(wall_tile) == WorldMap.Type.BRICK:
		failures.append("projectile did not continue through bushes to the brick wall")
	if is_instance_valid(projectile) and projectile.get_parent() != null:
		failures.append("projectile did not finish after reaching wall")
	arena.free()
	if failures.is_empty():
		print("BUSH_OK")
		quit(0)
		return
	for failure in failures:
		push_error("BUSH FAIL: " + failure)
	quit(1)

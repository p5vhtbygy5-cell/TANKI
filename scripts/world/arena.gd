extends Node3D
## Stage-1 test arena. The map data lives in WorldMap; this node is the view.

var map := WorldMap.new()
var ui: CanvasLayer
var _fancy := false
var _trauma := 0.0
var _camera_ready := false
var _chip: StandardMaterial3D
var _dust: StandardMaterial3D
var _spark: StandardMaterial3D
var _sway_clock := 0.0
var _sway_positions: Dictionary = {}
var _sway_energy: Dictionary = {}
var _debris_pool: Array[RigidBody3D] = []
var _active_debris_count := 0
var _chip_materials: Dictionary = {}


func _ready() -> void:
	var method := RenderingServer.get_current_rendering_method()
	_fancy = method != "gl_compatibility" and DisplayServer.get_name() != "headless"
	_install_input()
	_style_world()
	ArenaLayout.paint(map)
	var chunks := $Chunks as ChunkWorld
	chunks.map = map
	chunks.rebuild_all()
	ui = preload("res://scripts/ui/touch_controls.gd").new()
	ui.name = "TouchControls"
	add_child(ui)
	$Tank.setup(self, map, ui)
	_spawn_targets()
	_follow_camera(0.0)


func _process(delta: float) -> void:
	_follow_camera(delta)
	_sway_clock += delta
	if _sway_clock >= 0.1:
		_update_bush_sway(_sway_clock)
		_sway_clock = 0.0
	_trauma = maxf(_trauma - delta * 1.7, 0.0)
	if ui != null and ui.debug_open:
		ui.set_debug_text("FPS %d\nodłamki %d\ngruz %d\nmoc %d" % [
			Engine.get_frames_per_second(),
			_active_debris_count,
			map.rubble_count,
			int($Tank.shell_power),
		])


func _update_bush_sway(delta: float) -> void:
	var sway := PackedVector4Array()
	for node in get_tree().get_nodes_in_group("drivable_tank"):
		if not node is Node3D or not is_instance_valid(node):
			continue
		var tank := node as Node3D
		var key := tank.get_instance_id()
		var at := tank.global_position
		var previous: Vector3 = _sway_positions.get(key, at)
		_sway_positions[key] = at
		var tile_x := floori(at.x / WorldMap.TILE_SIZE)
		var tile_z := floori(at.z / WorldMap.TILE_SIZE)
		var near_bush := false
		for x in range(tile_x - 2, tile_x + 3):
			for z in range(tile_z - 2, tile_z + 3):
				for y in range(WorldMap.FLOOR_TOP + 1, WorldMap.FLOOR_TOP + 9):
					if map.stored_type(Vector3i(x, y, z)) == WorldMap.Type.BUSH:
						near_bush = true
						break
				if near_bush:
					break
			if near_bush:
				break
		var energy := float(_sway_energy.get(key, 0.0))
		if near_bush and at.distance_to(previous) > 0.012:
			energy = 1.0
		else:
			energy = maxf(energy - delta * 1.5, 0.0)
		_sway_energy[key] = energy
		if sway.size() < 6:
			sway.append(Vector4(at.x, at.y, at.z, energy))
	while sway.size() < 6:
		sway.append(Vector4.ZERO)
	($Chunks as ChunkWorld).set_sway_tanks(sway)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key := event as InputEventKey
	var code := key.physical_keycode if key.physical_keycode != 0 else key.keycode
	if code == KEY_F3:
		if ui != null:
			ui.toggle_debug()
		return
	if code == KEY_1 or code == KEY_2 or code == KEY_3:
		$Tank.set_shell_power(int(code - KEY_1) + 1)


func add_trauma(amount: float) -> void:
	_trauma = minf(_trauma + amount, 1.0)


func spawn_projectile(origin: Vector3, direction: Vector3) -> Node3D:
	var shot := preload("res://scripts/combat/projectile.gd").new()
	shot.direction = direction
	shot.map = map
	shot.arena = self
	shot.power = int($Tank.shell_power)
	shot.speed = Tuning.PROJECTILE_SPEED
	shot.max_distance = Tuning.PROJECTILE_RANGE
	add_child(shot)
	shot.global_position = origin + direction * 0.05
	shot.finished.connect(_on_projectile_finished)
	return shot


func muzzle_flash(at: Vector3, direction: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.4)
	light.light_energy = 6.0
	light.omni_range = 3.4
	light.shadow_enabled = false
	light.position = at
	$FX.add_child(light)
	var flash := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.34, 0.34, 0.34)
	flash.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.92, 0.6)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.7, 0.28)
	mat.emission_energy_multiplier = 4.0
	flash.material_override = mat
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flash.position = at
	$FX.add_child(flash)
	var tween := create_tween()
	tween.tween_interval(0.045)
	tween.tween_callback(func() -> void:
		if is_instance_valid(light):
			light.queue_free()
		if is_instance_valid(flash):
			flash.queue_free()
	)
	_puff(at + direction * 0.12, 4)


func nearest_target(origin: Vector3, direction: Vector3, max_distance: float) -> Dictionary:
	var best := -1.0
	var found: Node = null
	for node in get_tree().get_nodes_in_group("target_tank"):
		var tank := node as Node3D
		if tank == null or not is_instance_valid(tank):
			continue
		var distance: float = tank.ray_distance(origin, direction, max_distance)
		if distance < 0.0:
			continue
		if best < 0.0 or distance < best:
			best = distance
			found = tank
	if found == null:
		return {"hit": false}
	return {"hit": true, "distance": best, "tank": found}


func _on_projectile_finished(hit: Dictionary, at: Vector3) -> void:
	if not bool(hit.get("hit", false)):
		return
	if hit.get("tank") != null:
		_shatter_tank(hit["tank"], hit.get("normal", Vector3i(0, 0, 1)))
		return
	var tile: Vector3i = hit["tile"]
	var kind := map.stored_type(tile)
	var power := int(hit.get("power", 1))
	if not WorldMap.penetrates(kind, power):
		if kind == WorldMap.Type.STEEL or kind == WorldMap.Type.STONE:
			Sound.play("impact_steel")
			_spark_burst(at, hit["normal"])
			add_trauma(0.34)
		else:
			Sound.play("impact_blocked")
			_puff(at, 5)
			add_trauma(0.16)
		return
	var plan := map.plan_shot(tile, hit["normal"], power)
	var cleared: Array = plan["cleared"]
	if cleared.is_empty():
		Sound.play("impact_blocked")
		_spark_burst(at, hit["normal"])
		return
	var touched: Array[Vector3i] = []
	for cell in cleared:
		map.clear_tile(cell)
		touched.append(cell)
	var rests: Array = plan["rubble"]
	for cell in rests:
		touched.append(cell)
	_spill_rubble(cleared, rests, tile, hit["normal"], _chip_color(kind), plan.get("rubble_mat", {}))
	($Chunks as ChunkWorld).rebuild_tiles(touched)
	Sound.play("impact_brick")
	_puff(at, 14)
	add_trauma(0.48)


func _shatter_tank(tank: Node, normal: Vector3i) -> void:
	if tank == null or not is_instance_valid(tank):
		return
	var bits: Array = tank.world_voxels()
	var origin := Vector3i(
		floori(tank.global_position.x / WorldMap.TILE_SIZE),
		WorldMap.FLOOR_TOP,
		floori(tank.global_position.z / WorldMap.TILE_SIZE),
	)
	var rests := map.plan_ground_rubble(origin, bits.size(), normal)
	var sources: Array[Vector3i] = []
	for bit in bits:
		var at: Vector3 = bit["at"]
		sources.append(Vector3i(
			floori(at.x / WorldMap.TILE_SIZE),
			clampi(floori(at.y / WorldMap.TILE_SIZE), 0, WorldMap.HEIGHT_MAX),
			floori(at.z / WorldMap.TILE_SIZE),
		))
	_spill_rubble(sources, rests, origin, normal, Color(0.85, 0.62, 0.16), {}, WorldMap.Type.EAGLE)
	($Chunks as ChunkWorld).rebuild_tiles(rests)
	tank.queue_free()
	_puff(tank.global_position + Vector3.UP, 18)
	add_trauma(0.7)
	Sound.play("impact_brick")


func _spill_rubble(sources: Array, rests: Array, hit: Vector3i, normal: Vector3i, color: Color, mats: Dictionary = {}, fallback: int = WorldMap.Type.BRICK) -> void:
	var room := WorldMap.DEBRIS_BUDGET - _active_debris_count
	var limit := mini(sources.size(), rests.size())
	for i in limit:
		var rest: Vector3i = rests[i]
		var source: Vector3i = sources[i]
		if rest.y < 0:
			continue
		var material := int(mats.get(rest, fallback))
		if room > 0 and i < 48:
			map.conceal_rubble(rest, material)
			_launch_debris(source, rest, hit, normal, color)
			room -= 1
		else:
			map.write_rubble(rest, material)
			if i % 4 == 0:
				_cheap_chip(WorldMap.tile_center(source), color)
	for i in range(limit, rests.size()):
		var rest: Vector3i = rests[i]
		if rest.y >= 0:
			map.write_rubble(rest, int(mats.get(rest, fallback)))


func _launch_debris(source: Vector3i, rest: Vector3i, _hit: Vector3i, _normal: Vector3i = Vector3i.ZERO, color: Color = Color(0.7, 0.28, 0.14)) -> void:
	var body: RigidBody3D
	if _debris_pool.is_empty():
		body = RigidBody3D.new()
		body.mass = 0.3
		body.gravity_scale = 1.75
		body.linear_damp = 0.4
		body.angular_damp = 0.5
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.22
		var visual := MeshInstance3D.new()
		visual.mesh = box
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _fancy else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = box.size
		shape.shape = box_shape
		body.add_child(visual)
		body.add_child(shape)
		$Debris.add_child(body)
	else:
		body = _debris_pool.pop_back()
	var visual := body.get_child(0) as MeshInstance3D
	visual.material_override = _chip_material(color)
	body.collision_layer = 2
	body.collision_mask = 3
	body.freeze = false
	body.visible = true
	body.sleeping = false
	_active_debris_count += 1
	body.global_position = WorldMap.tile_center(source)
	body.global_transform = Transform3D(Basis.IDENTITY, body.global_position)
	var target := Vector3(
		float(rest.x) + 0.5,
		float(WorldMap.FLOOR_TOP) + (float(rest.y - WorldMap.FLOOR_TOP) + 0.5) * WorldMap.RUBBLE_HEIGHT,
		float(rest.z) + 0.5,
	)
	var displacement := target - body.global_position
	var away := Vector3(displacement.x, 0.0, displacement.z)
	var gravity := 9.8 * body.gravity_scale
	var hop := 4.0 + float(WorldMap.hash4(source.x, source.y, source.z, rest.x) % 4) * 0.25
	var discriminant := maxf(hop * hop - 2.0 * gravity * displacement.y, 0.0)
	var flight_time := maxf(Tuning.DEBRIS_LIFETIME, (hop + sqrt(discriminant)) / gravity)
	body.linear_velocity = away / flight_time + Vector3.UP * hop
	body.angular_velocity = Vector3(
		float(WorldMap.hash4(source.x, 1, source.z, 2) % 9) - 4.0,
		float(WorldMap.hash4(source.y, 3, rest.z, 4) % 9) - 4.0,
		float(WorldMap.hash4(rest.x, 5, source.y, 6) % 9) - 4.0,
	)
	var token := rest
	get_tree().create_timer(flight_time).timeout.connect(func() -> void:
		_settle_debris(token)
		if is_instance_valid(body):
			_release_debris(body)
	)


func _release_debris(body: RigidBody3D) -> void:
	if body == null or not is_instance_valid(body) or _debris_pool.has(body):
		return
	_active_debris_count = maxi(0, _active_debris_count - 1)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.collision_layer = 0
	body.collision_mask = 0
	body.freeze = true
	body.visible = false
	body.global_position = Vector3(0.0, -1000.0, 0.0)
	_debris_pool.append(body)


func _settle_debris(tile: Vector3i) -> void:
	if not map.reveal_rubble(tile):
		return
	($Chunks as ChunkWorld).rebuild_tiles([tile])


func _puff(at: Vector3, count: int) -> void:
	var mat := _dust_material()
	for i in count:
		var bit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.14
		bit.mesh = box
		bit.material_override = mat
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var jitter := Vector3(float((i * 3) % 5) - 2.0, float(i % 3) * 0.3, float((i * 5) % 5) - 2.0) * 0.06
		bit.position = at + jitter
		$FX.add_child(bit)
		var tween := create_tween()
		tween.tween_property(bit, "position", bit.position + Vector3(jitter.x, 0.4, jitter.z), 0.38)
		tween.parallel().tween_property(bit, "scale", Vector3(2.4, 2.4, 2.4), 0.38)
		tween.tween_callback(func() -> void:
			if is_instance_valid(bit):
				bit.queue_free()
		)


func _spark_burst(at: Vector3, normal: Vector3i) -> void:
	var n := Vector3(normal)
	if n.length_squared() < 0.01:
		n = Vector3.UP
	n = n.normalized()
	var mat := _spark_material()
	for i in 8:
		var bit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.08, 0.08, 0.16)
		bit.mesh = box
		bit.material_override = mat
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bit.position = at + n * 0.06
		$FX.add_child(bit)
		var side := Vector3(float((i % 3) - 1), float((i * 2) % 3) * 0.4, float((i % 5) - 2))
		var dest := at + n * (0.35 + 0.08 * i) + side * 0.12
		var tween := create_tween()
		tween.tween_property(bit, "position", dest, 0.16)
		tween.parallel().tween_property(bit, "scale", Vector3(0.2, 0.2, 0.2), 0.16)
		tween.tween_callback(func() -> void:
			if is_instance_valid(bit):
				bit.queue_free()
		)


func _follow_camera(delta: float) -> void:
	var tank := $Tank
	var cam := $Camera3D as Camera3D
	var ahead: Vector3 = -tank.global_transform.basis.z
	ahead.y = 0.0
	if ahead.length_squared() < 0.0001:
		ahead = tank.facing
	else:
		ahead = ahead.normalized()
	var look: Vector3 = tank.global_position + Vector3.UP * 1.5
	var desired: Vector3 = tank.global_position - ahead * 18.0 + Vector3.UP * 8.4
	if not _camera_ready:
		cam.global_position = desired
		_camera_ready = true
	else:
		var blend := 1.0 - exp(-4.2 * delta)
		cam.global_position = cam.global_position.lerp(desired, blend)
	var shake := _trauma * _trauma
	var time := Time.get_ticks_msec() * 0.001
	cam.global_position += Vector3(sin(time * 47.0), cos(time * 41.0), sin(time * 23.0) * 0.35) * shake * 0.16
	cam.look_at(look, Vector3.UP)
	cam.rotation.z = sin(time * 36.0) * shake * 0.025


func _style_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.4, 0.58, 0.82)
	sky_mat.sky_horizon_color = Color(0.95, 0.68, 0.42)
	sky_mat.ground_bottom_color = Color(0.28, 0.18, 0.12)
	sky_mat.ground_horizon_color = Color(0.62, 0.4, 0.24)
	sky_mat.sun_angle_max = 22.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.86, 0.72, 0.52)
	env.fog_density = 0.002
	env.fog_depth_begin = 48.0
	env.fog_depth_end = 220.0
	env.fog_depth_curve = 1.2
	env.fog_aerial_perspective = 0.4
	if _fancy:
		env.ssao_enabled = true
		env.ssao_radius = 1.35
		env.ssao_intensity = 0.85
		env.ssao_power = 1.35
		env.glow_enabled = true
		env.glow_intensity = 0.25
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.15
	var world := $WorldEnvironment as WorldEnvironment
	world.environment = env

	var sun := $Sun as DirectionalLight3D
	sun.rotation_degrees = Vector3(-46, -32, 0)
	sun.light_color = Color(1.0, 0.9, 0.72)
	sun.light_energy = 1.45
	sun.shadow_enabled = true
	sun.shadow_blur = 1.15
	sun.light_angular_distance = 1.05 if _fancy else 0.35
	sun.directional_shadow_max_distance = 140.0 if _fancy else 70.0
	sun.directional_shadow_fade_start = 0.82
	if OS.has_feature("web"):
		RenderingServer.directional_shadow_atlas_set_size(2048, true)

	var fill := $Fill as DirectionalLight3D
	fill.light_color = Color(0.9, 0.72, 0.52)
	fill.light_energy = 0.32
	fill.shadow_enabled = false
	fill.rotation_degrees = Vector3(-18, 148, 0)

	var ground := $Ground as MeshInstance3D
	ground.visible = false

	var cam := $Camera3D as Camera3D
	cam.fov = 48.0
	cam.far = 420.0
	cam.current = true
	if _fancy:
		var dof := CameraAttributesPractical.new()
		dof.dof_blur_far_enabled = true
		dof.dof_blur_far_distance = 36.0
		dof.dof_blur_far_transition = 28.0
		dof.dof_blur_amount = 0.05
		cam.attributes = dof


func _chip_material(color: Color = Color(0.7, 0.28, 0.14)) -> StandardMaterial3D:
	if _chip_materials.has(color):
		return _chip_materials[color]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.86
	_chip_materials[color] = mat
	return mat


func _chip_color(kind: int) -> Color:
	match kind:
		WorldMap.Type.STONE:
			return Color(0.52, 0.51, 0.48)
		WorldMap.Type.STEEL:
			return Color(0.68, 0.72, 0.76)
		WorldMap.Type.BUSH:
			return Color(0.22, 0.46, 0.16)
		_:
			return Color(0.7, 0.28, 0.14)


func _cheap_chip(at: Vector3, color: Color) -> void:
	var bit := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.22
	bit.mesh = box
	var mat := _chip_material(color)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bit.material_override = mat
	bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bit.position = at
	$FX.add_child(bit)
	var tween := create_tween()
	var hop := Vector3(0.4, 1.1, 0.2)
	tween.tween_property(bit, "position", at + hop, 0.45)
	tween.parallel().tween_property(bit, "scale", Vector3(0.2, 0.2, 0.2), 0.45)
	tween.tween_callback(func() -> void:
		if is_instance_valid(bit):
			bit.queue_free()
	)


func _spawn_targets() -> void:
	var posts := ArenaLayout.dummy_posts()
	for i in posts.size():
		var tank := preload("res://scripts/tank/tank.gd").new()
		tank.name = "Target%d" % i
		add_child(tank)
		tank.make_target(posts[i], i + 1)


func _dust_material() -> StandardMaterial3D:
	if _dust == null:
		_dust = StandardMaterial3D.new()
		_dust.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_dust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dust.albedo_color = Color(0.74, 0.56, 0.36, 0.42)
	return _dust


func _spark_material() -> StandardMaterial3D:
	if _spark == null:
		_spark = StandardMaterial3D.new()
		_spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark.albedo_color = Color(1.0, 0.86, 0.45)
		_spark.emission_enabled = true
		_spark.emission = Color(1.0, 0.7, 0.25)
		_spark.emission_energy_multiplier = 3.0
	return _spark


func _install_input() -> void:
	_bind("move_forward", [KEY_W])
	_bind("move_back", [KEY_S])
	_bind("move_left", [KEY_A])
	_bind("move_right", [KEY_D])
	_bind("pitch_up", [KEY_UP])
	_bind("pitch_down", [KEY_DOWN])
	_bind("fire", [KEY_SPACE])
	if not InputMap.has_action("fire"):
		InputMap.add_action("fire")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	if not InputMap.action_has_event("fire", mouse):
		InputMap.action_add_event("fire", mouse)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			InputMap.action_erase_event(action, event)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key as Key
		InputMap.action_add_event(action, event)

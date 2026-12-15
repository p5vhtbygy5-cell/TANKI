extends Node3D
## Player 1. Four cardinal directions, snapped to the tile grid.
## The turret is fixed to the hull. Only the barrel pitches.

const _GOLD := Color(0.93, 0.74, 0.16)
const _GOLD_DARK := Color(0.68, 0.48, 0.1)
const _TRACK := Color(0.15, 0.13, 0.11)
const _BARREL := Color(0.34, 0.27, 0.16)
const _STRIPE := Color(0.78, 0.2, 0.1)

const _HEADINGS: Array[Vector3] = [
	Vector3(0, 0, -1),
	Vector3(1, 0, 0),
	Vector3(0, 0, 1),
	Vector3(-1, 0, 0),
]

var facing := Vector3(0, 0, -1)
var map: WorldMap
var ui: CanvasLayer
var arena: Node

var _barrel: Node3D
var _muzzle: Node3D
var _pitch := 0.12
var _cooldown := 0.0
var _shot: Node
var _driving := false
var _heading := 0
var _held_turn := 0
var _buffer := 0
var _turning := false
var _turn_age := 0.0
var _yaw0 := 0.0
var _yaw1 := 0.0
var _repeat := 0.0
var shell_power := 1
var _hull_at := PackedVector3Array()
var _hull_color := PackedColorArray()
var _barrel_at := PackedVector3Array()


func _ready() -> void:
	add_to_group("drivable_tank")
	_build_visual()


func setup(host: Node, world: WorldMap, controls: CanvasLayer) -> void:
	arena = host
	map = world
	ui = controls
	global_position = ArenaLayout.spawn_position()
	_heading = 0
	facing = _HEADINGS[0]
	rotation.y = _yaw_of(0)
	_driving = true
	if ui != null and ui.has_signal("fire_pressed"):
		ui.fire_pressed.connect(try_fire)


func try_fire() -> void:
	if not _driving or _cooldown > 0.0:
		return
	if _shot != null and is_instance_valid(_shot):
		return
	if arena == null or _muzzle == null:
		return
	_cooldown = Tuning.FIRE_COOLDOWN
	var origin: Vector3 = _muzzle.global_position
	var direction := (-_barrel.global_transform.basis.z).normalized()
	_shot = arena.spawn_projectile(origin, direction)
	arena.muzzle_flash(origin, direction)
	arena.add_trauma(0.26)
	Sound.play("fire")


func _physics_process(delta: float) -> void:
	if not _driving:
		return
	_ride_heap(delta)
	_cooldown = maxf(_cooldown - delta, 0.0)
	_pitch = clampf(_pitch + _pitch_axis() * Tuning.PITCH_SPEED * delta, Tuning.PITCH_MIN, Tuning.PITCH_MAX)
	_barrel.rotation.x = _pitch
	var command := _command()
	var turn := command.x
	var throttle := command.y
	if turn != _held_turn:
		if turn != 0:
			_queue_turn(turn)
		_held_turn = turn
	if _turning:
		_advance_turn(delta)
		return
	if _repeat > 0.0:
		_repeat = maxf(_repeat - delta, 0.0)
		if _repeat == 0.0 and _held_turn != 0:
			_begin_turn(_held_turn)
			_advance_turn(delta)
			return
	if throttle != 0:
		_drive(throttle, delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _driving:
		return
	if event.is_action_pressed("fire"):
		try_fire()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			_pitch = minf(_pitch + Tuning.PITCH_WHEEL_STEP, Tuning.PITCH_MAX)
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_pitch = maxf(_pitch - Tuning.PITCH_WHEEL_STEP, Tuning.PITCH_MIN)


func _command() -> Vector2i:
	var stick := Vector2.ZERO
	if ui != null:
		stick = ui.move_vector
	var keys := Vector2.ZERO
	if Input.is_action_pressed("move_right"):
		keys.x += 1.0
	if Input.is_action_pressed("move_left"):
		keys.x -= 1.0
	if Input.is_action_pressed("move_forward"):
		keys.y += 1.0
	if Input.is_action_pressed("move_back"):
		keys.y -= 1.0
	var source := keys
	if stick.length() >= Tuning.STICK_DEADZONE:
		source = stick
	if absf(source.x) < Tuning.STICK_DEADZONE and absf(source.y) < Tuning.STICK_DEADZONE:
		return Vector2i.ZERO
	if absf(source.x) >= absf(source.y):
		return Vector2i(1 if source.x > 0.0 else -1, 0)
	return Vector2i(0, 1 if source.y > 0.0 else -1)


func _queue_turn(dir: int) -> void:
	if _turning:
		_buffer = dir
	else:
		_begin_turn(dir)


func _begin_turn(dir: int) -> void:
	_turning = true
	_turn_age = 0.0
	_repeat = 0.0
	_yaw0 = rotation.y
	_heading = posmod(_heading + dir, 4)
	var exact := _yaw_of(_heading)
	_yaw1 = _yaw0 + wrapf(exact - _yaw0, -PI, PI)


func _advance_turn(delta: float) -> void:
	_turn_age += delta
	var t := clampf(_turn_age / Tuning.TURN_DURATION, 0.0, 1.0)
	var eased := t * t * (3.0 - 2.0 * t)
	rotation.y = lerp_angle(_yaw0, _yaw1, eased)
	if t < 1.0:
		return
	_turning = false
	facing = _HEADINGS[_heading]
	rotation.y = _yaw_of(_heading)
	if _buffer != 0:
		var next := _buffer
		_buffer = 0
		_begin_turn(next)
	elif _held_turn != 0:
		_repeat = Tuning.TURN_REPEAT_DELAY


func _drive(throttle: float, delta: float) -> void:
	_snap_cross(facing)
	var nxt := global_position + facing * throttle * Tuning.TANK_SPEED * delta
	if not _blocked(nxt):
		global_position = nxt
		_ride_heap(delta)


func _ride_heap(delta: float) -> void:
	if map == null:
		return
	var forward := facing.normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var step := 1.15
	var ahead := map.rubble_surface_height(global_position.x + forward.x * step, global_position.z + forward.z * step)
	var behind := map.rubble_surface_height(global_position.x - forward.x * step, global_position.z - forward.z * step)
	var left := map.rubble_surface_height(global_position.x - side.x * step, global_position.z - side.z * step)
	var right := map.rubble_surface_height(global_position.x + side.x * step, global_position.z + side.z * step)
	var center := map.rubble_surface_height(global_position.x, global_position.z)
	var blend := clampf(delta * 14.0, 0.0, 1.0)
	global_position.y = lerpf(global_position.y, center, blend)
	rotation.x = lerpf(rotation.x, atan2(ahead - behind, step * 2.0), blend)
	rotation.z = lerpf(rotation.z, atan2(left - right, step * 2.0), blend)


func _yaw_of(heading: int) -> float:
	var dir := _HEADINGS[heading]
	return atan2(-dir.x, -dir.z)


func _pitch_axis() -> float:
	var analog := 0.0
	if ui != null:
		analog = ui.pitch_vector.y
	var keys := Input.get_axis("pitch_down", "pitch_up")
	if absf(keys) >= absf(analog):
		return keys
	return analog


func _snap_cross(dir: Vector3) -> void:
	var pos := global_position
	var tile := WorldMap.TILE_SIZE
	if absf(dir.x) > 0.5:
		pos.z = round(pos.z / tile) * tile
	else:
		pos.x = round(pos.x / tile) * tile
	global_position = pos


func set_shell_power(level: int) -> void:
	shell_power = clampi(level, 1, 3)


func make_target(at: Vector3, heading: int) -> void:
	set_physics_process(false)
	add_to_group("target_tank")
	global_position = at
	_heading = posmod(heading, 4)
	facing = _HEADINGS[_heading]
	rotation.y = _yaw_of(_heading)
	_driving = false


func ray_distance(origin: Vector3, direction: Vector3, max_distance: float) -> float:
	if direction.length_squared() < 0.000001 or max_distance <= 0.0:
		return -1.0
	var inv := global_transform.affine_inverse()
	var local_origin: Vector3 = inv * origin
	var local_dir: Vector3 = inv.basis * direction.normalized()
	var box_min := Vector3(-Tuning.TANK_HALF_X, 0.05, -Tuning.TANK_HALF_Z)
	var box_max := Vector3(Tuning.TANK_HALF_X, 1.55, Tuning.TANK_HALF_Z)
	var t_min := 0.0
	var t_max := max_distance
	for axis in 3:
		var dir_a := local_dir[axis]
		var origin_a := local_origin[axis]
		var min_a := box_min[axis]
		var max_a := box_max[axis]
		if absf(dir_a) < 0.000001:
			if origin_a < min_a or origin_a > max_a:
				return -1.0
			continue
		var t1 := (min_a - origin_a) / dir_a
		var t2 := (max_a - origin_a) / dir_a
		if t1 > t2:
			var swap := t1
			t1 = t2
			t2 = swap
		t_min = maxf(t_min, t1)
		t_max = minf(t_max, t2)
		if t_min > t_max:
			return -1.0
	return t_min


func world_voxels() -> Array[Dictionary]:
	var bits: Array[Dictionary] = []
	for i in _hull_at.size():
		bits.append({"at": to_global(_hull_at[i]), "color": _hull_color[i]})
	if _barrel != null:
		for point in _barrel_at:
			bits.append({"at": _barrel.to_global(point), "color": _BARREL})
	return bits


func _blocked(center: Vector3) -> bool:
	if map == null:
		return false
	var tile := WorldMap.TILE_SIZE
	var samples: Array[Vector3] = [
		Vector3(0, 0, 0),
		Vector3(Tuning.TANK_HALF_X, 0, Tuning.TANK_HALF_Z),
		Vector3(-Tuning.TANK_HALF_X, 0, Tuning.TANK_HALF_Z),
		Vector3(Tuning.TANK_HALF_X, 0, -Tuning.TANK_HALF_Z),
		Vector3(-Tuning.TANK_HALF_X, 0, -Tuning.TANK_HALF_Z),
		Vector3(0, 0, Tuning.TANK_HALF_Z),
		Vector3(0, 0, -Tuning.TANK_HALF_Z),
		Vector3(Tuning.TANK_HALF_X, 0, 0),
		Vector3(-Tuning.TANK_HALF_X, 0, 0),
	]
	var y0 := WorldMap.FLOOR_TOP
	var y1 := y0 + 1
	for sample in samples:
		var point := center + global_transform.basis * sample
		var tx := floori(point.x / tile)
		var tz := floori(point.z / tile)
		for y in range(y0, y1 + 1):
			if map.blocks_tank(Vector3i(tx, y, tz)):
				return true
	return false


func _build_visual() -> void:
	_stamp_hull(-4, 0, -6, -2, 2, 6, _TRACK)
	_stamp_hull(2, 0, -6, 4, 2, 6, _TRACK)
	for side in [-4, 2]:
		for wheel in [-5, -2, 1, 4]:
			_stamp_hull(side, 0, wheel, side + 2, 1, wheel + 1, Color(0.07, 0.06, 0.05))
	_stamp_hull(-2, 1, -5, 2, 3, 5, _GOLD)
	_stamp_hull(-2, 1, -7, 2, 2, 5, _GOLD_DARK)
	_stamp_hull(-2, 2, -6, 2, 3, -5, _GOLD)
	_stamp_hull(-2, 3, -1, 2, 4, 2, _STRIPE)
	_stamp_hull(-2, 4, -1, 2, 6, 3, _GOLD)
	_stamp_hull(-1, 6, 0, 1, 7, 2, _GOLD_DARK)
	var hull := MeshInstance3D.new()
	hull.name = "Hull"
	hull.mesh = _voxel_mesh(_hull_at, _hull_color)
	hull.material_override = _voxel_material(0.22, 0.5)
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(hull)
	var turret := Node3D.new()
	turret.name = "Turret"
	add_child(turret)
	_barrel = Node3D.new()
	_barrel.name = "BarrelPivot"
	_barrel.position = Vector3(0.0, 1.15, -0.55)
	turret.add_child(_barrel)
	_stamp_barrel(-1, -1, -8, 1, 1, 0)
	var barrel_mesh := MeshInstance3D.new()
	barrel_mesh.mesh = _voxel_mesh(_barrel_at, PackedColorArray())
	barrel_mesh.material_override = _voxel_material(0.4, 0.4)
	barrel_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_barrel.add_child(barrel_mesh)
	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, 0.0, -2.05)
	_barrel.add_child(_muzzle)
	_build_aim()
	_barrel.rotation.x = _pitch


func _stamp_hull(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, color: Color) -> void:
	for x in range(x0, x1):
		for y in range(y0, y1):
			for z in range(z0, z1):
				_hull_at.append(Vector3(x + 0.5, y + 0.5, z + 0.5) * _VOX)
				_hull_color.append(color)


func _stamp_barrel(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int) -> void:
	for x in range(x0, x1):
		for y in range(y0, y1):
			for z in range(z0, z1):
				_barrel_at.append(Vector3(x + 0.5, y + 0.5, z + 0.5) * _VOX)


func _build_aim() -> void:
	var aim := Node3D.new()
	aim.name = "Aim"
	_barrel.add_child(aim)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.86, 0.45, 0.45)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.72, 0.3)
	mat.emission_energy_multiplier = 0.6
	var count := 7
	for i in count:
		var bit := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.05, 0.05, 0.42)
		bit.mesh = box
		bit.material_override = mat
		bit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var along := 2.2 + float(i) * (Tuning.AIM_LENGTH / float(count))
		bit.position = Vector3(0.0, 0.0, -along)
		bit.scale = Vector3.ONE * (1.0 - float(i) * 0.08)
		aim.add_child(bit)


func _voxel_mesh(points: PackedVector3Array, colors: PackedColorArray) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := _VOX * 0.46
	for i in points.size():
		var color := _BARREL
		if i < colors.size():
			color = colors[i]
		_add_voxel(tool, points[i], half, color)
	tool.generate_normals()
	return tool.commit()


func _add_voxel(tool: SurfaceTool, center: Vector3, half: float, color: Color) -> void:
	var faces: Array[Vector3] = [
		Vector3(1, 0, 0), Vector3(-1, 0, 0),
		Vector3(0, 1, 0), Vector3(0, -1, 0),
		Vector3(0, 0, 1), Vector3(0, 0, -1),
	]
	for normal in faces:
		var tangent := Vector3(normal.z, normal.x, normal.y)
		if tangent.length_squared() < 0.01:
			tangent = Vector3.UP
		tangent = tangent.normalized()
		var bitangent := normal.cross(tangent)
		var origin := center + normal * half
		var corners: Array[Vector3] = [
			origin + (-tangent - bitangent) * half,
			origin + (tangent - bitangent) * half,
			origin + (tangent + bitangent) * half,
			origin + (-tangent + bitangent) * half,
		]
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[0])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[1])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[2])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[0])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[2])
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(corners[3])


func _voxel_material(metal: float, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = metal
	mat.roughness = rough
	return mat


const _VOX := 0.25

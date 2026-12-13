extends Node3D
## Player 1. Four cardinal directions, snapped to the tile grid.
## The turret is fixed to the hull. Only the barrel pitches.

const _GOLD := Color(0.93, 0.74, 0.16)
const _GOLD_DARK := Color(0.68, 0.48, 0.1)
const _TRACK := Color(0.15, 0.13, 0.11)
const _BARREL := Color(0.34, 0.27, 0.16)
const _STRIPE := Color(0.78, 0.2, 0.1)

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


func _ready() -> void:
	_build_visual()


func setup(host: Node, world: WorldMap, controls: CanvasLayer) -> void:
	arena = host
	map = world
	ui = controls
	global_position = ArenaLayout.spawn_position()
	facing = Vector3(0, 0, -1)
	rotation.y = atan2(-facing.x, -facing.z)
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
	_cooldown = maxf(_cooldown - delta, 0.0)
	_pitch = clampf(_pitch + _pitch_axis() * Tuning.PITCH_SPEED * delta, Tuning.PITCH_MIN, Tuning.PITCH_MAX)
	_barrel.rotation.x = -_pitch
	var wish := _wish()
	if wish == Vector3.ZERO:
		return
	if not _cross_aligned(wish):
		_slide(wish, delta)
		return
	_snap_cross(wish)
	if wish.dot(facing) < 0.99:
		facing = wish
		rotation.y = atan2(-facing.x, -facing.z)
	var nxt := global_position + facing * Tuning.TANK_SPEED * delta
	if not _blocked(nxt):
		global_position = nxt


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


func _wish() -> Vector3:
	var stick := Vector2.ZERO
	if ui != null:
		stick = ui.move_vector
	var keys := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var raw := stick if stick.length() >= keys.length() else keys
	if raw.length() < 0.4:
		return Vector3.ZERO
	var forward := Vector3(0, 0, -1)
	var right := Vector3(1, 0, 0)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		forward = -cam.global_basis.z
		forward.y = 0.0
		right = cam.global_basis.x
		right.y = 0.0
		if forward.length_squared() > 0.0001:
			forward = forward.normalized()
		if right.length_squared() > 0.0001:
			right = right.normalized()
	var world := right * raw.x + forward * raw.y
	if absf(world.x) >= absf(world.z):
		return Vector3(signf(world.x), 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(world.z))


func _pitch_axis() -> float:
	var analog := 0.0
	if ui != null:
		analog = ui.pitch_vector.y
	var keys := Input.get_axis("pitch_down", "pitch_up")
	if absf(keys) >= absf(analog):
		return keys
	return analog


func _cross_aligned(dir: Vector3) -> bool:
	if absf(dir.x) > 0.5:
		return _on_grid(global_position.z)
	return _on_grid(global_position.x)


func _on_grid(value: float) -> bool:
	var wrapped := fposmod(value, WorldMap.TILE_SIZE)
	return wrapped < 0.02 or wrapped > WorldMap.TILE_SIZE - 0.02


func _snap_cross(dir: Vector3) -> void:
	var pos := global_position
	var tile := WorldMap.TILE_SIZE
	if absf(dir.x) > 0.5:
		pos.z = round(pos.z / tile) * tile
	else:
		pos.x = round(pos.x / tile) * tile
	global_position = pos


func _slide(dir: Vector3, delta: float) -> void:
	var pos := global_position
	var tile := WorldMap.TILE_SIZE
	var step := Tuning.TANK_SPEED * delta
	if absf(dir.x) > 0.5:
		pos.z = move_toward(pos.z, round(pos.z / tile) * tile, step)
	else:
		pos.x = move_toward(pos.x, round(pos.x / tile) * tile, step)
	if not _blocked(pos):
		global_position = pos


func _blocked(center: Vector3) -> bool:
	if map == null:
		return false
	var tile := WorldMap.TILE_SIZE
	var half := Tuning.TANK_HALF
	var x0 := floori((center.x - half) / tile)
	var x1 := floori((center.x + half - 0.001) / tile)
	var z0 := floori((center.z - half) / tile)
	var z1 := floori((center.z + half - 0.001) / tile)
	var y0 := WorldMap.FLOOR_TOP
	var y1 := y0 + 1
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			for z in range(z0, z1 + 1):
				if map.is_solid(Vector3i(x, y, z)):
					return true
	return false


func _build_visual() -> void:
	_box(self, Vector3(0.2, 0.28, 0.98), Vector3(-0.4, 0.16, 0.0), _TRACK, 0.15, 0.84)
	_box(self, Vector3(0.2, 0.28, 0.98), Vector3(0.4, 0.16, 0.0), _TRACK, 0.15, 0.84)
	for side in [-0.4, 0.4]:
		for wheel in [-0.32, 0.0, 0.32]:
			_box(self, Vector3(0.22, 0.16, 0.16), Vector3(side, 0.1, wheel), Color(0.08, 0.07, 0.07), 0.4, 0.5)
	_box(self, Vector3(0.56, 0.22, 0.78), Vector3(0.0, 0.3, 0.02), _GOLD, 0.25, 0.48)
	_box(self, Vector3(0.48, 0.12, 0.22), Vector3(0.0, 0.26, -0.42), _GOLD_DARK, 0.2, 0.55)
	_box(self, Vector3(0.5, 0.06, 0.7), Vector3(0.0, 0.18, 0.0), _STRIPE, 0.05, 0.6)
	var turret := Node3D.new()
	turret.name = "Turret"
	turret.position = Vector3(0.0, 0.46, 0.02)
	add_child(turret)
	_box(turret, Vector3(0.42, 0.2, 0.46), Vector3(0.0, 0.1, 0.0), _GOLD, 0.3, 0.42)
	_box(turret, Vector3(0.18, 0.08, 0.18), Vector3(0.0, 0.24, 0.04), _GOLD_DARK, 0.2, 0.5)
	_barrel = Node3D.new()
	_barrel.name = "BarrelPivot"
	_barrel.position = Vector3(0.0, 0.08, -0.16)
	turret.add_child(_barrel)
	_box(_barrel, Vector3(0.12, 0.12, 0.58), Vector3(0.0, 0.0, -0.26), _BARREL, 0.45, 0.38)
	_box(_barrel, Vector3(0.18, 0.18, 0.08), Vector3(0.0, 0.0, -0.54), _BARREL, 0.5, 0.34)
	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, 0.0, -0.6)
	_barrel.add_child(_muzzle)
	_barrel.rotation.x = -_pitch


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, metal: float, rough: float) -> void:
	var mesh_node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_node.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = rough
	mesh_node.material_override = mat
	mesh_node.position = pos
	mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mesh_node)

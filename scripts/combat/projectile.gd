extends Node3D
## Kinematic shell. Impact comes from the grid DDA, not from a physics body.

signal finished(hit: Dictionary, at: Vector3)

var direction := Vector3.FORWARD
var speed := 22.0
var max_distance := 36.0
var map: WorldMap
var arena: Node
var power := 1
var _travelled := 0.0


func _ready() -> void:
	var shell := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.14, 0.14, 0.32)
	shell.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.86, 0.42)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.62, 0.22)
	mat.emission_energy_multiplier = 2.4
	shell.material_override = mat
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.72, 0.35)
	glow.light_energy = 1.6
	glow.omni_range = 2.4
	glow.shadow_enabled = false
	add_child(glow)


func _physics_process(delta: float) -> void:
	if map == null or direction.length_squared() < 0.000001:
		finished.emit({"hit": false}, global_position)
		queue_free()
		return
	var dir := direction.normalized()
	look_at(global_position + dir, Vector3.UP)
	var step := minf(speed * delta, max_distance - _travelled)
	if step <= 0.0:
		finished.emit({"hit": false}, global_position)
		queue_free()
		return
	var result := Hitscan.raycast(map, global_position, dir, step)
	var tile_distance := step + 1.0
	if bool(result["hit"]):
		tile_distance = float(result["distance"])
	if arena != null and arena.has_method("nearest_target"):
		var tank_hit: Dictionary = arena.nearest_target(global_position, dir, step)
		if bool(tank_hit.get("hit", false)) and float(tank_hit["distance"]) <= tile_distance:
			global_position += dir * float(tank_hit["distance"])
			tank_hit["power"] = power
			tank_hit["normal"] = _snapped_normal(dir)
			finished.emit(tank_hit, global_position)
			queue_free()
			return
	if bool(result["hit"]):
		global_position += dir * float(result["distance"])
		result["power"] = power
		finished.emit(result, global_position)
		queue_free()
		return
	global_position += dir * step
	_travelled += step
	if _travelled >= max_distance - 0.001:
		finished.emit({"hit": false}, global_position)
		queue_free()


func _snapped_normal(dir: Vector3) -> Vector3i:
	var axis := dir.abs()
	if axis.x >= axis.y and axis.x >= axis.z:
		return Vector3i(-1 if dir.x > 0.0 else 1, 0, 0)
	if axis.y >= axis.z:
		return Vector3i(0, -1 if dir.y > 0.0 else 1, 0)
	return Vector3i(0, 0, -1 if dir.z > 0.0 else 1)

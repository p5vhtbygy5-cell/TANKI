extends Node3D
## Kinematic shell. Impact comes from the grid DDA, not from a physics body.

signal finished(hit: Dictionary, at: Vector3)

var direction := Vector3.FORWARD
var speed := 22.0
var max_distance := 36.0
var map: WorldMap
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
	if bool(result["hit"]):
		global_position += dir * float(result["distance"])
		finished.emit(result, global_position)
		queue_free()
		return
	global_position += dir * step
	_travelled += step
	if _travelled >= max_distance - 0.001:
		finished.emit({"hit": false}, global_position)
		queue_free()

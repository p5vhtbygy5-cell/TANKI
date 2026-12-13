extends Node3D
## Stage 0 placeholder. Frames the title and the sun. Gameplay starts in stage 1.


func _ready() -> void:
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun:
		sun.rotation_degrees = Vector3(-48.0, -30.0, 0.0)
	var title := get_node_or_null("Title") as Node3D
	var camera := get_node_or_null("Camera3D") as Camera3D
	if title == null or camera == null:
		return
	camera.look_at(title.global_position)

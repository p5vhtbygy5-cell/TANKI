extends SceneTree
## Headless project check. Run: godot --headless --path . --script res://tests/smoke.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures: PackedStringArray = []

	var info := Engine.get_version_info()
	if int(info["major"]) != 4 or int(info["minor"]) != 7:
		failures.append("engine is %s.%s, expected Godot 4.7.x" % [info["major"], info["minor"]])

	if str(ProjectSettings.get_setting("application/config/name")) != "TANKI":
		failures.append("application/config/name is not TANKI")
	if str(ProjectSettings.get_setting("application/run/main_scene")) != "res://scenes/main.tscn":
		failures.append("main scene path is wrong")
	if str(ProjectSettings.get_setting("physics/3d/physics_engine")) != "Jolt Physics":
		failures.append("3D physics engine is not Jolt Physics")
	if str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) != "forward_plus":
		failures.append("desktop renderer is not forward_plus")
	if str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) != "forward_plus":
		failures.append("mobile renderer is not forward_plus")
	if str(ProjectSettings.get_setting("rendering/renderer/rendering_method.web")) != "gl_compatibility":
		failures.append("web renderer is not gl_compatibility")

	var width := int(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var height := int(ProjectSettings.get_setting("display/window/size/viewport_height"))
	if width <= height:
		failures.append("viewport %dx%d is not landscape" % [width, height])
	# 0 = landscape, 4 = sensor landscape. Stage 0 locks sensor landscape.
	if int(ProjectSettings.get_setting("display/window/handheld/orientation")) != 4:
		failures.append("handheld orientation is not sensor landscape")

	var presets_path := ProjectSettings.globalize_path("res://export_presets.cfg")
	var presets := FileAccess.get_file_as_string(presets_path)
	if presets.is_empty():
		failures.append("export_presets.cfg is missing or empty")
	elif not presets.contains("variant/thread_support=false") or presets.contains("variant/thread_support=true"):
		failures.append("Web export must keep variant/thread_support=false")
	if not bool(ProjectSettings.get_setting("input_devices/pointing/emulate_touch_from_mouse")):
		failures.append("desktop must keep emulate_touch_from_mouse so phone controls can be tried with a mouse")

	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		failures.append("main scene failed to load")
	else:
		var instance := packed.instantiate()
		root.add_child(instance)
		var sun := instance.get_node_or_null("Sun") as DirectionalLight3D
		if sun == null:
			failures.append("Sun light is missing")
		var tank := instance.get_node_or_null("Tank")
		if tank == null or tank.get_child_count() == 0:
			failures.append("Tank mesh is missing")
		var chunks := instance.get_node_or_null("Chunks")
		if chunks == null or chunks.get_child_count() == 0:
			failures.append("Arena chunks were not meshed")
		if instance.get_node_or_null("Title") != null:
			failures.append("stage-0 title placeholder is still in the main scene")
		instance.free()

	if failures.is_empty():
		print("SMOKE_OK")
		quit(0)
		return
	for failure in failures:
		push_error("SMOKE FAIL: " + failure)
	quit(1)

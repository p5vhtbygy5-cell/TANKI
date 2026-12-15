extends SceneTree
## Repeatable fixed-view arena benchmark; run windowed with the pinned Godot binary.
## Accepts an optional frame count after `--`, defaults to 300 measured frames.
const SCENE := "res://scenes/main.tscn"
var _samples: PackedFloat64Array = PackedFloat64Array()
var _frames := 0
var _limit := 300
var _last_usec := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_limit = maxi(60, int(args[0]))
	_run.call_deferred()

func _run() -> void:
	var arena := (load(SCENE) as PackedScene).instantiate()
	var build_started := Time.get_ticks_usec()
	root.add_child(arena)
	var arena_build_ms := float(Time.get_ticks_usec() - build_started) / 1000.0
	for _i in 120:
		await process_frame
	_last_usec = Time.get_ticks_usec()
	while _frames < _limit:
		await process_frame
		var now := Time.get_ticks_usec()
		_samples.append(float(now - _last_usec) / 1000.0)
		_last_usec = now
		_frames += 1
	var sorted := _samples.duplicate()
	sorted.sort()
	var sum := 0.0
	for value in sorted:
		sum += value
	var avg := sum / float(sorted.size())
	var p95 := sorted[mini(sorted.size() - 1, int(ceil(sorted.size() * 0.95)) - 1)]
	var chunks := arena.get_node("Chunks") as ChunkWorld
	print("BENCH frames=%d avg_ms=%.3f p95_ms=%.3f fps_avg=%.2f draws=%d primitives=%d objects=%d memory_bytes=%d memory_peak_bytes=%d" % [
		_frames, avg, p95, 1000.0 / avg,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
		OS.get_static_memory_usage(), OS.get_static_memory_peak_usage(),
	])
	print("PROFILE arena_build_ms=%.1f chunk_rebuilds=%d mesh_vertices=%d mesh_build_total_ms=%.1f collision_build_total_ms=%.1f last_chunk_mesh_ms=%.3f last_chunk_collision_ms=%.3f" % [
		arena_build_ms, chunks.rebuild_count, chunks.mesh_vertices_total, chunks.mesh_build_total_ms,
		chunks.collision_build_total_ms, chunks.last_rebuild_mesh_ms, chunks.last_rebuild_collision_ms,
	])
	quit()

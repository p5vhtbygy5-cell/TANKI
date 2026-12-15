class_name ChunkWorld
extends Node3D
## One mesh and one static trimesh per chunk. Remesh only the chunks a shot touched.

const CHUNK_TILES := 24

const _TYPES: Array[int] = [
	WorldMap.Type.FLOOR,
	WorldMap.Type.BRICK,
	WorldMap.Type.STONE,
	WorldMap.Type.STEEL,
	WorldMap.Type.BUSH,
	WorldMap.Type.RUBBLE,
	WorldMap.Type.WATER,
	WorldMap.Type.ICE,
	WorldMap.Type.EAGLE,
]

var map: WorldMap
var _shader: Shader
var _atlas_layout: Dictionary = {}
var _materials: Dictionary = {}
var _chunks: Dictionary = {}
var _pending: Array[Vector3i] = []
var _flush_queued := false
var _sway_tanks := PackedVector4Array()
var rebuild_count := 0
var last_rebuilt: Array[Vector3i] = []
var last_rebuild_mesh_ms := 0.0
var last_rebuild_collision_ms := 0.0
var last_mesh_vertices := 0
var mesh_build_total_ms := 0.0
var collision_build_total_ms := 0.0
var mesh_vertices_total := 0


func _ready() -> void:
	_shader = load("res://assets/shaders/voxel_world.gdshader")
	var atlas_file := FileAccess.open("res://assets/textures/voxel_atlas.json", FileAccess.READ)
	if atlas_file != null:
		var parsed: Variant = JSON.parse_string(atlas_file.get_as_text())
		if parsed is Dictionary:
			_atlas_layout = parsed.get("64", {})


func rebuild_all() -> void:
	for key in _chunks.keys():
		_free_chunk(key)
	var span := WorldMap.idiv(WorldMap.TILE_MAX, CHUNK_TILES) + 1
	for x in span:
		for z in span:
			var top := map.chunk_column_top(x, z)
			var layers := WorldMap.idiv(top, CHUNK_TILES) + 1
			for y in layers:
				_rebuild(Vector3i(x, y, z))


func rebuild_tiles(tiles: Array) -> void:
	for tile in tiles:
		_pending.append(tile)
	if _flush_queued:
		return
	_flush_queued = true
	_flush.call_deferred()


func _flush() -> void:
	_flush_queued = false
	var dirty: Dictionary = {}
	for tile in _pending:
		var index := _chunk_index(tile)
		dirty[index] = true
		var local: Vector3i = tile - _origin(index)
		if local.x == 0:
			dirty[index + Vector3i(-1, 0, 0)] = true
		elif local.x == CHUNK_TILES - 1:
			dirty[index + Vector3i(1, 0, 0)] = true
		if local.y == 0:
			dirty[index + Vector3i(0, -1, 0)] = true
		elif local.y == CHUNK_TILES - 1:
			dirty[index + Vector3i(0, 1, 0)] = true
		if local.z == 0:
			dirty[index + Vector3i(0, 0, -1)] = true
		elif local.z == CHUNK_TILES - 1:
			dirty[index + Vector3i(0, 0, 1)] = true
	_pending.clear()
	last_rebuilt.clear()
	for index in dirty.keys():
		if index.x < 0 or index.y < 0 or index.z < 0:
			continue
		_rebuild(index)
		last_rebuilt.append(index)


func _rebuild(index: Vector3i) -> void:
	var rebuild_started := Time.get_ticks_usec()
	last_mesh_vertices = 0
	rebuild_count += 1
	_free_chunk(index)
	var origin := _origin(index)
	var top := map.chunk_column_top(index.x, index.z)
	if top < origin.y:
		return
	var y_size := mini(CHUNK_TILES, top - origin.y + 1)
	var size := Vector3i(CHUNK_TILES, y_size, CHUNK_TILES)
	var dims := size + Vector3i(2, 2, 2)
	var volume := PackedByteArray()
	volume.resize(dims.x * dims.y * dims.z)
	var present_types: Dictionary = {}
	for z in dims.z:
		for y in dims.y:
			for x in dims.x:
				var world: Vector3i = origin + Vector3i(x - 1, y - 1, z - 1)
				var raw := map.mesh_sample(world)
				volume[ChunkMesher.volume_index(dims, x, y, z)] = raw
				if raw != WorldMap.Type.EMPTY:
					present_types[ChunkMesher._kind_of(raw)] = true
	var mesh := ArrayMesh.new()
	var collision_mesh := ArrayMesh.new()
	for type_id in _TYPES:
		if not present_types.has(type_id):
			continue
		var part := ChunkMesher.build_from_volume(volume, dims, origin, size, type_id, WorldMap.TILE_SIZE)
		if part == null:
			continue
		var surface_arrays: Array = part.surface_get_arrays(0)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(type_id))
		last_mesh_vertices += (surface_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if type_id != WorldMap.Type.BUSH:
			collision_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays)
	last_rebuild_mesh_ms = float(Time.get_ticks_usec() - rebuild_started) / 1000.0
	mesh_build_total_ms += last_rebuild_mesh_ms
	mesh_vertices_total += last_mesh_vertices
	if mesh.get_surface_count() == 0:
		return
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(instance)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape_node := CollisionShape3D.new()
	var collision_started := Time.get_ticks_usec()
	shape_node.shape = collision_mesh.create_trimesh_shape() if collision_mesh.get_surface_count() > 0 else null
	last_rebuild_collision_ms = float(Time.get_ticks_usec() - collision_started) / 1000.0
	collision_build_total_ms += last_rebuild_collision_ms
	body.add_child(shape_node)
	var chunk_nodes: Array = [instance]
	if shape_node.shape != null:
		add_child(body)
		chunk_nodes.append(body)
	else:
		body.free()
	_chunks[index] = chunk_nodes
	if _sway_tanks.size() > 0:
		_material(WorldMap.Type.BUSH).set_shader_parameter("sway_tanks", _sway_tanks)


func set_sway_tanks(tanks: PackedVector4Array) -> void:
	if tanks == _sway_tanks:
		return
	_sway_tanks = tanks
	_material(WorldMap.Type.BUSH).set_shader_parameter("sway_tanks", _sway_tanks)


func _material(type_id: int) -> ShaderMaterial:
	if _materials.has(type_id):
		return _materials[type_id]
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("albedo", _albedo(type_id))
	mat.set_shader_parameter("tile_size", WorldMap.TILE_SIZE)
	mat.set_shader_parameter("style", _style(type_id))
	mat.set_shader_parameter("mortar", 0.12 if type_id == WorldMap.Type.BUSH else (0.0 if type_id == WorldMap.Type.FLOOR else 0.04))
	var texture := _texture(type_id)
	if texture != null:
		mat.set_shader_parameter("albedo_tex", texture)
		mat.set_shader_parameter("tex_weight", 1.0)
		mat.set_shader_parameter("tex_world", 3.0)
		if type_id == WorldMap.Type.BRICK or type_id == WorldMap.Type.STONE or type_id == WorldMap.Type.STEEL:
			var atlas_size: Array = _atlas_layout.get("size", [512, 448])
			var materials: Dictionary = _atlas_layout.get("materials", {})
			var brick_data: Dictionary = materials.get("brick", {})
			var side_rects: Array = brick_data.get("side", [[0, 0, 64, 64]])
			var plate: Array = side_rects[0]
			mat.set_shader_parameter("atlas_resolution", Vector2(float(atlas_size[0]), float(atlas_size[1])))
			mat.set_shader_parameter("atlas_plate_size", Vector2(float(plate[2]), float(plate[3])))
	if type_id == WorldMap.Type.STEEL:
		mat.set_shader_parameter("metallic", 0.42)
		mat.set_shader_parameter("roughness", 0.38)
	elif type_id == WorldMap.Type.BUSH or type_id == WorldMap.Type.WATER:
		mat.set_shader_parameter("metallic", 0.0)
		mat.set_shader_parameter("roughness", 0.55 if type_id == WorldMap.Type.WATER else 0.78)
	elif type_id == WorldMap.Type.ICE:
		mat.set_shader_parameter("metallic", 0.15)
		mat.set_shader_parameter("roughness", 0.28)
	else:
		mat.set_shader_parameter("metallic", 0.0)
		mat.set_shader_parameter("roughness", 0.9)
	_materials[type_id] = mat
	return mat


func _style(type_id: int) -> int:
	match type_id:
		WorldMap.Type.STONE:
			return 1
		WorldMap.Type.STEEL:
			return 2
		WorldMap.Type.BUSH:
			return 3
		WorldMap.Type.FLOOR:
			return 4
		WorldMap.Type.RUBBLE:
			return 5
		WorldMap.Type.WATER:
			return 6
		WorldMap.Type.ICE:
			return 7
		WorldMap.Type.EAGLE:
			return 8
		_:
			return 0


func _albedo(type_id: int) -> Color:
	match type_id:
		WorldMap.Type.BRICK:
			return Color(0.74, 0.26, 0.13)
		WorldMap.Type.STONE:
			return Color(0.58, 0.57, 0.54)
		WorldMap.Type.STEEL:
			return Color(0.73, 0.77, 0.81)
		WorldMap.Type.BUSH:
			return Color(0.2, 0.46, 0.14)
		WorldMap.Type.RUBBLE:
			return Color(0.45, 0.26, 0.14)
		WorldMap.Type.WATER:
			return Color(0.18, 0.42, 0.62)
		WorldMap.Type.ICE:
			return Color(0.72, 0.86, 0.92)
		WorldMap.Type.EAGLE:
			return Color(0.82, 0.62, 0.18)
		WorldMap.Type.FLOOR:
			return Color(0.16, 0.15, 0.14)
		_:
			return Color(0.56, 0.4, 0.22)


func _texture(type_id: int) -> Texture2D:
	var file := ""
	match type_id:
		WorldMap.Type.BRICK, WorldMap.Type.STONE, WorldMap.Type.STEEL:
			file = "voxel_atlas.png"
		WorldMap.Type.RUBBLE:
			file = "brick.png"
		WorldMap.Type.BUSH:
			file = "bush.png"
		WorldMap.Type.WATER:
			file = "water.png"
		WorldMap.Type.ICE:
			file = "ice.png"
		_:
			return null
	return load("res://assets/textures/" + file) as Texture2D


func _free_chunk(index: Vector3i) -> void:
	if not _chunks.has(index):
		return
	for node in _chunks[index]:
		(node as Node).queue_free()
	_chunks.erase(index)


func _chunk_index(tile: Vector3i) -> Vector3i:
	return Vector3i(
		WorldMap.idiv(tile.x, CHUNK_TILES),
		WorldMap.idiv(tile.y, CHUNK_TILES),
		WorldMap.idiv(tile.z, CHUNK_TILES),
	)


func _origin(index: Vector3i) -> Vector3i:
	return index * CHUNK_TILES

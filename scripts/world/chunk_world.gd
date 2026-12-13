class_name ChunkWorld
extends Node3D
## One mesh and one static trimesh per chunk. Remesh only the chunks a shot touched.

const CHUNK_TILES := 24

const _TYPES: Array[int] = [
	WorldMap.Type.FLOOR,
	WorldMap.Type.BRICK,
	WorldMap.Type.STEEL,
	WorldMap.Type.RUBBLE,
]

var map: WorldMap
var _shader: Shader
var _materials: Dictionary = {}
var _chunks: Dictionary = {}
var _pending: Array[Vector3i] = []
var _flush_queued := false


func _ready() -> void:
	_shader = load("res://assets/shaders/voxel_world.gdshader")


func rebuild_all() -> void:
	for key in _chunks.keys():
		_free_chunk(key)
	for x in 2:
		for z in 2:
			_rebuild(Vector3i(x, 0, z))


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
	for index in dirty.keys():
		if index.x < 0 or index.y < 0 or index.z < 0:
			continue
		if index.x > 1 or index.z > 1 or index.y > 0:
			continue
		_rebuild(index)


func _rebuild(index: Vector3i) -> void:
	_free_chunk(index)
	var origin := _origin(index)
	var size := Vector3i(CHUNK_TILES, CHUNK_TILES, CHUNK_TILES)
	var dims := size + Vector3i(2, 2, 2)
	var volume := PackedByteArray()
	volume.resize(dims.x * dims.y * dims.z)
	for z in dims.z:
		for y in dims.y:
			for x in dims.x:
				var world: Vector3i = origin + Vector3i(x - 1, y - 1, z - 1)
				volume[ChunkMesher.volume_index(dims, x, y, z)] = map.tile_type(world)
	var mesh := ArrayMesh.new()
	for type_id in _TYPES:
		var part := ChunkMesher.build_from_volume(volume, dims, origin, size, type_id, WorldMap.TILE_SIZE)
		if part == null:
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0))
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(type_id))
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
	shape_node.shape = mesh.create_trimesh_shape()
	body.add_child(shape_node)
	add_child(body)
	_chunks[index] = [instance, body]


func _material(type_id: int) -> ShaderMaterial:
	if _materials.has(type_id):
		return _materials[type_id]
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("albedo", _albedo(type_id))
	mat.set_shader_parameter("tile_size", WorldMap.TILE_SIZE)
	mat.set_shader_parameter("mortar", 0.07)
	if type_id == WorldMap.Type.STEEL:
		mat.set_shader_parameter("metallic", 0.35)
		mat.set_shader_parameter("roughness", 0.42)
	else:
		mat.set_shader_parameter("metallic", 0.0)
		mat.set_shader_parameter("roughness", 0.9)
	_materials[type_id] = mat
	return mat


func _albedo(type_id: int) -> Color:
	match type_id:
		WorldMap.Type.BRICK:
			return Color(0.76, 0.3, 0.15)
		WorldMap.Type.STEEL:
			return Color(0.74, 0.78, 0.82)
		WorldMap.Type.RUBBLE:
			return Color(0.46, 0.2, 0.11)
		_:
			return Color(0.58, 0.4, 0.22)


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

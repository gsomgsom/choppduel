extends Node
class_name LevelLoader

const DEBUG_RECT_SCRIPT := preload("res://scripts/debug_rect.gd")

@export var tile_map_layer_path: NodePath = ^"../TileMapLayer"
@export var collider_parent_path: NodePath = ^"../LevelColliders"
@export_dir var levels_dir: String = "res://assets/maps"
@export var level_pattern: String = "level_%d.json"
@export var tile_set_source_id: int = 0
@export_file("*.png") var tiles_texture_path: String = "res://assets/tiles/tiles.png"
@export var grid_width: int = 20
@export var grid_height: int = 12
@export var tile_size_px: Vector2i = Vector2i(16, 16)
@export var clear_before_load: bool = true
@export var solid_tile_ids: PackedInt32Array = PackedInt32Array([27, 28, 29, 30, 31, 32, 33, 34])
@export var all_non_zero_tiles_are_solid: bool = true
@export var add_failsafe_floor: bool = true
@export var debug_draw_territory_colliders: bool = false

@export var tile_id_to_atlas_overrides: Dictionary = {}

var current_level_data: Array[int] = []
var current_level_index: int = 1
var _tile_map_layer: TileMapLayer
var _collider_parent: Node2D
var _warned_missing_tile_set: bool = false
var _atlas_columns: int = 0
var _atlas_rows: int = 0


func _ready() -> void:
	_tile_map_layer = get_node_or_null(tile_map_layer_path) as TileMapLayer
	if _tile_map_layer == null:
		push_warning("LevelLoader: TileMapLayer was not found at %s" % tile_map_layer_path)
		return
	_resolve_collider_parent()
	_ensure_runtime_tileset()


func load_level(level_index: int) -> bool:
	current_level_index = level_index
	if _tile_map_layer == null:
		return false

	var path := "%s/%s" % [levels_dir, level_pattern % level_index]
	if not FileAccess.file_exists(path):
		push_warning("Level file not found: %s" % path)
		return false

	var raw_text := FileAccess.get_file_as_string(path)
	var parsed_data := _parse_json_level_data(raw_text)
	if parsed_data.is_empty():
		push_warning("Level %d parsed no data." % level_index)
		return false

	var expected_cells := grid_width * grid_height
	if parsed_data.size() != expected_cells:
		push_warning(
			"Level %d expected %d cells but got %d." % [
				level_index,
				expected_cells,
				parsed_data.size(),
			]
		)

	current_level_data = parsed_data
	_apply_data_to_tilemap(current_level_data)
	_rebuild_level_colliders(current_level_data)
	return true


func get_cells_for_tile_id(tile_id: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for i in range(current_level_data.size()):
		if current_level_data[i] == tile_id:
			var x := i % grid_width
			var y := int(float(i) / float(grid_width))
			cells.append(Vector2i(x, y))
	return cells


func map_cell_to_global(cell: Vector2i) -> Vector2:
	if _tile_map_layer == null:
		return Vector2.ZERO
	if _tile_map_layer.tile_set == null:
		var fallback_local := Vector2(
			(cell.x + 0.5) * tile_size_px.x,
			(cell.y + 0.5) * tile_size_px.y
		)
		return _tile_map_layer.to_global(fallback_local)
	var local_pos := _tile_map_layer.map_to_local(cell)
	return _tile_map_layer.to_global(local_pos)


func get_world_rect() -> Rect2:
	if _tile_map_layer == null:
		return Rect2()
	var origin := _tile_map_layer.to_global(Vector2.ZERO)
	var size := Vector2(grid_width * tile_size_px.x, grid_height * tile_size_px.y)
	return Rect2(origin, size)


func get_tile_size() -> Vector2:
	return Vector2(tile_size_px)


func get_tile_id_at_global(global_position: Vector2) -> int:
	if _tile_map_layer == null:
		return -1
	var local_position := _tile_map_layer.to_local(global_position)
	var cell := _tile_map_layer.local_to_map(local_position)
	if cell.x < 0 or cell.y < 0 or cell.x >= grid_width or cell.y >= grid_height:
		return -1
	var index := cell.y * grid_width + cell.x
	if index < 0 or index >= current_level_data.size():
		return -1
	return current_level_data[index]


func atlas_coords_for_id(tile_id: int) -> Vector2i:
	if tile_id_to_atlas_overrides.has(tile_id):
		return tile_id_to_atlas_overrides[tile_id]
	if tile_id < 0 or _atlas_columns <= 0:
		return Vector2i(-1, -1)

	var x := tile_id % _atlas_columns
	var y := int(float(tile_id) / float(_atlas_columns))
	if y < 0 or y >= _atlas_rows:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


func _parse_json_level_data(raw_text: String) -> Array[int]:
	var parsed_variant: Variant = JSON.parse_string(raw_text)
	if typeof(parsed_variant) != TYPE_DICTIONARY:
		return []

	var parsed_dict := parsed_variant as Dictionary
	if not parsed_dict.has("data"):
		return []

	var raw_data_variant: Variant = parsed_dict.get("data")
	if typeof(raw_data_variant) != TYPE_ARRAY:
		return []
	var raw_data: Array = raw_data_variant

	var values: Array[int] = []
	for entry: Variant in raw_data:
		values.append(int(entry))
	return values


func _apply_data_to_tilemap(data: Array[int]) -> void:
	if _tile_map_layer == null:
		return
	if _tile_map_layer.tile_set == null:
		if not _warned_missing_tile_set:
			push_warning("TileMapLayer has no TileSet. Assign one in the scene to render level tiles.")
			_warned_missing_tile_set = true
		return

	if clear_before_load:
		_tile_map_layer.clear()

	for i in range(data.size()):
		var x := i % grid_width
		var y := int(float(i) / float(grid_width))
		var tile_id := data[i]
		var atlas := atlas_coords_for_id(tile_id)
		if atlas == Vector2i(-1, -1):
			continue
		_tile_map_layer.set_cell(Vector2i(x, y), tile_set_source_id, atlas)


func _ensure_runtime_tileset() -> void:
	if _tile_map_layer == null or _tile_map_layer.tile_set != null:
		return
	if not ResourceLoader.exists(tiles_texture_path):
		if not _warned_missing_tile_set:
			push_warning("Tiles texture not found: %s" % tiles_texture_path)
			_warned_missing_tile_set = true
		return

	var tiles_texture := load(tiles_texture_path) as Texture2D
	if tiles_texture == null:
		if not _warned_missing_tile_set:
			push_warning("Failed to load tiles texture: %s" % tiles_texture_path)
			_warned_missing_tile_set = true
		return

	var tile_set := TileSet.new()
	tile_set.tile_size = tile_size_px
	var atlas_source := TileSetAtlasSource.new()
	atlas_source.texture = tiles_texture
	atlas_source.texture_region_size = tile_size_px

	var tex_size := tiles_texture.get_size()
	_atlas_columns = int(floor(tex_size.x / tile_size_px.x))
	_atlas_rows = int(floor(tex_size.y / tile_size_px.y))
	if _atlas_columns <= 0 or _atlas_rows <= 0:
		push_warning("Invalid atlas dimensions for %s" % tiles_texture_path)
		return

	for y in range(_atlas_rows):
		for x in range(_atlas_columns):
			var atlas_coords := Vector2i(x, y)
			if atlas_source.get_tile_at_coords(atlas_coords) == Vector2i(-1, -1):
				atlas_source.create_tile(atlas_coords)

	tile_set.add_source(atlas_source, tile_set_source_id)
	_tile_map_layer.tile_set = tile_set

	for key in tile_id_to_atlas_overrides.keys():
		var atlas: Variant = tile_id_to_atlas_overrides[key]
		if atlas is Vector2i:
			var atlas_coords := atlas as Vector2i
			if atlas_source.get_tile_at_coords(atlas_coords) == Vector2i(-1, -1):
				atlas_source.create_tile(atlas_coords)


func _resolve_collider_parent() -> void:
	_collider_parent = get_node_or_null(collider_parent_path) as Node2D
	if _collider_parent != null:
		return

	_collider_parent = Node2D.new()
	_collider_parent.name = "LevelColliders"
	if _tile_map_layer != null and _tile_map_layer.get_parent() != null:
		_tile_map_layer.get_parent().add_child(_collider_parent)
	else:
		add_child(_collider_parent)


func _rebuild_level_colliders(data: Array[int]) -> void:
	if _collider_parent == null:
		return

	for child in _collider_parent.get_children():
		child.queue_free()

	for i in range(data.size()):
		var tile_id := data[i]
		var is_solid := tile_id != 0 if all_non_zero_tiles_are_solid else solid_tile_ids.has(tile_id)
		if not is_solid:
			continue

		var x := i % grid_width
		var y := int(float(i) / float(grid_width))
		var local_center := _cell_center_local(Vector2i(x, y))
		var cell_global := _tile_map_layer.to_global(local_center)

		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 1
		var shape_node := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(tile_size_px)
		shape_node.shape = rect
		body.add_child(shape_node)
		if debug_draw_territory_colliders:
			var debug_rect := DEBUG_RECT_SCRIPT.new()
			debug_rect.size = Vector2(tile_size_px)
			debug_rect.line_color = Color(1.0, 1.0, 0.0, 0.85)
			debug_rect.line_width = 1.0
			body.add_child(debug_rect)

		_collider_parent.add_child(body)
		body.position = _collider_parent.to_local(cell_global)

	if add_failsafe_floor:
		_add_failsafe_floor_collider()


func _add_failsafe_floor_collider() -> void:
	if _collider_parent == null or _tile_map_layer == null:
		return

	var world_size := Vector2(grid_width * tile_size_px.x, grid_height * tile_size_px.y)
	var local_center := Vector2(world_size.x * 0.5, world_size.y + tile_size_px.y * 0.5)
	var floor_global := _tile_map_layer.to_global(local_center)

	var floor_body := StaticBody2D.new()
	floor_body.name = "FailsafeFloor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 1

	var floor_shape_node := CollisionShape2D.new()
	var floor_shape := RectangleShape2D.new()
	floor_shape.size = Vector2(world_size.x, tile_size_px.y)
	floor_shape_node.shape = floor_shape
	floor_body.add_child(floor_shape_node)
	if debug_draw_territory_colliders:
		var debug_floor := DEBUG_RECT_SCRIPT.new()
		debug_floor.size = Vector2(world_size.x, tile_size_px.y)
		debug_floor.line_color = Color(1.0, 1.0, 0.0, 0.85)
		debug_floor.line_width = 1.0
		floor_body.add_child(debug_floor)

	_collider_parent.add_child(floor_body)
	floor_body.position = _collider_parent.to_local(floor_global)


func _cell_center_local(cell: Vector2i) -> Vector2:
	return Vector2(
		(cell.x + 0.5) * tile_size_px.x,
		(cell.y + 0.5) * tile_size_px.y
	)

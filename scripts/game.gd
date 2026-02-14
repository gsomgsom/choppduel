extends Node2D

@export var level_loader_path: NodePath = ^"LevelLoader"
@export var p1_path: NodePath = ^"P1"
@export var p2_path: NodePath = ^"P2"
@export var bullets_path: NodePath = ^"Bullets"
@export var starting_level_index: int = 1
@export var target_score: int = 10

@onready var level_loader: LevelLoader = get_node_or_null(level_loader_path) as LevelLoader
@onready var p1: Helicopter = get_node_or_null(p1_path) as Helicopter
@onready var p2: Helicopter = get_node_or_null(p2_path) as Helicopter
@onready var bullets_root: Node2D = get_node_or_null(bullets_path) as Node2D

var p1_score: int = 0
var p2_score: int = 0
var _match_over: bool = false
var winner_message: String = ""

signal request_menu


func _ready() -> void:
	_setup_input_map()
	_setup_players()
	_load_start_level()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		emit_signal("request_menu")
		get_viewport().set_input_as_handled()


func _setup_players() -> void:
	if p1 != null:
		p1.player_prefix = "p1"
		p1.set_level_loader(level_loader)
		p1.set_bullet_parent(bullets_root)
		p1.died.connect(_on_helicopter_died)
	if p2 != null:
		p2.player_prefix = "p2"
		p2.set_level_loader(level_loader)
		p2.set_bullet_parent(bullets_root)
		p2.died.connect(_on_helicopter_died)


func _load_start_level() -> void:
	if level_loader == null:
		push_warning("Game: LevelLoader not found at %s" % level_loader_path)
		return

	if level_loader.load_level(starting_level_index):
		_spawn_players_at_corners()
		_apply_world_bounds()


func _spawn_players_at_corners() -> void:
	if level_loader == null:
		return

	var left_top_cell := Vector2i(0, 0)
	var right_top_cell := Vector2i(level_loader.grid_width - 1, 0)

	if p1 != null:
		var p1_spawn := level_loader.map_cell_to_global(left_top_cell)
		p1.reset_for_spawn(p1_spawn)

	if p2 != null:
		var p2_spawn := level_loader.map_cell_to_global(right_top_cell)
		p2.reset_for_spawn(p2_spawn)


func _apply_world_bounds() -> void:
	var world_rect := level_loader.get_world_rect()
	if p1 != null:
		p1.set_world_bounds(world_rect)
	if p2 != null:
		p2.set_world_bounds(world_rect)


func _on_helicopter_died(victim: Helicopter, _killer: Helicopter, _reason: String) -> void:
	if _match_over:
		return

	if victim == p1:
		p2_score += 1
	elif victim == p2:
		p1_score += 1

	if p1_score >= target_score or p2_score >= target_score:
		_match_over = true
		_end_match()
		return

	var timer := get_tree().create_timer(1.1)
	await timer.timeout
	if victim == null or not is_instance_valid(victim):
		return
	var opponent := p2 if victim == p1 else p1
	var spawn := _choose_spawn_farther_from(opponent.global_position if opponent != null else Vector2.ZERO)
	victim.reset_for_spawn(spawn)


func _choose_spawn_farther_from(opponent_position: Vector2) -> Vector2:
	var left_spawn := level_loader.map_cell_to_global(Vector2i(0, 0))
	var right_spawn := level_loader.map_cell_to_global(Vector2i(level_loader.grid_width - 1, 0))
	if left_spawn.distance_to(opponent_position) >= right_spawn.distance_to(opponent_position):
		return left_spawn
	return right_spawn


func _end_match() -> void:
	winner_message = "Player 1 won!\nPress ESC" if p1_score >= target_score else "Player 2 won!\nPress ESC"

	if p1 != null:
		p1.set_controls_enabled(false)
		p1.velocity = Vector2.ZERO
	if p2 != null:
		p2.set_controls_enabled(false)
		p2.velocity = Vector2.ZERO

	if bullets_root != null:
		for child in bullets_root.get_children():
			child.queue_free()


func _setup_input_map() -> void:
	_bind_key("p2_up", KEY_W)
	_bind_key("p2_down", KEY_S)
	_bind_key("p2_left", KEY_A)
	_bind_key("p2_right", KEY_D)
	_bind_key("p2_fire", KEY_SHIFT, KEY_LOCATION_LEFT)

	_bind_key("p1_up", KEY_UP)
	_bind_key("p1_down", KEY_DOWN)
	_bind_key("p1_left", KEY_LEFT)
	_bind_key("p1_right", KEY_RIGHT)
	_bind_key("p1_fire", KEY_BACKSPACE)

	_bind_key("ui_cancel", KEY_ESCAPE)

func _bind_key(action_name: String, keycode: Key, location: int = KEY_LOCATION_UNSPECIFIED) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	InputMap.action_erase_events(action_name)

	var key_event := InputEventKey.new()
	key_event.keycode = keycode
	key_event.location = location as KeyLocation
	InputMap.action_add_event(action_name, key_event)


func set_starting_level(level_index: int) -> void:
	starting_level_index = maxi(1, level_index)

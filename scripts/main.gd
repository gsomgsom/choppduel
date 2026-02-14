extends Node

@export_file("*.tscn") var menu_scene_path: String = "res://scenes/menu.tscn"
@export_file("*.tscn") var game_scene_path: String = "res://scenes/game.tscn"
@export var fade_duration: float = 0.25

@onready var scene_root: Node = $SceneRoot
@onready var fade_rect: ColorRect = $FadeLayer/FadeRect

var _active_scene: Node
var _menu_scene: PackedScene
var _game_scene: PackedScene
var _is_transitioning: bool = false
var _selected_level: int = 1


func _ready() -> void:
	_menu_scene = load(menu_scene_path) as PackedScene
	_game_scene = load(game_scene_path) as PackedScene
	fade_rect.color = Color(0, 0, 0, 0)
	await _switch_to_menu(_selected_level, false)


func _connect_menu(menu: Node) -> void:
	if menu.has_signal("start_game"):
		menu.start_game.connect(_on_menu_start_game)


func _connect_game(game: Node) -> void:
	if game.has_signal("request_menu"):
		game.request_menu.connect(_on_game_request_menu)


func _on_menu_start_game(level_index: int) -> void:
	_selected_level = level_index
	await _switch_to_game(level_index)


func _on_game_request_menu() -> void:
	await _switch_to_menu(_selected_level, true)


func _switch_to_menu(initial_level: int, with_fade: bool) -> void:
	if _menu_scene == null:
		return
	if _is_transitioning:
		return
	_is_transitioning = true
	if with_fade:
		await _fade_to(1.0)
	var menu_instance := _menu_scene.instantiate()
	if menu_instance.has_method("set"):
		menu_instance.set("selected_level", initial_level)
	_replace_active_scene(menu_instance)
	_connect_menu(_active_scene)
	if with_fade:
		await _fade_to(0.0)
	_is_transitioning = false


func _switch_to_game(level_index: int) -> void:
	if _game_scene == null:
		return
	if _is_transitioning:
		return
	_is_transitioning = true
	await _fade_to(1.0)
	var game_instance := _game_scene.instantiate()
	if game_instance.has_method("set_starting_level"):
		game_instance.set_starting_level(level_index)
	_replace_active_scene(game_instance)
	_connect_game(_active_scene)
	await _fade_to(0.0)
	_is_transitioning = false


func _replace_active_scene(new_scene: Node) -> void:
	if _active_scene != null and is_instance_valid(_active_scene):
		_active_scene.queue_free()
	scene_root.add_child(new_scene)
	_active_scene = new_scene


func _fade_to(alpha: float) -> void:
	var tween := create_tween()
	tween.tween_property(fade_rect, "color", Color(0, 0, 0, alpha), fade_duration)
	await tween.finished

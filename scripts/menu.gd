extends Node2D

@export_file("*.ttf") var menu_font_path: String = "res://assets/fonts/OperationNapalm-Regular.ttf"
@export_file("*.png") var logo_texture_path: String = "res://assets/tiles/logo.png"
@export var max_level: int = 50
@export var selected_level: int = 1

@onready var menu_label: Label = $MenuLabel
@onready var mod_player: ModPlayer = $ModPlayer

var _is_help_screen: bool = false
var _menu_font: FontFile
var _logo_texture: Texture2D
var _logo_sprite: Sprite2D

signal start_game(level_index: int)


func _ready() -> void:
	if ResourceLoader.exists(menu_font_path):
		_menu_font = load(menu_font_path) as FontFile
		if _menu_font != null:
			menu_label.add_theme_font_override("font", _menu_font)
			menu_label.add_theme_font_size_override("font_size", 7)
	if ResourceLoader.exists(logo_texture_path):
		_logo_texture = load(logo_texture_path) as Texture2D
		_build_logo()
	_refresh_text()
	mod_player.file = "res://assets/music/intro.mod"
	mod_player.playing = true


func _unhandled_input(event: InputEvent) -> void:
	if _is_help_screen:
		if _is_escape(event):
			_is_help_screen = false
			_refresh_text()
			get_viewport().set_input_as_handled()
		return

	if _is_function_key(event, KEY_F1):
		emit_signal("start_game", selected_level)
		get_viewport().set_input_as_handled()
		return
	if _is_function_key(event, KEY_F2) or _is_function_key(event, KEY_F4):
		selected_level += 1
		if selected_level > max_level:
			selected_level = 1
		_refresh_text()
		get_viewport().set_input_as_handled()
		return
	if _is_function_key(event, KEY_F5):
		_is_help_screen = true
		_refresh_text()
		get_viewport().set_input_as_handled()
		return
	if _is_function_key(event, KEY_F10):
		get_tree().quit()
		get_viewport().set_input_as_handled()


func _refresh_text() -> void:
	if _is_help_screen:
		menu_label.text = "Chopper Duel remake\n\nOriginal game by Addict software, 1993\nGodot remake by Zhelnin Evgenii, 2026\n\nPlayer 1 keys:\nMove: WASD, Fire: Shift\n\nPlayer 2 keys:\n Move: Arrow keys, Fire: Backspace\n\n[Press ESC]"
		return

	menu_label.text = "F1 - Start game\nF4 - Battle field: %d\nF5 - Help & Credits\nF10 - Exit" % selected_level


func _build_logo() -> void:
	if _logo_texture == null or _logo_sprite != null:
		return
	_logo_sprite = Sprite2D.new()
	_logo_sprite.name = "Logo"
	_logo_sprite.texture = _logo_texture
	_logo_sprite.centered = true
	_logo_sprite.position = Vector2(160, 30)
	add_child(_logo_sprite)


func _is_function_key(event: InputEvent, keycode: Key) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		return (event as InputEventKey).keycode == keycode
	return false


func _is_escape(event: InputEvent) -> bool:
	return _is_function_key(event, KEY_ESCAPE)

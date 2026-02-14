extends CanvasLayer

const P1_SCORE_LINES: Array = [
	[Vector2(106.5, 1), Vector2(106.5, 7)],
	[Vector2(108.5, 1), Vector2(108.5, 7)],
	[Vector2(110.5, 1), Vector2(110.5, 7)],
	[Vector2(112.5, 1), Vector2(112.5, 7)],
	[Vector2(104.5, 5.5), Vector2(114.5, 2.5)],

	[Vector2(116.5, 1), Vector2(116.5, 7)],
	[Vector2(118.5, 1), Vector2(118.5, 7)],
	[Vector2(120.5, 1), Vector2(120.5, 7)],
	[Vector2(122.5, 1), Vector2(122.5, 7)],
	[Vector2(114.5, 5.5), Vector2(124.5, 2.5)],
]

const P2_SCORE_LINES: Array = [
	[Vector2(299.5, 1), Vector2(299.5, 7)],
	[Vector2(301.5, 1), Vector2(301.5, 7)],
	[Vector2(303.5, 1), Vector2(303.5, 7)],
	[Vector2(305.5, 1), Vector2(305.5, 7)],
	[Vector2(297.5, 5.5), Vector2(307.5, 2.5)],

	[Vector2(309.5, 1), Vector2(309.5, 7)],
	[Vector2(311.5, 1), Vector2(311.5, 7)],
	[Vector2(313.5, 1), Vector2(313.5, 7)],
	[Vector2(315.5, 1), Vector2(315.5, 7)],
	[Vector2(307.5, 5.5), Vector2(317.5, 2.5)],
]

@export var game_path: NodePath = ^".."
@export var p1_path: NodePath = ^"../P1"
@export var p2_path: NodePath = ^"../P2"
@export_file("*.png") var status_texture_path: String = "res://assets/tiles/status.png"
@export_file("*.ttf") var winner_font_path: String = "res://assets/fonts/OperationNapalm-Regular.ttf"

@export var p1_bar_start: Vector2 = Vector2(36.0, 2.0)
@export var p1_bar_end: Vector2 = Vector2(68.0, 6.0)
@export var p2_bar_start: Vector2 = Vector2(229.0, 2.0)
@export var p2_bar_end: Vector2 = Vector2(261.0, 6.0)

@export var p1_fuel_color: Color = Color(0.3, 0.95, 0.3)
@export var p2_fuel_color: Color = Color(0.95, 0.2, 0.2)
@export var fuel_back_color: Color = Color(0.15, 0.15, 0.15)

var _status_texture: Texture2D
var _winner_font: FontFile
var _root: Node2D
var _p1_back: ColorRect
var _p1_fill: ColorRect
var _p2_back: ColorRect
var _p2_fill: ColorRect
var _p1_score_marks: Array[Line2D] = []
var _p2_score_marks: Array[Line2D] = []
var _winner_label: Label

@onready var game: Node2D = get_node_or_null(game_path) as Node2D
@onready var p1: Helicopter = get_node_or_null(p1_path) as Helicopter
@onready var p2: Helicopter = get_node_or_null(p2_path) as Helicopter


func _ready() -> void:
	if ResourceLoader.exists(status_texture_path):
		_status_texture = load(status_texture_path) as Texture2D
	if ResourceLoader.exists(winner_font_path):
		_winner_font = load(winner_font_path) as FontFile
	_build_ui()


func _process(_delta: float) -> void:
	_update_fuel_bars()
	_update_score_marks()
	_update_winner_label()


func _fuel_ratio(heli: Helicopter) -> float:
	if heli == null or heli.max_fuel <= 0.0:
		return 0.0
	return heli.fuel / heli.max_fuel


func _bar_rect(a: Vector2, b: Vector2) -> Rect2:
	return Rect2(a, Vector2(b.x - a.x, b.y - a.y))


func _build_ui() -> void:
	if _root != null:
		return

	_root = Node2D.new()
	_root.name = "HUDRoot"
	add_child(_root)

	if _status_texture != null:
		var status_sprite := Sprite2D.new()
		status_sprite.texture = _status_texture
		status_sprite.centered = false
		_root.add_child(status_sprite)

	var p1_rect := _bar_rect(p1_bar_start, p1_bar_end)
	var p2_rect := _bar_rect(p2_bar_start, p2_bar_end)

	_p1_back = _create_bar_rect("P1Back", p1_rect, fuel_back_color)
	_p1_fill = _create_bar_rect("P1Fill", p1_rect, p1_fuel_color)
	_p2_back = _create_bar_rect("P2Back", p2_rect, fuel_back_color)
	_p2_fill = _create_bar_rect("P2Fill", p2_rect, p2_fuel_color)

	_root.add_child(_p1_back)
	_root.add_child(_p1_fill)
	_root.add_child(_p2_back)
	_root.add_child(_p2_fill)
	_winner_label = Label.new()
	_winner_label.name = "WinnerLabel"
	_winner_label.position = Vector2(160, 100)
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_winner_label.size = Vector2(320, 24)
	_winner_label.offset_left = -160
	_winner_label.offset_top = -12
	_winner_label.modulate = Color(1.0, 1.0, 1.0)
	if _winner_font != null:
		_winner_label.add_theme_font_override("font", _winner_font)
		_winner_label.add_theme_font_size_override("font_size", 7)
	_winner_label.visible = false
	_root.add_child(_winner_label)

	_build_score_marks()
	_update_fuel_bars()
	_update_score_marks()
	_update_winner_label()


func _create_bar_rect(node_name: String, rect: Rect2, color: Color) -> ColorRect:
	var bar := ColorRect.new()
	bar.name = node_name
	bar.position = rect.position
	bar.size = rect.size
	bar.color = color
	return bar


func _update_fuel_bars() -> void:
	if _p1_fill == null or _p2_fill == null:
		return

	var p1_rect := _bar_rect(p1_bar_start, p1_bar_end)
	var p2_rect := _bar_rect(p2_bar_start, p2_bar_end)
	var p1_ratio := clampf(_fuel_ratio(p1), 0.0, 1.0)
	var p2_ratio := clampf(_fuel_ratio(p2), 0.0, 1.0)

	_p1_fill.position = p1_rect.position
	_p2_fill.position = p2_rect.position
	_p1_fill.size = Vector2(p1_rect.size.x * p1_ratio, p1_rect.size.y)
	_p2_fill.size = Vector2(p2_rect.size.x * p2_ratio, p2_rect.size.y)


func _build_score_marks() -> void:
	for points in P1_SCORE_LINES:
		var mark := _create_score_line(points[0], points[1])
		_p1_score_marks.append(mark)
		_root.add_child(mark)

	for points in P2_SCORE_LINES:
		var mark := _create_score_line(points[0], points[1])
		_p2_score_marks.append(mark)
		_root.add_child(mark)


func _create_score_line(start: Vector2, finish: Vector2) -> Line2D:
	var line := Line2D.new()
	line.width = 1.0
	line.default_color = Color(1.0, 0.15, 0.15)
	line.antialiased = false
	line.add_point(start)
	line.add_point(finish)
	line.visible = false
	return line


func _update_score_marks() -> void:
	var p1_score := 0
	var p2_score := 0
	if game != null:
		p1_score = int(game.get("p1_score"))
		p2_score = int(game.get("p2_score"))

	for i in range(_p1_score_marks.size()):
		_p1_score_marks[i].visible = i < p1_score
	for i in range(_p2_score_marks.size()):
		_p2_score_marks[i].visible = i < p2_score


func _update_winner_label() -> void:
	if _winner_label == null:
		return
	var text := ""
	if game != null:
		text = str(game.get("winner_message"))
	_winner_label.text = text
	_winner_label.visible = not text.is_empty()

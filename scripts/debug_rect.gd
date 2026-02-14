extends Node2D

@export var size: Vector2 = Vector2(16, 16)
@export var line_color: Color = Color.YELLOW
@export var line_width: float = 1.0


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var half := size * 0.5
	var rect := Rect2(-half, size)
	draw_rect(rect, line_color, false, line_width)

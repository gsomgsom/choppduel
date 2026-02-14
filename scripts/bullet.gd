extends Area2D
class_name Bullet

@export var speed: float = 70.0
@export var life_seconds: float = 3.0
@export var radius: float = 1.0
@export var debug_draw: bool = true

var direction: Vector2 = Vector2.RIGHT
var owner_helicopter: Helicopter
var world_bounds: Rect2 = Rect2()
var has_world_bounds: bool = false
var _age: float = 0.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 1
	monitoring = true
	monitorable = true
	_ensure_collision_shape()


func _physics_process(delta: float) -> void:
	var from := global_position
	var to := from + direction.normalized() * speed * delta

	var query := PhysicsRayQueryParameters2D.create(from, to)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.collision_mask = 1

	var space := get_world_2d().direct_space_state
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var collider: Variant = hit["collider"]
		if collider != owner_helicopter:
			if collider is Helicopter:
				var target := collider as Helicopter
				target.kill(owner_helicopter, "bullet")
			queue_free()
			return

	global_position = to
	_age += delta
	if _age >= life_seconds:
		queue_free()
		return
	if has_world_bounds and not world_bounds.grow(radius * 2.0).has_point(global_position):
		queue_free()
		return


func set_world_bounds(bounds: Rect2) -> void:
	world_bounds = bounds
	has_world_bounds = true


func _ensure_collision_shape() -> void:
	for child in get_children():
		if child is CollisionShape2D:
			return
	var shape_node := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	shape_node.shape = shape
	add_child(shape_node)


func _draw() -> void:
	if not debug_draw:
		return
	draw_circle(Vector2.ZERO, radius, Color(1.0, 1.0, 1.0))

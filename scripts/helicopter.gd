extends CharacterBody2D
class_name Helicopter

const GREEN_LEFT_FRAMES: Array[int] = [1, 2, 3, 4, 5, 6]
const RED_LEFT_FRAMES: Array[int] = [7, 8, 9, 10, 11, 12]
const GREEN_RIGHT_FRAMES: Array[int] = [14, 15, 16, 17, 18, 19]
const RED_RIGHT_FRAMES: Array[int] = [20, 21, 22, 23, 24, 25]
const EXPLOSION_FRAMES_COUNT: int = 12

@export var player_prefix: String = "p1"
@export var gravity: float = 100.0
@export var thrust_strength: float = 370.0
@export var horizontal_accel: float = 285.0
@export var friction: float = 185.0
@export var max_horizontal_speed: float = 78.0
@export var max_speed: float = 90.0

@export var rotor_path: NodePath = ^"Rotor"
@export var rotor_base_rpm: float = 1.0
@export var rotor_thrust_bonus: float = 2.0
@export var rotor_fall_speed_reference: float = 260.0

@export var max_fuel: float = 100.0
@export var base_fuel_burn_rate: float = 1.2
@export var active_fuel_burn_rate: float = 1.2
@export var refuel_tile_id: int = 34
@export var refuel_rate: float = 10.0
@export var landing_speed_threshold: float = 18.0
@export var hitbox_size: Vector2 = Vector2(18, 12)
@export_file("*.png") var tiles_texture_path: String = "res://assets/tiles/tiles.png"
@export var frame_size_px: Vector2i = Vector2i(16, 16)
@export var debug_draw_body: bool = false
@export var debug_draw_collision: bool = false
@export var critical_collision_speed: float = 80.0
@export var max_active_bullets: int = 10
@export var bullet_spawn_offset: float = 10.0

var fuel: float = max_fuel
var controls_enabled: bool = true
var world_bounds_enabled: bool = false
var world_bounds: Rect2 = Rect2()
var level_loader: LevelLoader
var _atlas_columns: int = 0
var _atlas_rows: int = 0
var _has_visual_sprite: bool = false
var _facing_right: bool = false
var _is_dead: bool = false
var _active_bullets: Array[Bullet] = []
var _bullet_parent: Node2D
var _explosion_texture: Texture2D

@onready var rotor: AnimatedSprite2D = get_node_or_null(rotor_path) as AnimatedSprite2D
@onready var body_sprite: AnimatedSprite2D = get_node_or_null(^"Body") as AnimatedSprite2D
@onready var explosion_sprite: AnimatedSprite2D = get_node_or_null(^"Explosion") as AnimatedSprite2D

signal died(victim: Helicopter, killer: Helicopter, reason: String)


func _ready() -> void:
	fuel = max_fuel
	collision_layer = 1
	collision_mask = 1
	_ensure_collision_shape()
	_ensure_visual_sprite()
	_ensure_explosion_sprite()
	_build_body_animations()
	_build_explosion_animation()
	if rotor != null:
		if rotor.sprite_frames != null and rotor.sprite_frames.has_animation("spin"):
			rotor.play("spin")
		elif rotor.sprite_frames != null and rotor.sprite_frames.get_animation_names().size() > 0:
			rotor.play()


func _physics_process(delta: float) -> void:
	if _is_dead:
		return

	var has_fuel := fuel > 0.0
	var can_control := controls_enabled and has_fuel

	var thrust_pressed := can_control and Input.is_action_pressed(_action_name("up"))
	var horizontal_input := 0.0
	var fire_pressed := can_control and Input.is_action_just_pressed(_action_name("fire"))
	if can_control:
		horizontal_input = Input.get_axis(_action_name("left"), _action_name("right"))
	if fire_pressed:
		_fire_bullet()

	var pre_move_velocity := velocity

	velocity.y += gravity * delta
	if thrust_pressed:
		velocity.y -= thrust_strength * delta

	if absf(horizontal_input) > 0.001:
		velocity.x = move_toward(
			velocity.x,
			horizontal_input * max_horizontal_speed,
			horizontal_accel * delta
		)
	else:
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	velocity = velocity.limit_length(max_speed)
	move_and_slide()
	_constrain_to_bounds()
	_check_collision_death(pre_move_velocity)

	_update_fuel(delta, thrust_pressed, horizontal_input)
	if fuel <= 0.0:
		kill(null, "fuel")
		return
	_update_rotor(thrust_pressed)
	_update_body_animation(thrust_pressed, horizontal_input)
	queue_redraw()


func _update_fuel(delta: float, thrust_pressed: bool, horizontal_input: float) -> void:
	if _is_refueling():
		fuel = max_fuel
		return

	if fuel <= 0.0:
		fuel = 0.0
		return

	var input_applied := thrust_pressed or absf(horizontal_input) > 0.001
	var burn_rate := base_fuel_burn_rate + (active_fuel_burn_rate if input_applied else 0.0)
	fuel = maxf(0.0, fuel - burn_rate * delta)


func _update_rotor(is_thrusting: bool) -> void:
	var vertical_load := absf(velocity.y) / maxf(1.0, rotor_fall_speed_reference)
	var animation_speed := rotor_base_rpm + (rotor_thrust_bonus if is_thrusting else 0.0) + vertical_load
	if rotor != null:
		rotor.speed_scale = animation_speed
	if body_sprite != null and _has_visual_sprite:
		body_sprite.speed_scale = animation_speed


func _action_name(action_suffix: String) -> String:
	return "%s_%s" % [player_prefix, action_suffix]


func set_world_bounds(bounds: Rect2) -> void:
	world_bounds = bounds
	world_bounds_enabled = true


func set_level_loader(loader: LevelLoader) -> void:
	level_loader = loader


func set_bullet_parent(parent: Node2D) -> void:
	_bullet_parent = parent


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled


func reset_for_spawn(spawn_position: Vector2) -> void:
	_is_dead = false
	fuel = max_fuel
	velocity = Vector2.ZERO
	global_position = spawn_position
	_show_flight_visuals()
	set_physics_process(true)
	set_process(true)
	for child in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).disabled = false


func kill(killer: Helicopter = null, reason: String = "collision") -> void:
	if _is_dead:
		return
	_is_dead = true
	velocity = Vector2.ZERO
	_hide_flight_visuals()
	for child in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).disabled = true
	_play_explosion()
	emit_signal("died", self, killer, reason)


func _ensure_collision_shape() -> void:
	for child in get_children():
		if child is CollisionShape2D:
			return

	var collider := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = hitbox_size
	collider.shape = rect
	add_child(collider)


func _ensure_visual_sprite() -> void:
	if body_sprite != null:
		return
	body_sprite = AnimatedSprite2D.new()
	body_sprite.name = "Body"
	add_child(body_sprite)


func _ensure_explosion_sprite() -> void:
	if explosion_sprite != null:
		return
	explosion_sprite = AnimatedSprite2D.new()
	explosion_sprite.name = "Explosion"
	explosion_sprite.visible = false
	add_child(explosion_sprite)


func _build_body_animations() -> void:
	if body_sprite == null:
		return
	if not ResourceLoader.exists(tiles_texture_path):
		_has_visual_sprite = false
		return

	var texture := load(tiles_texture_path) as Texture2D
	if texture == null:
		_has_visual_sprite = false
		return

	var tex_size := texture.get_size()
	_atlas_columns = int(floor(tex_size.x / frame_size_px.x))
	_atlas_rows = int(floor(tex_size.y / frame_size_px.y))
	if _atlas_columns <= 0:
		_has_visual_sprite = false
		return

	var frames := SpriteFrames.new()
	_add_animation(frames, "green_left", texture, GREEN_LEFT_FRAMES)
	_add_animation(frames, "green_right", texture, GREEN_RIGHT_FRAMES)
	_add_animation(frames, "red_left", texture, RED_LEFT_FRAMES)
	_add_animation(frames, "red_right", texture, RED_RIGHT_FRAMES)

	body_sprite.sprite_frames = frames
	_has_visual_sprite = true
	_explosion_texture = texture
	_play_directional_animation()


func _add_animation(frames: SpriteFrames, animation_name: String, texture: Texture2D, indices: Array[int]) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_loop(animation_name, true)
	frames.set_animation_speed(animation_name, 10.0)
	for frame_index in indices:
		var atlas := _atlas_texture_from_index(texture, frame_index)
		if atlas != null:
			frames.add_frame(animation_name, atlas)


func _atlas_texture_from_index(texture: Texture2D, frame_index: int) -> AtlasTexture:
	if _atlas_columns <= 0 or frame_index < 0:
		return null
	var atlas_x := frame_index % _atlas_columns
	var atlas_y := int(float(frame_index) / float(_atlas_columns))
	var region := Rect2(
		Vector2(atlas_x * frame_size_px.x, atlas_y * frame_size_px.y),
		Vector2(frame_size_px)
	)
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = region
	return atlas


func _update_body_animation(_is_thrusting: bool, horizontal_input: float) -> void:
	if body_sprite == null or not _has_visual_sprite:
		return
	if horizontal_input > 0.05:
		_facing_right = true
	elif horizontal_input < -0.05:
		_facing_right = false
	_play_directional_animation()


func _play_directional_animation() -> void:
	if body_sprite == null or not _has_visual_sprite:
		return
	var animation_name := ""
	if player_prefix == "p1":
		animation_name = "green_right" if _facing_right else "green_left"
	else:
		animation_name = "red_right" if _facing_right else "red_left"
	if body_sprite.sprite_frames == null or not body_sprite.sprite_frames.has_animation(animation_name):
		return
	if body_sprite.animation != animation_name:
		body_sprite.play(animation_name)
	elif not body_sprite.is_playing():
		body_sprite.play(animation_name)


func _build_explosion_animation() -> void:
	if explosion_sprite == null or _explosion_texture == null or _atlas_columns <= 0 or _atlas_rows <= 0:
		return
	var total_frames := _atlas_columns * _atlas_rows
	var start_idx: int = maxi(0, total_frames - EXPLOSION_FRAMES_COUNT)
	var frames := SpriteFrames.new()
	frames.add_animation("explode")
	frames.set_animation_loop("explode", false)
	frames.set_animation_speed("explode", 16.0)
	for i in range(start_idx, total_frames):
		var atlas := _atlas_texture_from_index(_explosion_texture, i)
		if atlas != null:
			frames.add_frame("explode", atlas)
	explosion_sprite.sprite_frames = frames
	explosion_sprite.animation_finished.connect(_on_explosion_finished)


func _play_explosion() -> void:
	if explosion_sprite == null or explosion_sprite.sprite_frames == null:
		return
	explosion_sprite.visible = true
	explosion_sprite.play("explode")


func _hide_flight_visuals() -> void:
	if body_sprite != null:
		body_sprite.visible = false
	if rotor != null:
		rotor.visible = false


func _show_flight_visuals() -> void:
	if body_sprite != null:
		body_sprite.visible = true
	if rotor != null:
		rotor.visible = true
	if explosion_sprite != null:
		explosion_sprite.visible = false


func _on_explosion_finished() -> void:
	if explosion_sprite != null:
		explosion_sprite.visible = false


func _check_collision_death(pre_move_velocity: Vector2) -> void:
	var impact_speed := pre_move_velocity.length()
	if impact_speed < critical_collision_speed:
		return
	for i in range(get_slide_collision_count()):
		var collision := get_slide_collision(i)
		var collider := collision.get_collider()
		if collider is StaticBody2D or collider is Helicopter:
			kill(collider as Helicopter, "impact")
			return


func _fire_bullet() -> void:
	_cleanup_bullets()
	if _active_bullets.size() >= max_active_bullets:
		return
	if _bullet_parent == null:
		return

	var bullet := Bullet.new()
	bullet.owner_helicopter = self
	bullet.direction = Vector2.RIGHT if _facing_right else Vector2.LEFT
	bullet.global_position = global_position + bullet.direction * bullet_spawn_offset
	if world_bounds_enabled:
		bullet.set_world_bounds(world_bounds)
	_bullet_parent.add_child(bullet)
	_active_bullets.append(bullet)


func _cleanup_bullets() -> void:
	var alive: Array[Bullet] = []
	for bullet in _active_bullets:
		if is_instance_valid(bullet):
			alive.append(bullet)
	_active_bullets = alive


func _constrain_to_bounds() -> void:
	if not world_bounds_enabled:
		return

	var half_size := hitbox_size * 0.5
	var min_x := world_bounds.position.x + half_size.x
	var max_x := world_bounds.position.x + world_bounds.size.x - half_size.x
	var min_y := world_bounds.position.y + half_size.y
	var max_y := world_bounds.position.y + world_bounds.size.y - half_size.y

	var clamped := Vector2(
		clampf(global_position.x, min_x, max_x),
		clampf(global_position.y, min_y, max_y)
	)

	if not is_equal_approx(clamped.x, global_position.x):
		velocity.x = 0.0
	if not is_equal_approx(clamped.y, global_position.y):
		velocity.y = 0.0

	global_position = clamped


func _draw() -> void:
	if not debug_draw_body and _has_visual_sprite and not debug_draw_collision:
		return

	if debug_draw_body or not _has_visual_sprite:
		var body_color := Color(0.2, 0.95, 0.4) if player_prefix == "p1" else Color(0.95, 0.2, 0.2)
		draw_rect(Rect2(Vector2(-8, -4), Vector2(16, 8)), body_color, true)
		draw_rect(Rect2(Vector2(-2, -8), Vector2(4, 2)), Color.WHITE, true)
	if debug_draw_collision:
		var half := hitbox_size * 0.5
		draw_rect(Rect2(-half, hitbox_size), Color(0.2, 1.0, 0.2, 0.95), false, 1.0)


func _is_refueling() -> bool:
	if level_loader == null:
		return false
	if not is_on_floor():
		return false
	if absf(velocity.y) > landing_speed_threshold:
		return false
	var feet_pos := global_position + Vector2(0.0, hitbox_size.y * 0.5 + 1.0)
	return level_loader.get_tile_id_at_global(feet_pos) == refuel_tile_id

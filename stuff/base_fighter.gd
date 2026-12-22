extends CharacterBody2D
class_name BaseFighter

signal player_died
signal enemy_hit(points_earned: int, current_multiplier: int)

const BLACK_FLASH_IMPACT_SHADER = preload("res://stuff/black_flash_impact.gdshader")

# UNIVERSAL NODES
@onready var crosshair = $Crosshair
@onready var aim_pivot = $AimPivot
@onready var anim_sprite = $AnimatedSprite2D
@onready var audio_manager = $AudioManager
@onready var tile_map = get_parent().get_node_or_null("board")
@export var footstep_particle_scene: PackedScene

# UNIVERSAL STATS & STATES
@export var max_hp: int = 6
@export var walk_speed: float = 180.0
@export var run_speed: float = 300.0
@export var dash_speed: int = 500
@export var dash_cooldown: float = 1.2
@export var block_speed_multiplier: float = 0.3
@export var combo_drop_time: float = 1.8
@export var damage_popup_scene: PackedScene

var score_combo: int = 0
var last_anim_dir: String = "right"
var anim_suffix: String = ""
var current_hp: int
var direction: Vector2 = Vector2(1, 1)
var speed: float = walk_speed
var is_under_overlay: bool = false
var is_attacking: bool = false
var is_blocking: bool = false
var is_dashing: bool = false
var is_using_skill: bool = false
var is_invincible: bool = false
var guaranteed_black_flash: bool = false

var speed_boost_timer: float = 0.0
var speed_boost_multiplier: float = 1.0

var current_combo: int = 0
var time_since_last_hit: float = 0.0
var current_dash_cooldown: float = 0.0
var punch_cooldown: float = 0.0
var enemies_hit_this_punch: Array = []

var _hit_stop_token: int = 0
var _was_domain_key_down: bool = false

func _ready() -> void:
	current_hp = max_hp

	var death_screen = get_tree().get_first_node_in_group("death_screen")
	if death_screen and death_screen.material:
		death_screen.visible = true
		var mat = death_screen.material

		mat.set_shader_parameter("bw_blend", 0.0)
		mat.set_shader_parameter("bar_progress", 0.0)
		mat.set_shader_parameter("global_blur", 0.0)
		mat.set_shader_parameter("vignette_blur", 4.0)

		var tween = create_tween()
		tween.tween_method(func(val): mat.set_shader_parameter("vignette_blur", val), 4.0, 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

		await tween.finished
		if is_instance_valid(death_screen):
			death_screen.visible = false

func _physics_process(delta: float):
	if current_hp <= 0:
		return

	if current_dash_cooldown > 0:
		current_dash_cooldown -= delta
	if punch_cooldown > 0:
		punch_cooldown -= delta
	if speed_boost_timer > 0:
		speed_boost_timer -= delta
		if speed_boost_timer <= 0:
			speed_boost_multiplier = 1.0

	if tile_map:
		var check_pos = global_position + Vector2(0, 16)
		var player_tile_pos = tile_map.local_to_map(tile_map.to_local(check_pos))
		var has_tile_above = tile_map.get_cell_source_id(3, player_tile_pos) != -1
		if has_tile_above != is_under_overlay:
			is_under_overlay = has_tile_above
			fade_tilemap_layer(3, 0.3 if is_under_overlay else 1.0)

	if crosshair:
		crosshair.global_position = get_global_mouse_position()
	if aim_pivot and not is_attacking and not is_using_skill:
		aim_pivot.look_at(get_global_mouse_position())

	if (current_combo > 0 or score_combo > 0) and not is_attacking:
		time_since_last_hit += delta
		if time_since_last_hit >= combo_drop_time:
			current_combo = 0
			score_combo = 0

	# Edge-triggered Domain Expansion key (E)
	var domain_key_down = Input.is_key_pressed(KEY_E)
	if domain_key_down and not _was_domain_key_down:
		try_domain_expansion()
	_was_domain_key_down = domain_key_down

	if not is_using_skill and not is_dashing:
		direction = Input.get_vector("move_left", "move_right", "move_up", "move_down")

		if Input.is_action_pressed("sprint") and direction != Vector2.ZERO and punch_cooldown <= 0 and not is_attacking:
			speed = run_speed * speed_boost_multiplier
		else:
			speed = walk_speed * speed_boost_multiplier

		if is_attacking or (punch_cooldown > 0 and Input.is_action_pressed("attack")):
			velocity = direction * (speed * 0.3)
			if anim_sprite:
				anim_sprite.flip_h = get_global_mouse_position().x < global_position.x
		elif Input.is_key_pressed(KEY_F):
			if not is_blocking:
				if audio_manager:
					audio_manager.play_random_sound(audio_manager.light_whiffs, 0.8, 0.1, -5.0)
			is_blocking = true
			velocity = direction * (speed * block_speed_multiplier)
		else:
			is_blocking = false
			velocity = direction * speed

		if Input.is_key_pressed(KEY_Q) and current_dash_cooldown <= 0:
			perform_dash()
		elif Input.is_action_pressed("attack") and not is_attacking and punch_cooldown <= 0:
			perform_punch()

	move_and_slide()
	update_animation()

func try_domain_expansion() -> void:
	pass

func get_domain_manager() -> DomainExpansionManager:
	return get_tree().get_first_node_in_group("domain_manager") as DomainExpansionManager

func get_skill_hud_state() -> Array:
	return []

func apply_speed_boost(duration: float, multiplier: float = 1.35) -> void:
	speed_boost_timer = maxf(speed_boost_timer, duration)
	speed_boost_multiplier = multiplier

func heal(amount: int) -> void:
	if current_hp <= 0:
		return
	current_hp = mini(current_hp + amount, max_hp)

func spawn_callout_popup(pos: Vector2, text: String, color: Color = Color.WHITE, scale_mult: float = 0.85) -> void:
	if damage_popup_scene and get_tree().current_scene:
		var popup = damage_popup_scene.instantiate()
		popup.global_position = pos + Vector2(0, -24)
		get_tree().current_scene.add_child(popup)
		if popup.has_method("setup_text"):
			popup.setup_text(text, color, scale_mult)

# UNIVERSAL MECHANICS
func spawn_footstep_dust():
	if footstep_particle_scene and get_tree().current_scene:
		var dust = footstep_particle_scene.instantiate()
		dust.global_position = global_position + Vector2(0, 12)
		get_tree().current_scene.add_child(dust)

func perform_dash():
	is_using_skill = true
	is_dashing = true
	is_invincible = true
	current_dash_cooldown = dash_cooldown
	if audio_manager:
		audio_manager.play_random_sound(audio_manager.dashes)

	var dash_dir = direction
	if dash_dir == Vector2.ZERO:
		dash_dir = global_position.direction_to(get_global_mouse_position())

	velocity = dash_dir.normalized() * dash_speed

	var anim_name = "dash-up" if dash_dir.y < 0 else "dash"
	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation(anim_name + anim_suffix):
		anim_sprite.play(anim_name + anim_suffix)
		anim_sprite.flip_h = dash_dir.x < 0
		await anim_sprite.animation_finished
	else:
		await get_tree().create_timer(0.22, false, false, true).timeout

	velocity = Vector2.ZERO
	is_using_skill = false
	is_dashing = false
	is_invincible = false

func perform_punch():
	is_attacking = true
	if aim_pivot:
		aim_pivot.look_at(get_global_mouse_position())
	time_since_last_hit = 0.0
	enemies_hit_this_punch.clear()

	current_combo += 1
	if current_combo > 3:
		current_combo = 1

	var mouse_pos = get_global_mouse_position()
	var lunge_dir = global_position.direction_to(mouse_pos)
	if current_combo == 2:
		velocity = lunge_dir * 160.0
	elif current_combo == 3:
		velocity = lunge_dir * 260.0

	var facing_front = mouse_pos.y > global_position.y
	var suffix = "-front" if facing_front else ""

	var anim_to_play = "m1"
	if current_combo == 1:
		anim_to_play = "m1-1-front" if facing_front else "m1"
	elif current_combo == 2:
		anim_to_play = "m1-2" + suffix
	elif current_combo == 3:
		anim_to_play = "m1-3" + suffix

	if anim_sprite:
		anim_sprite.play(anim_to_play + anim_suffix)
		anim_sprite.flip_h = mouse_pos.x < global_position.x

	if audio_manager:
		audio_manager.play_random_sound(audio_manager.light_whiffs)

	var aim_sprite_node = $AimPivot/AimSprite if has_node("AimPivot/AimSprite") else null
	if aim_sprite_node:
		aim_sprite_node.show()
		if current_combo == 1 or current_combo == 3:
			aim_sprite_node.play("swipe1")
			aim_sprite_node.flip_v = false
		elif current_combo == 2:
			aim_sprite_node.play("swipe2")
			aim_sprite_node.flip_v = true

func execute_hitbox():
	pass

func take_damage(damage_amount: int, knockback_force: Vector2 = Vector2.ZERO, attacker_pos: Vector2 = Vector2.ZERO):
	if is_invincible:
		return
	if is_blocking:
		if audio_manager:
			audio_manager.play_random_sound(audio_manager.blocks)
		velocity = knockback_force * 0.5
		damage_amount = int(damage_amount * 0.2)
		shake_camera(5.0)
		move_and_slide()
		if damage_amount <= 0:
			return
	if is_using_skill and not is_blocking:
		return
	current_hp -= damage_amount
	shake_camera(10.0)
	if current_hp <= 0:
		die()
	else:
		is_invincible = true
		if anim_sprite:
			var flash_tween = get_tree().create_tween()
			flash_tween.set_loops(5)
			flash_tween.tween_property(anim_sprite, "modulate", Color(10, 10, 10, 1), 0.05)
			flash_tween.tween_property(anim_sprite, "modulate", Color(1, 1, 1, 1), 0.05)
			await get_tree().create_timer(0.5, false, false, true).timeout
			if is_instance_valid(flash_tween):
				flash_tween.kill()
			if is_instance_valid(anim_sprite):
				anim_sprite.modulate = Color(1, 1, 1, 1)
			is_invincible = false

func die():
	set_physics_process(false)
	velocity = Vector2.ZERO
	is_invincible = true
	Engine.time_scale = 1.0

	var dm = get_domain_manager()
	if dm and dm.is_active:
		dm.end_domain()

	if audio_manager:
		audio_manager.play_random_sound(audio_manager.death_sounds, 1.0, 0.05, 2.0)

	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("death"):
		anim_sprite.play("death")

	var master_shader = get_tree().get_first_node_in_group("master_shader")
	if master_shader and master_shader.material:
		var mat = master_shader.material
		var dissolve_tween = create_tween().set_parallel(true)
		dissolve_tween.tween_method(func(v): mat.set_shader_parameter("bw_blend", v), 0.0, 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		dissolve_tween.tween_method(func(v): mat.set_shader_parameter("blur_amount", v), 0.0, 5.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		dissolve_tween.tween_method(func(v): mat.set_shader_parameter("pixel_size", v), 1.0, 32.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

		await dissolve_tween.finished

		var focus_tween = create_tween().set_parallel(true)
		focus_tween.tween_method(func(v): mat.set_shader_parameter("pixel_size", v), 32.0, 1.0, 0.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		focus_tween.tween_method(func(v): mat.set_shader_parameter("blur_amount", v), 5.0, 0.0, 0.6).set_trans(Tween.TRANS_SINE)

		await focus_tween.finished
		var bar_tween = create_tween()
		bar_tween.tween_method(
			func(v): mat.set_shader_parameter("bar_progress", v),
			0.0,
			0.5,
			0.3
		).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)

		await bar_tween.finished
	elif anim_sprite:
		await anim_sprite.animation_finished
	player_died.emit()

func shake_camera(intensity: float):
	var camera = $Camera2D if has_node("Camera2D") else null
	if not camera:
		return
	if camera.has_method("apply_shake"):
		camera.apply_shake(intensity)
		return
	var shake_tween = create_tween()
	for i in range(4):
		var offset = Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		shake_tween.tween_property(camera, "offset", offset, 0.04)
		intensity *= 0.5
	shake_tween.tween_property(camera, "offset", Vector2.ZERO, 0.04)

func trigger_hit_stop(duration: float = 0.08, time_scale_val: float = 0.08):
	_hit_stop_token += 1
	var my_token = _hit_stop_token
	Engine.time_scale = time_scale_val
	await get_tree().create_timer(duration, true, false, true).timeout
	if is_inside_tree() and my_token == _hit_stop_token:
		Engine.time_scale = 1.0

func trigger_black_flash_screen_effect(duration_scale: float = 1.0) -> void:
	if not get_tree().current_scene:
		return
	_hit_stop_token += 1
	var my_token = _hit_stop_token
	Engine.time_scale = 0.1

	var impact_layer = CanvasLayer.new()
	impact_layer.layer = 120
	var color_rect = ColorRect.new()
	color_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat = ShaderMaterial.new()
	mat.shader = BLACK_FLASH_IMPACT_SHADER
	color_rect.material = mat

	impact_layer.add_child(color_rect)
	get_tree().current_scene.add_child(impact_layer)

	color_rect.visible = true
	await get_tree().create_timer(0.035 * duration_scale, true, false, true).timeout
	if is_instance_valid(color_rect):
		color_rect.visible = false

	await get_tree().create_timer(0.035 * duration_scale, true, false, true).timeout
	if is_instance_valid(color_rect):
		color_rect.visible = true

	await get_tree().create_timer(0.035 * duration_scale, true, false, true).timeout
	if is_instance_valid(color_rect):
		color_rect.visible = false
	await get_tree().create_timer(0.05 * duration_scale, true, false, true).timeout

	if is_instance_valid(impact_layer):
		impact_layer.queue_free()
	if is_inside_tree() and my_token == _hit_stop_token:
		Engine.time_scale = 1.0

func update_animation():
	if is_attacking or is_dashing or (punch_cooldown > 0 and Input.is_action_pressed("attack")):
		return

	var anim = ""

	if is_blocking and anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation("block" + anim_suffix):
		anim_sprite.play("block" + anim_suffix)
		return

	if velocity != Vector2.ZERO:
		if speed >= run_speed:
			if velocity.y < 0 and abs(velocity.y) > abs(velocity.x) * 1.5:
				anim = "up-run"
				last_anim_dir = "up"
			else:
				anim = "right-run"
				last_anim_dir = "right"
		else:
			if velocity.y < 0 and abs(velocity.y) > abs(velocity.x) * 1.5:
				anim = "up-walk"
				last_anim_dir = "up"
			else:
				anim = "right-walk"
				last_anim_dir = "right"

		if velocity.x != 0 and anim_sprite:
			anim_sprite.flip_h = velocity.x < 0
	else:
		anim = last_anim_dir
	if anim_sprite and anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation(anim + anim_suffix):
		anim_sprite.play(anim + anim_suffix)

func fade_tilemap_layer(layer_index: int, target_alpha: float):
	if not tile_map:
		return
	var tween = create_tween()
	var current_color = tile_map.get_layer_modulate(layer_index)
	var target_color = Color(current_color.r, current_color.g, current_color.b, target_alpha)
	tween.tween_method(
		func(c): tile_map.set_layer_modulate(layer_index, c),
		current_color,
		target_color,
		0.25
	)

func show_cooldown_warning(skill_name: String, custom_text: String = ""):
	if has_node("CooldownCanvas"):
		get_node("CooldownCanvas").queue_free()

	var canvas = CanvasLayer.new()
	canvas.name = "CooldownCanvas"
	canvas.layer = 15

	var label = Label.new()
	if custom_text == "":
		label.text = skill_name + " is on cooldown!"
	else:
		label.text = custom_text

	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = 0.72
	label.anchor_bottom = 0.72
	label.offset_left = 0
	label.offset_right = 0
	label.offset_top = 0
	label.offset_bottom = 0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	label.add_theme_font_override("font", preload("res://addons/ASSETS/fonts/Pixellari.ttf"))
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	label.add_theme_constant_override("outline_size", 6)

	canvas.add_child(label)
	add_child(canvas)

	var tween = create_tween()
	tween.tween_interval(1.0)
	tween.tween_property(label, "modulate:a", 0.0, 0.5)
	await tween.finished

	if is_instance_valid(canvas):
		canvas.queue_free()

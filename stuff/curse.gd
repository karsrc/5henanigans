extends CharacterBody2D

signal enemy_died(enemy_node: Node)

@onready var health_bar = $ProgressBar
@onready var anim = $AnimatedSprite2D
@onready var soft_collision = $SoftCollision

var small_hit_particle_scene = preload("res://stuff/small_hit_particle.tscn")
const DEATH_SOUNDS = [
	preload("res://addons/ASSETS/sounds/EnemyDeath.wav"),
	preload("res://addons/ASSETS/sounds/EnemyDeath1.wav"),
	preload("res://addons/ASSETS/sounds/EnemyDeath2.wav"),
]

@export_enum("slime", "dragon") var enemy_type: String = "slime"

var color_prefix: String = ""
var is_spawning: bool = true

# Core Stats
var max_hp: int = 32
var current_hp: int = 32
var speed: float = 132.0
var soft_push_force: float = 360.0

# Combat & States
var player = null
var attack_cooldown: float = 1.0
var current_attack_cooldown: float = 0.0
var attack_range: float = 55.0

# Brawler Physics Additions
var knockback_velocity: Vector2 = Vector2.ZERO
var knockback_friction: float = 600.0

# State Flags
var is_stunned: bool = false
var is_slowed: bool = false
var is_preparing_attack: bool = false
var _is_dead: bool = false

func _ready():
	player = get_tree().get_first_node_in_group("player")
	current_hp = max_hp
	health_bar.max_value = max_hp
	health_bar.value = current_hp

	var slime_colors = ["green", "blue", "orange", "brown"]
	var dragon_colors = ["yellow", "green", "purple"]

	var chosen_color = slime_colors.pick_random() if enemy_type == "slime" else dragon_colors.pick_random()
	color_prefix = enemy_type + "_" + chosen_color + "_"

	var spawn_anim = "spawn1" if randi() % 2 == 0 else "spawn2"
	anim.play(color_prefix + spawn_anim)

	await anim.animation_finished
	is_spawning = false

func apply_wave_scaling(wave_num: int) -> void:
	max_hp = 30 + (wave_num - 1) * 6
	current_hp = max_hp
	speed = minf(130.0 + (wave_num - 1) * 5.0, 195.0)
	if is_instance_valid(health_bar):
		health_bar.max_value = max_hp
		health_bar.value = current_hp

func _physics_process(delta: float):
	if is_spawning or current_hp <= 0 or _is_dead:
		return

	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")

	if current_attack_cooldown > 0:
		current_attack_cooldown -= delta

	if knockback_velocity != Vector2.ZERO:
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, knockback_friction * delta)
		velocity = knockback_velocity
		move_and_slide()
		return

	if is_stunned or is_preparing_attack:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if is_instance_valid(player):
		var distance_to_player = global_position.distance_to(player.global_position)
		var direction_to_player = global_position.direction_to(player.global_position)

		var desired_velocity = Vector2.ZERO
		if distance_to_player > attack_range:
			desired_velocity = direction_to_player * speed

		var push_vector = Vector2.ZERO
		if soft_collision:
			var overlapping_bodies = soft_collision.get_overlapping_bodies()
			for body in overlapping_bodies:
				if body != self and body.is_in_group("enemy"):
					var away = body.global_position.direction_to(global_position)
					if away == Vector2.ZERO:
						away = Vector2.RIGHT.rotated(randf() * TAU)
					push_vector += away

		velocity = (desired_velocity + push_vector.normalized() * soft_push_force * 0.45).limit_length(speed)

		if current_attack_cooldown <= 0 and distance_to_player <= attack_range and not is_slowed:
			prepare_and_attack()

	move_and_slide()
	update_animation()

func update_animation():
	if is_spawning or is_preparing_attack or is_stunned or current_hp <= 0:
		return

	if is_instance_valid(player) and knockback_velocity == Vector2.ZERO:
		anim.flip_h = global_position.x > player.global_position.x

	if velocity.length() > 10:
		anim.play(color_prefix + "walk")
	else:
		anim.play(color_prefix + "idle")

func take_damage(damage_amount: int, source_position: Vector2 = Vector2.ZERO, knockback_force: float = 250.0):
	if current_hp <= 0 or _is_dead:
		return
	current_hp -= damage_amount
	health_bar.value = maxi(current_hp, 0)

	var camera = get_viewport().get_camera_2d()
	if camera and camera.has_method("apply_shake"):
		camera.apply_shake(5.0)

	var flash_tween = create_tween()
	anim.self_modulate = Color(20, 20, 20, 1)
	flash_tween.tween_property(anim, "self_modulate", Color(1, 1, 1, 1), 0.1)

	if small_hit_particle_scene and get_tree().current_scene:
		var smoke = small_hit_particle_scene.instantiate()
		get_tree().current_scene.add_child(smoke)
		smoke.set_as_top_level(true)
		var random_push = Vector2(randf_range(-40, 40), randf_range(-50, -5))
		smoke.global_position = global_position + random_push
		smoke.scale = Vector2(3.5, 3.5)
		smoke.z_index = 1

	if source_position != Vector2.ZERO:
		var knockback_dir = source_position.direction_to(global_position)
		knockback_velocity = knockback_dir * knockback_force

	if current_hp <= 0:
		die()
	else:
		stun(0.15)

func die():
	if _is_dead:
		return
	_is_dead = true
	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	Global.kills += 1
	var combo_val = player.score_combo if (is_instance_valid(player) and "score_combo" in player) else 1
	Global.add_score(120, maxi(combo_val, 1))
	_play_death_sfx()
	_maybe_drop_pickup()
	enemy_died.emit(self)

	var death_anim = "death1" if randi() % 2 == 0 else "death2"
	anim.play(color_prefix + death_anim)

	await anim.animation_finished
	queue_free()

func _maybe_drop_pickup() -> void:
	if randf() > 0.22 or not get_tree().current_scene:
		return
	var roll = randf()
	var drop_type = "coin"
	if roll < 0.30:
		drop_type = "health"
	elif roll < 0.65:
		drop_type = "energy"
	var pickup = CursedPickup.new()
	pickup.setup(drop_type, global_position)
	get_tree().current_scene.call_deferred("add_child", pickup)

func _play_death_sfx() -> void:
	var scene = get_tree().current_scene
	if not scene:
		return
	var p = AudioStreamPlayer.new()
	p.stream = DEATH_SOUNDS.pick_random()
	p.bus = "SFX"
	p.pitch_scale = randf_range(0.9, 1.15)
	p.volume_db = -5.0
	scene.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func stun(duration: float):
	is_stunned = true
	is_preparing_attack = false
	anim.play(color_prefix + "hurt")

	await get_tree().create_timer(duration, false, false, true).timeout
	if not is_inside_tree() or current_hp <= 0:
		return

	if current_hp > 0:
		is_stunned = false

func apply_slow():
	if is_slowed:
		return
	is_slowed = true
	var original_speed = speed
	speed = original_speed * 0.4
	await get_tree().create_timer(0.6, false, false, true).timeout
	if is_inside_tree():
		speed = original_speed
		is_slowed = false

func prepare_and_attack():
	is_preparing_attack = true
	anim.play(color_prefix + "idle")
	await get_tree().create_timer(0.4, false, false, true).timeout

	if not is_instance_valid(self) or is_stunned or current_hp <= 0:
		is_preparing_attack = false
		return

	if is_instance_valid(player) and global_position.distance_to(player.global_position) <= attack_range:
		if player.has_method("take_damage"):
			var kb = global_position.direction_to(player.global_position) * 180.0
			player.take_damage(1, kb, global_position)

	if get_tree() == null:
		return
	await get_tree().create_timer(0.2, false, false, true).timeout

	current_attack_cooldown = attack_cooldown
	is_preparing_attack = false

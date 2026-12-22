extends CharacterBody2D

signal enemy_died(enemy_node: Node)

@onready var health_bar = $ProgressBar
@onready var anim = $AnimatedSprite2D
@onready var soft_collision = $SoftCollision

var small_hit_particle_scene = preload("res://stuff/small_hit_particle.tscn")
const SKILL_3_EXPLOSION = preload("res://skill_3_explosion.tscn")
const DEATH_SOUNDS = [
	preload("res://addons/ASSETS/sounds/EnemyDeath.wav"),
	preload("res://addons/ASSETS/sounds/EnemyDeath1.wav"),
	preload("res://addons/ASSETS/sounds/EnemyDeath2.wav"),
]
const BOSS_NAMES = [
	"SPECIAL GRADE: FINGER BEARER",
	"SPECIAL GRADE: SHIBUYA DREAD",
	"SPECIAL GRADE: DISASTER WYRM",
	"SPECIAL GRADE: CURSED SOVEREIGN",
]

@export_enum("slime", "dragon") var enemy_type: String = "dragon"

var color_prefix: String = ""
var is_spawning: bool = true
var is_boss: bool = false
var boss_title: String = ""

# Core Stats
var max_hp: int = 50
var current_hp: int = 50
var speed: float = 152.0
var soft_push_force: float = 360.0
var attack_damage: int = 2

# Combat & States
var player = null
var attack_cooldown: float = 0.85
var current_attack_cooldown: float = 0.0
var attack_range: float = 58.0
var boss_attack_count: int = 0

# Brawler Physics Additions (DRAGON SPECIFIC)
var knockback_velocity: Vector2 = Vector2.ZERO
var knockback_friction: float = 350.0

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

	var dragon_colors = ["yellow", "green", "purple"]
	var chosen_color = "purple" if is_boss else dragon_colors.pick_random()
	color_prefix = "dragon_" + chosen_color + "_"

	var spawn_anim = "spawn1" if randi() % 2 == 0 else "spawn2"
	anim.play(color_prefix + spawn_anim)

	await anim.animation_finished
	is_spawning = false

func apply_wave_scaling(wave_num: int) -> void:
	if is_boss:
		return
	max_hp = 48 + (wave_num - 1) * 10
	current_hp = max_hp
	speed = minf(150.0 + (wave_num - 1) * 6.0, 220.0)
	if is_instance_valid(health_bar):
		health_bar.max_value = max_hp
		health_bar.value = current_hp

func setup_as_boss(wave_num: int) -> void:
	is_boss = true
	add_to_group("boss")
	boss_title = BOSS_NAMES[(int(wave_num / 3) - 1) % BOSS_NAMES.size()]
	max_hp = 260 + wave_num * 55
	current_hp = max_hp
	speed = minf(165.0 + wave_num * 4.0, 230.0)
	attack_range = 82.0
	attack_cooldown = 0.95
	attack_damage = 2
	scale = Vector2(1.75, 1.75)
	modulate = Color(1.25, 0.72, 1.35, 1.0)
	if is_instance_valid(health_bar):
		health_bar.max_value = max_hp
		health_bar.value = current_hp
		health_bar.hide()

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
		camera.apply_shake(8.0 if is_boss else 6.0)

	var flash_tween = create_tween()
	anim.self_modulate = Color(20, 20, 20, 1)
	flash_tween.tween_property(anim, "self_modulate", Color(1, 1, 1, 1), 0.1)

	if small_hit_particle_scene and get_tree().current_scene:
		var smoke = small_hit_particle_scene.instantiate()
		get_tree().current_scene.add_child(smoke)
		smoke.set_as_top_level(true)
		var random_push = Vector2(randf_range(-45, 45), randf_range(-55, -5))
		smoke.global_position = global_position + random_push
		smoke.scale = Vector2(4.2, 4.2) if is_boss else Vector2(3.5, 3.5)
		smoke.z_index = 1

	if source_position != Vector2.ZERO:
		var kb_mult = 0.35 if is_boss else 1.0
		var knockback_dir = source_position.direction_to(global_position)
		knockback_velocity = knockback_dir * (knockback_force * kb_mult)

	if current_hp <= 0:
		die()
	else:
		if not is_boss:
			stun(0.15)

func die():
	if _is_dead:
		return
	_is_dead = true
	var camera = get_viewport().get_camera_2d()
	if camera and camera.has_method("apply_shake"):
		camera.apply_shake(28.0 if is_boss else 12.0)

	velocity = Vector2.ZERO
	knockback_velocity = Vector2.ZERO
	Global.kills += 1
	var combo_val = player.score_combo if (is_instance_valid(player) and "score_combo" in player) else 1
	Global.add_score(1200 if is_boss else 220, maxi(combo_val, 1))

	if is_boss and is_instance_valid(player):
		if player.has_method("add_ult_charge"):
			player.add_ult_charge(500)
		if player.has_method("spawn_callout_popup"):
			player.spawn_callout_popup(global_position, "EXORCISED! MAX CE!", Color(1.0, 0.85, 0.2), 1.15)

	_play_death_sfx()
	_maybe_drop_pickup()
	enemy_died.emit(self)

	var death_anim = "death1" if randi() % 2 == 0 else "death2"
	anim.play(color_prefix + death_anim)

	await anim.animation_finished
	queue_free()

func _maybe_drop_pickup() -> void:
	if not get_tree().current_scene:
		return
	if is_boss:
		for drop_type in ["health", "energy", "coin"]:
			var pickup = CursedPickup.new()
			pickup.setup(drop_type, global_position + Vector2(randf_range(-35, 35), randf_range(-35, 35)))
			get_tree().current_scene.call_deferred("add_child", pickup)
		return

	if randf() > 0.38:
		return
	var roll = randf()
	var drop_type = "coin"
	if roll < 0.35:
		drop_type = "health"
	elif roll < 0.72:
		drop_type = "energy"
	var p = CursedPickup.new()
	p.setup(drop_type, global_position)
	get_tree().current_scene.call_deferred("add_child", p)

func _play_death_sfx() -> void:
	var scene = get_tree().current_scene
	if not scene:
		return
	var p = AudioStreamPlayer.new()
	p.stream = DEATH_SOUNDS.pick_random()
	p.bus = "SFX"
	p.pitch_scale = 0.68 if is_boss else randf_range(0.85, 1.05)
	p.volume_db = 2.0 if is_boss else -4.0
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
	speed = original_speed * (0.65 if is_boss else 0.4)
	await get_tree().create_timer(0.6, false, false, true).timeout
	if is_inside_tree():
		speed = original_speed
		is_slowed = false

func prepare_and_attack():
	is_preparing_attack = true
	boss_attack_count += 1
	var is_slam = is_boss and (boss_attack_count % 2 == 0)

	var attack_anim = color_prefix + ("attack1" if randi() % 2 == 0 else "attack2")
	if anim.sprite_frames.has_animation(attack_anim):
		anim.play(attack_anim)
		var fps = anim.sprite_frames.get_animation_speed(attack_anim)
		var frames = anim.sprite_frames.get_frame_count(attack_anim)
		if fps > 0:
			var time_to_hit = (frames / fps) / 2.0
			await get_tree().create_timer(time_to_hit, false, false, true).timeout
			if not is_inside_tree() or current_hp <= 0:
				return
	else:
		await get_tree().create_timer(0.5, false, false, true).timeout

	if not is_instance_valid(self) or is_stunned or current_hp <= 0:
		is_preparing_attack = false
		return

	var hit_reach = attack_range + (45.0 if is_slam else 0.0)
	if is_slam and SKILL_3_EXPLOSION and get_tree().current_scene:
		var burst = SKILL_3_EXPLOSION.instantiate()
		burst.global_position = global_position
		burst.modulate = Color(0.85, 0.25, 1.0, 1.0)
		burst.scale = Vector2(4.5, 4.5)
		get_tree().current_scene.add_child(burst)
		var cam = get_viewport().get_camera_2d()
		if cam and cam.has_method("apply_shake"):
			cam.apply_shake(18.0)

	if is_instance_valid(player) and global_position.distance_to(player.global_position) <= hit_reach:
		if player.has_method("take_damage"):
			var kb = global_position.direction_to(player.global_position) * (320.0 if is_slam else 230.0)
			player.take_damage(attack_damage, kb, global_position)

	if anim.is_playing():
		await anim.animation_finished

	current_attack_cooldown = attack_cooldown
	is_preparing_attack = false

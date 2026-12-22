extends BaseFighter

@onready var aim_sprite = $AimPivot/AimSprite
@onready var black_flash_scene = preload("res://stuff/black_flash_sparks.tscn")
@onready var attack_area = $AimPivot/AttackArea
@export var skill_3_explosion_scene: PackedScene
@export var skill_3_landing_scene: PackedScene

const FALLBACK_LANDING_SCENE = preload("res://skill_3_landing.tscn")
const FALLBACK_BLAST_SCENE = preload("res://stuff/yt_projectile.tscn")
const RIKA_ORB_TEX = preload("res://addons/ASSETS/sprites/blackflash.png")
const SFX_BLACKFLASH = preload("res://addons/ASSETS/sounds/blackflash.wav")

# Skill 1: Cursed Energy Blast
var current_skill_1_cooldown: float = 0.0
var skill_1_cooldown: float = 5.5
@export var ce_blast_scene: PackedScene

@export var small_hit_particle_scene: PackedScene

# Skill 2: CE Pulse
var current_skill_2_cooldown: float = 0.0
var skill_2_cooldown: float = 13.0
var is_pulse_charging: bool = false
var enemies_hit_skill_2: Array = []

# Skill 3: Cursed Energy Surge Dash
var current_skill_3_cooldown: float = 0.0
var skill_3_cooldown: float = 5.0
var is_leaping: bool = false

# Ultimate: Come, Rika! & Domain Expansion: Authentic Mutual Love
var max_ult_charge: int = 500
var current_ult_charge: int = 0
var is_awakened: bool = false
var awakening_duration: float = 14.0
var awakening_timer: float = 0.0
var rika_spirit: Sprite2D = null
var rika_fire_timer: float = 0.0

# General Combat
var current_damage_multiplier: float = 1.0
var was_blocking: bool = false
var _is_updating_aim: bool = false

func _ready() -> void:
	block_speed_multiplier = 0.0
	if not damage_popup_scene:
		damage_popup_scene = preload("res://stuff/damage_popup.tscn")
	if not skill_3_landing_scene:
		skill_3_landing_scene = FALLBACK_LANDING_SCENE
	if not ce_blast_scene:
		ce_blast_scene = FALLBACK_BLAST_SCENE
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	if crosshair:
		crosshair.z_index = 1000
	current_hp = max_hp
	$AnimatedSprite2D.frame_changed.connect(_on_frame_changed)
	$AnimatedSprite2D.animation_finished.connect(_on_animation_finished)
	if has_node("AimPivot/AimSprite"):
		var aim_sp = $AimPivot/AimSprite
		aim_sp.hide()
		if not aim_sp.animation_finished.is_connected(aim_sp.hide):
			aim_sp.animation_finished.connect(aim_sp.hide)
		if not aim_sp.frame_changed.is_connected(_randomize_aim_sprite):
			aim_sp.frame_changed.connect(_randomize_aim_sprite)
	combo_drop_time = 1.6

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

	var anim_name = "dash_backwards" if dash_dir.y < 0 else "dash"
	if anim_sprite and anim_sprite.sprite_frames.has_animation(anim_name):
		anim_sprite.play(anim_name)
		anim_sprite.flip_h = dash_dir.x < 0
		await anim_sprite.animation_finished
	else:
		await get_tree().create_timer(0.22, false, false, true).timeout

	velocity = Vector2.ZERO
	is_using_skill = false
	is_dashing = false
	is_invincible = false

func _physics_process(delta: float):
	if current_hp <= 0:
		return

	# Domain Expansion (Authentic Mutual Love) halves cooldowns!
	var cd_rate = 2.0 if Global.is_domain_active else 1.0
	if current_skill_1_cooldown > 0:
		current_skill_1_cooldown -= delta * cd_rate
	if current_skill_2_cooldown > 0:
		current_skill_2_cooldown -= delta * cd_rate
	if current_skill_3_cooldown > 0:
		current_skill_3_cooldown -= delta * cd_rate

	if awakening_timer > 0:
		awakening_timer -= delta
		current_ult_charge = int((awakening_timer / awakening_duration) * max_ult_charge)
		_update_rika_spirit(delta)
		if awakening_timer <= 0 and is_awakened:
			exit_awakening()

	if is_blocking and not was_blocking:
		$AnimatedSprite2D.play("block")
	elif not is_blocking and was_blocking:
		$AnimatedSprite2D.play_backwards("block")
	was_blocking = is_blocking

	if not is_blocking and not is_using_skill:
		if Input.is_action_just_pressed("special_r"):
			perform_rct()

		elif Input.is_action_just_pressed("skill_1"):
			if current_skill_1_cooldown <= 0:
				perform_skill_1()
			else:
				show_cooldown_warning("Energy Blast")

		elif Input.is_action_just_pressed("skill_2"):
			if current_skill_2_cooldown <= 0:
				perform_skill_2()
			else:
				show_cooldown_warning("Energy Pressure Wave")

		elif Input.is_action_just_pressed("skill_3"):
			if current_skill_3_cooldown <= 0:
				perform_skill_3()
			else:
				show_cooldown_warning("Energy Surge Dash")

		elif Input.is_action_just_pressed("skill_4"):
			if current_ult_charge >= max_ult_charge and not is_awakened:
				enter_awakening()
			elif current_ult_charge < max_ult_charge and not is_awakened:
				show_cooldown_warning("", "Come, Rika isn't ready yet!")

	super._physics_process(delta)

	if is_blocking:
		velocity = Vector2.ZERO

func try_domain_expansion() -> void:
	var dm = get_domain_manager()
	if not dm:
		return
	if dm.is_active:
		show_cooldown_warning("", "Domain Expansion already active!")
		return
	var min_needed = int(max_ult_charge * 0.5) if is_awakened else max_ult_charge
	if current_ult_charge < min_needed:
		show_cooldown_warning("", "Fill Rika gauge for Domain Expansion!")
		return

	var started = await dm.activate_domain(self, "mutual_love")
	if started:
		if not is_awakened:
			is_awakened = true
			_spawn_rika_spirit()
		awakening_duration = dm.domain_duration
		awakening_timer = dm.domain_timer
		$AnimatedSprite2D.speed_scale = 1.35

func get_skill_hud_state() -> Array:
	var rct_cost = int(max_ult_charge * 0.25)
	var domain_ready = (not Global.is_domain_active) and (
		(is_awakened and current_ult_charge >= int(max_ult_charge * 0.5))
		or (current_ult_charge >= max_ult_charge)
	)
	return [
		{"key": "1", "name": "BLAST", "cd": maxf(current_skill_1_cooldown, 0.0), "max_cd": skill_1_cooldown, "active": false},
		{"key": "2", "name": "WAVE", "cd": maxf(current_skill_2_cooldown, 0.0), "max_cd": skill_2_cooldown, "active": is_pulse_charging},
		{"key": "3", "name": "SURGE", "cd": maxf(current_skill_3_cooldown, 0.0), "max_cd": skill_3_cooldown, "active": is_leaping},
		{"key": "R", "name": "RCT", "cd": 0.0 if current_ult_charge >= rct_cost else 1.0, "max_cd": 1.0, "active": false, "ready": current_ult_charge >= rct_cost and current_hp < max_hp},
		{"key": "Q", "name": "DASH", "cd": maxf(current_dash_cooldown, 0.0), "max_cd": dash_cooldown, "active": is_dashing},
		{"key": "G", "name": "RIKA", "cd": 0.0 if (current_ult_charge >= max_ult_charge or is_awakened) else 1.0, "max_cd": 1.0, "active": is_awakened, "ult": true, "ready": current_ult_charge >= max_ult_charge and not is_awakened},
		{"key": "E", "name": "DOMAIN", "cd": 0.0 if (domain_ready or Global.is_domain_active) else 1.0, "max_cd": 1.0, "active": Global.is_domain_active, "domain": true, "ready": domain_ready},
	]

func update_animation():
	if is_attacking or is_using_skill or is_blocking or is_dashing:
		return

	var anim = ""
	if velocity != Vector2.ZERO:
		if speed >= run_speed:
			if velocity.y < 0 and abs(velocity.y) > abs(velocity.x):
				anim = "run_backwards"
				last_anim_dir = "up"
			else:
				anim = "run"
				last_anim_dir = "right"
		else:
			if velocity.y < 0 and abs(velocity.y) > abs(velocity.x):
				anim = "walk_backwards"
				last_anim_dir = "up"
			else:
				anim = "walk"
				last_anim_dir = "right"

		if velocity.x != 0 and anim_sprite:
			anim_sprite.flip_h = velocity.x < 0
	else:
		anim = "right"

	if anim_sprite and anim_sprite.sprite_frames.has_animation(anim + anim_suffix):
		anim_sprite.play(anim + anim_suffix)

func take_damage(damage_amount: int, knockback_force: Vector2 = Vector2.ZERO, attacker_pos: Vector2 = Vector2.ZERO):
	if is_invincible:
		return

	if is_blocking:
		var block_cost = damage_amount * 25
		if current_ult_charge >= block_cost:
			current_ult_charge -= block_cost
			$AnimatedSprite2D.play("block")
			$AnimatedSprite2D.frame = 6
			if audio_manager:
				audio_manager.play_random_sound(audio_manager.blocks)
			shake_camera(5.0)
			spawn_callout_popup(global_position, "GUARD!", Color(0.75, 0.55, 1.0), 0.75)
			return
		else:
			is_blocking = false
			show_cooldown_warning("", "GUARD BROKEN!")
			damage_amount = maxi(int(damage_amount * 1.5), damage_amount + 1)
			current_ult_charge = 0
			if has_node("AudioManager"):
				$AudioManager.play_random_sound($AudioManager.heavy_impacts, 1.2, 0.1, -2.0)

	if is_pulse_charging and anim_sprite.animation == "skill2" and anim_sprite.frame < 5:
		is_pulse_charging = false
		is_using_skill = false
		anim_sprite.play("right")
		show_cooldown_warning("", "Interrupted!")
	elif is_using_skill and not is_blocking:
		return

	is_attacking = false
	$AnimatedSprite2D.speed_scale = 1.0
	if has_node("AimPivot/AimSprite"):
		$AimPivot/AimSprite.hide()

	super.take_damage(damage_amount, knockback_force, attacker_pos)

func perform_punch():
	if is_blocking:
		return

	is_attacking = true
	time_since_last_hit = 0.0
	enemies_hit_this_punch.clear()

	current_combo += 1
	if current_combo > 3:
		current_combo = 1

	var mouse_pos = get_global_mouse_position()
	var diff = mouse_pos - global_position

	$AnimatedSprite2D.flip_h = diff.x < 0
	var lunge_dir = diff.normalized()
	if current_combo == 1 or current_combo == 2:
		velocity = lunge_dir * 320.0
	elif current_combo == 3:
		velocity = lunge_dir * 420.0

	if has_node("AudioManager"):
		$AudioManager.play_random_sound($AudioManager.light_whiffs)

	var aim_sprite_node = $AimPivot/AimSprite if has_node("AimPivot/AimSprite") else null
	if aim_sprite_node:
		aim_sprite_node.show()
		aim_sprite_node.play("swipe1")

	# Match actual SpriteFrames names in player_executioner.tscn: m1 / m1-backwards
	var suffix = ""
	if diff.y < 0 and abs(diff.y) > abs(diff.x) * 1.2:
		suffix = "-backwards"
	var anim_to_play = "m1"

	if current_combo == 1:
		anim_to_play = "m1" + suffix
		$AnimatedSprite2D.speed_scale = 1.15
	elif current_combo == 2:
		anim_to_play = "m1-2" + suffix
		$AnimatedSprite2D.speed_scale = 1.45
	elif current_combo == 3:
		anim_to_play = "m1-3" + suffix
		$AnimatedSprite2D.speed_scale = 1.75

	if $AnimatedSprite2D.sprite_frames.has_animation(anim_to_play):
		$AnimatedSprite2D.play(anim_to_play)
	else:
		$AnimatedSprite2D.play("m1")

func execute_hitbox():
	var hit_enemy = false
	var last_hit_pos = Vector2.ZERO
	var all_enemies = get_tree().get_nodes_in_group("enemy")

	var locked_aim_direction = Vector2.RIGHT
	if has_node("AimPivot"):
		locked_aim_direction = Vector2.RIGHT.rotated($AimPivot.rotation)

	var triggered_natural_bf = (not is_awakened) and current_combo == 3 and randf() < 0.20
	var is_black_flash_hit = is_awakened or triggered_natural_bf

	for enemy in all_enemies:
		if not is_instance_valid(enemy):
			continue

		var distance = global_position.distance_to(enemy.global_position)
		var dir_to_enemy = global_position.direction_to(enemy.global_position)
		var is_in_front = locked_aim_direction.dot(dir_to_enemy) > 0.3
		if attack_area.overlaps_body(enemy) or (distance <= 85 and is_in_front):
			if enemy.has_method("take_damage"):
				if enemy in enemies_hit_this_punch:
					continue

				enemies_hit_this_punch.append(enemy)
				hit_enemy = true
				last_hit_pos = enemy.global_position

				score_combo += 1
				time_since_last_hit = 0.0
				var base_points = 50 + ((score_combo - 1) * 20)
				if is_black_flash_hit:
					base_points += 100
				Global.add_score(base_points, score_combo)

				if audio_manager:
					if current_combo == 3 or is_black_flash_hit:
						audio_manager.play_random_sound(audio_manager.heavy_impacts, 1.2, 0.1)
					else:
						audio_manager.play_random_sound(audio_manager.light_impacts)

				var base_damage: int = int((9 + (current_combo * 2)) * current_damage_multiplier)
				var kb_force: float = (180.0 + (current_combo * 50.0)) * current_damage_multiplier

				if is_black_flash_hit:
					base_damage += 18
					kb_force += 120.0
					if is_awakened:
						current_hp = mini(current_hp + 1, max_hp)

				enemy.take_damage(base_damage, global_position, kb_force)

				if enemy.has_node("AnimatedSprite2D"):
					var sprite = enemy.get_node("AnimatedSprite2D")
					var flash_tween = create_tween()
					sprite.self_modulate = Color(15, 15, 15, 1)
					flash_tween.tween_property(sprite, "self_modulate", Color(1, 1, 1, 1), 0.15)
				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = enemy.global_position + Vector2(0, -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(base_damage, current_combo, is_black_flash_hit)
				add_ult_charge(base_damage + (35 if triggered_natural_bf else 0))
				if enemy.has_method("apply_slow"):
					enemy.apply_slow()

	if hit_enemy:
		var shake_intensity = 6.0 * current_damage_multiplier
		if current_combo >= 3:
			shake_intensity = 16.0
		if is_black_flash_hit:
			shake_intensity += 16.0
			Global.black_flashes += 1
		shake_camera(shake_intensity)
		if last_hit_pos != Vector2.ZERO:
			var recoil_force = 40.0 * current_damage_multiplier
			if is_black_flash_hit:
				recoil_force = 140.0
			velocity += -global_position.direction_to(last_hit_pos) * recoil_force
		if is_black_flash_hit and last_hit_pos != Vector2.ZERO and black_flash_scene != null:
			if audio_manager:
				audio_manager.play_random_sound(audio_manager.heavy_impacts, 1.5, 0.1, -2.0)
			var sparks = black_flash_scene.instantiate()
			sparks.global_position = last_hit_pos
			get_tree().current_scene.add_child(sparks)
			if triggered_natural_bf:
				spawn_callout_popup(last_hit_pos, "BLACK FLASH!", Color(0.85, 0.35, 1.0), 1.0)
				_play_blackflash_sfx()
				trigger_black_flash_screen_effect(0.7)
			else:
				trigger_hit_stop(0.12, 0.08)
		else:
			var stop_duration = 0.03
			if current_combo == 3:
				stop_duration = 0.08
			trigger_hit_stop(stop_duration, 0.08)

func _play_blackflash_sfx() -> void:
	var p = AudioStreamPlayer.new()
	p.stream = SFX_BLACKFLASH
	p.bus = "SFX"
	p.volume_db = 2.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _on_frame_changed():
	var anim = $AnimatedSprite2D.animation
	var frame = $AnimatedSprite2D.frame
	if anim in ["run", "run_backwards"]:
		if frame in [2, 6]:
			spawn_footstep_dust()
			if has_node("AudioManager"):
				$AudioManager.play_random_sound($AudioManager.footsteps_run, 1.0, 0.1, -8.0)

	elif anim == "walk":
		if frame in [2, 6]:
			spawn_footstep_dust()
			if has_node("AudioManager"):
				$AudioManager.play_random_sound($AudioManager.footsteps_walk)

	elif anim == "walk_backwards":
		if frame in [1, 3]:
			spawn_footstep_dust()
			if has_node("AudioManager"):
				$AudioManager.play_random_sound($AudioManager.footsteps_walk)

	if anim in ["m1", "m1-backwards"]:
		if frame == 2:
			current_damage_multiplier = 1.0
			execute_hitbox()
	elif anim in ["m1-2", "m1-2-backwards"]:
		if frame == 3:
			current_damage_multiplier = 1.0
			execute_hitbox()
	elif anim in ["m1-3", "m1-3-backwards"]:
		if frame == 1:
			current_damage_multiplier = 2.0
			execute_hitbox()
	elif anim == "skill1":
		if frame == 3:
			velocity = Vector2.ZERO
			fire_ce_blast()
	elif anim == "skill2":
		var explosion_radius = 0.0
		if frame == 6:
			explosion_radius = 50.0
		elif frame == 7:
			explosion_radius = 95.0
			shake_camera(35.0)
			if has_node("AudioManager") and $AudioManager.skill_sounds.size() >= 3:
				var sound_1: Array[AudioStream] = [$AudioManager.skill_sounds[1]]
				var sound_2: Array[AudioStream] = [$AudioManager.skill_sounds[2]]
				$AudioManager.play_random_sound(sound_1, 1.0, 0.0, 8.0)
				$AudioManager.play_random_sound(sound_2, 1.0, 0.0, 8.0)
		elif frame == 8:
			explosion_radius = 135.0

		if explosion_radius > 0:
			process_skill_2_hitbox(explosion_radius)

	elif anim == "skill3":
		if frame == 1:
			launch_meteor_leap()
		elif frame == 7:
			stop_meteor_leap()

	elif anim == "block":
		if frame == 5:
			$AnimatedSprite2D.pause()

func process_skill_2_hitbox(radius: float):
	var all_enemies = get_tree().get_nodes_in_group("enemy")

	for enemy in all_enemies:
		if not is_instance_valid(enemy) or enemy in enemies_hit_skill_2:
			continue
		var distance = global_position.distance_to(enemy.global_position)
		if distance <= radius:
			if enemy.has_method("take_damage"):
				enemies_hit_skill_2.append(enemy)

				var base_damage = 60
				if is_awakened:
					base_damage += 20

				enemy.take_damage(base_damage, global_position, 420.0)
				add_ult_charge(base_damage)
				score_combo += 1
				time_since_last_hit = 0.0
				Global.add_score(130, score_combo)

				if enemy.has_node("AnimatedSprite2D"):
					var sprite = enemy.get_node("AnimatedSprite2D")
					var flash_tween = create_tween()
					sprite.self_modulate = Color(15, 15, 15, 1)
					flash_tween.tween_property(sprite, "self_modulate", Color(1, 1, 1, 1), 0.15)

				if enemy.has_method("apply_slow"):
					enemy.apply_slow()

				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = enemy.global_position + Vector2(0, -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(base_damage, 3, is_awakened)

func _on_animation_finished():
	var anim = $AnimatedSprite2D.animation
	if anim.begins_with("m1"):
		if has_node("AimPivot/AimSprite"):
			$AimPivot/AimSprite.hide()
		if current_combo == 3:
			punch_cooldown = 0.55
		else:
			punch_cooldown = 0.14
		is_attacking = false
		$AnimatedSprite2D.speed_scale = 1.0

	elif anim == "skill1":
		is_using_skill = false
		$AnimatedSprite2D.speed_scale = 1.0
		update_animation()

	elif anim == "skill2":
		is_using_skill = false
		is_pulse_charging = false
		is_invincible = false
		$AnimatedSprite2D.speed_scale = 1.0
		current_skill_2_cooldown = skill_2_cooldown
		update_animation()

	elif anim == "skill3":
		is_using_skill = false
		is_leaping = false
		$AnimatedSprite2D.speed_scale = 1.0
		current_skill_3_cooldown = skill_3_cooldown
		update_animation()

	elif anim == "block":
		if is_blocking:
			$AnimatedSprite2D.play("block")
			$AnimatedSprite2D.frame = 5
			$AnimatedSprite2D.pause()

func fire_ce_blast(from_pos: Vector2 = Vector2.INF, custom_dir: Vector2 = Vector2.ZERO, tint: Color = Color(1, 1, 1, 1)):
	shake_camera(14.0)

	if has_node("AudioManager") and $AudioManager.skill_sounds.size() > 0:
		var sound_arr: Array[AudioStream] = [$AudioManager.skill_sounds[0]]
		$AudioManager.play_random_sound(sound_arr, 1.0, 0.05, 10.0)
	if not ce_blast_scene:
		return
	var blast = ce_blast_scene.instantiate()
	blast.global_position = global_position if from_pos == Vector2.INF else from_pos
	var aim_dir = custom_dir if custom_dir != Vector2.ZERO else global_position.direction_to(get_global_mouse_position())
	blast.direction = aim_dir
	blast.rotation = aim_dir.angle()
	blast.modulate = tint
	get_tree().current_scene.add_child(blast)

func perform_skill_1():
	is_using_skill = true
	current_skill_1_cooldown = skill_1_cooldown
	var mouse_pos = get_global_mouse_position()
	$AnimatedSprite2D.flip_h = mouse_pos.x < global_position.x
	var recoil_dir = -global_position.direction_to(mouse_pos)
	velocity = recoil_dir * 30.0
	$AnimatedSprite2D.play("skill1")

func perform_skill_2():
	is_using_skill = true
	is_pulse_charging = true
	current_skill_2_cooldown = skill_2_cooldown
	velocity = Vector2.ZERO
	enemies_hit_skill_2.clear()
	$AnimatedSprite2D.play("skill2")

func perform_skill_3():
	is_using_skill = true
	is_leaping = true
	$AnimatedSprite2D.speed_scale = 1.9
	$AnimatedSprite2D.play("skill3")

func launch_meteor_leap():
	if skill_3_explosion_scene:
		var explosion = skill_3_explosion_scene.instantiate()
		explosion.global_position = global_position + Vector2(0, 15)
		get_tree().current_scene.add_child(explosion)

	if has_node("AudioManager") and $AudioManager.skill_sounds.size() >= 4:
		var sound_1: Array[AudioStream] = [$AudioManager.skill_sounds[3]]
		$AudioManager.play_random_sound(sound_1, 1.0, 0.05, 4.0)

	var dash_direction = global_position.direction_to(get_global_mouse_position())
	$AnimatedSprite2D.flip_h = dash_direction.x < 0
	velocity = dash_direction * 1400.0

func stop_meteor_leap():
	velocity = Vector2.ZERO
	shake_camera(15.0)

	if skill_3_landing_scene:
		var smoke = skill_3_landing_scene.instantiate()
		smoke.global_position = global_position + Vector2(0, 15)
		if has_node("AnimatedSprite2D"):
			smoke.flip_h = $AnimatedSprite2D.flip_h
		get_tree().current_scene.add_child(smoke)
		if smoke is AnimatedSprite2D:
			smoke.play("default")
			smoke.animation_finished.connect(smoke.queue_free)

	if has_node("AudioManager"):
		if $AudioManager.skill_sounds.size() >= 5:
			var land_sound: Array[AudioStream] = [$AudioManager.skill_sounds[4]]
			$AudioManager.play_random_sound(land_sound, 1.0, 0.05, 5.0)
		else:
			$AudioManager.play_random_sound($AudioManager.heavy_impacts, 1.2, 0.1, 2.0)

func perform_rct():
	var rct_cost = int(max_ult_charge * 0.25)
	if current_hp >= max_hp:
		show_cooldown_warning("", "Health is already full!")
		return

	if current_ult_charge >= rct_cost:
		current_ult_charge -= rct_cost
		current_hp = mini(current_hp + 2, max_hp)
		spawn_callout_popup(global_position, "RCT +1 HEART", Color(0.5, 1.0, 0.85), 0.9)
		var flash_tween = create_tween()
		$AnimatedSprite2D.modulate = Color(2.0, 2.0, 2.0, 1.0)
		flash_tween.tween_property($AnimatedSprite2D, "modulate", Color(1, 1, 1, 1), 0.3)
		if has_node("AudioManager"):
			$AudioManager.play_random_sound($AudioManager.blocks)
	else:
		show_cooldown_warning("", "Not enough Cursed Energy!")

func enter_awakening():
	is_using_skill = true
	is_awakened = true
	awakening_duration = 14.0
	awakening_timer = awakening_duration
	velocity = Vector2.ZERO
	var flash_layer = CanvasLayer.new()
	flash_layer.layer = 100
	var flash = ColorRect.new()
	flash.color = Color(0.08, 0.0, 0.12, 1.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_layer.add_child(flash)
	add_child(flash_layer)
	Engine.time_scale = 0.05
	shake_camera(25.0)
	spawn_callout_popup(global_position, "COME, RIKA!", Color(0.9, 0.4, 1.0), 1.15)
	await get_tree().create_timer(0.06, true, false, true).timeout
	if is_instance_valid(flash_layer):
		flash_layer.queue_free()
	Engine.time_scale = 1.0

	_spawn_rika_spirit()
	$AnimatedSprite2D.speed_scale = 1.35
	is_using_skill = false

func _spawn_rika_spirit() -> void:
	if is_instance_valid(rika_spirit):
		return
	rika_spirit = Sprite2D.new()
	rika_spirit.texture = RIKA_ORB_TEX
	rika_spirit.scale = Vector2(2.4, 2.4)
	rika_spirit.modulate = Color(0.85, 0.32, 1.0, 0.88)
	rika_spirit.z_index = 6
	rika_spirit.position = Vector2(-28, -28)
	add_child(rika_spirit)
	rika_fire_timer = 1.0

func _update_rika_spirit(delta: float) -> void:
	if not is_instance_valid(rika_spirit):
		return
	var t = Time.get_ticks_msec() * 0.004
	rika_spirit.position = Vector2(cos(t) * 34.0, sin(t * 1.4) * 18.0 - 24.0)
	rika_spirit.rotation += delta * 2.4
	rika_fire_timer -= delta
	if rika_fire_timer <= 0.0:
		rika_fire_timer = 1.35
		var nearest = _find_nearest_enemy()
		if nearest:
			var dir = rika_spirit.global_position.direction_to(nearest.global_position)
			fire_ce_blast(rika_spirit.global_position, dir, Color(0.9, 0.4, 1.0, 1.0))

func _find_nearest_enemy() -> Node2D:
	var best: Node2D = null
	var best_dist = 420.0
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and "current_hp" in enemy and enemy.current_hp > 0:
			var d = global_position.distance_to(enemy.global_position)
			if d < best_dist:
				best_dist = d
				best = enemy
	return best

func exit_awakening():
	is_awakened = false
	$AnimatedSprite2D.speed_scale = 1.0
	$AnimatedSprite2D.modulate = Color(1, 1, 1)
	if is_instance_valid(rika_spirit):
		rika_spirit.queue_free()
		rika_spirit = null

func add_ult_charge(amount: int):
	if is_awakened or Global.is_domain_active:
		return
	if current_ult_charge >= max_ult_charge:
		return
	current_ult_charge += amount
	if current_ult_charge >= max_ult_charge:
		current_ult_charge = max_ult_charge

func _randomize_aim_sprite():
	if _is_updating_aim:
		return
	var aim = $AimPivot/AimSprite
	if not aim.is_playing():
		return
	var current_frame = aim.frame
	var new_anim = "swipe1" if randf() > 0.5 else "swipe2"
	if aim.animation != new_anim:
		_is_updating_aim = true
		aim.animation = new_anim
		aim.frame = current_frame
		aim.flip_v = randf() > 0.5
		_is_updating_aim = false

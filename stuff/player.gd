extends BaseFighter

@onready var aim_spirte = $AimPivot/AimSprite
@onready var black_flash_scene = preload("res://stuff/black_flash_sparks.tscn")
@onready var attack_area = $AimPivot/AttackArea

const SFX_BLACKFLASH = preload("res://addons/ASSETS/sounds/blackflash.wav")

# Skill 1
var barrage_duration: float = 2.0
var barrage_hits: int = 30
var barrage_damage: int = 8
var is_barraging: bool = false
var barrage_cooldown: float = 9.0
var current_barrage_cooldown: float = 0.0

# Skill 2
var is_cursed_enhanced: bool = false
var ce_cooldown: float = 0.0
var ce_max_cooldown: float = 15.0
var ce_tween: Tween
var ce_drain_accumulator: float = 0.0

# Skill 3
var leap_speed: int = 400
var leap_duration: float = 0.9
var leap_damage: int = 30
var leap_cooldown: float = 10.0
var current_leap_cooldown: float = 0.0
var is_leaping: bool = false

# Special
var manji_cooldown: float = 5.0
var current_manji_cooldown: float = 0.0
var is_countering: bool = false
var manji_damage: int = 28

# Ultimate & Domain Expansion
var max_ult_charge: int = 500
var current_ult_charge: int = 0
var is_in_the_zone: bool = false
var zone_duration: float = 18.0
var zone_timer: float = 0.0

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	if crosshair:
		crosshair.z_index = 1000
	current_hp = max_hp
	$AnimatedSprite2D.frame_changed.connect(_on_frame_changed)
	$AnimatedSprite2D.animation_finished.connect(_on_animation_finished)
	$AimPivot/AimSprite.hide()

func _physics_process(delta: float):
	if current_hp <= 0:
		return

	if current_leap_cooldown > 0:
		current_leap_cooldown -= delta
	if current_barrage_cooldown > 0:
		current_barrage_cooldown -= delta
	if current_manji_cooldown > 0:
		current_manji_cooldown -= delta
	if ce_cooldown > 0:
		ce_cooldown -= delta

	if is_cursed_enhanced and not is_in_the_zone:
		ce_drain_accumulator += 25.0 * delta
		if ce_drain_accumulator >= 1.0:
			var drain_amount = int(ce_drain_accumulator)
			current_ult_charge -= drain_amount
			ce_drain_accumulator -= drain_amount

			if current_ult_charge <= 0:
				current_ult_charge = 0
				deactivate_cursed_energy()

	if zone_timer > 0:
		zone_timer -= delta
		current_ult_charge = int((zone_timer / zone_duration) * max_ult_charge)
		if zone_timer <= 0 and is_in_the_zone:
			exit_the_zone()

	if Input.is_action_just_pressed("skill_2"):
		if is_cursed_enhanced:
			deactivate_cursed_energy()
		elif ce_cooldown <= 0:
			if current_ult_charge > 0 or is_in_the_zone:
				activate_cursed_energy()
			else:
				show_cooldown_warning("", "Not enough Cursed Energy!")
		else:
			show_cooldown_warning("Cursed Enhancement")

	elif Input.is_action_just_pressed("special_r") and not is_using_skill:
		if current_manji_cooldown <= 0:
			enter_manji_stance()
		else:
			show_cooldown_warning("Manji Kick")

	elif Input.is_action_just_pressed("skill_4") and not is_using_skill:
		if current_ult_charge >= max_ult_charge and not is_in_the_zone:
			enter_the_zone()
		elif current_ult_charge < max_ult_charge and not is_in_the_zone:
			show_cooldown_warning("", "The Zone isn't ready yet!")

	elif Input.is_action_just_pressed("skill_1") and not is_using_skill:
		if current_barrage_cooldown <= 0:
			perform_barrage()
		else:
			show_cooldown_warning("Barrage")

	elif Input.is_action_just_pressed("skill_3") and not is_using_skill:
		if current_leap_cooldown <= 0:
			perform_leap()
		else:
			show_cooldown_warning("Knife Leap")

	super._physics_process(delta)

func try_domain_expansion() -> void:
	var dm = get_domain_manager()
	if not dm:
		return
	if dm.is_active:
		show_cooldown_warning("", "Domain Expansion already active!")
		return
	var min_needed = int(max_ult_charge * 0.5) if is_in_the_zone else max_ult_charge
	if current_ult_charge < min_needed:
		show_cooldown_warning("", "Fill The Zone gauge for Domain Expansion!")
		return

	# Activate Malevolent Shrine + enter The Zone for the domain's duration
	var started = await dm.activate_domain(self, "shrine")
	if started:
		is_in_the_zone = true
		zone_duration = dm.domain_duration
		zone_timer = dm.domain_timer
		$AnimatedSprite2D.speed_scale = 1.5

func get_skill_hud_state() -> Array:
	var domain_ready = (not Global.is_domain_active) and (
		(is_in_the_zone and current_ult_charge >= int(max_ult_charge * 0.5))
		or (current_ult_charge >= max_ult_charge)
	)
	return [
		{"key": "1", "name": "BARRAGE", "cd": maxf(current_barrage_cooldown, 0.0), "max_cd": barrage_cooldown, "active": is_barraging},
		{"key": "2", "name": "ENHANCE", "cd": maxf(ce_cooldown, 0.0), "max_cd": ce_max_cooldown, "active": is_cursed_enhanced},
		{"key": "3", "name": "LEAP", "cd": maxf(current_leap_cooldown, 0.0), "max_cd": leap_cooldown, "active": is_leaping},
		{"key": "R", "name": "MANJI", "cd": maxf(current_manji_cooldown, 0.0), "max_cd": manji_cooldown, "active": is_countering},
		{"key": "Q", "name": "DASH", "cd": maxf(current_dash_cooldown, 0.0), "max_cd": dash_cooldown, "active": is_dashing},
		{"key": "G", "name": "THE ZONE", "cd": 0.0 if (current_ult_charge >= max_ult_charge or is_in_the_zone) else 1.0, "max_cd": 1.0, "active": is_in_the_zone, "ult": true, "ready": current_ult_charge >= max_ult_charge and not is_in_the_zone},
		{"key": "E", "name": "DOMAIN", "cd": 0.0 if (domain_ready or Global.is_domain_active) else 1.0, "max_cd": 1.0, "active": Global.is_domain_active, "domain": true, "ready": domain_ready},
	]

func take_damage(damage_amount: int, knockback_force: Vector2 = Vector2.ZERO, attacker_pos: Vector2 = Vector2.ZERO):
	if is_countering:
		trigger_manji_kick(attacker_pos)
		return

	super.take_damage(damage_amount, knockback_force, attacker_pos)

func _on_frame_changed():
	var current_anim = $AnimatedSprite2D.animation
	var current_frame = $AnimatedSprite2D.frame

	if current_anim.begins_with("up-run"):
		if current_frame in [0, 2, 4]:
			spawn_footstep_dust()
			$AudioManager.play_random_sound($AudioManager.footsteps_run, 1.0, 0.1, -8.0)

	elif current_anim.contains("run"):
		if current_frame in [2, 6, 7]:
			spawn_footstep_dust()
			$AudioManager.play_random_sound($AudioManager.footsteps_run, 1.0, 0.1, -8.0)
	elif current_anim.begins_with("up-walk"):
		if current_frame in [0, 2, 4]:
			spawn_footstep_dust()
			$AudioManager.play_random_sound($AudioManager.footsteps_walk)

	elif current_anim.contains("walk"):
		if current_frame in [0, 2, 4, 6]:
			spawn_footstep_dust()
			$AudioManager.play_random_sound($AudioManager.footsteps_walk)

	if current_anim.begins_with("m1"):
		if current_frame == 1:
			execute_hitbox()
	if current_anim.begins_with("manji-kick"):
		if current_frame == 0:
			execute_hitbox()

func execute_hitbox():
	var hit_enemy = false
	var last_hit_pos = Vector2.ZERO
	var all_enemies = get_tree().get_nodes_in_group("enemy")

	var locked_aim_direction = Vector2.RIGHT
	if has_node("AimPivot"):
		locked_aim_direction = Vector2.RIGHT.rotated($AimPivot.rotation)

	# Natural Black Flash roll on 3rd combo hit or guaranteed after Manji Parry!
	var triggered_natural_bf = false
	if not is_in_the_zone:
		if guaranteed_black_flash:
			triggered_natural_bf = true
			guaranteed_black_flash = false
		elif current_combo == 3 and randf() < 0.22:
			triggered_natural_bf = true

	var is_black_flash_hit = is_in_the_zone or triggered_natural_bf

	for enemy in all_enemies:
		if not is_instance_valid(enemy):
			continue

		var distance = global_position.distance_to(enemy.global_position)
		var dir_to_enemy = global_position.direction_to(enemy.global_position)
		var is_in_front = locked_aim_direction.dot(dir_to_enemy) > 0.3

		if $AimPivot/AttackArea.overlaps_body(enemy) or (distance <= 48 and is_in_front):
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

				if is_cursed_enhanced or is_black_flash_hit:
					if $AudioManager:
						$AudioManager.play_random_sound($AudioManager.heavy_impacts, 0.9, 0.1)
				else:
					if $AudioManager:
						$AudioManager.play_random_sound($AudioManager.light_impacts)

				var base_damage: int = 10 + (current_combo * 2)
				var kb_force: float = 180.0 + (current_combo * 55.0)

				if is_cursed_enhanced:
					kb_force += 90.0
					base_damage = int(base_damage * 1.5)

				if is_black_flash_hit:
					base_damage += 22
					kb_force += 130.0
					if is_in_the_zone:
						current_hp = mini(current_hp + 1, max_hp)

				enemy.take_damage(base_damage, global_position, kb_force)

				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = enemy.global_position + Vector2(0, -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(base_damage, current_combo, is_black_flash_hit)

				if has_method("add_ult_charge"):
					var ult_gain = base_damage + (40 if triggered_natural_bf else 0)
					add_ult_charge(ult_gain)

				if enemy.has_method("apply_slow"):
					enemy.apply_slow()

	if hit_enemy:
		var shake_intensity = 5.0
		if current_combo >= 3:
			shake_intensity = 12.0
		if is_cursed_enhanced:
			shake_intensity += 6.0
		if is_black_flash_hit:
			shake_intensity += 18.0
			Global.black_flashes += 1
		shake_camera(shake_intensity)

		if (is_cursed_enhanced or is_black_flash_hit) and last_hit_pos != Vector2.ZERO:
			var recoil_dir = -global_position.direction_to(last_hit_pos)
			var recoil_force = 190.0 if is_black_flash_hit else 130.0
			velocity += recoil_dir * recoil_force

		if is_black_flash_hit:
			if $AudioManager:
				$AudioManager.play_random_sound($AudioManager.heavy_impacts, 1.5, 0.1, -2.0)
			if triggered_natural_bf:
				spawn_callout_popup(last_hit_pos, "BLACK FLASH!", Color(1.0, 0.2, 0.28), 1.0)
				_play_blackflash_sfx()

			if last_hit_pos != Vector2.ZERO and black_flash_scene != null:
				var sparks = black_flash_scene.instantiate()
				sparks.global_position = last_hit_pos
				if "spark_velocity" in sparks:
					var punch_dir = global_position.direction_to(last_hit_pos)
					sparks.spark_velocity = punch_dir * 1200.0
				get_tree().current_scene.add_child(sparks)

			for hit_target in enemies_hit_this_punch:
				if is_instance_valid(hit_target) and hit_target.has_node("AnimatedSprite2D"):
					var sprite = hit_target.get_node("AnimatedSprite2D")
					var flash_tween = create_tween()
					sprite.self_modulate = Color(0, 0, 0, 1)
					flash_tween.tween_property(sprite, "self_modulate", Color(5, 0.5, 0.5, 1), 0.1)
					flash_tween.tween_property(sprite, "self_modulate", Color(1, 1, 1, 1), 0.1)

			trigger_black_flash_screen_effect(1.0 if is_in_the_zone else 0.75)
		else:
			var stop_duration = 0.03
			if is_cursed_enhanced:
				stop_duration = 0.07
			trigger_hit_stop(stop_duration, 0.1)

func _play_blackflash_sfx() -> void:
	var p = AudioStreamPlayer.new()
	p.stream = SFX_BLACKFLASH
	p.bus = "SFX"
	p.volume_db = 2.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _on_animation_finished():
	if $AnimatedSprite2D.animation.begins_with("m1"):
		$AimPivot/AimSprite.hide()
		if current_combo == 3:
			punch_cooldown = 0.35
		else:
			punch_cooldown = 0.1
		is_attacking = false

func enter_the_zone():
	is_using_skill = true
	is_in_the_zone = true
	zone_duration = 18.0
	zone_timer = zone_duration
	velocity = Vector2.ZERO
	var flash_layer = CanvasLayer.new()
	flash_layer.layer = 100
	var flash = ColorRect.new()
	flash.color = Color(0, 0, 0, 1)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_layer.add_child(flash)
	add_child(flash_layer)
	Engine.time_scale = 0.05
	shake_camera(25.0)
	spawn_callout_popup(global_position, "THE ZONE!", Color(1.0, 0.25, 0.32), 1.1)
	await get_tree().create_timer(0.05, true, false, true).timeout
	if is_instance_valid(flash_layer):
		flash_layer.queue_free()
	Engine.time_scale = 1.0

	$AnimatedSprite2D.speed_scale = 1.5
	is_using_skill = false

func exit_the_zone():
	is_in_the_zone = false
	$AnimatedSprite2D.speed_scale = 1.0

	if is_cursed_enhanced:
		$AnimatedSprite2D.modulate = Color(1.2, 1.5, 2)
	else:
		$AnimatedSprite2D.modulate = Color(1, 1, 1)

func perform_barrage():
	is_using_skill = true
	is_barraging = true
	current_barrage_cooldown = barrage_cooldown

	$AimPivot/AimSprite.show()
	if not $AimPivot/AimSprite.is_playing():
		$AimPivot/AimSprite.play()

	$AnimatedSprite2D.play("barrage" + anim_suffix)

	for i in range(barrage_hits):
		if not Input.is_action_pressed("skill_1") or current_hp <= 0:
			break
		if not $AimPivot/AimSprite.is_playing():
			$AimPivot/AimSprite.play()

		var move_dir = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		velocity = move_dir * (walk_speed * 0.35)

		if has_node("AimPivot"):
			$AimPivot.look_at(get_global_mouse_position())
		$AnimatedSprite2D.flip_h = get_global_mouse_position().x < global_position.x

		var overlapping_bodies = attack_area.get_overlapping_bodies()
		var hit_someone = false

		for body in overlapping_bodies:
			if body.is_in_group("enemy") and body.has_method("take_damage"):
				hit_someone = true
				var dmg = int(barrage_damage * 1.4) if is_cursed_enhanced else barrage_damage
				body.take_damage(dmg, global_position, 90.0)
				add_ult_charge(2)
				score_combo += 1
				time_since_last_hit = 0.0
				Global.add_score(18, score_combo)

				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = body.global_position + Vector2(randf_range(-15, 15), -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(dmg, 1, is_in_the_zone)

		if hit_someone:
			if has_node("AudioManager"):
				$AudioManager.play_random_sound($AudioManager.light_impacts, 1.1, 0.2, -8.0)
		else:
			if has_node("AudioManager"):
				$AudioManager.play_random_sound($AudioManager.light_whiffs, 1.3, 0.2, -12.0)
		await get_tree().create_timer(0.08, false, false, true).timeout

	$AimPivot/AimSprite.hide()
	is_barraging = false
	is_using_skill = false
	velocity = Vector2.ZERO
	update_animation()

func update_animation():
	if is_leaping or is_barraging or is_countering:
		return

	super.update_animation()

func enter_manji_stance():
	is_using_skill = true
	velocity = Vector2.ZERO
	current_combo = 0
	current_manji_cooldown = manji_cooldown
	is_countering = true

	$AnimatedSprite2D.play("manji-stance" + anim_suffix)

	await get_tree().create_timer(0.45, false, false, true).timeout

	if is_countering:
		is_countering = false
		is_using_skill = false

func trigger_manji_kick(attacker_pos: Vector2):
	is_countering = false
	guaranteed_black_flash = true

	if attacker_pos != Vector2.ZERO:
		$AnimatedSprite2D.flip_h = attacker_pos.x < global_position.x
		if aim_pivot:
			aim_pivot.look_at(attacker_pos)

	spawn_callout_popup(global_position, "MANJI PARRY!", Color(1.0, 0.85, 0.25), 0.95)
	$AudioManager.play_random_sound($AudioManager.heavy_whiffs, 0.8, 0.1)
	$AnimatedSprite2D.play("manji-kick" + anim_suffix)

	# Heavy counter blow to nearby attackers
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and global_position.distance_to(enemy.global_position) <= 85.0:
			if enemy.has_method("take_damage"):
				enemy.take_damage(manji_damage, global_position, 420.0)
				if enemy.has_method("stun"):
					enemy.stun(1.2)
				add_ult_charge(35)
				Global.add_score(120, maxi(score_combo, 1))
				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = enemy.global_position + Vector2(0, -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(manji_damage, 3, true)

	shake_camera(16.0)
	trigger_hit_stop(0.09, 0.06)

	await $AnimatedSprite2D.animation_finished
	is_using_skill = false

func perform_leap() -> void:
	is_using_skill = true
	is_attacking = false
	current_combo = 0
	is_leaping = true

	velocity = Vector2.ZERO
	$AnimatedSprite2D.play("knife-stance" + anim_suffix)
	await $AnimatedSprite2D.animation_finished

	if current_hp <= 0:
		return

	$AnimatedSprite2D.play("knife-leap" + anim_suffix)

	var all_enemies = get_tree().get_nodes_in_group("enemy")
	for enemy in all_enemies:
		if is_instance_valid(enemy):
			add_collision_exception_with(enemy)

	var dash_direction = global_position.direction_to(get_global_mouse_position())
	$AnimatedSprite2D.flip_h = dash_direction.x < 0
	velocity = dash_direction * leap_speed
	current_leap_cooldown = leap_cooldown

	var dash_time_passed = 0.0
	var enemies_hit = []
	var hit_someone = false

	while dash_time_passed < leap_duration and current_hp > 0:
		await get_tree().physics_frame
		dash_time_passed += get_physics_process_delta_time()

		for body in attack_area.get_overlapping_bodies():
			if body.is_in_group("enemy") and body.has_method("take_damage"):
				if not enemies_hit.has(body):
					var dmg = int(leap_damage * 1.35) if is_cursed_enhanced else leap_damage
					body.take_damage(dmg, global_position, 260.0)
					add_ult_charge(dmg)
					score_combo += 1
					time_since_last_hit = 0.0
					Global.add_score(85, score_combo)
					if damage_popup_scene:
						var popup = damage_popup_scene.instantiate()
						popup.global_position = body.global_position + Vector2(0, -10)
						get_tree().current_scene.add_child(popup)
						popup.setup(dmg, 3, is_in_the_zone)
					if body.has_method("stun"):
						body.stun(1.5)
					enemies_hit.append(body)
					hit_someone = true

	velocity = Vector2.ZERO

	all_enemies = get_tree().get_nodes_in_group("enemy")
	for enemy in all_enemies:
		if not is_instance_valid(enemy):
			continue
		var distance = global_position.distance_to(enemy.global_position)
		if distance < 85.0:
			if enemy.has_method("take_damage") and not enemies_hit.has(enemy):
				enemy.take_damage(25, global_position, 320.0)
				add_ult_charge(25)
				Global.add_score(70, maxi(score_combo, 1))
				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = enemy.global_position + Vector2(0, -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(25, 2, is_in_the_zone)
			if enemy.has_method("stun"):
				enemy.stun(1.5)
			hit_someone = true

	if hit_someone:
		trigger_hit_stop(0.08, 0.06)
		shake_camera(20.0)

	for enemy in all_enemies:
		if is_instance_valid(enemy):
			remove_collision_exception_with(enemy)

	$AnimatedSprite2D.play("knife-leap-land" + anim_suffix)
	await $AnimatedSprite2D.animation_finished

	is_leaping = false
	is_using_skill = false

func add_ult_charge(amount: int):
	if is_in_the_zone or Global.is_domain_active:
		return
	if current_ult_charge >= max_ult_charge:
		return

	current_ult_charge += amount

	if current_ult_charge >= max_ult_charge:
		current_ult_charge = max_ult_charge

func activate_cursed_energy():
	is_cursed_enhanced = true
	anim_suffix = "_ce"
	ce_drain_accumulator = 0.0
	if ce_tween:
		ce_tween.kill()
	ce_tween = create_tween().set_loops()
	ce_tween.tween_property($AnimatedSprite2D, "modulate", Color(1.2, 1.5, 2), 0.5)
	ce_tween.tween_property($AnimatedSprite2D, "modulate", Color(1, 1, 1), 0.5)

func deactivate_cursed_energy():
	is_cursed_enhanced = false
	anim_suffix = ""
	ce_cooldown = ce_max_cooldown
	if ce_tween:
		ce_tween.kill()
	$AnimatedSprite2D.modulate = Color(1, 1, 1)

extends BaseFighter

@onready var aim_sprite = $AimPivot/AimSprite
@onready var black_flash_scene = preload("res://stuff/black_flash_sparks.tscn")
@onready var attack_area = $AimPivot/AttackArea
@export var skill_3_explosion_scene: PackedScene
@export var skill_3_landing_scene: PackedScene

# special r
# old code but im too lazy to delete ts
var is_pink_aura_active: bool = false
var aura_tween: Tween

# Skill 1: Cursed Energy Blast
var current_skill_1_cooldown: float = 0.0
var skill_1_cooldown: float = 6.0
@export var ce_blast_scene: PackedScene 

@export var small_hit_particle_scene: PackedScene

# Skill 2: CE Pulse
var current_skill_2_cooldown: float = 0.0
var skill_2_cooldown: float = 15.0
var is_pulse_charging: bool = false
var enemies_hit_skill_2: Array = []

# Skill 3: Cursed Energy Surge Dash
var current_skill_3_cooldown: float = 0.0
var skill_3_cooldown: float = 5.0
var is_leaping: bool = false

# Ultimate: Come here Rika, give me everything.
var max_ult_charge: int = 1000000
var current_ult_charge: int = 0
var is_awakened: bool = false
var awakening_duration: float = 12.0
var awakening_timer: float = 0.0

# General Combat
var current_damage_multiplier: float = 1.0
var was_blocking: bool = false

var _is_updating_aim: bool = false 

func _ready() -> void:
	block_speed_multiplier = 0.0
	if not damage_popup_scene:
		damage_popup_scene = preload("res://stuff/damage_popup.tscn")
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	if crosshair: crosshair.z_index = 1000
	current_hp = max_hp
	$AnimatedSprite2D.frame_changed.connect(_on_frame_changed)
	$AnimatedSprite2D.animation_finished.connect(_on_animation_finished)
	if has_node("AimPivot/AimSprite"): 
		var aim_sprite = $AimPivot/AimSprite
		aim_sprite.hide()
		
		
		if not aim_sprite.animation_finished.is_connected(aim_sprite.hide):
			aim_sprite.animation_finished.connect(aim_sprite.hide)
		if not aim_sprite.frame_changed.is_connected(_randomize_aim_sprite):
			aim_sprite.frame_changed.connect(_randomize_aim_sprite)
	combo_drop_time = 0.35
	

func perform_dash():
	pass 


func _physics_process(delta: float):
	if current_skill_1_cooldown > 0: current_skill_1_cooldown -= delta
	if current_skill_2_cooldown > 0: current_skill_2_cooldown -= delta
	if current_skill_3_cooldown > 0: current_skill_3_cooldown -= delta
	if awakening_timer > 0:
		awakening_timer -= delta
		current_ult_charge = int((awakening_timer / awakening_duration) * max_ult_charge)
		if awakening_timer <= 0 and is_awakened: exit_awakening()
	if is_blocking and not was_blocking:
		$AnimatedSprite2D.play("block")
	elif not is_blocking and was_blocking:
		$AnimatedSprite2D.play_backwards("block")
	was_blocking = is_blocking
	if not is_blocking and not is_using_skill:
		if Input.is_action_just_pressed("special_r"):
			perform_rct()
			
		elif Input.is_action_just_pressed("skill_1") and not is_using_skill:
			if current_skill_1_cooldown <= 0:
				perform_skill_1()
			else:
				show_cooldown_warning("Energy Blast")
				
		elif Input.is_action_just_pressed("skill_2") and not is_using_skill:
			if current_skill_2_cooldown <= 0:
				perform_skill_2()
			else:
				show_cooldown_warning("Energy Pressure Wave")
				
		elif Input.is_action_just_pressed("skill_3"):
			if current_skill_3_cooldown <= 0: perform_skill_3()
			else: show_cooldown_warning("Energy Surge Dash")
				
		elif Input.is_action_just_pressed("skill_4"):
			if current_ult_charge >= max_ult_charge and not is_awakened: enter_awakening()
			elif current_ult_charge < max_ult_charge and not is_awakened: show_cooldown_warning("", "Awakening isn't ready yet!")
			
	super._physics_process(delta)
	
	if is_blocking:
		velocity = Vector2.ZERO
func update_animation():
	if is_attacking or is_using_skill or is_blocking:
		return 
	super.update_animation() 
		
	var anim = "" 
	if velocity != Vector2.ZERO:
		if speed == run_speed:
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

	if anim_sprite:
		anim_sprite.play(anim + anim_suffix)

func take_damage(damage_amount: int, knockback_force: Vector2 = Vector2.ZERO, attacker_pos: Vector2 = Vector2.ZERO):
	if is_blocking:
		var block_cost = damage_amount * 2
		
		if current_ult_charge >= block_cost:
			current_ult_charge -= block_cost
			$AnimatedSprite2D.play("block")
			$AnimatedSprite2D.frame = 6
			damage_amount = 0
		else:
			is_blocking = false
			show_cooldown_warning("", "GUARD BROKEN!")
			damage_amount = int(damage_amount * 1.5)
			current_ult_charge = 0
			if has_node("AudioManager"): 
				$AudioManager.play_random_sound($AudioManager.heavy_impacts, 1.2, 0.1, -2.0)

	if is_pulse_charging and anim_sprite.animation == "skill2" and anim_sprite.frame < 5:
		is_pulse_charging = false
		is_using_skill = false
		anim_sprite.play("right")
		show_cooldown_warning("", "Interrupted!")
		
	if is_invincible:
		return
	is_attacking = false
	is_using_skill = false
	$AnimatedSprite2D.speed_scale = 1.0
	if has_node("AimPivot/AimSprite"):
		$AimPivot/AimSprite.hide()
		
	super.take_damage(damage_amount, knockback_force, attacker_pos)
func perform_punch():
	if is_blocking: return
	
	is_attacking = true
	time_since_last_hit = 0
	enemies_hit_this_punch.clear() 
	
	current_combo += 1
	if current_combo > 3: current_combo = 1
	
	var mouse_pos = get_global_mouse_position()
	var diff = mouse_pos - global_position
	
	$AnimatedSprite2D.flip_h = diff.x < 0
	var lunge_dir = diff.normalized()
	if current_combo == 1 or current_combo == 2:
		velocity = lunge_dir * 350.0
	elif current_combo == 3:
		velocity = lunge_dir * 450.0 
	
	if has_node("AudioManager"): 
		$AudioManager.play_random_sound($AudioManager.light_whiffs)
		
	var aim_sprite_node = $AimPivot/AimSprite if has_node("AimPivot/AimSprite") else null
	if aim_sprite_node:
		aim_sprite_node.show() 
		aim_sprite_node.play("swipe1")
			
	var suffix = ""
	if diff.y > 0 and abs(diff.y) > abs(diff.x) * 1.2:
		suffix = "-front"
	var anim_to_play = "m1"
	
	if current_combo == 1: 
		anim_to_play = "m1" + suffix
		$AnimatedSprite2D.speed_scale = 1.1
	elif current_combo == 2: 
		anim_to_play = "m1-2" + suffix
		$AnimatedSprite2D.speed_scale = 1.4
	elif current_combo == 3: 
		anim_to_play = "m1-3" + suffix
		$AnimatedSprite2D.speed_scale = 1.7
		
	$AnimatedSprite2D.play(anim_to_play)

func execute_hitbox():
	var hit_enemy = false
	var last_hit_pos = Vector2.ZERO
	var all_enemies = get_tree().get_nodes_in_group("enemy")
	
	var locked_aim_direction = Vector2.RIGHT
	if has_node("AimPivot"):
		locked_aim_direction = Vector2.RIGHT.rotated($AimPivot.rotation)
	
	for enemy in all_enemies:
		if not is_instance_valid(enemy): continue
		
		var distance = global_position.distance_to(enemy.global_position)
		var dir_to_enemy = global_position.direction_to(enemy.global_position)
		var is_in_front = locked_aim_direction.dot(dir_to_enemy) > 0.3
		if attack_area.overlaps_body(enemy) or (distance <= 85 and is_in_front):
			if enemy.has_method("take_damage"):
				if enemy in enemies_hit_this_punch: continue
					
				enemies_hit_this_punch.append(enemy)
				hit_enemy = true
				last_hit_pos = enemy.global_position
				
				score_combo += 1
				Global.total_score += 50 + ((score_combo - 1) * 25)
				get_tree().call_group("hud", "update_score_display")
				
				if audio_manager:
					if current_combo == 3:
						audio_manager.play_random_sound(audio_manager.heavy_impacts, 1.2, 0.1)
					else:
						audio_manager.play_random_sound(audio_manager.light_impacts)
					
				var base_damage: int = int((8 + (current_combo * 2)) * current_damage_multiplier)
				var knockback_distance: float = (8.0 + (current_combo * 3.0)) * current_damage_multiplier
					
				if is_awakened:
					base_damage += 15
					knockback_distance += 8.0
					current_hp = min(current_hp + 1, max_hp)
					
				var shove_dir = global_position.direction_to(enemy.global_position)
				enemy.global_position += shove_dir * knockback_distance
				
				enemy.take_damage(base_damage)
				if enemy.has_node("AnimatedSprite2D"):
					var sprite = enemy.get_node("AnimatedSprite2D")
					var flash_tween = create_tween()
					sprite.self_modulate = Color(15, 15, 15, 1) 
					flash_tween.tween_property(sprite, "self_modulate", Color(1, 1, 1, 1), 0.15)
				if damage_popup_scene:
					var popup = damage_popup_scene.instantiate()
					popup.global_position = enemy.global_position + Vector2(0, -10)
					get_tree().current_scene.add_child(popup)
					popup.setup(base_damage, current_combo, is_awakened)
				add_ult_charge(base_damage)
				if enemy.has_method("apply_slow"): enemy.apply_slow()

	if hit_enemy:
		var shake_intensity = 6.0 * current_damage_multiplier
		if current_combo >= 3: shake_intensity = 18.0
		if is_awakened: shake_intensity += 20.0
		shake_camera(shake_intensity)
		if last_hit_pos != Vector2.ZERO:
			var recoil_force = 40.0 * current_damage_multiplier
			if is_awakened: recoil_force = 150.0
			velocity += -global_position.direction_to(last_hit_pos) * recoil_force
		if is_awakened and last_hit_pos != Vector2.ZERO and black_flash_scene != null:
			if audio_manager: audio_manager.play_random_sound(audio_manager.heavy_impacts, 1.5, 0.1, -2.0)
			var sparks = black_flash_scene.instantiate()
			sparks.global_position = last_hit_pos
			get_tree().current_scene.add_child(sparks)
		var stop_duration = 0.03
		if current_combo == 3: stop_duration = 0.09
		if is_awakened: stop_duration = 0.18
		
		trigger_hit_stop_custom(stop_duration)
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

	if anim in ["m1", "m1-front"]:
		if frame == 2: 
			current_damage_multiplier = 1.0
			execute_hitbox()
	elif anim in ["m1-2", "m1-2-front"]:
		if frame == 3: 
			current_damage_multiplier = 1.0
			execute_hitbox()
	elif anim in ["m1-3", "m1-3-front"]:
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
			explosion_radius = 45.0 
		elif frame == 7:
			explosion_radius = 85.0 
			shake_camera(55.0)
			
			if has_node("AudioManager") and $AudioManager.skill_sounds.size() >= 3:
				var sound_1: Array[AudioStream] = [$AudioManager.skill_sounds[1]]
				var sound_2: Array[AudioStream] = [$AudioManager.skill_sounds[2]]
				$AudioManager.play_random_sound(sound_1, 1.0, 0.0, 8.0)
				$AudioManager.play_random_sound(sound_2, 1.0, 0.0, 8.0)
				
		elif frame == 8:
			explosion_radius = 120.0 
			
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
				if is_awakened: base_damage += 20
				
				var blast_dir = global_position.direction_to(enemy.global_position)
				enemy.global_position += blast_dir * 50.0 
				
				enemy.take_damage(base_damage)
				add_ult_charge(base_damage)
				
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
					popup.setup(base_damage, 0, is_awakened)

func _on_animation_finished():
	var anim = $AnimatedSprite2D.animation
	if anim.begins_with("m1"):
		if has_node("AimPivot/AimSprite"): 
			$AimPivot/AimSprite.hide()
		if current_combo == 3:
			punch_cooldown = 0.65 
		else:
			punch_cooldown = 0.15 
		is_attacking = false
		$AnimatedSprite2D.speed_scale = 1.0 
		
	elif anim == "skill1":
		is_using_skill = false
		update_animation()
		
	elif anim == "skill2":
		is_using_skill = false
		is_pulse_charging = false
		is_invincible = false
		current_skill_2_cooldown = skill_2_cooldown
		update_animation()
		
	elif anim == "skill3":
		is_using_skill = false
		is_leaping = false
		current_skill_3_cooldown = skill_3_cooldown
		
	elif anim == "block":
		if is_blocking:
			$AnimatedSprite2D.play("block")
			$AnimatedSprite2D.frame = 5
			$AnimatedSprite2D.pause()

func fire_ce_blast():
	shake_camera(15.0)
	
	if has_node("AudioManager") and $AudioManager.skill_sounds.size() > 0:
		var sound_arr: Array[AudioStream] = [$AudioManager.skill_sounds[0]]
		$AudioManager.play_random_sound(sound_arr, 1.0, 0.05, 16.0) 
	var blast = ce_blast_scene.instantiate()
	blast.global_position = global_position
	var aim_dir = global_position.direction_to(get_global_mouse_position())
	blast.direction = aim_dir
	blast.rotation = aim_dir.angle()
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
	current_skill_2_cooldown = skill_2_cooldown
	velocity = Vector2.ZERO
	enemies_hit_skill_2.clear()
	$AnimatedSprite2D.play("skill2")

func execute_pulse_explosion():
	shake_camera(20.0)
	var all_enemies = get_tree().get_nodes_in_group("enemy")
	for enemy in all_enemies:
		if global_position.distance_to(enemy.global_position) <= 120.0:
			if enemy.has_method("take_damage"):
				enemy.take_damage(30)
				if enemy.has_method("stun"): enemy.stun(2.0)
				enemy.global_position += global_position.direction_to(enemy.global_position) * 60.0

func _loop_barrage():
	if $AnimatedSprite2D.animation == "skill1":
		$AnimatedSprite2D.frame = 2 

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
	velocity = dash_direction * 1800.0

func stop_meteor_leap():
	velocity = Vector2.ZERO
	
	shake_camera(15.0)
	
	if skill_3_landing_scene:
		var smoke = skill_3_landing_scene.instantiate()
		smoke.global_position = global_position + Vector2(0, 15)
		if has_node("AnimatedSprite2D"):
			smoke.flip_h = $AnimatedSprite2D.flip_h
			
		get_tree().current_scene.add_child(smoke)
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
		current_hp += 2
		if current_hp > max_hp: 
			current_hp = max_hp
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
	awakening_timer = awakening_duration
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
	await get_tree().create_timer(0.05, true, false, true).timeout
	flash_layer.queue_free()
	Engine.time_scale = 1.0
	
	$AnimatedSprite2D.speed_scale = 1.5
	is_using_skill = false

func exit_awakening():
	is_awakened = false
	$AnimatedSprite2D.speed_scale = 1.0
	$AnimatedSprite2D.modulate = Color(1, 1, 1)
	max_ult_charge = int(max_ult_charge * 1.5)

func add_ult_charge(amount: int):
	if current_ult_charge >= max_ult_charge: return
	current_ult_charge += amount
	if current_ult_charge >= max_ult_charge: current_ult_charge = max_ult_charge

func trigger_hit_stop_custom(duration: float):
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1.0

func _randomize_aim_sprite():
	if _is_updating_aim: return
	var aim = $AimPivot/AimSprite
	if not aim.is_playing(): return
	var current_frame = aim.frame
	var new_anim = "swipe1" if randf() > 0.5 else "swipe2"
	if aim.animation != new_anim:
		_is_updating_aim = true
		aim.animation = new_anim
		aim.frame = current_frame
		aim.flip_v = randf() > 0.5 
		_is_updating_aim = false

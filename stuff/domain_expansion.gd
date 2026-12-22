extends Node
class_name DomainExpansionManager

signal domain_started(domain_id: String, display_name: String, accent_color: Color)
signal domain_ended(domain_id: String)

const DOMAIN_SHADER = preload("res://stuff/domain_expansion.gdshader")
const PIXELED_FONT = preload("res://addons/ASSETS/fonts/Pixeled.ttf")
const PIXELLARI_FONT = preload("res://addons/ASSETS/fonts/Pixellari.ttf")
const DAMAGE_POPUP_SCENE = preload("res://stuff/damage_popup.tscn")
const SMALL_HIT_PARTICLE = preload("res://stuff/small_hit_particle.tscn")
const BLACK_FLASH_SPARKS = preload("res://stuff/black_flash_sparks.tscn")
const SKILL_3_EXPLOSION = preload("res://skill_3_explosion.tscn")
const BLADE_TEX = preload("res://stuff/skill1.png")

const SFX_KOKUSEN_1 = preload("res://addons/ASSETS/sounds/kokusen2-1.wav")
const SFX_KOKUSEN_2 = preload("res://addons/ASSETS/sounds/kokusen2-2.wav")
const SFX_EXPLOSION = preload("res://addons/ASSETS/sounds/explosion.wav")
const SFX_YUTA_1 = preload("res://addons/ASSETS/sounds/yutaskill1.wav")
const SFX_YUTA_2 = preload("res://addons/ASSETS/sounds/yutaskill2.wav")
const SFX_SLASH_1 = preload("res://addons/ASSETS/sounds/LightImpact1.wav")
const SFX_SLASH_2 = preload("res://addons/ASSETS/sounds/HeavyImpact1.wav")
const SFX_POWERUP = preload("res://addons/ASSETS/sounds/power_up.wav")

var is_active: bool = false
var current_domain_id: String = ""
var domain_duration: float = 12.0
var domain_timer: float = 0.0
var sure_hit_timer: float = 0.0
var heal_timer: float = 0.0
var pulse_value: float = 0.0

var owner_fighter: Node2D = null
var shader_layer: CanvasLayer = null
var shader_rect: ColorRect = null
var shader_mat: ShaderMaterial = null
var banner_layer: CanvasLayer = null
var world_vfx_nodes: Array[Node] = []

func _ready() -> void:
	add_to_group("domain_manager")

func activate_domain(fighter: Node2D, domain_id: String) -> bool:
	if is_active or not is_instance_valid(fighter):
		return false

	is_active = true
	owner_fighter = fighter
	current_domain_id = domain_id
	domain_duration = 12.0
	domain_timer = domain_duration
	sure_hit_timer = 0.55
	heal_timer = 3.5
	pulse_value = 1.0

	var display_name := "MALEVOLENT SHRINE"
	var subtitle := "SURE-HIT: CLEAVE & DISMANTLE"
	var primary_col := Color(0.88, 0.1, 0.16, 1.0)
	var dark_col := Color(0.05, 0.01, 0.02, 1.0)

	if domain_id == "mutual_love":
		display_name = "AUTHENTIC MUTUAL LOVE"
		subtitle = "SURE-HIT: CURSED BLADES & JACOB'S LADDER"
		primary_col = Color(0.74, 0.25, 0.88, 1.0)
		dark_col = Color(0.04, 0.01, 0.08, 1.0)

	Global.is_domain_active = true
	Global.active_domain_name = display_name
	Global.active_domain_duration = domain_duration
	Global.active_domain_time_left = domain_duration
	Global.domains_cast += 1

	domain_started.emit(domain_id, display_name, primary_col)

	_setup_shader_overlay(primary_col, dark_col)
	_play_domain_cast_sfx(domain_id)
	_show_domain_banner(display_name, subtitle, primary_col)

	if fighter.has_method("shake_camera"):
		fighter.shake_camera(35.0)

	if domain_id == "mutual_love":
		_spawn_domain_blades()

	# Dramatic time slow & expanding barrier ring
	Engine.time_scale = 0.08
	var expand_tw = create_tween()
	expand_tw.set_ignore_time_scale(true)
	expand_tw.tween_method(
		func(v):
			if is_instance_valid(shader_mat):
				shader_mat.set_shader_parameter("expand_progress", v),
		0.0,
		1.55,
		0.55
	).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	await get_tree().create_timer(0.32, true, false, true).timeout
	if is_inside_tree():
		Engine.time_scale = 1.0

	return true

func _process(delta: float) -> void:
	if not is_active:
		return

	if not is_instance_valid(owner_fighter) or ("current_hp" in owner_fighter and owner_fighter.current_hp <= 0):
		end_domain()
		return

	domain_timer -= delta
	Global.active_domain_time_left = maxf(domain_timer, 0.0)

	if pulse_value > 0.0:
		pulse_value = maxf(pulse_value - delta * 3.5, 0.0)
		if is_instance_valid(shader_mat):
			shader_mat.set_shader_parameter("pulse", pulse_value)

	if domain_timer <= 0.0:
		end_domain()
		return

	# Sure-hit strikes
	sure_hit_timer -= delta
	if sure_hit_timer <= 0.0:
		if current_domain_id == "shrine":
			sure_hit_timer = 0.45
			_trigger_shrine_slashes()
		else:
			sure_hit_timer = 0.55
			_trigger_mutual_love_pillars()

	# Passive RCT regeneration inside Authentic Mutual Love
	if current_domain_id == "mutual_love":
		heal_timer -= delta
		if heal_timer <= 0.0:
			heal_timer = 3.5
			if "current_hp" in owner_fighter and "max_hp" in owner_fighter:
				if owner_fighter.current_hp < owner_fighter.max_hp:
					owner_fighter.current_hp = mini(owner_fighter.current_hp + 1, owner_fighter.max_hp)
					_play_one_shot(SFX_POWERUP, 1.25, -10.0)

	# Gently orbit spectral blades around the player in Mutual Love
	if current_domain_id == "mutual_love" and not world_vfx_nodes.is_empty():
		var t = Time.get_ticks_msec() * 0.001
		for i in range(world_vfx_nodes.size()):
			var blade = world_vfx_nodes[i]
			if is_instance_valid(blade):
				var angle = (float(i) / float(world_vfx_nodes.size())) * TAU + t * 0.65
				var radius = 140.0 + sin(t * 2.5 + float(i)) * 18.0
				var target_pos = owner_fighter.global_position + Vector2(cos(angle), sin(angle)) * radius
				blade.global_position = blade.global_position.lerp(target_pos, minf(delta * 5.0, 1.0))
				blade.rotation = angle + PI * 0.5 + sin(t * 4.0 + float(i)) * 0.15

func end_domain() -> void:
	if not is_active:
		return
	is_active = false
	var finished_id = current_domain_id
	current_domain_id = ""

	Global.is_domain_active = false
	Global.active_domain_name = ""
	Global.active_domain_time_left = 0.0

	for node in world_vfx_nodes:
		if is_instance_valid(node):
			var fade = node.create_tween()
			fade.tween_property(node, "modulate:a", 0.0, 0.35)
			fade.finished.connect(node.queue_free)
	world_vfx_nodes.clear()

	if is_instance_valid(shader_mat) and is_instance_valid(shader_layer):
		var layer_ref = shader_layer
		var mat_ref = shader_mat
		var out_tw = create_tween()
		out_tw.tween_method(
			func(v):
				if is_instance_valid(mat_ref):
					mat_ref.set_shader_parameter("domain_intensity", v),
			1.0,
			0.0,
			0.45
		)
		out_tw.finished.connect(func():
			if is_instance_valid(layer_ref):
				layer_ref.queue_free()
		)
	elif is_instance_valid(shader_layer):
		shader_layer.queue_free()

	shader_layer = null
	shader_rect = null
	shader_mat = null

	domain_ended.emit(finished_id)

func _setup_shader_overlay(primary_col: Color, dark_col: Color) -> void:
	if is_instance_valid(shader_layer):
		shader_layer.queue_free()

	shader_layer = CanvasLayer.new()
	shader_layer.layer = 8

	shader_rect = ColorRect.new()
	shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	shader_mat = ShaderMaterial.new()
	shader_mat.shader = DOMAIN_SHADER
	shader_mat.set_shader_parameter("expand_progress", 0.0)
	shader_mat.set_shader_parameter("domain_intensity", 1.0)
	shader_mat.set_shader_parameter("pulse", 1.0)
	shader_mat.set_shader_parameter("primary_color", primary_col)
	shader_mat.set_shader_parameter("dark_color", dark_col)

	shader_rect.material = shader_mat
	shader_layer.add_child(shader_rect)
	get_tree().current_scene.add_child(shader_layer)

func _show_domain_banner(title_text: String, subtitle_text: String, accent: Color) -> void:
	if is_instance_valid(banner_layer):
		banner_layer.queue_free()

	banner_layer = CanvasLayer.new()
	banner_layer.layer = 50

	var root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_layer.add_child(root)

	# Dark manga cut-in band across center screen
	var band = ColorRect.new()
	band.color = Color(0.03, 0.02, 0.05, 0.92)
	band.anchor_left = 0.0
	band.anchor_right = 1.0
	band.anchor_top = 0.36
	band.anchor_bottom = 0.64
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(band)

	var top_border = ColorRect.new()
	top_border.color = accent
	top_border.anchor_left = 0.0
	top_border.anchor_right = 1.0
	top_border.anchor_top = 0.0
	top_border.anchor_bottom = 0.0
	top_border.offset_bottom = 6.0
	band.add_child(top_border)

	var bot_border = ColorRect.new()
	bot_border.color = accent
	bot_border.anchor_left = 0.0
	bot_border.anchor_right = 1.0
	bot_border.anchor_top = 1.0
	bot_border.anchor_bottom = 1.0
	bot_border.offset_top = -6.0
	band.add_child(bot_border)

	var vbox = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 8)
	band.add_child(vbox)

	var pre_lbl = Label.new()
	pre_lbl.text = "DOMAIN EXPANSION"
	pre_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pre_lbl.add_theme_font_override("font", PIXELLARI_FONT)
	pre_lbl.add_theme_font_size_override("font_size", 34)
	pre_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
	vbox.add_child(pre_lbl)

	var main_lbl = Label.new()
	main_lbl.text = title_text
	main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_lbl.add_theme_font_override("font", PIXELED_FONT)
	main_lbl.add_theme_font_size_override("font_size", 46)
	main_lbl.add_theme_color_override("font_color", accent.lightened(0.25))
	vbox.add_child(main_lbl)

	var sub_lbl = Label.new()
	sub_lbl.text = subtitle_text
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_override("font", PIXELLARI_FONT)
	sub_lbl.add_theme_font_size_override("font_size", 24)
	sub_lbl.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9, 0.9))
	vbox.add_child(sub_lbl)

	get_tree().current_scene.add_child(banner_layer)

	band.modulate.a = 0.0
	var tw = create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(band, "modulate:a", 1.0, 0.12)
	tw.tween_interval(1.35)
	tw.tween_property(band, "modulate:a", 0.0, 0.35)
	var b_ref = banner_layer
	tw.finished.connect(func():
		if is_instance_valid(b_ref):
			b_ref.queue_free()
	)

func _trigger_shrine_slashes() -> void:
	var enemies = _get_living_enemies()
	if enemies.is_empty():
		return

	enemies.shuffle()
	var max_targets = mini(enemies.size(), 6)
	pulse_value = 0.75

	_play_one_shot(SFX_SLASH_1 if randf() > 0.35 else SFX_SLASH_2, randf_range(1.35, 1.75), -8.0)

	for i in range(max_targets):
		var enemy = enemies[i]
		if not is_instance_valid(enemy):
			continue
		var dmg = 16
		_spawn_slash_vfx(enemy.global_position, Color(1.0, 0.16, 0.22, 1.0))
		enemy.take_damage(dmg, owner_fighter.global_position, 110.0)
		if enemy.has_method("apply_slow"):
			enemy.apply_slow()
		_spawn_popup(enemy.global_position, dmg, true)
		var combo_val = owner_fighter.score_combo if "score_combo" in owner_fighter else 1
		Global.add_score(40, maxi(combo_val, 1))

	if is_instance_valid(owner_fighter) and owner_fighter.has_method("shake_camera"):
		owner_fighter.shake_camera(5.0)

func _trigger_mutual_love_pillars() -> void:
	var enemies = _get_living_enemies()
	if enemies.is_empty():
		return

	enemies.shuffle()
	var max_targets = mini(enemies.size(), 5)
	pulse_value = 0.85

	_play_one_shot(SFX_YUTA_1 if randf() > 0.5 else SFX_YUTA_2, randf_range(1.1, 1.4), -10.0)

	for i in range(max_targets):
		var enemy = enemies[i]
		if not is_instance_valid(enemy):
			continue
		var dmg = 22
		_spawn_pillar_vfx(enemy.global_position, Color(0.82, 0.38, 1.0, 1.0))
		enemy.take_damage(dmg, owner_fighter.global_position, 140.0)
		if enemy.has_method("stun"):
			enemy.stun(0.25)
		_spawn_popup(enemy.global_position, dmg, true)
		var combo_val = owner_fighter.score_combo if "score_combo" in owner_fighter else 1
		Global.add_score(50, maxi(combo_val, 1))

	if is_instance_valid(owner_fighter) and owner_fighter.has_method("shake_camera"):
		owner_fighter.shake_camera(7.0)

func _spawn_slash_vfx(pos: Vector2, color: Color) -> void:
	var scene = get_tree().current_scene
	if not scene:
		return

	for s in range(2):
		var line = Line2D.new()
		line.top_level = true
		line.z_index = 40
		line.width = 4.5 if s == 0 else 2.5
		line.default_color = color if s == 0 else Color(1.0, 0.92, 0.92, 1.0)
		var angle = randf_range(0.0, PI)
		var half_len = randf_range(28.0, 44.0)
		var offset = Vector2(cos(angle), sin(angle)) * half_len
		line.add_point(pos - offset)
		line.add_point(pos + offset)
		scene.add_child(line)

		var tw = line.create_tween().set_parallel(true)
		tw.tween_property(line, "width", 0.0, 0.22)
		tw.tween_property(line, "modulate:a", 0.0, 0.22)
		tw.finished.connect(line.queue_free)

	if SMALL_HIT_PARTICLE:
		var spark = SMALL_HIT_PARTICLE.instantiate()
		spark.global_position = pos
		spark.modulate = color
		spark.scale = Vector2(3.5, 3.5)
		spark.z_index = 39
		scene.add_child(spark)

func _spawn_pillar_vfx(pos: Vector2, color: Color) -> void:
	var scene = get_tree().current_scene
	if not scene:
		return

	var beam = Line2D.new()
	beam.top_level = true
	beam.z_index = 40
	beam.width = 24.0
	beam.default_color = Color(color.r, color.g, color.b, 0.85)
	beam.add_point(pos + Vector2(0, -260))
	beam.add_point(pos + Vector2(0, 12))
	scene.add_child(beam)

	var core = Line2D.new()
	core.top_level = true
	core.z_index = 41
	core.width = 8.0
	core.default_color = Color(1.0, 0.95, 1.0, 0.95)
	core.add_point(pos + Vector2(0, -260))
	core.add_point(pos + Vector2(0, 12))
	scene.add_child(core)

	var tw = beam.create_tween().set_parallel(true)
	tw.tween_property(beam, "width", 0.0, 0.28)
	tw.tween_property(beam, "modulate:a", 0.0, 0.28)
	tw.finished.connect(beam.queue_free)

	var tw2 = core.create_tween().set_parallel(true)
	tw2.tween_property(core, "width", 0.0, 0.22)
	tw2.tween_property(core, "modulate:a", 0.0, 0.22)
	tw2.finished.connect(core.queue_free)

	if SKILL_3_EXPLOSION:
		var burst = SKILL_3_EXPLOSION.instantiate()
		burst.global_position = pos
		burst.modulate = color
		burst.scale = Vector2(2.4, 2.4)
		burst.z_index = 39
		scene.add_child(burst)

func _spawn_domain_blades() -> void:
	var scene = get_tree().current_scene
	if not scene or not is_instance_valid(owner_fighter):
		return

	for i in range(8):
		var blade = Sprite2D.new()
		blade.texture = BLADE_TEX
		blade.scale = Vector2(1.5, 1.5)
		blade.modulate = Color(0.85, 0.45, 1.0, 0.72)
		blade.z_index = 5
		var angle = (float(i) / 8.0) * TAU
		blade.global_position = owner_fighter.global_position + Vector2(cos(angle), sin(angle)) * 140.0
		scene.add_child(blade)
		world_vfx_nodes.append(blade)

func _spawn_popup(pos: Vector2, dmg: int, is_special: bool) -> void:
	if DAMAGE_POPUP_SCENE and get_tree().current_scene:
		var popup = DAMAGE_POPUP_SCENE.instantiate()
		popup.global_position = pos + Vector2(randf_range(-10, 10), -14)
		get_tree().current_scene.add_child(popup)
		popup.setup(dmg, 3, is_special)

func _get_living_enemies() -> Array:
	var living: Array = []
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(enemy) and "current_hp" in enemy and enemy.current_hp > 0:
			if not ("is_spawning" in enemy and enemy.is_spawning):
				living.append(enemy)
	return living

func _play_domain_cast_sfx(domain_id: String) -> void:
	_play_one_shot(SFX_KOKUSEN_1, 0.72, 4.0)
	_play_one_shot(SFX_KOKUSEN_2, 0.65, 2.0)
	if domain_id == "shrine":
		_play_one_shot(SFX_EXPLOSION, 0.75, 1.0)
	else:
		_play_one_shot(SFX_YUTA_2, 0.85, 3.0)

func _play_one_shot(stream: AudioStream, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if not stream or not is_inside_tree():
		return
	var p = AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "SFX"
	p.pitch_scale = pitch
	p.volume_db = vol_db
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

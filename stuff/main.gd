extends Node2D

const GLITCH_SHADER = preload("res://stuff/glitch_overlay.gdshader")
const BGM_STREAM = preload("res://addons/ASSETS/music/time_for_adventure.mp3")
const PIXELED_FONT = preload("res://addons/ASSETS/fonts/Pixeled.ttf")
const PIXELLARI_FONT = preload("res://addons/ASSETS/fonts/Pixellari.ttf")

@onready var player = $Player
@onready var spawner = $Spawner
@onready var gameplay_hud = $hud
@onready var main_menu_layer = $MainMenuLayer

@onready var bg_void = %BackgroundVoid
@onready var logo_sprite = $MainMenuLayer/LogoSprite
@onready var start_label = $MainMenuLayer/StartLabel
@onready var char_sprite = $MainMenuLayer/CharacterRow/SpriteSpacer/AnimatedSprite2D
@onready var char_name_label = $MainMenuLayer/CharNameLabel
@onready var left_btn = $MainMenuLayer/CharacterRow/LeftArrow
@onready var right_btn = $MainMenuLayer/CharacterRow/RightArrow

@onready var menu_camera = %MenuCamera

var roster = [
	"VESSEL",
	"THE EXECUTIONER",
	"STRAW DOLL",
	"THE KING OF CURSES",
	"10 SHADOWS",
	"THE CANNON",
	"THE HONORED ONE",
	"SEANCE",
	"HEAD OF THE HEI",
]

var time_in_menu: float = 0.0
var time_until_next_glitch = randf_range(8.0, 20.0)
var glitch_accumulator: float = 0.0
var current_idx = 0
var is_starting = false
var is_game_over = false
var logo_timer = 0.0
var is_logo_resting = false

var domain_manager: DomainExpansionManager = null
var bgm_player: AudioStreamPlayer = null
var game_over_layer: CanvasLayer = null

func _ready():
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.set_custom_mouse_cursor(null)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	var was_quick_restart = Global.quick_restart
	Global.quick_restart = false
	Global.reset_run()

	# Restore previously selected character index
	var saved_idx = roster.find(Global.selected_character)
	if saved_idx != -1:
		current_idx = saved_idx

	# Setup Domain Expansion Manager
	domain_manager = DomainExpansionManager.new()
	domain_manager.name = "DomainExpansionManager"
	add_child(domain_manager)
	domain_manager.domain_started.connect(_on_domain_started)
	domain_manager.domain_ended.connect(_on_domain_ended)

	# Setup background music player
	bgm_player = AudioStreamPlayer.new()
	bgm_player.name = "BGMPlayer"
	bgm_player.stream = BGM_STREAM
	bgm_player.volume_db = -16.0
	if bgm_player.stream is AudioStreamMP3:
		bgm_player.stream.loop = true
	add_child(bgm_player)

	get_tree().call_group("hud", "update_score_display")

	if is_instance_valid(menu_camera):
		menu_camera.make_current()

	if is_instance_valid(bg_void):
		bg_void.material = null
		bg_void.color = Color(0.06, 0.08, 0.12, 0.85)

	if is_instance_valid(player):
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.hide()
	if is_instance_valid(spawner):
		spawner.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(gameplay_hud):
		gameplay_hud.hide()

	if is_instance_valid(left_btn):
		left_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		left_btn.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				cycle_character(-1)
		)

	if is_instance_valid(right_btn):
		right_btn.mouse_filter = Control.MOUSE_FILTER_STOP
		right_btn.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				cycle_character(1)
		)

	update_character_display()

	if is_instance_valid(logo_sprite):
		if logo_sprite.sprite_frames != null and logo_sprite.sprite_frames.has_animation("default"):
			logo_sprite.sprite_frames.set_animation_loop("default", false)
		logo_sprite.play("default")
		if not logo_sprite.animation_finished.is_connected(_on_logo_finished):
			logo_sprite.animation_finished.connect(_on_logo_finished)
		var start_y: float = logo_sprite.position.y
		var float_tween = create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		float_tween.tween_property(logo_sprite, "position:y", start_y - 12.0, 2.0)
		float_tween.tween_property(logo_sprite, "position:y", start_y, 2.0)

	play_opening_bars()

	if was_quick_restart:
		call_deferred("_on_play_pressed")

func _process(delta):
	if main_menu_layer.visible and is_logo_resting:
		logo_timer += delta
		if logo_timer >= 10.0:
			logo_timer = 0.0
			is_logo_resting = false
			logo_sprite.play("default")

	if main_menu_layer.visible and not is_starting:
		time_in_menu += delta
		if time_in_menu >= 3.0:
			glitch_accumulator += delta
			if glitch_accumulator >= time_until_next_glitch:
				trigger_aesthetic_glitch()
				glitch_accumulator = 0.0
				time_until_next_glitch = randf_range(2.0, 7.0)

func _input(event):
	# Mute/Unmute music toggle (M)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		Global.music_muted = not Global.music_muted
		Global.save_high_score()
		if is_instance_valid(bgm_player):
			if Global.music_muted:
				bgm_player.stop()
			elif not main_menu_layer.visible and not is_game_over:
				bgm_player.play()
		return

	# Game Over controls
	if is_game_over:
		if event.is_action_pressed("ui_accept"):
			Global.quick_restart = true
			get_tree().call_deferred("reload_current_scene")
		elif event.is_action_pressed("ui_cancel"):
			Global.quick_restart = false
			get_tree().call_deferred("reload_current_scene")
		return

	if not main_menu_layer.visible or is_starting:
		return

	if event.is_action_pressed("ui_left"):
		cycle_character(-1)
	elif event.is_action_pressed("ui_right"):
		cycle_character(1)
	elif event.is_action_pressed("ui_accept"):
		_on_play_pressed()
	elif event.is_action_pressed("ui_cancel"):
		get_tree().quit()

func cycle_character(direction: int):
	current_idx += direction
	if current_idx < 0:
		current_idx = roster.size() - 1
	elif current_idx >= roster.size():
		current_idx = 0

	var tap = AudioStreamPlayer.new()
	tap.stream = load("res://addons/ASSETS/sounds/tap.wav")
	if tap.stream:
		add_child(tap)
		tap.play()
		tap.finished.connect(tap.queue_free)

	update_character_display()

	if is_instance_valid(char_sprite):
		var tw = create_tween()
		char_sprite.modulate = Color(10, 10, 10, 1)
		tw.tween_property(char_sprite, "modulate", Color(1, 1, 1, 1), 0.15)

func update_character_display():
	char_name_label.text = roster[current_idx]

	if is_instance_valid(char_sprite):
		char_sprite.scale = Vector2(7, 7)
		if not char_sprite.animation_finished.is_connected(_on_char_sprite_finished):
			char_sprite.animation_finished.connect(_on_char_sprite_finished)

		if roster[current_idx] == "VESSEL":
			char_sprite.play("default")
		elif roster[current_idx] == "THE EXECUTIONER":
			char_sprite.play("executionerH")
		else:
			char_sprite.stop()

		if roster[current_idx] not in ["VESSEL", "THE EXECUTIONER"]:
			char_sprite.self_modulate = Color("#090a14")
		else:
			char_sprite.self_modulate = Color(1, 1, 1, 1)

func _on_char_sprite_finished():
	if char_sprite.animation == "executionerH" and roster[current_idx] == "THE EXECUTIONER":
		char_sprite.play("executioner")

func _on_logo_finished():
	logo_sprite.stop()
	logo_sprite.frame = 0
	is_logo_resting = true

func _on_play_pressed():
	if is_starting:
		return

	# Prevent playing locked characters
	if roster[current_idx] not in ["VESSEL", "THE EXECUTIONER"]:
		var err = AudioStreamPlayer.new()
		err.stream = load("res://addons/ASSETS/sounds/Block.wav")
		if err.stream:
			err.pitch_scale = 0.9
			add_child(err)
			err.play()
			err.finished.connect(err.queue_free)

		var shake = create_tween()
		var start_x = char_name_label.position.x
		for i in range(3):
			shake.tween_property(char_name_label, "position:x", start_x - 8, 0.04)
			shake.tween_property(char_name_label, "position:x", start_x + 8, 0.04)
		shake.tween_property(char_name_label, "position:x", start_x, 0.04)
		return

	is_starting = true
	Global.selected_character = roster[current_idx]
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN

	# Swap character cleanly
	var chosen_scene: PackedScene
	if roster[current_idx] == "VESSEL":
		chosen_scene = load("res://stuff/player.tscn")
	elif roster[current_idx] == "THE EXECUTIONER":
		chosen_scene = load("res://stuff/player_executioner.tscn")

	if chosen_scene:
		var old_player = player
		var spawn_pos = old_player.global_position if is_instance_valid(old_player) else Vector2.ZERO
		var spawn_scale = old_player.scale if is_instance_valid(old_player) else Vector2.ONE
		if is_instance_valid(old_player):
			old_player.name = "OldPlayer"
			old_player.remove_from_group("player")
			old_player.queue_free()

		var new_player = chosen_scene.instantiate()
		new_player.global_position = spawn_pos
		new_player.scale = spawn_scale
		new_player.hide()
		new_player.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(new_player)

		player = new_player
		player.name = "Player"
		gameplay_hud.player = player

		if not player.player_died.is_connected(_on_player_died):
			player.player_died.connect(_on_player_died)

	var sfx_player = AudioStreamPlayer.new()
	sfx_player.stream = load("res://addons/ASSETS/sounds/GameBegin.wav")
	if sfx_player.stream:
		sfx_player.pitch_scale = 0.8
		add_child(sfx_player)
		sfx_player.play()

	if is_instance_valid(start_label):
		var blink_tw = create_tween().set_loops(4)
		blink_tw.tween_property(start_label, "modulate:a", 0.0, 0.05)
		blink_tw.tween_property(start_label, "modulate:a", 1.0, 0.05)

	await get_tree().create_timer(0.2).timeout

	var transition_layer = CanvasLayer.new()
	transition_layer.layer = main_menu_layer.layer
	add_child(transition_layer)

	var screen_size = get_viewport_rect().size
	var num_bars = 5
	var bar_width = screen_size.x / float(num_bars)
	var bars = []
	for i in range(num_bars):
		var bar = ColorRect.new()
		bar.color = Color("#090a14")
		bar.size = Vector2(ceil(bar_width) + 2, screen_size.y)
		bar.position = Vector2(-bar.size.x, 0)
		transition_layer.add_child(bar)
		bars.append(bar)

	var wipe_in = create_tween().set_parallel(true)
	var delay = 0.0
	for i in range(num_bars):
		var target_x = i * bar_width
		wipe_in.tween_property(bars[i], "position:x", target_x, 0.2).set_delay(delay).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		delay += 0.04

	await wipe_in.finished
	main_menu_layer.hide()

	if is_instance_valid(player):
		for child in player.get_children():
			if child is Camera2D:
				child.make_current()
				break
		player.process_mode = Node.PROCESS_MODE_INHERIT
		player.show()

	if is_instance_valid(spawner):
		spawner.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(gameplay_hud):
		gameplay_hud.show()

	if is_instance_valid(bgm_player) and not Global.music_muted:
		bgm_player.pitch_scale = 1.0
		bgm_player.play()

	var wipe_out = create_tween().set_parallel(true)
	delay = 0.0
	for i in range(num_bars):
		var target_x = screen_size.x + 10
		wipe_out.tween_property(bars[i], "position:x", target_x, 0.2).set_delay(delay).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		delay += 0.04

	await wipe_out.finished

	transition_layer.queue_free()
	if is_instance_valid(sfx_player):
		sfx_player.queue_free()

	if is_instance_valid(spawner) and spawner.has_method("start_game"):
		spawner.start_game()

func _on_domain_started(_domain_id: String, _display_name: String, _accent: Color) -> void:
	if is_instance_valid(bgm_player) and bgm_player.playing:
		var tw = create_tween()
		tw.tween_property(bgm_player, "pitch_scale", 0.86, 0.4)
		tw.parallel().tween_property(bgm_player, "volume_db", -20.0, 0.4)

func _on_domain_ended(_domain_id: String) -> void:
	if is_instance_valid(bgm_player) and bgm_player.playing:
		var tw = create_tween()
		tw.tween_property(bgm_player, "pitch_scale", 1.0, 0.5)
		tw.parallel().tween_property(bgm_player, "volume_db", -16.0, 0.5)

func _on_player_died():
	if is_game_over:
		return
	is_game_over = true
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if is_instance_valid(spawner):
		spawner.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(gameplay_hud):
		gameplay_hud.hide()
	if is_instance_valid(bgm_player) and bgm_player.playing:
		bgm_player.stop()

	var is_new_record = Global.total_score > 0 and Global.total_score >= Global.high_score
	Global.save_high_score()
	_show_game_over_screen(is_new_record)

func _show_game_over_screen(is_new_record: bool) -> void:
	if is_instance_valid(game_over_layer):
		game_over_layer.queue_free()

	game_over_layer = CanvasLayer.new()
	game_over_layer.layer = 110

	var bg = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.03, 0.03, 0.06, 0.92)
	game_over_layer.add_child(bg)

	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_over_layer.add_child(center)

	var card = PanelContainer.new()
	card.custom_minimum_size = Vector2(720, 480)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.11, 0.96)
	style.set_border_width_all(3)
	style.border_color = Color(0.88, 0.22, 0.28, 0.95)
	style.content_margin_left = 42
	style.content_margin_right = 42
	style.content_margin_top = 36
	style.content_margin_bottom = 36
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)

	var vb = VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 16)
	card.add_child(vb)

	var title = Label.new()
	title.text = "DEFEATED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", PIXELED_FONT)
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(0.95, 0.25, 0.32))
	vb.add_child(title)

	if is_new_record:
		var rec = Label.new()
		rec.text = "NEW HIGH SCORE!"
		rec.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rec.add_theme_font_override("font", PIXELED_FONT)
		rec.add_theme_font_size_override("font_size", 22)
		rec.add_theme_color_override("font_color", Color(1.0, 0.88, 0.3))
		vb.add_child(rec)

	var stats_lines = [
		"CHARACTER:  " + Global.selected_character,
		"SCORE:  " + str(Global.total_score) + "   (BEST: " + str(Global.high_score) + ")",
		"WAVE REACHED:  " + str(Global.current_wave),
		"CURSES EXORCISED:  " + str(Global.kills),
		"BLACK FLASHES:  " + str(Global.black_flashes) + "   |   DOMAINS:  " + str(Global.domains_cast),
	]
	for line in stats_lines:
		var lbl = Label.new()
		lbl.text = line
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", PIXELLARI_FONT)
		lbl.add_theme_font_size_override("font_size", 28)
		lbl.add_theme_color_override("font_color", Color(0.9, 0.92, 0.96))
		vb.add_child(lbl)

	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	vb.add_child(spacer)

	var actions = Label.new()
	actions.text = "[ENTER] PLAY AGAIN      |      [ESC] MAIN MENU"
	actions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	actions.add_theme_font_override("font", PIXELLARI_FONT)
	actions.add_theme_font_size_override("font_size", 26)
	actions.add_theme_color_override("font_color", Color(0.55, 0.95, 0.7))
	vb.add_child(actions)

	add_child(game_over_layer)

	card.modulate.a = 0.0
	var tw = create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.35)

func play_opening_bars():
	var master_shader = get_tree().get_first_node_in_group("master_shader")

	if master_shader and master_shader.material:
		var mat = master_shader.material

		mat.set_shader_parameter("bw_blend", 0.0)
		mat.set_shader_parameter("blur_amount", 0.0)
		mat.set_shader_parameter("pixel_size", 1.0)
		mat.set_shader_parameter("bar_progress", 0.5)

		var tw = create_tween()
		tw.tween_method(
			func(v): mat.set_shader_parameter("bar_progress", v),
			0.5,
			0.0,
			0.4
		).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

func trigger_aesthetic_glitch():
	var rect = ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var mat = ShaderMaterial.new()
	mat.shader = GLITCH_SHADER
	rect.material = mat

	main_menu_layer.add_child(rect)

	await get_tree().create_timer(0.12, true, false, true).timeout
	if is_instance_valid(rect):
		rect.queue_free()

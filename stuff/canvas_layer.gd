extends CanvasLayer

const HEART_FULL = preload("res://stuff/heart_full.tres")
const HEART_HALF = preload("res://stuff/heart_half.tres")
const HEART_EMPTY = preload("res://stuff/heart_empty.tres")
const PIXELED_FONT = preload("res://addons/ASSETS/fonts/Pixeled.ttf")
const PIXELLARI_FONT = preload("res://addons/ASSETS/fonts/Pixellari.ttf")

var player: CharacterBody2D:
	set(value):
		player = value
		_update_hud_identity()
		_rebuild_skill_slots()

@onready var ult_bar = $UltBar
@onready var ult_label = %Label
@onready var score_label = $MarginContainer2/ScoreLabel

@onready var hearts = [
	$MarginContainer/HBoxContainer/Heart1,
	$MarginContainer/HBoxContainer/Heart2,
	$MarginContainer/HBoxContainer/Heart3
]

# Dynamic HUD elements
var wave_label: Label = null
var best_label: Label = null
var combo_box: VBoxContainer = null
var combo_count_label: Label = null
var combo_grade_label: Label = null
var boss_bar_container: VBoxContainer = null
var boss_name_label: Label = null
var boss_hp_bar: ProgressBar = null
var domain_timer_label: Label = null
var skill_bar_container: HBoxContainer = null
var skill_slot_nodes: Array = []
var wave_banner_panel: PanelContainer = null
var wave_banner_title: Label = null
var wave_banner_sub: Label = null
var _wave_banner_tween: Tween = null
var _accent_color: Color = Color(0.85, 0.22, 0.25, 1.0)

func _ready() -> void:
	add_to_group("hud")
	_build_extended_hud()
	update_score_display()
	update_wave_display()

func _build_extended_hud() -> void:
	# 1. Wave & Best Score info under top-left score
	var top_left_info = VBoxContainer.new()
	top_left_info.position = Vector2(100, 118)
	top_left_info.add_theme_constant_override("separation", 4)
	add_child(top_left_info)

	best_label = _make_label("BEST: " + str(Global.high_score), PIXELLARI_FONT, 24, Color(0.78, 0.8, 0.88))
	top_left_info.add_child(best_label)

	wave_label = _make_label("WAVE 1", PIXELED_FONT, 22, Color(0.95, 0.85, 0.4))
	top_left_info.add_child(wave_label)

	# 2. Top-center Boss HP Bar & Active Domain Timer
	var top_center = VBoxContainer.new()
	top_center.anchor_left = 0.25
	top_center.anchor_right = 0.75
	top_center.anchor_top = 0.0
	top_center.anchor_bottom = 0.0
	top_center.offset_top = 34
	top_center.offset_bottom = 160
	top_center.add_theme_constant_override("separation", 8)
	add_child(top_center)

	domain_timer_label = _make_label("", PIXELED_FONT, 20, Color(1.0, 0.45, 0.55))
	domain_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	domain_timer_label.visible = false
	top_center.add_child(domain_timer_label)

	boss_bar_container = VBoxContainer.new()
	boss_bar_container.visible = false
	boss_bar_container.add_theme_constant_override("separation", 4)
	top_center.add_child(boss_bar_container)

	boss_name_label = _make_label("SPECIAL GRADE CURSE", PIXELED_FONT, 18, Color(0.95, 0.45, 1.0))
	boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar_container.add_child(boss_name_label)

	boss_hp_bar = ProgressBar.new()
	boss_hp_bar.custom_minimum_size = Vector2(520, 22)
	boss_hp_bar.show_percentage = false
	var boss_bg = StyleBoxFlat.new()
	boss_bg.bg_color = Color(0.06, 0.04, 0.09, 0.85)
	boss_bg.set_border_width_all(2)
	boss_bg.border_color = Color(0.9, 0.35, 1.0, 0.9)
	var boss_fill = StyleBoxFlat.new()
	boss_fill.bg_color = Color(0.72, 0.14, 0.58, 0.95)
	boss_hp_bar.add_theme_stylebox_override("background", boss_bg)
	boss_hp_bar.add_theme_stylebox_override("fill", boss_fill)
	boss_bar_container.add_child(boss_hp_bar)

	# 3. Right-side Combo & JJK Grade display
	combo_box = VBoxContainer.new()
	combo_box.anchor_left = 1.0
	combo_box.anchor_right = 1.0
	combo_box.anchor_top = 0.0
	combo_box.anchor_bottom = 0.0
	combo_box.offset_left = -360
	combo_box.offset_right = -96
	combo_box.offset_top = 150
	combo_box.offset_bottom = 260
	combo_box.visible = false
	add_child(combo_box)

	combo_count_label = _make_label("0 HIT", PIXELED_FONT, 30, Color(1.0, 0.88, 0.32))
	combo_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_box.add_child(combo_count_label)

	combo_grade_label = _make_label("GRADE 4 (1.0x)", PIXELLARI_FONT, 24, Color(0.9, 0.9, 0.96))
	combo_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_box.add_child(combo_grade_label)

	# 4. Bottom-right Skill Hotbar + Controls hint
	var bottom_right = VBoxContainer.new()
	bottom_right.anchor_left = 1.0
	bottom_right.anchor_right = 1.0
	bottom_right.anchor_top = 1.0
	bottom_right.anchor_bottom = 1.0
	bottom_right.offset_left = -820
	bottom_right.offset_right = -64
	bottom_right.offset_top = -142
	bottom_right.offset_bottom = -28
	bottom_right.add_theme_constant_override("separation", 6)
	add_child(bottom_right)

	skill_bar_container = HBoxContainer.new()
	skill_bar_container.alignment = BoxContainer.ALIGNMENT_END
	skill_bar_container.add_theme_constant_override("separation", 8)
	bottom_right.add_child(skill_bar_container)

	var hint_lbl = _make_label("M1: ATTACK   |   F: BLOCK   |   SHIFT: SPRINT   |   M: MUSIC", PIXELLARI_FONT, 18, Color(0.75, 0.78, 0.85, 0.85))
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom_right.add_child(hint_lbl)

	# 5. Center Wave Banner
	wave_banner_panel = PanelContainer.new()
	wave_banner_panel.anchor_left = 0.2
	wave_banner_panel.anchor_right = 0.8
	wave_banner_panel.anchor_top = 0.18
	wave_banner_panel.anchor_bottom = 0.31
	wave_banner_panel.visible = false
	wave_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var banner_style = StyleBoxFlat.new()
	banner_style.bg_color = Color(0.04, 0.04, 0.08, 0.82)
	banner_style.border_width_top = 3
	banner_style.border_width_bottom = 3
	banner_style.border_color = Color(0.95, 0.85, 0.35, 0.9)
	banner_style.content_margin_top = 12
	banner_style.content_margin_bottom = 12
	wave_banner_panel.add_theme_stylebox_override("panel", banner_style)
	add_child(wave_banner_panel)

	var bv = VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	wave_banner_panel.add_child(bv)

	wave_banner_title = _make_label("WAVE 1", PIXELED_FONT, 30, Color(0.95, 0.85, 0.35))
	wave_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(wave_banner_title)

	wave_banner_sub = _make_label("EXORCISE THE CURSES", PIXELLARI_FONT, 22, Color(0.9, 0.9, 0.95))
	wave_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(wave_banner_sub)

func _make_label(text: String, font: Font, size: int, color: Color) -> Label:
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.06, 0.95))
	lbl.add_theme_constant_override("outline_size", 4)
	return lbl

func _rebuild_skill_slots() -> void:
	if not is_instance_valid(skill_bar_container):
		return
	for child in skill_bar_container.get_children():
		child.queue_free()
	skill_slot_nodes.clear()

	if not is_instance_valid(player) or not player.has_method("get_skill_hud_state"):
		return

	var states = player.get_skill_hud_state()
	for entry in states:
		var panel = PanelContainer.new()
		panel.custom_minimum_size = Vector2(96, 74)
		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.06, 0.1, 0.84)
		style.set_border_width_all(2)
		style.border_color = Color(0.35, 0.38, 0.48, 0.9)
		style.corner_radius_top_left = 4
		style.corner_radius_top_right = 4
		style.corner_radius_bottom_left = 4
		style.corner_radius_bottom_right = 4
		panel.add_theme_stylebox_override("panel", style)

		var vb = VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 2)
		panel.add_child(vb)

		var key_lbl = _make_label("[" + str(entry["key"]) + "]", PIXELED_FONT, 15, Color(0.95, 0.95, 1.0))
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(key_lbl)

		var name_lbl = _make_label(str(entry["name"]), PIXELLARI_FONT, 17, Color(0.85, 0.88, 0.95))
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(name_lbl)

		var cd_lbl = _make_label("READY", PIXELLARI_FONT, 15, Color(0.55, 0.95, 0.65))
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(cd_lbl)

		skill_bar_container.add_child(panel)
		skill_slot_nodes.append({
			"panel": panel,
			"style": style,
			"key_lbl": key_lbl,
			"name_lbl": name_lbl,
			"cd_lbl": cd_lbl,
		})

func _process(_delta: float) -> void:
	if is_instance_valid(player):
		if "current_ult_charge" in player and "max_ult_charge" in player:
			ult_bar.max_value = player.max_ult_charge
			ult_bar.value = player.current_ult_charge

		if "current_hp" in player:
			var hp = player.current_hp
			for i in range(hearts.size()):
				hearts[i].modulate = Color(1, 1, 1, 1)
				if hp >= (i + 1) * 2:
					hearts[i].texture = HEART_FULL
				elif hp == (i * 2) + 1:
					hearts[i].texture = HEART_HALF
				else:
					hearts[i].texture = HEART_EMPTY

		# Update Combo & Grade
		if "score_combo" in player and is_instance_valid(combo_box):
			var c = player.score_combo
			if c >= 2:
				combo_box.visible = true
				combo_count_label.text = str(c) + " HIT!"
				var grade = Global.get_grade_name(c)
				var mult = Global.get_grade_multiplier(c)
				combo_grade_label.text = grade + " (" + str(mult) + "x)"
				if grade == "SPECIAL GRADE":
					combo_count_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.85))
				elif grade == "GRADE 1":
					combo_count_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
				else:
					combo_count_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.32))
			else:
				combo_box.visible = false

		# Update Skill Cooldown Slots
		if player.has_method("get_skill_hud_state") and not skill_slot_nodes.is_empty():
			var states = player.get_skill_hud_state()
			var count = mini(states.size(), skill_slot_nodes.size())
			for i in range(count):
				var s = states[i]
				var ui = skill_slot_nodes[i]
				var style: StyleBoxFlat = ui["style"]
				var cd_lbl: Label = ui["cd_lbl"]
				var is_active = bool(s.get("active", false))
				var is_domain = bool(s.get("domain", false))
				var is_ult = bool(s.get("ult", false))
				var is_ready_flag = bool(s.get("ready", false))
				var cd = float(s.get("cd", 0.0))

				if is_active:
					style.border_color = _accent_color.lightened(0.2)
					style.bg_color = Color(_accent_color.r * 0.35, _accent_color.g * 0.25, _accent_color.b * 0.35, 0.92)
					cd_lbl.text = "ACTIVE"
					cd_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.55))
				elif is_domain or is_ult:
					if is_ready_flag:
						var pulse = 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.01)
						style.border_color = _accent_color.lightened(0.25 * pulse)
						style.bg_color = Color(_accent_color.r * 0.3, _accent_color.g * 0.15, _accent_color.b * 0.3, 0.9)
						cd_lbl.text = "READY!"
						cd_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
					else:
						style.border_color = Color(0.25, 0.27, 0.35, 0.7)
						style.bg_color = Color(0.04, 0.05, 0.08, 0.75)
						cd_lbl.text = "CHARGE"
						cd_lbl.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65))
				elif cd > 0.05:
					style.border_color = Color(0.28, 0.3, 0.38, 0.75)
					style.bg_color = Color(0.03, 0.03, 0.05, 0.85)
					cd_lbl.text = "%.1fs" % cd
					cd_lbl.add_theme_color_override("font_color", Color(0.95, 0.45, 0.45))
				else:
					style.border_color = Color(0.45, 0.52, 0.65, 0.95)
					style.bg_color = Color(0.06, 0.08, 0.13, 0.88)
					cd_lbl.text = "READY"
					cd_lbl.add_theme_color_override("font_color", Color(0.55, 0.95, 0.65))

	# Active Domain Timer Banner
	if is_instance_valid(domain_timer_label):
		if Global.is_domain_active:
			domain_timer_label.visible = true
			domain_timer_label.text = "DOMAIN: " + Global.active_domain_name + "  [%.1fs]" % Global.active_domain_time_left
			domain_timer_label.add_theme_color_override("font_color", _accent_color.lightened(0.25))
		else:
			domain_timer_label.visible = false

	# Boss Health Bar
	if is_instance_valid(boss_bar_container):
		var boss = get_tree().get_first_node_in_group("boss")
		if is_instance_valid(boss) and "current_hp" in boss and boss.current_hp > 0:
			boss_bar_container.visible = true
			boss_name_label.text = boss.boss_title if "boss_title" in boss else "SPECIAL GRADE CURSE"
			boss_hp_bar.max_value = boss.max_hp
			boss_hp_bar.value = boss.current_hp
		else:
			boss_bar_container.visible = false

func update_score_display() -> void:
	if is_instance_valid(score_label):
		score_label.text = "SCORE: " + str(Global.total_score)
	if is_instance_valid(best_label):
		best_label.text = "BEST: " + str(Global.high_score)

func update_wave_display() -> void:
	if is_instance_valid(wave_label):
		wave_label.text = "WAVE " + str(Global.current_wave) + "  |  " + str(Global.enemies_remaining_in_wave) + " LEFT"

func show_wave_banner(title_text: String, sub_text: String, accent: Color = Color(0.95, 0.85, 0.35)) -> void:
	if not is_instance_valid(wave_banner_panel):
		return
	if _wave_banner_tween and _wave_banner_tween.is_valid():
		_wave_banner_tween.kill()

	wave_banner_title.text = title_text
	wave_banner_title.add_theme_color_override("font_color", accent)
	wave_banner_sub.text = sub_text
	var style = wave_banner_panel.get_theme_stylebox("panel")
	if style is StyleBoxFlat:
		style.border_color = accent

	wave_banner_panel.visible = true
	wave_banner_panel.modulate.a = 0.0
	_wave_banner_tween = create_tween()
	_wave_banner_tween.tween_property(wave_banner_panel, "modulate:a", 1.0, 0.25)
	_wave_banner_tween.tween_interval(2.0)
	_wave_banner_tween.tween_property(wave_banner_panel, "modulate:a", 0.0, 0.4)
	_wave_banner_tween.finished.connect(func():
		if is_instance_valid(wave_banner_panel):
			wave_banner_panel.visible = false
	)

func _update_hud_identity() -> void:
	if not is_instance_valid(player):
		return

	var fill_style = ult_bar.get_theme_stylebox("fill").duplicate()

	if player.has_method("enter_awakening"):
		ult_label.text = "   COME, RIKA"
		fill_style.bg_color = Color("#a23e8c")
		_accent_color = Color("#c852b0")
	else:
		ult_label.text = "   THE ZONE"
		fill_style.bg_color = Color(0.647, 0.190, 0.190, 0.813)
		_accent_color = Color(0.92, 0.24, 0.28, 1.0)

	ult_bar.add_theme_stylebox_override("fill", fill_style)

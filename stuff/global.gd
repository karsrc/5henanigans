extends Node

const SAVE_PATH = "user://shenanigans_save.cfg"

var selected_character: String = "VESSEL"
var total_score: int = 0
var high_score: int = 0
var current_wave: int = 1
var enemies_remaining_in_wave: int = 0
var kills: int = 0
var black_flashes: int = 0
var domains_cast: int = 0
var music_muted: bool = false
var quick_restart: bool = false
var is_domain_active: bool = false
var active_domain_name: String = ""
var active_domain_time_left: float = 0.0
var active_domain_duration: float = 12.0

func _ready() -> void:
	load_high_score()

func reset_run() -> void:
	total_score = 0
	current_wave = 1
	enemies_remaining_in_wave = 0
	kills = 0
	black_flashes = 0
	domains_cast = 0
	is_domain_active = false
	active_domain_name = ""
	active_domain_time_left = 0.0
	Engine.time_scale = 1.0

func add_score(base_points: int, combo_count: int = 1) -> int:
	var grade_mult: float = get_grade_multiplier(combo_count)
	var earned: int = int(round(base_points * grade_mult))
	total_score += earned
	if total_score > high_score:
		high_score = total_score
	get_tree().call_group("hud", "update_score_display")
	return earned

func get_grade_name(combo_count: int) -> String:
	if combo_count >= 25:
		return "SPECIAL GRADE"
	elif combo_count >= 16:
		return "GRADE 1"
	elif combo_count >= 9:
		return "GRADE 2"
	elif combo_count >= 4:
		return "GRADE 3"
	return "GRADE 4"

func get_grade_multiplier(combo_count: int) -> float:
	if combo_count >= 25:
		return 2.5
	elif combo_count >= 16:
		return 2.0
	elif combo_count >= 9:
		return 1.5
	elif combo_count >= 4:
		return 1.25
	return 1.0

func save_high_score() -> void:
	var cfg = ConfigFile.new()
	cfg.set_value("stats", "high_score", high_score)
	cfg.set_value("audio", "music_muted", music_muted)
	cfg.save(SAVE_PATH)

func load_high_score() -> void:
	var cfg = ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		high_score = int(cfg.get_value("stats", "high_score", 0))
		music_muted = bool(cfg.get_value("audio", "music_muted", false))

extends Node2D

var slime_scene = preload("res://stuff/curse.tscn")
var dragon_scene = preload("res://stuff/dragon.tscn")

var min_spawn_distance: float = 170.0
var max_spawn_distance: float = 440.0

var current_wave: int = 0
var enemies_to_spawn: int = 0
var enemies_alive: int = 0
var max_concurrent_enemies: int = 8
var dragon_chance: float = 0.15
var spawn_boss_this_wave: bool = false
var wave_in_progress: bool = false
var game_started: bool = false

func _ready():
	$Timer.stop()

func start_game() -> void:
	game_started = true
	current_wave = 0
	enemies_alive = 0
	enemies_to_spawn = 0
	wave_in_progress = false
	$Timer.stop()
	await get_tree().create_timer(1.4, false, false, true).timeout
	if is_inside_tree() and game_started:
		_start_next_wave()

func _start_next_wave() -> void:
	current_wave += 1
	Global.current_wave = current_wave
	wave_in_progress = true

	var is_boss_wave = (current_wave % 3 == 0)
	spawn_boss_this_wave = is_boss_wave
	enemies_to_spawn = 5 + current_wave * 3
	if is_boss_wave:
		enemies_to_spawn += 1

	dragon_chance = minf(0.12 + (current_wave - 1) * 0.08, 0.55)
	max_concurrent_enemies = mini(6 + current_wave * 2, 18)
	var interval = maxf(0.85, 2.4 - (current_wave - 1) * 0.15)
	$Timer.wait_time = interval

	Global.enemies_remaining_in_wave = enemies_to_spawn

	var banner_title = "WAVE " + str(current_wave)
	var banner_sub = "EXORCISE THE CURSES"
	var banner_color = Color(0.95, 0.85, 0.35)
	if is_boss_wave:
		banner_title = "WAVE " + str(current_wave) + " — SPECIAL GRADE"
		banner_sub = "A MASSIVE CURSED ENERGY SIGNATURE DETECTED!"
		banner_color = Color(0.95, 0.3, 0.85)

	get_tree().call_group("hud", "show_wave_banner", banner_title, banner_sub, banner_color)
	get_tree().call_group("hud", "update_wave_display")

	# Spawn first enemy promptly so the action flows immediately
	_spawn_one()
	$Timer.start()

func _on_timer_timeout():
	if not game_started or not wave_in_progress:
		return
	if enemies_to_spawn <= 0:
		$Timer.stop()
		return
	if enemies_alive >= max_concurrent_enemies:
		return
	_spawn_one()

func _spawn_one() -> void:
	if enemies_to_spawn <= 0:
		return

	var player = get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		return

	var safe_spawns = get_tree().get_nodes_in_group("EnemySpawns")
	if safe_spawns.is_empty():
		return

	var valid_spawns = []
	for spawn in safe_spawns:
		var distance = spawn.global_position.distance_to(player.global_position)
		if distance >= min_spawn_distance and distance <= max_spawn_distance:
			valid_spawns.append(spawn)

	var chosen_spawn = valid_spawns.pick_random() if valid_spawns.size() > 0 else safe_spawns.pick_random()

	var new_enemy: Node2D = null
	if spawn_boss_this_wave:
		spawn_boss_this_wave = false
		new_enemy = dragon_scene.instantiate()
		new_enemy.setup_as_boss(current_wave)
	else:
		var selected_enemy_scene = dragon_scene if randf() < dragon_chance else slime_scene
		new_enemy = selected_enemy_scene.instantiate()

	new_enemy.global_position = chosen_spawn.global_position
	get_tree().current_scene.add_child(new_enemy)

	if new_enemy.has_method("apply_wave_scaling"):
		new_enemy.apply_wave_scaling(current_wave)
	if new_enemy.has_signal("enemy_died"):
		new_enemy.enemy_died.connect(_on_enemy_died)

	enemies_to_spawn -= 1
	enemies_alive += 1
	Global.enemies_remaining_in_wave = enemies_to_spawn + enemies_alive
	get_tree().call_group("hud", "update_wave_display")

func _on_enemy_died(_enemy_node: Node) -> void:
	enemies_alive = maxi(enemies_alive - 1, 0)
	Global.enemies_remaining_in_wave = enemies_to_spawn + enemies_alive
	get_tree().call_group("hud", "update_wave_display")

	if wave_in_progress and enemies_to_spawn <= 0 and enemies_alive <= 0:
		_on_wave_cleared()

func _on_wave_cleared() -> void:
	wave_in_progress = false
	$Timer.stop()

	var wave_bonus = current_wave * 250
	Global.add_score(wave_bonus, 1)

	# Breather heal (+0.5 heart) between waves
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and player.has_method("heal"):
		player.heal(1)
		if player.has_method("spawn_callout_popup"):
			player.spawn_callout_popup(player.global_position, "WAVE CLEAR! +" + str(wave_bonus), Color(0.45, 1.0, 0.65), 1.0)

	get_tree().call_group("hud", "show_wave_banner", "WAVE " + str(current_wave) + " CLEARED!", "+" + str(wave_bonus) + " BONUS SCORE  |  +0.5 HEART", Color(0.45, 1.0, 0.65))

	await get_tree().create_timer(3.2, false, false, true).timeout
	if is_inside_tree() and game_started:
		var p = get_tree().get_first_node_in_group("player")
		if is_instance_valid(p) and "current_hp" in p and p.current_hp > 0:
			_start_next_wave()

extends Area2D
class_name CursedPickup

const HEALTH_TEX = preload("res://addons/ASSETS/sprites/health_box.png")
const COFFEE_TEX = preload("res://addons/ASSETS/sprites/coffee_box.png")
const COIN_TEX = preload("res://addons/ASSETS/sprites/coin.png")
const SFX_POWERUP = preload("res://addons/ASSETS/sounds/power_up.wav")
const SFX_COIN = preload("res://addons/ASSETS/sounds/coin.wav")

var pickup_type: String = "coin" # "health", "energy", "coin"
var sprite: Sprite2D = null
var lifetime: float = 18.0
var bob_time: float = 0.0
var coin_frame_timer: float = 0.0
var collected: bool = false

func setup(type: String, spawn_pos: Vector2) -> void:
	pickup_type = type
	global_position = spawn_pos

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	z_index = 4

	var shape = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 20.0
	shape.shape = circle
	add_child(shape)

	sprite = Sprite2D.new()
	match pickup_type:
		"health":
			sprite.texture = HEALTH_TEX
			sprite.scale = Vector2(0.72, 0.72)
			sprite.modulate = Color(1.1, 1.15, 1.1, 1.0)
		"energy":
			sprite.texture = COFFEE_TEX
			sprite.scale = Vector2(0.72, 0.72)
			sprite.modulate = Color(0.85, 0.85, 1.35, 1.0)
		_:
			sprite.texture = COIN_TEX
			sprite.hframes = 12
			sprite.frame = 0
			sprite.scale = Vector2(1.7, 1.7)
	add_child(sprite)

	body_entered.connect(_on_body_entered)

	# Pop-in bounce
	var target_scale = sprite.scale
	sprite.scale = Vector2.ZERO
	var tw = create_tween()
	tw.tween_property(sprite, "scale", target_scale, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
	if collected:
		return

	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	bob_time += delta * 4.5
	if sprite:
		sprite.position.y = sin(bob_time) * 4.0
		if pickup_type == "coin":
			coin_frame_timer += delta
			if coin_frame_timer >= 0.075:
				coin_frame_timer = 0.0
				sprite.frame = (sprite.frame + 1) % 12
		if lifetime < 4.0:
			sprite.visible = int(lifetime * 10.0) % 2 == 0

	# Gentle magnetic pull toward player
	var player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and player is Node2D:
		var dist = global_position.distance_to(player.global_position)
		if dist < 95.0:
			global_position = global_position.move_toward(player.global_position, 240.0 * delta)
		if dist < 24.0:
			_collect(player)

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("player"):
		_collect(body)

func _collect(player: Node) -> void:
	if collected:
		return
	collected = true

	match pickup_type:
		"health":
			if player.has_method("heal"):
				player.heal(2)
			if player.has_method("spawn_callout_popup"):
				player.spawn_callout_popup(global_position, "+1 HEART", Color(0.4, 1.0, 0.55), 0.9)
			_play_sfx(SFX_POWERUP, 1.1)
		"energy":
			if player.has_method("add_ult_charge"):
				player.add_ult_charge(160)
			if player.has_method("apply_speed_boost"):
				player.apply_speed_boost(5.0, 1.28)
			if player.has_method("spawn_callout_popup"):
				player.spawn_callout_popup(global_position, "+CE SURGE!", Color(0.45, 0.85, 1.0), 0.95)
			_play_sfx(SFX_POWERUP, 1.35)
		_:
			var combo_val = player.score_combo if "score_combo" in player else 1
			var earned = Global.add_score(300, maxi(combo_val, 1))
			if "time_since_last_hit" in player:
				player.time_since_last_hit = 0.0
			if player.has_method("spawn_callout_popup"):
				player.spawn_callout_popup(global_position, "+" + str(earned), Color(1.0, 0.88, 0.3), 0.9)
			_play_sfx(SFX_COIN, randf_range(0.95, 1.15))

	queue_free()

func _play_sfx(stream: AudioStream, pitch: float) -> void:
	var scene = get_tree().current_scene
	if not scene or not stream:
		return
	var p = AudioStreamPlayer.new()
	p.stream = stream
	p.bus = "SFX"
	p.pitch_scale = pitch
	p.volume_db = -3.0
	scene.add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

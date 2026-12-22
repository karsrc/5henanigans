extends Area2D

const DAMAGE_POPUP_SCENE = preload("res://stuff/damage_popup.tscn")

var speed: float = 750.0
var damage: int = 40
var direction: Vector2 = Vector2.RIGHT
var enemies_hit = []

func _ready():
	collision_mask = 2
	if has_node("AnimatedSprite2D"):
		var sprite = $AnimatedSprite2D
		sprite.play()
		sprite.animation_finished.connect(queue_free)
	else:
		await get_tree().create_timer(1.5).timeout
		queue_free()

func _physics_process(delta):
	position += direction * speed * delta

func _on_body_entered(body):
	if body.is_in_group("enemy") and body.has_method("take_damage"):
		if body in enemies_hit:
			return

		enemies_hit.append(body)
		body.take_damage(damage, global_position, 280.0)

		var player = get_tree().get_first_node_in_group("player")
		var combo_val = 1
		if player:
			if "score_combo" in player:
				player.score_combo += 1
				player.time_since_last_hit = 0.0
				combo_val = player.score_combo
			if player.has_method("add_ult_charge"):
				player.add_ult_charge(25)

		Global.add_score(75, combo_val)

		if DAMAGE_POPUP_SCENE and get_tree().current_scene:
			var popup = DAMAGE_POPUP_SCENE.instantiate()
			popup.global_position = body.global_position + Vector2(0, -10)
			get_tree().current_scene.add_child(popup)
			popup.setup(damage, 3, Global.is_domain_active)

		if body.has_method("apply_slow"):
			body.apply_slow()

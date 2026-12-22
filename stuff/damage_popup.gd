extends Marker2D

@onready var label = $Label

func _ready():
	z_index = 999
	z_as_relative = false

func setup(amount: int, combo_hit: int, is_black_flash: bool = false):
	label.text = str(amount)

	var target_color = Color.WHITE
	var target_scale = Vector2(0.6, 0.6)

	if is_black_flash:
		target_color = Color("#e03846")
		target_scale = Vector2(1.15, 1.15)
	elif combo_hit >= 3:
		target_color = Color("#e8c170")
		target_scale = Vector2(0.85, 0.85)

	_animate_popup(target_color, target_scale, 0.4)

func setup_text(text: String, color: Color = Color.WHITE, scale_mult: float = 0.85):
	label.text = text
	_animate_popup(color, Vector2(scale_mult, scale_mult), 0.55)

func _animate_popup(target_color: Color, target_scale: Vector2, rise_time: float):
	label.modulate = target_color
	label.scale = target_scale * 0.3

	var random_x = randf_range(-36, 36)
	var target_pos = position + Vector2(random_x, -64)

	var tween = create_tween().set_parallel(true)
	tween.tween_property(self, "position", target_pos, rise_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", target_scale, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(self, "modulate:a", 0.0, 0.25).set_delay(0.12)

	await tween.finished
	if is_instance_valid(self):
		queue_free()

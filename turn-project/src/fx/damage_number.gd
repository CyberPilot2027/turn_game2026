extends Label
## 浮动伤害/提示数字：上飘 + 淡出 + 弹一下

func setup_damage(amount: int, is_crit: bool) -> void:
	text = ("%d!" % amount) if is_crit else str(amount)
	add_theme_font_size_override("font_size", 26 if is_crit else 19)
	modulate = Color(1.0, 0.85, 0.25) if is_crit else Color(1.0, 0.95, 0.92)
	_play(pivot_offset + Vector2(-10.0, 0.0))

func setup_text(content: String, color: Color) -> void:
	text = content
	add_theme_font_size_override("font_size", 16)
	modulate = color
	_play(pivot_offset)

func _play(pivot: Vector2) -> void:
	pivot_offset = pivot
	z_index = 50
	var start := position
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "position", start + Vector2(0, -38), 0.6) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "modulate:a", 0.0, 0.4).set_delay(0.22)
	tw.tween_property(self, "scale", Vector2(1.22, 1.22), 0.1) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(queue_free)

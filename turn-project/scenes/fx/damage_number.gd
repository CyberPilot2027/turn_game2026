class_name DamageNumber
extends Node2D
## 上飘的伤害数字。用两条独立 Tween（上升 + 淡出）避免链式 API 的时序问题。

var _amount: float = 0.0
var _is_crit: bool = false
var _label: Label


func setup(amount: float, is_crit: bool) -> void:
	_amount = amount
	_is_crit = is_crit


func _ready() -> void:
	z_index = 5

	_label = Label.new()
	var amount_text := int(round(_amount))
	if _is_crit:
		_label.text = "暴击 -%d" % amount_text
	else:
		_label.text = "-%d" % amount_text
	_label.add_theme_font_size_override("font_size", 21 if _is_crit else 15)
	_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.2) if _is_crit else Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_label.add_theme_constant_override("outline_size", 5)
	_label.position = Vector2(-56.0, -12.0)
	_label.size = Vector2(112.0, 24.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

	var rise := create_tween()
	rise.tween_property(self, "position:y", position.y - 44.0, 0.55) \
		.set_trans(Tween.TRANS_CUBIC) \
		.set_ease(Tween.EASE_OUT)

	var fade := create_tween()
	fade.tween_interval(0.2)
	fade.tween_property(_label, "modulate:a", 0.0, 0.35)
	fade.finished.connect(queue_free)

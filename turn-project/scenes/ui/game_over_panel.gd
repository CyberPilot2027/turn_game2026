class_name GameOverPanel
extends CanvasLayer
## 结算面板：展示本局成绩，并用结晶购买永久成长，然后重新开局。

signal restart_requested

var _root: Control
var _summary_label: Label
var _crystal_label: Label
var _meta_buttons: Array[Button] = []
var _summary: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build()


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.06, 0.02, 0.03, 0.86)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(overlay)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.offset_left = -330.0
	center.offset_right = 330.0
	center.offset_top = -270.0
	center.offset_bottom = 270.0
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 12)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var title := Label.new()
	title.text = "本局结束"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(1.0, 0.7, 0.55))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(title)

	_summary_label = Label.new()
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.add_theme_font_size_override("font_size", 17)
	_summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_summary_label)

	_crystal_label = Label.new()
	_crystal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crystal_label.add_theme_font_size_override("font_size", 17)
	_crystal_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_crystal_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_crystal_label)

	var hint := Label.new()
	hint.text = "用结晶购买永久成长（下一局生效，并自动保存）"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(hint)

	for kind in ["attack", "hp", "speed"]:
		var button := Button.new()
		button.custom_minimum_size = Vector2(0.0, 44.0)
		button.add_theme_font_size_override("font_size", 15)
		button.pressed.connect(_on_meta_pressed.bind(kind))
		_meta_buttons.append(button)
		center.add_child(button)

	var restart := Button.new()
	restart.text = "再来一局"
	restart.custom_minimum_size = Vector2(0.0, 54.0)
	restart.add_theme_font_size_override("font_size", 20)
	restart.pressed.connect(_on_restart_pressed)
	center.add_child(restart)

	_root.visible = false


func open(summary: Dictionary) -> void:
	_summary = summary
	refresh()
	_root.visible = true


func close() -> void:
	if _root != null:
		_root.visible = false


func refresh() -> void:
	_summary_label.text = "坚持到第 %d 波　击杀 %d\n历史最佳：第 %d 波" % [
		int(_summary.get("wave", 0)),
		int(_summary.get("kills", 0)),
		GameManager.best_wave,
	]
	_crystal_label.text = "本局获得结晶 +%d　　当前结晶 %d" % [
		int(_summary.get("crystals", 0)),
		GameManager.crystals,
	]
	_update_meta_buttons()


func _update_meta_buttons() -> void:
	var specs := [
		["attack", "永久攻击 +1", "已拥有 +%d" % GameManager.meta_attack],
		["hp", "永久生命 +%d" % int(GameManager.balance_value("meta_hp_amount", 10.0)), "已拥有 +%d" % GameManager.meta_hp],
		["speed", "永久攻速 +%d%%" % int(round(GameManager.balance_value("meta_speed_amount", 0.05) * 100.0)), "已拥有 +%d%%" % int(round(GameManager.meta_attack_speed * 100.0))],
	]
	for i in _meta_buttons.size():
		var button := _meta_buttons[i]
		var spec: Array = specs[i]
		var cost := GameManager.meta_cost(String(spec[0]))
		button.text = "%s（%d 结晶 / %s）" % [String(spec[1]), cost, String(spec[2])]
		button.disabled = GameManager.crystals < cost


func _on_meta_pressed(kind: String) -> void:
	if GameManager.buy_meta(kind):
		refresh()


func _on_restart_pressed() -> void:
	restart_requested.emit()

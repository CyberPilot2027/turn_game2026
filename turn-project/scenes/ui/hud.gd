class_name Hud
extends CanvasLayer
## 常驻 HUD：左上角数值面板、右下角升级按钮、顶部波次提示。
## 用 0.1 秒轮询刷新，避免为每个数值单独接信号而漏更新。

signal upgrade_requested

var _stats: Dictionary = {}
var _titles: Dictionary = {}
var _button: Button
var _banner: Label
var _banner_tween: Tween
var _refresh_cd: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5
	_build()


func _process(delta: float) -> void:
	_refresh_cd -= delta
	if _refresh_cd <= 0.0:
		_refresh_cd = 0.1
		refresh()


func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var panel := PanelContainer.new()
	panel.position = Vector2(16.0, 16.0)
	panel.custom_minimum_size = Vector2(228.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	panel.add_child(vb)

	_add_row(vb, "wave", "波次")
	_add_row(vb, "gold", "金币")
	_add_row(vb, "damage", "攻击力")
	_add_row(vb, "interval", "攻击间隔")
	_add_row(vb, "range", "攻击范围")
	_add_row(vb, "crit", "暴击率")
	_add_row(vb, "hp", "生命")
	_add_row(vb, "crystals", "结晶")

	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bottom.offset_left = -252.0
	bottom.offset_top = -92.0
	bottom.offset_right = -20.0
	bottom.offset_bottom = -20.0
	root.add_child(bottom)

	_button = Button.new()
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_button.add_theme_font_size_override("font_size", 16)
	_button.pressed.connect(_on_button_pressed)
	bottom.add_child(_button)

	var hint := Label.new()
	hint.text = "空格 / U 打开升级　1 / 2 / 3 选择　ESC 稍后再说"
	hint.position = Vector2(18.0, 0.0)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.offset_left = 18.0
	hint.offset_top = -34.0
	hint.offset_right = 620.0
	hint.offset_bottom = -12.0
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hint)

	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -320.0
	_banner.offset_right = 320.0
	_banner.offset_top = 84.0
	_banner.offset_bottom = 132.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 28)
	_banner.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	_banner.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08))
	_banner.add_theme_constant_override("outline_size", 6)
	_banner.modulate.a = 0.0
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_banner)


func _add_row(parent: VBoxContainer, key: String, title: String) -> void:
	var label := Label.new()
	label.text = "%s：-" % title
	label.add_theme_font_size_override("font_size", 14)
	parent.add_child(label)
	_stats[key] = label
	_titles[key] = title


func _set_value(key: String, value: String) -> void:
	var label := _stats.get(key) as Label
	if label == null:
		return
	label.text = "%s：%s" % [String(_titles.get(key, key)), value]


func refresh() -> void:
	if _stats.is_empty():
		return
	_set_value("wave", "%d（击杀 %d）" % [GameManager.wave, GameManager.kills])
	_set_value("gold", "%d" % GameManager.gold)
	_set_value("crystals", "%d（最佳第 %d 波）" % [GameManager.crystals, GameManager.best_wave])

	var player := get_tree().get_first_node_in_group("player") as PlayerUnit
	if player != null and is_instance_valid(player):
		_set_value("damage", "%.0f" % player.damage)
		_set_value("interval", "%.2f 秒" % player.attack_interval)
		_set_value("range", "%.0f" % player.attack_range)
		_set_value("crit", "%d%%" % int(round(player.crit_chance * 100.0)))
		_set_value("hp", "%d / %d" % [ceili(maxf(player.current_hp, 0.0)), ceili(player.max_hp)])
	else:
		_set_value("damage", "-")
		_set_value("interval", "-")
		_set_value("range", "-")
		_set_value("crit", "-")
		_set_value("hp", "-")

	if _button != null:
		var price := GameManager.upgrade_cost()
		_button.text = "升级（空格）　%d 金币" % price
		_button.disabled = GameManager.gold < price


func show_banner(text: String) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.modulate.a = 1.0
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_interval(0.7)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.6)


func _on_button_pressed() -> void:
	upgrade_requested.emit()

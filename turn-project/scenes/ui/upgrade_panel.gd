class_name UpgradePanel
extends CanvasLayer
## 三选一升级面板。打开时由 Main 负责暂停游戏；本节点设为 ALWAYS，暂停中仍可交互。

signal option_chosen(index: int)
signal dismissed

var _root: Control
var _cards: HBoxContainer
var _gold_label: Label
var _offers: Array = []
var _price: int = 0
var _gold: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build()


func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0.03, 0.04, 0.07, 0.84)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(overlay)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.offset_left = -540.0
	center.offset_right = 540.0
	center.offset_top = -240.0
	center.offset_bottom = 240.0
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 16)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var title := Label.new()
	title.text = "选择一项升级"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(title)

	_gold_label = Label.new()
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gold_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_gold_label.add_theme_font_size_override("font_size", 16)
	_gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_gold_label)

	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 18)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_cards)

	var skip_wrap := HBoxContainer.new()
	skip_wrap.alignment = BoxContainer.ALIGNMENT_CENTER
	skip_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(skip_wrap)

	var skip := Button.new()
	skip.text = "稍后再说（ESC）"
	skip.custom_minimum_size = Vector2(180.0, 40.0)
	skip.pressed.connect(_on_skip_pressed)
	skip_wrap.add_child(skip)

	_root.visible = false


func open(offers: Array, price: int, gold: int) -> void:
	_offers = offers
	_price = price
	_gold = gold
	_gold_label.text = "当前金币 %d　　本次升级花费 %d" % [gold, price]
	_rebuild_cards()
	_root.visible = true


func close() -> void:
	if _root != null:
		_root.visible = false


func is_open() -> bool:
	return _root != null and _root.visible


func _rebuild_cards() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for i in _offers.size():
		_cards.add_child(_make_card(i, _offers[i]))


func _make_card(index: int, upgrade: UpgradeData) -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(244.0, 216.0)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)

	var title := Label.new()
	title.text = upgrade.title
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", upgrade.color)
	vb.add_child(title)

	var desc := Label.new()
	desc.text = upgrade.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(216.0, 84.0)
	desc.add_theme_font_size_override("font_size", 14)
	vb.add_child(desc)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(spacer)

	var pick := Button.new()
	pick.text = "选择（%d 金币）" % _price
	pick.custom_minimum_size = Vector2(0.0, 40.0)
	pick.disabled = _gold < _price
	pick.pressed.connect(_on_card_pressed.bind(index))
	vb.add_child(pick)

	return panel


func _on_card_pressed(index: int) -> void:
	if _gold < _price:
		return
	if index < 0 or index >= _offers.size():
		return
	option_chosen.emit(index)


func _on_skip_pressed() -> void:
	dismissed.emit()


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	match key_event.keycode:
		KEY_1:
			_on_card_pressed(0)
		KEY_2:
			_on_card_pressed(1)
		KEY_3:
			_on_card_pressed(2)
		KEY_ESCAPE:
			_on_skip_pressed()

extends CanvasLayer
## 局内增量升级面板：每波随机提供 3 个选项，用金币购买其一生效
## 支持鼠标点击与键盘 1/2/3

signal purchase_requested(index: int, card: Dictionary)

var wave: int = 1
var bought_count: int = 0
var _cards: Array = []

@onready var card_buttons: Array = [$Root/Panel/VBox/Card1, $Root/Panel/VBox/Card2, $Root/Panel/VBox/Card3]
@onready var title_label: Label = $Root/Panel/VBox/Title
@onready var coins_label: Label = $Root/Panel/VBox/Coins
@onready var hint_label: Label = $Root/Panel/VBox/Hint

func _ready() -> void:
	for i in card_buttons.size():
		var b: Button = card_buttons[i]
		b.pressed.connect(_on_card_pressed.bind(i))
	GameManager.coins_changed.connect(_on_coins_changed)
	roll()

func set_wave(value: int) -> void:
	wave = value
	title_label.text = "增量升级 · 第 %d 波" % wave
	roll()

## 重置为本波全新的 3 个候选
func roll() -> void:
	_cards = GameData.roll_upgrades(wave, card_buttons.size())
	refresh()

func current_cost(card: Dictionary) -> int:
	return int(round(float(card.get("cost", 8)) * (1.0 + float(bought_count) * 0.22)))

func refresh() -> void:
	coins_label.text = "金币 %d" % GameManager.run_coins
	for i in card_buttons.size():
		var b: Button = card_buttons[i]
		if i >= _cards.size():
			b.text = "—"
			b.disabled = true
			continue
		var card: Dictionary = _cards[i]
		var cost := current_cost(card)
		var affordable := GameManager.run_coins >= cost
		b.text = "[%d] %s — %d 金币\n%s" % [i + 1, String(card.get("title", "")), cost, String(card.get("desc", ""))]
		b.disabled = not affordable
		b.modulate = Color(1, 1, 1, 1) if affordable else Color(0.62, 0.66, 0.74, 1)

func _on_coins_changed(_coins: int) -> void:
	refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("upgrade_1"):
		_on_card_pressed(0)
	elif event.is_action_pressed("upgrade_2"):
		_on_card_pressed(1)
	elif event.is_action_pressed("upgrade_3"):
		_on_card_pressed(2)

func _on_card_pressed(index: int) -> void:
	if index < 0 or index >= _cards.size():
		return
	var card: Dictionary = _cards[index]
	if GameManager.run_coins < current_cost(card):
		SfxManager.play("ui", 0.2, -14.0)
		return
	purchase_requested.emit(index, card)

## 由主场景在支付成功、应用效果之后调用
func on_purchase_success() -> void:
	bought_count += 1
	roll()

func card_at(index: int) -> Dictionary:
	if index < 0 or index >= _cards.size():
		return {}
	return _cards[index]

extends CanvasLayer
## ============================================================
## 商店 UI（v5.0）
## 靠近商人按 E → 世界暂停 → 3 件货物 / 付费刷新 / 1·2·3 快捷购买
## E 或 ESC 关闭（Close 时恢复运行）
## process_mode = ALWAYS：暂停时 UI 仍可交互
## ============================================================

signal closed()

@onready var shop_manager: ShopManager = $ShopManager
@onready var panel: PanelContainer = $Center/Panel
@onready var title_label: Label = $Center/Panel/VBox/Title
@onready var coins_label: Label = $Center/Panel/VBox/Coins
@onready var refresh_button: Button = $Center/Panel/VBox/RefreshButton
@onready var hint_label: Label = $Center/Panel/VBox/Hint
@onready var toast_label: Label = $Center/Panel/VBox/Toast

var player: PlayerUnit = null

var _cards: Array[PanelContainer] = []
var _titles: Array[Label] = []
var _descs: Array[Label] = []
var _buys: Array[Button] = []
var _toast_tween: Tween = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	add_to_group("shop_ui")
	for i in 3:
		var card: PanelContainer = $Center/Panel/VBox.get_node("Card%d" % (i + 1))
		_cards.append(card)
		_titles.append(card.get_node("VBox/Title"))
		_descs.append(card.get_node("VBox/Desc"))
		var buy: Button = card.get_node("VBox/Buy")
		_buys.append(buy)
		buy.pressed.connect(_on_card_pressed.bind(i))
	refresh_button.pressed.connect(_on_refresh_pressed)
	GameManager.coins_changed.connect(_on_coins_changed)
	shop_manager.stock_changed.connect(_on_stock_changed)
	shop_manager.purchase_failed.connect(_on_purchase_failed)
	shop_manager.purchase_succeeded.connect(_on_purchase_succeeded)
	toast_label.text = ""
	hint_label.text = "点击购买 / 按 1·2·3 快捷购买　E 或 ESC 离开"

# ============================================================
# 开关
# ============================================================
func open(p: PlayerUnit) -> void:
	if p == null or not is_instance_valid(p) or not p.alive:
		return
	player = p
	shop_manager.bind_player(p)
	shop_manager.set_wave(int(GameManager.run_wave))
	visible = true
	_refresh()
	# 商店期间禁止开火，并同步关闭玩家的自动战斗状态（HUD 与武器保持一致）
	if p.weapon_manager:
		p.weapon_manager.suppressed = true
	if p.auto_battle:
		p.set_auto_battle(false)
	get_tree().paused = true
	SfxManager.set_bgm_ducked(true)
	SfxManager.play("ui", 0.05, -6.0)
	pop_in()

func close() -> void:
	if not visible:
		return
	visible = false
	if player and is_instance_valid(player) and player.weapon_manager:
		player.weapon_manager.suppressed = false
	get_tree().paused = false
	SfxManager.set_bgm_ducked(false)
	SfxManager.play("ui", 0.05, -8.0)
	closed.emit()

func pop_in() -> void:
	panel.modulate.a = 0.0
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("toggle_pause"):
		close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("upgrade_1"):
		shop_manager.try_buy(0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("upgrade_2"):
		shop_manager.try_buy(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("upgrade_3"):
		shop_manager.try_buy(2)
		get_viewport().set_input_as_handled()

# ============================================================
# 刷新显示
# ============================================================
func _refresh() -> void:
	if not visible:
		return
	title_label.text = "商人的货摊 · 第 %d 波" % shop_manager.wave
	coins_label.text = "金币 %d" % GameManager.run_coins
	for i in _buys.size():
		var buy := _buys[i]
		var card := _cards[i]
		if i >= shop_manager.current_stock.size():
			_titles[i].text = "—"
			_descs[i].text = ""
			buy.text = "无货"
			buy.disabled = true
			card.modulate = Color(0.6, 0.62, 0.7, 1)
			continue
		var item: Dictionary = shop_manager.current_stock[i]
		var rarity := String(item.get("rarity", "Common"))
		var need := shop_manager.coupon_requirement(i)
		var suffix := ""
		if not need.is_empty():
			suffix = " · %s专用" % String({"Melee": "刀", "Bow": "弓", "Laser": "激光"}.get(need, need))
		_titles[i].text = "%s [%d] %s%s" % [
			GameData.rarity_name(rarity), i + 1, String(item.get("title", "")), suffix]
		_descs[i].text = String(item.get("desc", ""))
		var price := shop_manager.price_of(i)
		var reason := shop_manager.purchase_block_reason(i)
		if reason.is_empty():
			buy.text = "购买 · %d 金币" % price
			buy.disabled = false
			card.modulate = Color.WHITE
		else:
			buy.text = _short_block_reason(reason, price)
			buy.disabled = true
			card.modulate = Color(0.62, 0.64, 0.72, 1)
	var cost := shop_manager.get_refresh_cost()
	refresh_button.text = "刷新货物 · %d 金币" % cost
	refresh_button.disabled = GameManager.run_coins < cost

# ============================================================
# 事件
# ============================================================
func _short_block_reason(reason: String, price: int) -> String:
	if reason.begins_with("这件货物"):
		return "已售罄"
	if reason.contains("已经强化过"):
		return "已购 · 本武器"
	if reason.begins_with("需要装备"):
		return reason
	if reason.begins_with("金币不足"):
		return "需要 %d 金币" % price
	return "不可购买"

func _on_card_pressed(index: int) -> void:
	shop_manager.try_buy(index)

func _on_refresh_pressed() -> void:
	shop_manager.try_refresh()

func _on_stock_changed(_stock: Array) -> void:
	_refresh()

func _on_coins_changed(_value: int) -> void:
	_refresh()

func _on_purchase_succeeded(_index: int, item: Dictionary) -> void:
	_refresh()
	_show_toast("已购买：%s" % String(item.get("title", "")), Color(0.62, 1.0, 0.8))

func _on_purchase_failed(reason: String) -> void:
	_show_toast(reason, Color(1.0, 0.55, 0.45))

func _show_toast(text: String, color: Color) -> void:
	toast_label.text = text
	toast_label.modulate = color
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(toast_label, "modulate:a", 0.0, 0.4)

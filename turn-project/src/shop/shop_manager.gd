class_name ShopManager
extends Node
## ============================================================
## 商店逻辑（v5.0）：固定商人 + 每波 3 件货物 + 付费刷新
## 货物来自 data/upgrades.json（含稀有度权重），刷新价格 5 → 10 → 15 ...
## 价格只与波次和物品有关，因此刷新不会越刷越贵（除刷新本身）
## ============================================================

signal stock_changed(stock: Array)
signal purchase_failed(reason: String)
signal purchase_succeeded(index: int, item: Dictionary)

const REFRESH_BASE_COST := 5

@export var stock_size: int = 3

var wave: int = 1
var current_stock: Array = []
var sold: Array[bool] = []
var refresh_count: int = 0
var purchases: int = 0
var player: PlayerUnit = null

func _ready() -> void:
	restock()

func bind_player(p: PlayerUnit) -> void:
	player = p

func set_wave(value: int) -> void:
	wave = maxi(1, value)

## 波次开始：整组重 roll，刷新计数归零
func on_wave_started(value: int) -> void:
	set_wave(value)
	refresh_count = 0
	restock()

## 清波奖励后重置刷新价格（不出新货，保留玩家当前的选择）
func on_wave_cleared() -> void:
	refresh_count = 0

func restock() -> void:
	var wt := current_weapon_type()
	var excluded: Array = []
	if player != null and is_instance_valid(player) and player.weapon_manager != null:
		var wm := player.weapon_manager
		for u in GameData.upgrades():
			var id := String(u.get("id", ""))
			if wm.is_coupon(u) and wm.coupon_owned(id, wt):
				excluded.append(id)
	current_stock = GameData.roll_shop_stock(wave, stock_size, "weapon_coupon", wt, excluded)
	sold.clear()
	for _i in current_stock.size():
		sold.append(false)
	stock_changed.emit(current_stock)

func current_weapon_type() -> String:
	if player != null and is_instance_valid(player) and player.weapon_manager != null:
		return player.weapon_manager.current_weapon_type()
	return ""

func is_coupon(index: int) -> bool:
	if index < 0 or index >= current_stock.size():
		return false
	var item: Dictionary = current_stock[index]
	return not String(item.get("effect", "")).is_empty()

func coupon_requirement(index: int) -> String:
	if not is_coupon(index):
		return ""
	return String((current_stock[index] as Dictionary).get("requires_weapon", ""))

## 已购买的券 / 当前武器不匹配 / 金币不足都给出可显示的短原因。
## 返回空串 = 现在可以买。
func purchase_block_reason(index: int) -> String:
	if index < 0 or index >= current_stock.size():
		return "无货"
	if is_sold(index):
		return "这件货物已经卖掉了"
	if player == null or not is_instance_valid(player) or not player.alive:
		return "现在不能购买"
	var item: Dictionary = current_stock[index]
	if is_coupon(index):
		if player.weapon_manager == null:
			return "武器系统未就绪"
		var check: Dictionary = player.weapon_manager.can_apply_coupon(item)
		if not bool(check.get("ok", false)):
			return String(check.get("reason", "现在不能使用这张武器券"))
	var price := price_of(index)
	if GameManager.run_coins < price:
		return "金币不足（需要 %d）" % price
	return ""

func price_of(index: int) -> int:
	if index < 0 or index >= current_stock.size():
		return 0
	return int(round(float(current_stock[index].get("cost", 8))))

func get_refresh_cost() -> int:
	return REFRESH_BASE_COST * (refresh_count + 1)

func is_sold(index: int) -> bool:
	return index >= 0 and index < sold.size() and sold[index]

func can_buy(index: int) -> bool:
	return purchase_block_reason(index).is_empty()

func try_buy(index: int) -> bool:
	var reason := purchase_block_reason(index)
	if not reason.is_empty():
		_fail(reason)
		return false
	var item: Dictionary = current_stock[index]
	var price := price_of(index)
	if not GameManager.spend_coins(price):
		_fail("金币不足（需要 %d）" % price)
		return false
	var effect := String(item.get("effect", ""))
	if effect.is_empty():
		player.apply_upgrade(String(item.get("stat", "")), float(item.get("value", 0.0)))
	else:
		var result: Dictionary = player.weapon_manager.apply_coupon(item)
		if not bool(result.get("ok", false)):
			# 校验与扣费之间状态变了（例如测试里手动换枪）：原价退回，绝不吞钱
			GameManager.add_coins(price)
			_fail(String(result.get("reason", "这张武器券现在用不了")))
			return false
	sold[index] = true
	purchases += 1
	SfxManager.play("buy", 0.05, -6.0)
	var popup_color := Color(1.0, 0.84, 0.32) if not effect.is_empty() else Color(0.62, 1.0, 0.8)
	CombatFx.popup_text(player.get_parent(),
		player.global_position + Vector2(0, -52.0),
		String(item.get("title", "")), popup_color)
	purchase_succeeded.emit(index, item)
	stock_changed.emit(current_stock)
	return true

func try_refresh() -> bool:
	var cost := get_refresh_cost()
	if not GameManager.spend_coins(cost):
		_fail("金币不足（刷新需要 %d）" % cost)
		return false
	refresh_count += 1
	SfxManager.play("buy", 0.1, -10.0)
	restock()
	return true

func _fail(reason: String) -> void:
	purchase_failed.emit(reason)
	SfxManager.play("ui", 0.2, -14.0)

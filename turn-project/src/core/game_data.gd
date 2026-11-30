class_name GameData
extends RefCounted
## 数据驱动：所有平衡数值放在 res://data/*.json，改数值不用改代码

const ENEMY_PATH := "res://data/enemies.json"
const UPGRADE_PATH := "res://data/upgrades.json"

static var _enemies: Dictionary = {}
static var _upgrades: Array = []

## 全部敌人原型（id -> 字典）
static func enemies() -> Dictionary:
	if _enemies.is_empty():
		var parsed: Variant = _load_json(ENEMY_PATH)
		if parsed is Dictionary:
			_enemies = parsed
	return _enemies

## 全部升级选项
static func upgrades() -> Array:
	if _upgrades.is_empty():
		var parsed: Variant = _load_json(UPGRADE_PATH)
		if parsed is Dictionary:
			_upgrades = parsed.get("upgrades", [])
	return _upgrades

## 按 wave 权重随机抽一个敌人原型（精英/Boss 不参与随机池，由波次系统单独投放）
static func roll_enemy(wave: int) -> Dictionary:
	var pool: Array[Dictionary] = []
	var total_weight := 0.0
	for id in enemies().keys():
		var d: Dictionary = enemies()[id]
		if String(d.get("rank", "minion")) != "minion":
			continue
		if int(d.get("min_wave", 1)) > wave:
			continue
		pool.append(d)
		total_weight += float(d.get("weight", 1.0))
	if pool.is_empty():
		return {}
	var pick := randf() * total_weight
	for d in pool:
		pick -= float(d.get("weight", 1.0))
		if pick <= 0.0:
			return d
	return pool[pool.size() - 1]

## 按阶级取敌人原型（minion / elite / boss）
static func rank_config(rank: String) -> Dictionary:
	for id in enemies().keys():
		var d: Dictionary = enemies()[id]
		if String(d.get("rank", "minion")) == rank:
			return d
	return {}

## 抽取 count 个互不重复、且已按 wave 解锁的升级选项
static func roll_upgrades(wave: int, count: int) -> Array:
	var pool: Array = []
	for u in upgrades():
		if int(u.get("min_wave", 1)) <= wave:
			pool.append(u)
	pool.shuffle()
	var result: Array = []
	for u in pool:
		if result.size() >= count:
			break
		result.append(u)
	return result

## ============================================================
## 商店 / 稀有度（v5.0）：固定商人的 3 件货物按稀有度加权抽
## ============================================================
const RARITY_WEIGHT := {"Common": 6.0, "Rare": 3.0, "Epic": 1.0}
const RARITY_NAME := {"Common": "普通", "Rare": "稀有", "Epic": "史诗"}

static func rarity_name(rarity: String) -> String:
	return String(RARITY_NAME.get(rarity, "普通"))

## 抽取 count 件互不重复的商店货物（按稀有度加权，越稀有越少见）
static func roll_shop_stock(wave: int, count: int) -> Array:
	var pool: Array = []
	for u in upgrades():
		if int(u.get("min_wave", 1)) <= wave:
			pool.append(u)
	var result: Array = []
	while result.size() < count and not pool.is_empty():
		var idx := _pick_weighted(pool)
		if idx < 0:
			break
		result.append(pool[idx])
		pool.remove_at(idx)
	return result

static func _pick_weighted(pool: Array) -> int:
	var total := 0.0
	for u in pool:
		total += float(u.get("weight", 1.0)) * _rarity_weight(String(u.get("rarity", "Common")))
	if total <= 0.0:
		return -1
	var pick := randf() * total
	for i in pool.size():
		pick -= float(pool[i].get("weight", 1.0)) * _rarity_weight(String(pool[i].get("rarity", "Common")))
		if pick <= 0.0:
			return i
	return pool.size() - 1

static func _rarity_weight(rarity: String) -> float:
	return float(RARITY_WEIGHT.get(rarity, 1.0))

static func _load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("数据文件不存在: %s" % path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("无法读取数据文件: %s" % path)
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("JSON 解析失败: %s" % path)
		return {}
	return parsed

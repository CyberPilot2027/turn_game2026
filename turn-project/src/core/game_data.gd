class_name GameData
extends RefCounted
## 数据驱动：所有平衡数值放在 res://data/*.json，改数值不用改代码

const ENEMY_PATH := "res://data/enemies.json"
const UPGRADE_PATH := "res://data/upgrades.json"
const PICKUP_PATH := "res://data/pickups.json"
const META_PATH := "res://data/meta.json"

static var _enemies: Dictionary = {}
static var _upgrades: Array = []
static var _pickup_cfg: Dictionary = {}
static var _meta_cfg: Dictionary = {}

## data/meta.json 缺失 / 改坏时的兜底：数值与仓库里的 JSON 保持一致
const DEFAULT_META := {
	"meta": {
		"max_level": 1000,
		"ad_per_level": 1.5,
		"ad_softcap_level": 100,
		"ad_softcap_factor": 0.5,
		"cost_base": 5,
		"cost_per_10_levels": 1,
	},
	"crit": {
		"Melee": { "rate": 0.20, "damage_mult": 3.0 },
		"Bow": { "rate": 0.05, "damage_mult": 2.0 },
		"Laser": { "rate": 0.05, "damage_mult": 1.5 },
	},
}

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
## 限时道具（v7.7）
## ------------------------------------------------------------
## 数值全部在 data/pickups.json；文件缺失/改坏时返回空 defs，
## 只是"本局不刷道具"，绝不让主流程起不来。
## ============================================================
static func pickups_config() -> Dictionary:
	if _pickup_cfg.is_empty():
		var parsed: Variant = _load_json(PICKUP_PATH)
		if parsed is Dictionary:
			_pickup_cfg = parsed
	if _pickup_cfg.is_empty():
		return {"defs": []}
	return _pickup_cfg

## 按 id 取道具定义；不存在返回空字典（调用方必须判空）
static func pickup_def(id: String) -> Dictionary:
	for d in pickups_config().get("defs", []):
		if d is Dictionary and String((d as Dictionary).get("id", "")) == id:
			return d
	return {}

## 清缓存：改完 JSON 热重载 / 测试里换配置时用
static func clear_pickup_cache() -> void:
	_pickup_cfg.clear()

## ============================================================
## 局外 AD / 武器暴击（v7.6）
## ------------------------------------------------------------
## 全部数值在 data/meta.json；文件缺失/改坏时用 DEFAULT_META，
## 主流程照常可跑（只是回到内置数值），绝不因数据补丁崩游戏。
## ============================================================
static func meta_cfg() -> Dictionary:
	if _meta_cfg.is_empty():
		var parsed: Variant = _load_json(META_PATH)
		_meta_cfg = DEFAULT_META.duplicate(true)
		if parsed is Dictionary:
			for section in ["meta", "crit"]:
				var src: Variant = (parsed as Dictionary).get(section, null)
				if not (src is Dictionary):
					continue
				var dst: Dictionary = _meta_cfg[section]
				for key in (src as Dictionary).keys():
					dst[key] = (src as Dictionary)[key]
				_meta_cfg[section] = dst
	return _meta_cfg

## 某把武器的暴击配置；未知类型回落到 5% / 1.5 倍
static func crit_cfg(weapon_type: String) -> Dictionary:
	var all_crit: Dictionary = meta_cfg().get("crit", {})
	var d: Variant = all_crit.get(weapon_type, null)
	if d is Dictionary:
		return d
	return { "rate": 0.05, "damage_mult": 1.5 }

static func clear_meta_cache() -> void:
	_meta_cfg.clear()

## ============================================================
## 商店 / 稀有度（v5.0）：固定商人的 3 件货物按稀有度加权抽
## ============================================================
const RARITY_WEIGHT := {"Common": 6.0, "Rare": 3.0, "Epic": 1.0}
const RARITY_NAME := {"Common": "普通", "Rare": "稀有", "Epic": "史诗"}

static func rarity_name(rarity: String) -> String:
	return String(RARITY_NAME.get(rarity, "普通"))

## 抽取 count 件互不重复的商店货物（按稀有度加权，越稀有越少见）
## v7.9：可要求至少 1 件 tag 匹配、且当前武器能用的货物（武器券保底）
## excluded_ids：本武器已购买的券，不再出现在货摊里
static func roll_shop_stock(wave: int, count: int, guarantee_tag: String = "",
		current_weapon: String = "", excluded_ids: Array = []) -> Array:
	var pool: Array = []
	for u in upgrades():
		if int(u.get("min_wave", 1)) > wave:
			continue
		if excluded_ids.has(String(u.get("id", ""))):
			continue
		pool.append(u)
	var result: Array = []
	if not guarantee_tag.is_empty() and count > 0:
		var coupon_pool: Array = []
		for u in pool:
			if String(u.get("tag", "")) != guarantee_tag:
				continue
			var need := String(u.get("requires_weapon", ""))
			if not need.is_empty() and need != current_weapon:
				continue
			coupon_pool.append(u)
		if not coupon_pool.is_empty():
			var guarantee_idx := _pick_weighted(coupon_pool)
			if guarantee_idx >= 0:
				var chosen: Dictionary = coupon_pool[guarantee_idx]
				result.append(chosen)
				var chosen_id := String(chosen.get("id", ""))
				for i in range(pool.size() - 1, -1, -1):
					if String((pool[i] as Dictionary).get("id", "")) == chosen_id:
						pool.remove_at(i)
						break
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

## ============================================================
## 像素立绘（v6.0）
## ------------------------------------------------------------
## 优先级：res://assets/pixel_mod/<阵营>/<art>.png（真素材）
##         → PixelArt 程序化占位图（同一 id 的 idle / _attack 两帧）
## 真素材目录里只放了 idle 时，attack 帧复用 idle，绝不混搭两种画风。
## ============================================================
const PIXEL_MOD_DIR := "res://assets/pixel_mod/"
## 敌人 id → 立绘 id（JSON 里显式写 "art" 可覆盖）
const ENEMY_ART := {
	"grunt": "blue_drop",
	"skirmisher": "red_bat",
	"spitter": "gray_gunner",
	"brute": "egg_turtle",
	"elite": "frostmourn",
	"boss": "mecha_twin",
}
const PIXEL_SIDE_DIR := {
	"minion": "enemies/",
	"elite": "bosses/",
	"boss": "bosses/",
	"player": "player/",
}

static var _sprite_cache: Dictionary = {}

## 取敌人立绘 id：JSON 的 "art" 优先，其次内置 id 映射，空串 = 不用像素外观
static func enemy_art(d: Dictionary) -> String:
	var explicit := String(d.get("art", ""))
	if not explicit.is_empty():
		return explicit
	return String(ENEMY_ART.get(String(d.get("id", "")), ""))

## 读 res://assets/pixel_mod/<rel>；不存在 / 未导入都返回 null（不报错，交给程序化兜底）
static func load_sprite(rel_path: String) -> Texture2D:
	var path := PIXEL_MOD_DIR + rel_path
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D

## 解析一张立绘（带缓存：同屏 40 只怪只查一次文件系统）
static func sprite_for(art_id: String, side: String, attack: bool = false) -> Texture2D:
	if art_id.is_empty():
		return null
	var key := "%s|%s|%s" % [art_id, side, "atk" if attack else "idle"]
	if _sprite_cache.has(key):
		return _sprite_cache[key]
	var sub := String(PIXEL_SIDE_DIR.get(side, "enemies/"))
	var tex: Texture2D = load_sprite("%s%s.png" % [sub, art_id])
	if tex != null:
		if attack:
			var atk := load_sprite("%s%s_attack.png" % [sub, art_id])
			if atk != null:
				tex = atk
	else:
		tex = PixelArt.texture(art_id, "attack" if attack else "idle")
	_sprite_cache[key] = tex
	return tex

## 与 sprite_for 配套的原始像素高；0 = 用贴图自身高度（真素材 / 未知 id）
static func sprite_height(art_id: String, side: String) -> float:
	if art_id.is_empty():
		return 0.0
	var hkey := "h|%s|%s" % [art_id, side]
	if _sprite_cache.has(hkey):
		return float(_sprite_cache[hkey])
	var sub := String(PIXEL_SIDE_DIR.get(side, "enemies/"))
	var h := 0.0
	if load_sprite("%s%s.png" % [sub, art_id]) == null and PixelArt.has(art_id):
		h = float(PixelArt.canvas_size(art_id))
	_sprite_cache[hkey] = h
	return h

## Mod 热更 / 换图后清空（真素材与程序化图都重新解析）
static func clear_sprite_cache() -> void:
	_sprite_cache.clear()
	PixelArt.clear_cache()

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

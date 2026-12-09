class_name PickupEffects
extends RefCounted
## ============================================================
## 限时道具效果管理（v7.7）
## ------------------------------------------------------------
## 设计要点（与文档 §11 的易错点一一对应）：
##   1. 同名再次拾取 = 刷新剩余时间，不叠加数值。
##   2. 到期只回收"道具贡献"：每次变化都从零重算，
##      因此不会出现浮点残留，也不会把商店攻速/移速一起抹掉。
##   3. 所有乘区都落在 WeaponManager / UnitBase.speed_mult 上；
##      商店仍写 player.attack_rate_mult / move_speed，两边互不覆盖。
## ============================================================

static var _active: Dictionary = {}

## 重开一局 / 测试前清空（只清道具状态，不动玩家数值）
static func reset() -> void:
	_active.clear()

static func active_count() -> int:
	return _active.size()

static func is_active(id: String) -> bool:
	return _active.has(id)

## 剩余秒数；不存在返回 -1
static func time_left(id: String) -> float:
	if not _active.has(id):
		return -1.0
	return maxf(0.0, float(_active[id].get("remaining", 0.0)))

static func apply(mgr, def: Dictionary) -> void:
	if mgr == null or not is_instance_valid(mgr) or def.is_empty():
		return
	var id := String(def.get("id", ""))
	if id.is_empty():
		return
	var life := float(def.get("lifetime", 3.0))
	if _active.has(id):
		# 同名续时：只刷新时间，数值仍只算一份
		_active[id]["remaining"] = life
		_active[id]["def"] = def.duplicate(true)
	else:
		_active[id] = {"def": def.duplicate(true), "remaining": life}
	_recompute(mgr)

## 由 WeaponManager._physics_process 每帧驱动（暂停时物理帧不走，自然冻结）
static func tick(mgr, delta: float) -> void:
	if _active.is_empty():
		return
	for id in _active.keys():
		var e: Dictionary = _active[id]
		e["remaining"] = float(e.get("remaining", 0.0)) - delta
		if float(e["remaining"]) <= 0.0:
			_active.erase(id)
	_recompute(mgr)

## 从零重算三个乘区 + 移速系数 + 染色
static func _recompute(mgr) -> void:
	if mgr == null or not is_instance_valid(mgr):
		return
	var rate := 0.0
	var range_m := 1.0
	var damage_m := 1.0
	var speed_m := 1.0
	var tint := Color.WHITE
	var tint_rank := -1
	for e in _active.values():
		var def: Dictionary = e.get("def", {})
		var value := float(def.get("value", 0.0))
		match String(def.get("effect", "")):
			"rate_mult":
				rate += value
			"range_mult":
				range_m += value
			"speed_mult":
				speed_m += value
		damage_m *= 1.0 + float(def.get("damage_mult", 0.0))
		var rank := _tint_rank(String(def.get("effect", "")))
		if rank > tint_rank:
			var t: Array = def.get("tint", [])
			if t.size() >= 3:
				tint_rank = rank
				tint = Color(float(t[0]), float(t[1]), float(t[2]))
	mgr.rate_bonus = rate
	mgr.range_mult = range_m
	mgr.damage_mult = damage_m
	var p = mgr.player
	if p == null or not is_instance_valid(p):
		return
	p.speed_mult = speed_m
	p._apply_speed_cap()
	# 染色只动 PixelVisual 的父节点 modulate：受击白闪改的是子 Sprite2D，
	# 两者互不覆盖（玩家一定有程序化立绘，缺图时跳过染色）
	if p.pixel_visual != null and p.pixel_visual.has_sprite():
		p.pixel_visual.modulate = tint

static func _tint_rank(effect: String) -> int:
	match effect:
		"range_mult":
			return 3
		"rate_mult":
			return 2
		"speed_mult":
			return 1
	return 0

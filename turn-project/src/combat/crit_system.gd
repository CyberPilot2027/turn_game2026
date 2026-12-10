class_name CritSystem
extends RefCounted
## ============================================================
## 武器差异化暴击（v7.6）
## ------------------------------------------------------------
## 直击（刀 / 弓 / 激光）各自按 data/meta.json 的基线掷点；
## 弓在出箭瞬间快照，飞行途中不随属性变化；
## 溅射 / 感电链由调用方显式传 false —— AOE 永远不暴击。
##
## 与旧通用暴击的关系：
##   · UnitBase.strike()（敌人 AI / 旧入口）仍按 crit_chance 掷点；
##   · 武器直击改走 UnitBase.strike_with()，这里掷一次，绝不双掷。
##
## 测试钩子：
##   CritSystem.force_roll = 1  → 必暴击
##   CritSystem.force_roll = 0  → 必不暴击
##   CritSystem.force_roll = -1 → 自然掷点
##   CritSystem.enabled = false → 全部关闭（老测试做精确伤害断言时用）
## ============================================================

## 暴击火花 / 描边统一金色（与 damage_number 的 is_crit 金一致）
const CRIT_COLOR := Color(1.0, 0.85, 0.25)
const DEFAULT_RATE := 0.05
const DEFAULT_MULT := 1.5
## 暴击火花相对普通火花的放大倍率
const FX_SCALE := 1.8

static var enabled: bool = true
static var force_roll: int = -1
## 真正结算过的暴击次数（strike_with 内累加，供测试断言 AOE 不暴击）
static var debug_crit_count: int = 0

## 某把武器的最终暴击率 = JSON 基线 + 玩家通用暴击（商店「致命专注」）
static func rate_for(mgr: Node, weapon_type: String) -> float:
	if not enabled:
		return 0.0
	var base := float(GameData.crit_cfg(weapon_type).get("rate", DEFAULT_RATE))
	var extra := 0.0
	if mgr != null and is_instance_valid(mgr):
		var p: Variant = mgr.get("player")
		if p != null and is_instance_valid(p):
			extra = maxf(0.0, float(p.crit_chance))
	return clampf(base + extra, 0.0, 1.0)

## 某把武器的暴击伤害倍率（刀 3.0 / 弓 2.0 / 激光 1.5）
static func mult_for(weapon_type: String) -> float:
	return maxf(1.0, float(GameData.crit_cfg(weapon_type).get("damage_mult", DEFAULT_MULT)))

## 直击掷点：返回 [最终伤害:int, 是否暴击:bool]
static func roll(mgr: Node, weapon_type: String, base_damage: int) -> Array:
	if not enabled or mgr == null:
		return [maxi(1, base_damage), false]
	return roll_values(rate_for(mgr, weapon_type), mult_for(weapon_type), base_damage)

## 已快照参数的掷点（弓的飞行箭矢用）
static func roll_values(rate: float, mult: float, base_damage: int) -> Array:
	var is_crit := false
	if enabled:
		if force_roll == 1:
			is_crit = true
		elif force_roll != 0:
			is_crit = randf() < clampf(rate, 0.0, 1.0)
	var dmg := maxi(1, base_damage)
	if is_crit:
		dmg = maxi(1, int(round(float(base_damage) * maxf(1.0, mult))))
	return [dmg, is_crit]

## 暴击反馈：金色放大的命中火花（复用 HitSparkFx，无新素材）
static func crit_fx(host: Node, world_pos: Vector2) -> void:
	if host == null or not is_instance_valid(host):
		return
	CombatFx.hit_spark(host, world_pos, CRIT_COLOR, FX_SCALE)

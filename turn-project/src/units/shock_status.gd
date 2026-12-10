class_name ShockStatus
extends RefCounted
## ============================================================
## 感电状态 / 感电传导（v7.8）
## ------------------------------------------------------------
## 激光命中主目标后按 shock_chance 使其定身 shock_duration 秒；
## 每个被激光穿透命中的目标都独立掷一次，并各自从自己开始跳链：
##   · 60px 内找最近的"未感电"敌人
##   · 伤害每跳 ×chain_falloff（5 → 3 → 2）
##   · 链上目标必定感电（不再掷概率）
##   · Boss 可以作为中间点，但不能作为链尾
## ============================================================

const COLOR := Color(1.0, 0.86, 0.25)
const DEFAULT_DURATION := 0.8
## Boss 感电时长倍率：0.8 × 0.4 = 0.32s，避免把 Boss 定住太久
const BOSS_DURATION_MULT := 0.4
const DEFAULT_CHAIN_RADIUS := 60.0
const DEFAULT_CHAIN_JUMPS := 2
const DEFAULT_CHAIN_FALLOFF := 0.6

## 最终时长：Boss 走 0.4 倍率。apply() 只接收最终时长，避免调用方重复乘。
static func duration_for(unit: UnitBase, base_duration: float) -> float:
	if unit == null or not is_instance_valid(unit):
		return 0.0
	var duration: float = maxf(0.0, base_duration)
	if unit.is_boss:
		duration *= BOSS_DURATION_MULT
	return duration

static func apply(unit: UnitBase, duration: float) -> void:
	if unit == null or not is_instance_valid(unit) or not unit.alive or duration <= 0.0:
		return
	unit.apply_shock(duration)

## 传入"基础时长"：内部按 Boss 规则换算，调用方不需要知道 0.4
static func apply_scaled(unit: UnitBase, base_duration: float) -> void:
	apply(unit, duration_for(unit, base_duration))

static func is_shocked(unit: UnitBase) -> bool:
	return unit != null and is_instance_valid(unit) and unit.is_shocked()

static func time_left(unit: UnitBase) -> float:
	if unit == null or not is_instance_valid(unit):
		return 0.0
	return unit.shock_left

static func clear(unit: UnitBase) -> void:
	if unit != null and is_instance_valid(unit):
		unit.clear_shock()

## 从 from 开始向周围跳链，返回所有被链中的世界坐标（供测试/调试做特效回放）。
## host 必须是 Node2D（通常是 main 的 Units 根节点），FX 会加在它下面。
static func chain(
	host: Node,
	from: UnitBase,
	dmg: int,
	owner_unit: UnitBase,
	chain_radius: float = DEFAULT_CHAIN_RADIUS,
	max_jumps: int = DEFAULT_CHAIN_JUMPS,
	falloff: float = DEFAULT_CHAIN_FALLOFF
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if host == null or not is_instance_valid(host):
		return out
	if from == null or not is_instance_valid(from) or not from.alive:
		return out
	if owner_unit == null or not is_instance_valid(owner_unit) or not owner_unit.alive:
		return out

	var jumps: int = clampi(max_jumps, 0, 8)
	if jumps <= 0:
		return out
	var visited: Array[UnitBase] = [from]
	var current: UnitBase = from
	var current_dmg: int = maxi(1, dmg)
	var base_duration: float = float(from.get_meta("shock_duration_base", DEFAULT_DURATION))

	for jump in range(jumps):
		var is_tail: bool = jump == jumps - 1
		var next := _nearest_unshocked(from, current.global_position,
			maxf(0.0, chain_radius), visited, is_tail)
		if next == null:
			break
		visited.append(next)
		var next_pos: Vector2 = next.global_position
		current_dmg = maxi(1, int(round(float(current_dmg) * clampf(falloff, 0.05, 1.0))))

		# 走 player.strike_with(false)：吸血 / 伤害数字与直伤共用，但链伤害永不暴击（v7.6）
		owner_unit.strike_with(next, current_dmg, false)
		# 链上目标必定感电：使用主目标的基础时长，Boss 再按 0.4 缩短
		ShockStatus.apply_scaled(next, base_duration)
		CombatFx.zap_chain(host, current.global_position, next_pos)
		out.append(next_pos)

		if not next.alive:
			break
		current = next
	return out

## 在 origin 的 "enemies" 组里找最近的未感电敌人。
## 距离按"中心距 ≤ chain_radius + 目标 body_radius"计算，贴体型敌人不会漏跳。
## is_tail = true 时跳过 Boss：Boss 只允许作为中间点，不能作为链尾。
static func _nearest_unshocked(
	origin: UnitBase,
	from_pos: Vector2,
	radius: float,
	visited: Array[UnitBase],
	is_tail: bool
) -> UnitBase:
	if origin == null or not is_instance_valid(origin) or not origin.is_inside_tree():
		return null
	var best: UnitBase = null
	var best_d := INF
	for node in origin.get_tree().get_nodes_in_group("enemies"):
		if not (node is UnitBase):
			continue
		var enemy := node as UnitBase
		if enemy == origin or not enemy.alive:
			continue
		if visited.has(enemy) or enemy.is_shocked():
			continue
		if is_tail and enemy.is_boss:
			continue
		var d: float = from_pos.distance_to(enemy.global_position)
		if d > radius + enemy.body_radius:
			continue
		if d < best_d:
			best_d = d
			best = enemy
	return best

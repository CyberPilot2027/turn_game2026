class_name FilthGolem
extends UnitBase
## ============================================================
## 腐泥巨怪（v7.4 第 3 个新 Boss，近战 · 区域控制）
## ------------------------------------------------------------
## 它的威胁不是单体伤害，而是"把地面变成它的"：
##   A. 泥沼：站在它 mud_radius 内就持续被减速（每 mud_tick 刷新一次）
##   B. 重击：拍到玩家时额外挂一段更狠的减速
## 设计意图：近战 Boss 以往只能靠血量堆压迫感；这里让"贴脸站桩"本身变成惩罚，
## 玩家必须"打了就跑"，和章鱼喵的走位教学形成进阶。
## ============================================================

@export_group("泥沼")
## 泥沼半径：站在这个圈里就一直被减速（比 body_radius 大一倍多，压迫感来自"地")
@export var mud_radius: float = 150.0
## 刷新间隔：0.5s 刷一次，离开泥沼后减速最多再多压 0.7s
@export var mud_tick: float = 0.5
@export var mud_slow_mult: float = 0.50
@export var mud_slow_time: float = 0.70

@export_group("重击")
## 拍中玩家时的额外减速（比重击伤害更难受）
@export var hit_slow_mult: float = 0.45
@export var hit_slow_time: float = 1.60

var _mud_timer: float = 0.0

func _ready() -> void:
	super()
	behavior = "melee"

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if not alive:
		return
	# v7.8 感电定身：泥沼刷新计时器冻结
	if is_shocked():
		return
	_mud_timer += delta
	if _mud_timer >= mud_tick:
		_mud_timer = 0.0
		_tick_mud()

## 泥沼：范围内的玩家持续减速。不用 Area2D / 独立地面节点 ——
## 减速状态在 UnitBase 里统一结算，Boss 死了泥沼自然消失（不会留下"幽灵减速区"）
func _tick_mud() -> void:
	if not alive or is_shocked():
		return
	for u in get_tree().get_nodes_in_group("players"):
		if not (u is UnitBase):
			continue
		var other := u as UnitBase
		if not other.alive:
			continue
		if global_position.distance_to(other.global_position) <= mud_radius + other.body_radius:
			other.apply_slow(mud_slow_mult, mud_slow_time)

## 重击：先走基类的伤害结算，再补一段减速 + 泥浆火花
func _apply_hit(victim: UnitBase) -> void:
	super(victim)
	if victim == null or not is_instance_valid(victim) or not victim.alive:
		return
	if victim.faction != "players":
		return
	victim.apply_slow(hit_slow_mult, hit_slow_time)
	var host := get_parent()
	if host != null and is_instance_valid(host):
		CombatFx.hit_spark(host, victim.global_position, Color(0.55, 0.82, 0.42))

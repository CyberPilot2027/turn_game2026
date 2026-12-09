class_name OctoMeow
extends UnitBase
## ============================================================
## 章鱼喵（近战教学 Boss，v5.1 引入 / v5.2 动画化）
## 攻击流程：起手锁方向 → 播 5 帧前扑动画 → attack_2 帧结算 120° 横扫
## 状态机（AttackState / RepositionState）只调用 perform_attack()，
## 完全不知道"动画"的存在 —— 动画与结算全部封装在本类内部。
## ============================================================

## 横扫半角：120° 扇形（±60°）
const SWEEP_HALF_ARC_DEG := 60.0
const HIT_STOP_TRAUMA := 0.18

var _visual: OctoMeowVisual = null
## 狂暴变色只做一次（每次受伤都刷 modulate 会把受击白闪的观感冲掉）
var _enrage_shown: bool = false
## 结算帧时锁定的攻击方向：动画要 0.08s 才结算，期间玩家会移动，
## 必须用出招瞬间的方向，否则会出现"转头追人打"的怪异手感
var _pending_dir: Vector2 = Vector2.RIGHT

func _ready() -> void:
	super()
	_bind_visual()

func _bind_visual() -> void:
	if visual == null:
		return
	_visual = visual.get_node_or_null("OctoAnim") as OctoMeowVisual
	if _visual:
		_visual.sync_scale(body_radius)
		_visual.sync_facing(Vector2.RIGHT.rotated(facing_angle))
		if enraged:
			_visual.set_enraged(true)
			_enrage_shown = true

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if _visual == null or not alive:
		return
	# v7.8 感电定身：视觉同步可以停，攻击动画的结算回调由 _do_sweep_damage 兜底
	if is_shocked():
		return
	# 成长后体型同步（Boss 随波次变大）
	_visual.sync_scale(body_radius)
	_lift_hp_bar()
	# 半血狂暴：整只 Boss 泛红（受击白闪由父节点 modulate 负责，互不覆盖）
	if enraged and not _enrage_shown:
		_enrage_shown = true
		_visual.set_enraged(true)
	# 攻击期间锁定视觉朝向：AttackState 每帧都会覆写 facing_angle，
	# 若视觉跟着转，前扑动画会"贴脸拐弯"，方向锁定就白做了
	var look := _pending_dir if _visual.is_attacking() else Vector2.RIGHT.rotated(facing_angle)
	_visual.sync_facing(look)

## 精灵含触须/猫耳，比碰撞圈大一圈：血条必须顶到精灵上方，
## 否则会被章鱼喵的头顶盖住（基类只按 body_radius 算高度）。
func apply_special_visuals(wave: int) -> void:
	super(wave)
	_lift_hp_bar()

func _lift_hp_bar() -> void:
	if hp_bar == null or _visual == null:
		return
	var top: float = -(_visual.visual_top_offset() + 8.0)
	hp_bar.offset_top = top
	hp_bar.offset_bottom = top + 13.0

## 状态机入口：只负责"起手"——锁方向 + 播动画，伤害由动画帧触发
func perform_attack(target_unit: Node2D) -> void:
	if not can_attack() or target_unit == null:
		return
	var victim := target_unit as UnitBase
	if victim == null or not victim.alive:
		return
	_begin_attack_cooldown()

	# 出招瞬间锁定方向（关键手感设计）
	_pending_dir = (victim.global_position - global_position).normalized()
	if _pending_dir.length() < 0.001:
		_pending_dir = Vector2.RIGHT.rotated(facing_angle)
	facing_angle = _pending_dir.angle()

	if _visual:
		_visual.play_attack(_do_sweep_damage, attack_rate_mult)
	else:
		# 无视觉节点的兜底：立即结算（测试环境 / 降级路径）
		_do_sweep_damage()

## 结算帧回调：120° 扇形判定 + 命中反馈（由 attack_2 帧触发）
func _do_sweep_damage() -> void:
	if not alive or is_shocked():
		return
	var half_arc := deg_to_rad(SWEEP_HALF_ARC_DEG)
	var reach := attack_range + body_radius
	var dir := _pending_dir

	# 近战横扫可能扫到多个玩家单位，架构上保持组遍历
	for node in get_tree().get_nodes_in_group("players"):
		if not (is_instance_valid(node) and node is UnitBase):
			continue
		var victim := node as UnitBase
		if not victim.alive:
			continue
		var to: Vector2 = victim.global_position - global_position
		if to.length() > reach + victim.body_radius * 0.8:
			continue
		if absf(angle_difference(dir.angle(), to.angle())) > half_arc:
			continue
		victim.take_damage(damage)
		CameraShake.add_trauma(HIT_STOP_TRAUMA)

	# 表现：横扫弧线与触须最长帧同步
	CombatFx.slash(get_parent(), global_position, dir.angle(), reach,
		Color(1.0, 0.35, 0.3))
	SfxManager.play("attack", 0.14, -8.0)

class_name MeleeWeapon
extends Node2D
## 刀：朝鼠标方向做扇形瞬时判定（可同时命中多个敌人）
## 伤害走 UnitBase.strike_with()，因此暴击/吸血/伤害数字与自动攻击完全一致
##
## v7.1 —— 特效是判定的"回放"，不是独立装饰：
## 旧写法特效只会拍一个固定半径的弧，于是"弧扫在身上却没伤害"、"伤害跳了但弧没罩住"
## 同时存在。现在 attack() 判定时顺手把每个命中者的真实几何记进 HitRecord，
## _sync_fx() **只用这份记录**作图，特效层再也无法自作主张：
##   · 命中：弧起止角 = 实际命中扇区，半径 = 最远命中距离 + ARC_PAD，每个命中者一个火花
##   · 落空：半径 = reach 的半透明弱弧（MISS_ALPHA），无火花 —— 一眼看出"没砍到"

## 落空弱弧透明度：和命中弧拉开明显差距，杜绝视觉误导
const MISS_ALPHA := 0.45
## 命中弧半径比最远命中距离多出的余量（像素）
const ARC_PAD := 10.0
## 命中扇区太窄时的保底系数（避免画成一条线看不清）
const ARC_MIN_SPAN := 0.6
## 弧半角相对判定半角的额外余量系数
const ARC_SPAN_PAD := 0.15

var player: UnitBase = null

## 一次挥砍中每个命中者的真实几何 —— 特效唯一的数据源
class HitRecord:
	var pos: Vector2 = Vector2.ZERO   ## 受害者被结算伤害时的坐标
	var dist: float = 0.0             ## 实际命中距离（弧扫到这里都"算数"）
	var angle: float = 0.0            ## 相对原点的角度

func attack(data: WeaponData, origin: Vector2, target_pos: Vector2) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	var aim := target_pos - origin
	if aim.length() < 0.01:
		aim = Vector2.RIGHT.rotated(player.facing_angle)
	var aim_angle := aim.angle()
	var half_arc := deg_to_rad(data.range_arc_deg) * 0.5
	# v7.7：射程与伤害走 WeaponManager 乘区（大剑化同时放大判定弧、回放弧与伤害）
	var mgr := get_parent() as WeaponManager
	var reach: float = mgr.current_range(data.weapon_type) if mgr != null else data.range_length
	var hit_damage: int = mgr.damage_for(data.damage, data.weapon_type) if mgr != null else player.weapon_damage_for(data.damage)
	var hits: Array = []   ## ★ 判定真相：命中几何逐条记录，供 _sync_fx() 回放

	for node in get_tree().get_nodes_in_group("enemies"):
		if not (node is UnitBase):
			continue
		var victim: UnitBase = node
		if not is_instance_valid(victim) or not victim.alive:
			continue
		var to_victim: Vector2 = victim.global_position - origin
		# 判定吃满敌人整个身体：弧压到身体边缘也算命中（旧版只认 0.6 半径，容易"贴脸空挥"）
		if to_victim.length() > reach + victim.body_radius:
			continue
		var victim_angle := to_victim.angle()
		if absf(angle_difference(aim_angle, victim_angle)) > half_arc:
			continue
		var rec := HitRecord.new()
		rec.pos = victim.global_position
		rec.dist = to_victim.length()
		rec.angle = victim_angle
		hits.append(rec)
		# v7.6：刀直击单独掷暴击（20% / 3.0×），结果交给 strike_with，避免双掷
		var res: Array = CritSystem.roll(mgr, data.weapon_type, hit_damage) if mgr != null \
			else CritSystem.roll_values(0.0, 1.0, hit_damage)
		player.strike_with(victim, int(res[0]), bool(res[1]))

	_sync_fx(origin, aim_angle, half_arc, reach, hits, data.icon_color)
	SfxManager.play("attack", 0.10, -10.0)
	if not hits.is_empty():
		# v7.2：命中震屏 0.05 → 0.10（一刀 30 伤害要有重量）
		# v7.3：真命中才有顿帧 —— 落空不顿，与"特效=判定回放"同一条原则
		CameraShake.add_trauma(0.10)
		HitStop.freeze()

## ★ 弧光 / 火花全部由 hits 推导 —— 有伤害必有特效，有特效必有伤害
func _sync_fx(origin: Vector2, slash_angle: float, half_arc: float, reach: float,
		hits: Array, color: Color) -> void:
	var host := player.get_parent() if player != null and is_instance_valid(player) else null
	if host == null:
		return
	if hits.is_empty():
		# 落空：半径就是 reach（够不到就是够不到），半透明弱弧，无火花
		CombatFx.slash(host, origin, slash_angle, reach, color, MISS_ALPHA)
		return
	var min_a := slash_angle
	var max_a := slash_angle
	var max_dist := 0.0
	for h in hits:
		min_a = minf(min_a, h.angle)
		max_a = maxf(max_a, h.angle)
		max_dist = maxf(max_dist, h.dist)
	# 弧中心 = 实际命中扇区中心；半角 = 命中扇区半宽 + 判定半角余量
	var center_a := (min_a + max_a) * 0.5
	var span := maxf(max_a - min_a, half_arc * ARC_MIN_SPAN)
	CombatFx.slash_arc(host, origin, center_a, span * 0.5 + half_arc * ARC_SPAN_PAD,
		max_dist + ARC_PAD, color, 1.0)
	for h in hits:
		CombatFx.hit_spark(host, h.pos, color)

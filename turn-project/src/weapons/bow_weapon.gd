class_name BowWeapon
extends Node2D
## 弓：发射箭矢投射物（箭矢自行飞行并在命中敌人时结算伤害）
##
## v7.2 手感三件套：
##   1. 软锁 ±8°：鼠标偏一点也打得中，但不会自动帮你转向（还是得"瞄"）
##   2. 箭速 ×1.25：预瞄距离缩短，移动靶更好打
##   3. 后坐：射击瞬间把玩家往后推 26px/s（0.08s 内回到原速），有"放箭"的分量
## 伤害/命中框的数值在 bow.tres 与 arrow.gd（箭矢自身 1.5× 命中框）
## v7.6：暴击率 / 倍率与爆裂参数一起在出箭瞬间快照，飞行途中不再受属性变化影响

const ARROW_SCENE := preload("res://src/weapons/projectile/arrow.tscn")
## 620 × 1.25：完整射程 220px 的飞行时间从 0.35s 压到 0.28s
const ARROW_SPEED := 775.0
## 软锁锥半角（度）：瞄准与最近敌人夹角小于它就吸附过去
const AIM_ASSIST_DEG := 8.0
## 射击后坐推力（px/s）：由 UnitBase.add_recoil 逐帧衰减
const RECOIL_PUSH := 26.0

var player: UnitBase = null

func attack(data: WeaponData, origin: Vector2, target_pos: Vector2) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	var dir := target_pos - origin
	if dir.length() < 0.01:
		dir = Vector2.RIGHT.rotated(player.facing_angle)
	# v7.7：射程 / 软锁半径 / 箭矢伤害都吃 WeaponManager 乘区
	var mgr := get_parent() as WeaponManager
	var shot_range: float = mgr.current_range(data.weapon_type) if mgr != null else data.range_length
	var shot_damage: int = mgr.damage_for(data.damage, data.weapon_type) if mgr != null else player.weapon_damage_for(data.damage)
	dir = _aim_assist(origin, dir.normalized(), shot_range)
	var arrow: Arrow = ARROW_SCENE.instantiate()
	arrow.direction = dir
	arrow.speed = ARROW_SPEED
	arrow.max_range = shot_range
	arrow.damage = shot_damage
	arrow.color = data.icon_color
	arrow.attacker = player
	# v7.9：爆裂参数在出箭瞬间快照；飞行途中再买火药囊，这支箭仍按发射时数值结算
	arrow.blast_radius = mgr.effective_explode_radius(data) if mgr != null else data.explode_radius
	arrow.blast_damage_mult = mgr.effective_explode_mult(data) if mgr != null else data.explode_damage_mult
	arrow.blast_color = data.explode_color
	# v7.6：暴击在出箭瞬间快照（5% / 2.0× + 玩家通用暴击），溅射不暴击
	arrow.crit_rate = CritSystem.rate_for(mgr, data.weapon_type) if mgr != null else 0.0
	arrow.crit_mult = CritSystem.mult_for(data.weapon_type) if mgr != null else 1.0
	# 挂到世界层（Units）而不是玩家身上：箭矢不跟随玩家移动，且随场景一起释放
	var host := player.get_parent()
	host.add_child(arrow)
	arrow.global_position = origin
	# v7.2 后坐：把玩家往射击反方向推（箭往右 → 人往左）
	player.add_recoil(-dir, RECOIL_PUSH)
	SfxManager.play("shoot", 0.10, -12.0)

## 软锁：射程内、夹角小于 AIM_ASSIST_DEG 的最近敌人 → 把方向拧到它身上。
## 只拧"一点点"，锥外依旧按玩家瞄准打（不是自动瞄准）
func _aim_assist(origin: Vector2, dir: Vector2, max_dist: float) -> Vector2:
	var best := dir
	var best_d := INF
	var cone := deg_to_rad(AIM_ASSIST_DEG)
	for node in get_tree().get_nodes_in_group("enemies"):
		if not (node is UnitBase):
			continue
		var victim := node as UnitBase
		if not is_instance_valid(victim) or not victim.alive:
			continue
		var to: Vector2 = victim.global_position - origin
		var d := to.length()
		if d < 1.0 or d > max_dist + victim.body_radius:
			continue
		if absf(angle_difference(dir.angle(), to.angle())) > cone:
			continue
		if d < best_d:
			best_d = d
			best = to.normalized()
	return best


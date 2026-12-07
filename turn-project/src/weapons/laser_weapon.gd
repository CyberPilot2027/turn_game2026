class_name LaserWeapon
extends Node2D
## 激光：即时射线，可穿透（v7.3）
## 用 PhysicsRayQueryParameters2D 直接查询：RayCast2D 在非物理帧
## force_raycast_update() 仍会使用上一物理帧的变换，点击时容易漏检
##
## v7.3 穿透：一束光最多打穿 MAX_PIERCE 个敌人，撞墙/障碍就停 ——
##   · 打中敌人 → 记下受害者，从体表继续往后查（排除已命中的 RID，否则永远打同一只）
##   · 撞墙/障碍 → 光束终点 = 墙面，后面的敌人不受伤
##   · 一只都没打中 → 光束打满射程（打空也要看得见"这枪放出去了"）
## 火花与顿帧只在真受伤时出现（与 v7.1「特效=判定的回放」同一条原则）

const LASER_FX_SCRIPT := preload("res://src/weapons/laser_fx.gd")
const HIT_MASK := 6  ## 敌人(2) + 障碍物(4)
## 单次光束最多穿透几个敌人（再多就变成"清屏"，失去定位感）
const MAX_PIERCE := 3

var player: UnitBase = null

func attack(data: WeaponData, origin: Vector2, target_pos: Vector2) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	var dir := target_pos - origin
	if dir.length() < 0.01:
		dir = Vector2.RIGHT.rotated(player.facing_angle)
	dir = dir.normalized()

	# 从身体边缘外开始，避免起点落在自身碰撞体内部
	var start := origin + dir * (player.body_radius + 2.0)
	var beam := _trace(start, start + dir * data.range_length, dir)
	var victims: Array = beam["victims"]
	var end: Vector2 = beam["end"]
	for v in victims:
		player.strike(v as UnitBase, player.weapon_damage_for(data.damage))

	_spawn_fx(start, end, data.icon_color, victims)
	if not victims.is_empty():
		# 激光单发只有 5 点伤害：震屏/顿帧都要比刀轻，否则连发会一直"卡"
		CameraShake.add_trauma(0.05)
		HitStop.freeze(0.02)
	SfxManager.play("shoot", 0.25, -16.0)

## 穿透查询：返回 { victims: Array[UnitBase], end: Vector2 }
## end = 光束真正的终点（撞墙处 / 打空时的最大射程）
func _trace(start: Vector2, max_end: Vector2, dir: Vector2) -> Dictionary:
	var victims: Array[UnitBase] = []
	var stop := max_end
	var space := get_world_2d().direct_space_state
	if space == null:
		return {"victims": victims, "end": stop}
	var cursor := start
	# 排除自己 + 已打穿的敌人：不排除的话每一段都会重新命中最近的那只
	var excluded: Array[RID] = [player.get_rid()]
	for _i in MAX_PIERCE:
		var query := PhysicsRayQueryParameters2D.create(cursor, max_end, HIT_MASK, excluded)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var pos: Vector2 = hit.get("position", max_end)
		var collider: Variant = hit.get("collider")
		if collider is UnitBase:
			var victim := collider as UnitBase
			if victim.alive and victim.is_in_group("enemies"):
				victims.append(victim)
				excluded.append(victim.get_rid())
				cursor = pos + dir * 0.5   # 从体表继续往后打（+0.5 防自碰撞）
				continue
		# 墙 / 障碍 / 已死单位：光束到此为止，后面的敌人安全
		stop = pos
		break
	return {"victims": victims, "end": stop}

func _spawn_fx(from: Vector2, to: Vector2, color: Color, victims: Array = []) -> void:
	var host := player.get_parent()
	if host == null:
		return
	var fx: Node2D = LASER_FX_SCRIPT.new()
	host.add_child(fx)
	fx.setup(from, to, color)
	# v7.1：只有真的打中敌人（造成伤害）才有火花；打墙 / 打空只有光束
	# v7.3：穿透时每个受害者各一朵，位置 = 其本体（和刀/箭的取值方式一致）
	for v in victims:
		if is_instance_valid(v):
			CombatFx.hit_spark(host, (v as UnitBase).global_position, color)


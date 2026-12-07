class_name LaserWeapon
extends Node2D
## 激光：即时射线（命中第一个敌人），并绘制 0.08s 渐隐射线特效
## 用 PhysicsRayQueryParameters2D 直接查询：RayCast2D 在非物理帧
## force_raycast_update() 仍会使用上一物理帧的变换，点击时容易漏检

const LASER_FX_SCRIPT := preload("res://src/weapons/laser_fx.gd")
const HIT_MASK := 6  ## 敌人(2) + 障碍物(4)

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
	var end := start + dir * data.range_length
	var struck_enemy := false
	var space := get_world_2d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters2D.create(start, end, HIT_MASK, [player.get_rid()])
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			# v7.1：光束终点 = 真正被挡住/命中的位置，打多远画多远
			end = hit.get("position", end)
			var collider: Variant = hit.get("collider")
			if collider is UnitBase:
				var victim: UnitBase = collider
				if victim.alive and victim.is_in_group("enemies"):
					player.strike(victim, player.weapon_damage_for(data.damage))
					struck_enemy = true

	_spawn_fx(start, end, data.icon_color, struck_enemy)
	SfxManager.play("shoot", 0.25, -16.0)

func _spawn_fx(from: Vector2, to: Vector2, color: Color, struck_enemy: bool = false) -> void:
	var fx: Node2D = LASER_FX_SCRIPT.new()
	var host := player.get_parent()
	if host == null:
		return
	host.add_child(fx)
	fx.setup(from, to, color)
	# v7.1：只有真的打中敌人（造成伤害）才有火花；打墙 / 打空只有光束
	if struck_enemy:
		CombatFx.hit_spark(host, to, color)

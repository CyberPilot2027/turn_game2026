class_name MeleeWeapon
extends Node2D
## 刀：朝鼠标方向做扇形瞬时判定（可同时命中多个敌人）
## 伤害走 UnitBase.strike()，因此暴击/吸血/伤害数字与自动攻击完全一致

var player: UnitBase = null

func attack(data: WeaponData, origin: Vector2, target_pos: Vector2) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	var aim := target_pos - origin
	if aim.length() < 0.01:
		aim = Vector2.RIGHT.rotated(player.facing_angle)
	var aim_angle := aim.angle()
	var half_arc := deg_to_rad(data.range_arc_deg) * 0.5
	var hits := 0

	for node in get_tree().get_nodes_in_group("enemies"):
		if not (node is UnitBase):
			continue
		var victim: UnitBase = node
		if not is_instance_valid(victim) or not victim.alive:
			continue
		var to_victim: Vector2 = victim.global_position - origin
		if to_victim.length() > data.range_length + victim.body_radius * 0.6:
			continue
		if absf(angle_difference(aim_angle, to_victim.angle())) > half_arc:
			continue
		player.strike(victim, player.weapon_damage_for(data.damage))
		hits += 1

	CombatFx.slash(player.get_parent(), origin, aim_angle, data.range_length + 16.0, data.icon_color)
	SfxManager.play("attack", 0.10, -10.0)
	if hits > 0:
		CameraShake.add_trauma(0.05)

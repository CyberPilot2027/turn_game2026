class_name BowWeapon
extends Node2D
## 弓：发射箭矢投射物（箭矢自行飞行并在命中敌人时结算伤害）

const ARROW_SCENE := preload("res://src/weapons/projectile/arrow.tscn")
const ARROW_SPEED := 620.0

var player: UnitBase = null

func attack(data: WeaponData, origin: Vector2, target_pos: Vector2) -> void:
	if player == null or not is_instance_valid(player) or data == null:
		return
	var dir := target_pos - origin
	if dir.length() < 0.01:
		dir = Vector2.RIGHT.rotated(player.facing_angle)
	var arrow: Arrow = ARROW_SCENE.instantiate()
	arrow.direction = dir.normalized()
	arrow.speed = ARROW_SPEED
	arrow.max_range = data.range_length
	arrow.damage = player.weapon_damage_for(data.damage)
	arrow.color = data.icon_color
	arrow.attacker = player
	# 挂到世界层（Units）而不是玩家身上：箭矢不跟随玩家移动，且随场景一起释放
	var host := player.get_parent()
	host.add_child(arrow)
	arrow.global_position = origin
	SfxManager.play("shoot", 0.10, -12.0)

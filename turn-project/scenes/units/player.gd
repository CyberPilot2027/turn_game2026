class_name PlayerUnit
extends Unit
## 玩家单位：站位固定、自动攻击最近敌人。玩家的操作全部体现在"选择哪个升级"上。

var crit_chance: float = 0.05
var attack_speed_mult: float = 1.0

var _base_interval: float = 0.8


func _apply_base_stats() -> void:
	team = Team.PLAYER
	body_color = Color(0.36, 0.68, 1.0)
	body_size = Vector2(36.0, 36.0)
	show_health_bar = true

	max_hp = GameManager.balance_value("player_base_hp", 60.0) + float(GameManager.meta_hp)
	damage = GameManager.balance_value("player_base_damage", 5.0) + float(GameManager.meta_attack)
	attack_range = GameManager.balance_value("player_attack_range", 260.0)
	gold_reward = 0
	move_speed = 0.0

	_base_interval = GameManager.balance_value("player_attack_interval", 0.8)
	attack_speed_mult = 1.0 + GameManager.meta_attack_speed
	attack_interval = _base_interval / attack_speed_mult

	add_to_group("player")


func _tick(_delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	if not can_attack():
		return
	if global_position.distance_to(_target.global_position) <= attack_range:
		attack(_target)


func attack(target_unit: Node2D) -> void:
	_attack_cd = attack_interval
	var is_crit := randf() < crit_chance
	var final_damage := damage * (2.0 if is_crit else 1.0)
	_spawn_line(global_position, target_unit.global_position, Color(0.55, 0.85, 1.0, 0.9))
	if target_unit.has_method("take_damage"):
		target_unit.take_damage(final_damage, is_crit)


## 应用一条升级。所有分支都只改数值，不改变操作方式。
func apply_upgrade(upgrade: UpgradeData) -> void:
	match upgrade.stat:
		"damage":
			damage += upgrade.amount
		"attack_speed":
			attack_speed_mult += upgrade.amount
			attack_interval = _base_interval / maxf(attack_speed_mult, 0.1)
		"max_hp":
			max_hp += upgrade.amount
			current_hp += upgrade.amount
		"range":
			attack_range += upgrade.amount
		"crit":
			crit_chance = minf(crit_chance + upgrade.amount, 0.75)
		_:
			push_warning("未知升级类型：%s" % upgrade.stat)
	_update_health_bar()
	Events.upgrade_applied.emit(upgrade.title)

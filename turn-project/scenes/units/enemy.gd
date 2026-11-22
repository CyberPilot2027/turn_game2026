class_name EnemyUnit
extends Unit
## 敌人：向玩家靠近，进入攻击范围后原地攻击。原型数值来自 EnemyStats 资源。

var stats: EnemyStats
var _wave: int = 1


## 必须在 add_child 之前调用，这样 _ready 里的初始化才能拿到正确数值。
func configure(enemy_stats: EnemyStats, wave: int) -> void:
	stats = enemy_stats
	_wave = wave


func _apply_base_stats() -> void:
	team = Team.ENEMY
	if stats == null:
		stats = EnemyStats.new()

	var hp_growth := GameManager.balance_value("enemy_hp_growth", 1.16)
	var damage_growth := GameManager.balance_value("enemy_damage_growth", 1.1)
	var speed_growth := GameManager.balance_value("enemy_speed_growth", 1.02)
	var step := float(maxi(_wave - 1, 0))

	max_hp = stats.max_hp * pow(hp_growth, step)
	damage = stats.damage * pow(damage_growth, step)
	move_speed = stats.move_speed * pow(speed_growth, step) * randf_range(0.9, 1.12)
	attack_interval = stats.attack_interval
	attack_range = stats.attack_range
	body_color = stats.body_color
	body_size = stats.body_size
	gold_reward = stats.gold_reward

	add_to_group("enemies")


func _tick(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var to_target := _target.global_position - global_position
	var dist := to_target.length()
	if dist > attack_range:
		global_position += to_target.normalized() * move_speed * delta
	elif can_attack():
		attack(_target)


func attack(target_unit: Node2D) -> void:
	_attack_cd = attack_interval
	_spawn_line(global_position, target_unit.global_position, Color(1.0, 0.45, 0.35, 0.7))
	if target_unit.has_method("take_damage"):
		target_unit.take_damage(damage, false)

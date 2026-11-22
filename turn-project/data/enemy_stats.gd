class_name EnemyStats
extends Resource
## 一种敌人原型的基础数值。波次成长在 EnemyUnit 里按系数叠加。

@export var id: StringName = &"grunt"
@export var display_name: String = "杂兵"
@export var max_hp: float = 18.0
@export var damage: float = 3.0
@export var move_speed: float = 62.0
@export var attack_interval: float = 1.2
@export var attack_range: float = 26.0
@export var body_color: Color = Color(0.9, 0.36, 0.34)
@export var body_size: Vector2 = Vector2(26.0, 26.0)
## 抽卡权重
@export var weight: float = 1.0
@export var gold_reward: int = 1
## 从第几波开始出现
@export var min_wave: int = 1

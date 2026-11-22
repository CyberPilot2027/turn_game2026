class_name UpgradeData
extends Resource
## 一条升级选项。数值放在 .tres 里，代码只负责按 stat 分发，方便调平衡而不改逻辑。

@export var id: StringName = &"upgrade"
@export var title: String = "升级"
@export_multiline var description: String = ""
## 可选值：damage / attack_speed / max_hp / range / crit
@export var stat: String = "damage"
@export var amount: float = 1.0
@export var color: Color = Color(0.42, 0.78, 1.0)

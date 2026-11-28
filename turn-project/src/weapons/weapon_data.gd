class_name WeaponData
extends Resource
## ============================================================
## 单把武器的数据（数据驱动：改 .tres 即可调平衡，不动代码）
## 三把武器：刀（近战爆发）/ 弓（中远程主力）/ 激光（远程压制）
## ============================================================

@export_enum("Melee", "Bow", "Laser") var weapon_type: String = "Melee"
@export var display_name: String = "刀"
@export var damage: float = 15.0
@export var attack_interval: float = 0.6   ## 攻击间隔（秒），越小越快
@export var range_length: float = 35.0     ## 攻击距离
@export var range_arc_deg: float = 90.0    ## 近战扇形角度
@export var hold_to_fire: bool = false     ## 是否支持按住连发（激光 = true）
@export var icon_color: Color = Color.WHITE

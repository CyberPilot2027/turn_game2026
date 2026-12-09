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

@export_group("感电 / 传导（v7.8）")
## 激光命中时使目标感电（定身）的概率
@export_range(0.0, 1.0, 0.01) var shock_chance: float = 0.25
## 感电基础时长（秒）；Boss 实际时长为该值 × 0.4
@export var shock_duration: float = 0.8
## 感电后向周围未感电敌人跳链的搜索半径（px）
@export var chain_radius: float = 60.0
## 每次感电最多跳几跳（2 跳 = 主目标 + 2 个链目标）
@export var chain_max_jumps: int = 2
## 每跳伤害衰减（0.6 = 100% → 60% → 36%）
@export_range(0.05, 1.0, 0.01) var chain_falloff: float = 0.6

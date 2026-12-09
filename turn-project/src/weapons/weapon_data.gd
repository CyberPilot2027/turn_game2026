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

@export_group("武器券上限（v7.9）")
## 避雷针最多把感电概率推到多少（不会压低 .tres 的基础值）
@export_range(0.0, 1.0, 0.01) var shock_chance_cap: float = 0.45
## 避雷针最多把链半径推到多少
@export var chain_radius_cap: float = 90.0
## 避雷针最多把跳数推到多少
@export var chain_max_jumps_cap: int = 3

@export_group("爆裂（v7.9）")
## 命中后的溅射半径（0 = 不爆裂；目前只有弓使用）
@export var explode_radius: float = 0.0
## 溅射伤害 = 箭矢实际伤害 × 该倍率（0 = 不爆裂）
@export var explode_damage_mult: float = 0.0
## 火药囊最多把爆裂半径推到多少
@export var blast_radius_cap: float = 90.0
## 火药囊最多把溅射倍率推到多少
@export var blast_mult_cap: float = 0.70
## 爆裂环颜色（暖橙；火药囊不会改色，保持美术一致性）
@export var explode_color: Color = Color(1.0, 0.62, 0.30)

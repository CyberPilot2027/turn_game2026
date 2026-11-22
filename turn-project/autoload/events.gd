extends Node
## 全局信号总线：战斗、经济、UI 之间只通过信号通信，避免互相持有引用。

signal gold_changed(total: int)
signal crystals_changed(total: int)
signal wave_changed(wave: int)
signal damage_dealt(world_position: Vector2, amount: float, is_crit: bool)
signal wave_cleared(wave: int, bonus_gold: int)
signal upgrade_applied(upgrade_title: String)
signal player_died(wave: int, kills: int)

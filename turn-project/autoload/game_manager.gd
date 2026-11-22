extends Node
## 全局状态：局内（金币 / 波次 / 击杀）与局外（结晶 / 永久成长）分开管理。
## 所有可调数值优先从 data/balance.json 读取，读不到时回退到 DEFAULT_BALANCE。

const SAVE_PATH := "user://save.cfg"
const BALANCE_PATH := "res://data/balance.json"

const DEFAULT_BALANCE := {
	"player_base_hp": 60.0,
	"player_base_damage": 5.0,
	"player_attack_interval": 0.8,
	"player_attack_range": 260.0,
	"wave_first_count": 4.0,
	"wave_count_growth": 2.0,
	"wave_max_count": 26.0,
	"wave_spawn_interval": 0.45,
	"wave_break_time": 1.6,
	"wave_clear_gold_base": 5.0,
	"wave_clear_gold_growth": 2.0,
	"enemy_hp_growth": 1.16,
	"enemy_damage_growth": 1.1,
	"enemy_speed_growth": 1.02,
	"spawn_margin": 60.0,
	"upgrade_base_cost": 8.0,
	"upgrade_cost_growth": 1.35,
	"meta_attack_cost": 3.0,
	"meta_hp_cost": 3.0,
	"meta_speed_cost": 5.0,
	"meta_hp_amount": 10.0,
	"meta_speed_amount": 0.05,
	"crystals_per_wave": 3.0,
	"crystals_per_kill": 0.2,
}

# ---- 局内状态 ----
var gold: int = 0
var wave: int = 1
var kills: int = 0
var run_active: bool = false
var upgrade_purchases: int = 0

# ---- 局外状态（跨局保留并落盘）----
var crystals: int = 0
var meta_attack: int = 0
var meta_hp: int = 0
var meta_attack_speed: float = 0.0
var best_wave: int = 0

var balance: Dictionary = {}


func _ready() -> void:
	_load_balance()
	load_save()
	_apply_ui_theme()


# ---------------------------------------------------------------- 数值与主题
func _load_balance() -> void:
	balance = DEFAULT_BALANCE.duplicate()
	if not FileAccess.file_exists(BALANCE_PATH):
		push_warning("balance.json 不存在，使用内置默认数值")
		return
	var text := FileAccess.get_file_as_string(BALANCE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		for key in parsed.keys():
			balance[key] = parsed[key]
	else:
		push_warning("balance.json 解析失败，使用内置默认数值")


func balance_value(key: String, fallback: float) -> float:
	if balance.has(key):
		return float(balance[key])
	return fallback


## 内置字体不含中日韩字形，这里用系统字体兜底，保证中文 UI 不出现方块。
func _apply_ui_theme() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Microsoft YaHei",
		"SimHei",
		"Noto Sans CJK SC",
		"PingFang SC",
		"Sans-Serif",
	])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 15
	get_tree().root.theme = theme


# ---------------------------------------------------------------- 局内经济
func start_run() -> void:
	gold = 0
	wave = 1
	kills = 0
	upgrade_purchases = 0
	run_active = true
	Events.gold_changed.emit(gold)
	Events.wave_changed.emit(wave)


func add_gold(amount: int) -> void:
	gold = maxi(gold + amount, 0)
	Events.gold_changed.emit(gold)


func try_spend_gold(amount: int) -> bool:
	if gold < amount:
		return false
	add_gold(-amount)
	return true


func upgrade_cost() -> int:
	var base := balance_value("upgrade_base_cost", 8.0)
	var growth := balance_value("upgrade_cost_growth", 1.35)
	return int(round(base * pow(growth, upgrade_purchases)))


func register_upgrade_purchase() -> void:
	upgrade_purchases += 1


## 结束一局：把本局表现折算成结晶，写入存档，并返回结算数据。
func end_run() -> Dictionary:
	run_active = false
	var gained := int(round(
		wave * balance_value("crystals_per_wave", 3.0)
		+ kills * balance_value("crystals_per_kill", 0.2)
	))
	crystals += gained
	best_wave = maxi(best_wave, wave)
	save_game()
	Events.crystals_changed.emit(crystals)
	Events.player_died.emit(wave, kills)
	return {
		"wave": wave,
		"kills": kills,
		"crystals": gained,
		"best_wave": best_wave,
	}


# ---------------------------------------------------------------- 局外成长
func meta_cost(kind: String) -> int:
	match kind:
		"attack":
			return int(balance_value("meta_attack_cost", 3.0))
		"hp":
			return int(balance_value("meta_hp_cost", 3.0))
		"speed":
			return int(balance_value("meta_speed_cost", 5.0))
	return 0


func buy_meta(kind: String) -> bool:
	var cost := meta_cost(kind)
	if cost <= 0 or crystals < cost:
		return false
	crystals -= cost
	match kind:
		"attack":
			meta_attack += 1
		"hp":
			meta_hp += int(balance_value("meta_hp_amount", 10.0))
		"speed":
			meta_attack_speed += balance_value("meta_speed_amount", 0.05)
		_:
			return false
	save_game()
	Events.crystals_changed.emit(crystals)
	return true


# ---------------------------------------------------------------- 存档
func load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	crystals = int(cfg.get_value("meta", "crystals", 0))
	meta_attack = int(cfg.get_value("meta", "meta_attack", 0))
	meta_hp = int(cfg.get_value("meta", "meta_hp", 0))
	meta_attack_speed = float(cfg.get_value("meta", "meta_attack_speed", 0.0))
	best_wave = int(cfg.get_value("meta", "best_wave", 0))


func save_game() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "crystals", crystals)
	cfg.set_value("meta", "meta_attack", meta_attack)
	cfg.set_value("meta", "meta_hp", meta_hp)
	cfg.set_value("meta", "meta_attack_speed", meta_attack_speed)
	cfg.set_value("meta", "best_wave", best_wave)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_error("存档写入失败：%s" % err)

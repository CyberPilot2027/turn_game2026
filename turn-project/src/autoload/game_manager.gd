extends Node
## 全局单例（Autoload: GameManager）
## 职责：局外成长(Meta) / 局内结算(In-Run) / 输入映射注册 / 存档读写

signal coins_changed(value: int)
signal souls_changed(value: int)
signal meta_changed()

const SAVE_PATH := "user://meta_save.cfg"

## 局外成长：每级加成
const ATK_PER_LEVEL := 2
const HP_PER_LEVEL := 12
const SPEED_PER_LEVEL := 6.0
const META_MAX_LEVEL := 10
const META_BASE_COST := 10
const META_COST_STEP := 12

# ---------------- 局外（跨局保留） ----------------
var souls: int = 0
var meta_attack_level: int = 0
var meta_hp_level: int = 0
var meta_speed_level: int = 0
var best_wave: int = 0
var total_runs: int = 0

# ---------------- 局内（重开时清空） ----------------
var run_coins: int = 0
var run_kills: int = 0
var run_wave: int = 1
var run_started: bool = false
var last_run_coins: int = 0  # 暂停/结束时保存的局内快照（可选继承）

func _ready() -> void:
	# 暂停时仍需响应（存档、信号）
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input_map()
	load_meta()

# ============================================================
# 输入映射（运行时注册，避免手写 project.godot 事件序列）
# ============================================================
func _setup_input_map() -> void:
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("move_up", [KEY_W, KEY_UP])
	_add_action("move_down", [KEY_S, KEY_DOWN])
	_add_action("toggle_pause", [KEY_ESCAPE])
	_add_action("toggle_auto", [KEY_F])
	_add_action("dash", [KEY_SHIFT])
	_add_action("interact", [KEY_E])
	_add_action("upgrade_1", [KEY_1])
	_add_action("upgrade_2", [KEY_2])
	_add_action("upgrade_3", [KEY_3])
	_add_action("weapon_switch", [KEY_Q, KEY_TAB])
	# 手柄 Start 也能暂停（文档 6.7 手柄支持）
	_add_joy_button("toggle_pause", JOY_BUTTON_START)

func _add_joy_button(action: StringName, button_index: int) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button_index
	if not InputMap.action_has_event(action, ev):
		InputMap.action_add_event(action, ev)

func _add_action(action: StringName, keycodes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for kc in keycodes:
		var ev := InputEventKey.new()
		ev.physical_keycode = kc
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)

# ============================================================
# 局外成长数值
# ============================================================
func attack_bonus() -> int:
	return meta_attack_level * ATK_PER_LEVEL

func hp_bonus() -> int:
	return meta_hp_level * HP_PER_LEVEL

func speed_bonus() -> float:
	return meta_speed_level * SPEED_PER_LEVEL

func meta_level(kind: String) -> int:
	match kind:
		"attack": return meta_attack_level
		"hp": return meta_hp_level
		"speed": return meta_speed_level
		"ad": return MetaAD.level
	return 0

## 局外 AD 的成本曲线：cost_base + floor(level / 10) × cost_per_10_levels
## 1000 级总投入约 5.5 万灵魂（旧的 10 + 12×level 在 1000 级会要 600 万）
func _ad_cost(level: int) -> int:
	var cfg: Dictionary = GameData.meta_cfg().get("meta", {})
	var base := int(cfg.get("cost_base", 5))
	var step := int(cfg.get("cost_per_10_levels", 1))
	return maxi(1, base + int(maxi(0, level) / 10) * step)

func meta_cost(kind: String) -> int:
	if kind == "ad":
		return _ad_cost(MetaAD.level)
	return META_BASE_COST + meta_level(kind) * META_COST_STEP

func meta_maxed(kind: String) -> bool:
	if kind == "ad":
		return MetaAD.level >= MetaAD.max_level()
	return meta_level(kind) >= META_MAX_LEVEL

## 消耗灵魂购买一级永久强化
func buy_meta(kind: String) -> bool:
	if meta_maxed(kind):
		return false
	var cost := meta_cost(kind)
	if souls < cost:
		return false
	souls -= cost
	match kind:
		"attack": meta_attack_level += 1
		"hp": meta_hp_level += 1
		"speed": meta_speed_level += 1
		"ad": MetaAD.add_level(1)
		_:
			souls += cost
			return false
	souls_changed.emit(souls)
	meta_changed.emit()
	save_meta()
	return true

# ============================================================
# 局内生命周期
# ============================================================
func start_run() -> void:
	run_coins = 0
	run_kills = 0
	run_wave = 1
	run_started = true
	last_run_coins = 0
	coins_changed.emit(run_coins)

func add_coins(value: int) -> void:
	run_coins += value
	coins_changed.emit(run_coins)

func spend_coins(value: int) -> bool:
	if run_coins < value:
		return false
	run_coins -= value
	coins_changed.emit(run_coins)
	return true

func register_kill() -> void:
	run_kills += 1

func set_wave(value: int) -> void:
	run_wave = value

## 玩家死亡：结算局外货币并返回摘要字典
func finish_run(wave: int) -> Dictionary:
	run_started = false
	last_run_coins = run_coins
	var earned := 5 + wave * 4 + run_kills
	souls += earned
	total_runs += 1
	if wave > best_wave:
		best_wave = wave
	souls_changed.emit(souls)
	save_meta()
	return {
		"wave": wave,
		"kills": run_kills,
		"coins": run_coins,
		"souls_earned": earned,
		"souls_total": souls,
		"best_wave": best_wave,
	}

# ============================================================
# 存档（局外成长永久保留）
# ============================================================
func save_meta() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "souls", souls)
	cfg.set_value("meta", "attack_level", meta_attack_level)
	cfg.set_value("meta", "hp_level", meta_hp_level)
	cfg.set_value("meta", "speed_level", meta_speed_level)
	cfg.set_value("meta", "ad_level", MetaAD.level)
	cfg.set_value("meta", "best_wave", best_wave)
	cfg.set_value("meta", "total_runs", total_runs)
	var err := cfg.save(SAVE_PATH)
	if err != OK:
		push_warning("存档写入失败: %s" % err)

func load_meta() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	souls = int(cfg.get_value("meta", "souls", 0))
	meta_attack_level = int(cfg.get_value("meta", "attack_level", 0))
	meta_hp_level = int(cfg.get_value("meta", "hp_level", 0))
	meta_speed_level = int(cfg.get_value("meta", "speed_level", 0))
	MetaAD.level = clampi(int(cfg.get_value("meta", "ad_level", 0)), 0, MetaAD.max_level())
	best_wave = int(cfg.get_value("meta", "best_wave", 0))
	total_runs = int(cfg.get_value("meta", "total_runs", 0))

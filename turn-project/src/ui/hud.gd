extends CanvasLayer
## HUD：生命 / 波次(类型) / 金币 / 灵魂 / 敌人数量 / 自动战斗 / 当前武器 + 波次横幅

@onready var hp_bar: ProgressBar = $TopLeft/Panel/VBox/HPBar
@onready var hp_label: Label = $TopLeft/Panel/VBox/HPLabel
@onready var wave_label: Label = $TopLeft/Panel/VBox/WaveLabel
@onready var coin_label: Label = $TopLeft/Panel/VBox/CoinLabel
@onready var soul_label: Label = $TopLeft/Panel/VBox/SoulLabel
@onready var enemy_label: Label = $TopLeft/Panel/VBox/EnemyLabel
@onready var auto_label: Label = $TopLeft/Panel/VBox/AutoLabel
@onready var weapon_label: Label = $TopLeft/Panel/VBox/WeaponLabel
@onready var crit_label: Label = $TopLeft/Panel/VBox/CritLabel
@onready var ad_label: Label = $TopLeft/Panel/VBox/ADLabel
@onready var banner: Label = $Banner
@onready var tips: Label = $Tips

var player: PlayerUnit = null
var _count_accum: float = 0.0
var _enemy_count: int = 0
var _banner_tween: Tween = null
var _weapon_index: int = -1
var _weapon_interval: float = -1.0
var _weapon_crit_rate: float = -1.0

func _ready() -> void:
	GameManager.souls_changed.connect(_on_souls_changed)
	GameManager.coins_changed.connect(set_coins)
	soul_label.text = "灵魂 %d" % GameManager.souls
	coin_label.text = "金币 0"
	wave_label.text = "波次 1"
	enemy_label.text = "场上敌人 0"
	auto_label.text = "自动战斗: 关 (F)"
	weapon_label.text = "武器 魔焰刃 · 近战 (右键)"
	crit_label.text = "暴击 20% ×3.0"
	ad_label.text = "局外 AD +%.1f (Lv.%d)" % [MetaAD.total_ad(), MetaAD.level]
	banner.modulate.a = 0.0
	tips.text = "WASD 移动　左键攻击　右键/Q 换武器　Shift 冲刺　F 自动战斗　E 找商人　ESC 暂停"

func bind_player(p: PlayerUnit) -> void:
	player = p
	if player:
		hp_bar.max_value = float(player.max_hp)
		hp_bar.value = float(player.current_hp)
		_set_auto_label(player.auto_battle)
		if not player.weapon_changed.is_connected(_on_weapon_changed):
			player.weapon_changed.connect(_on_weapon_changed)
		_on_weapon_changed(player.current_weapon())

func _process(delta: float) -> void:
	if player and is_instance_valid(player):
		hp_bar.max_value = float(player.max_hp)
		hp_bar.value = float(player.current_hp)
		hp_label.text = "生命 %d / %d" % [player.current_hp, player.max_hp]
		_set_auto_label(player.auto_battle)
		_refresh_weapon_text()
	_count_accum += delta
	if _count_accum >= 0.25:
		_count_accum = 0.0
		_enemy_count = 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e):
				_enemy_count += 1
		enemy_label.text = "场上敌人 %d" % _enemy_count

func set_wave(wave: int, kind: String = "Normal") -> void:
	var suffix := ""
	match kind:
		"Elite":
			suffix = " · 精英"
		"Boss":
			suffix = " · BOSS"
	wave_label.text = "波次 %d%s" % [wave, suffix]
	wave_label.modulate = Color(1.0, 0.72, 0.35) if kind == "Elite" else (
		Color(1.0, 0.45, 0.4) if kind == "Boss" else Color(1, 1, 1))

func set_coins(coins: int) -> void:
	coin_label.text = "金币 %d" % coins

func set_enemy_count(n: int) -> void:
	_enemy_count = n
	enemy_label.text = "场上敌人 %d" % n

## 武器切换指示：名称 + 类型 + 实际伤害/攻击间隔（攻速升级后无需切枪也会刷新）
func _on_weapon_changed(_weapon: WeaponData) -> void:
	_refresh_weapon_text(true)

func _refresh_weapon_text(force: bool = false) -> void:
	if player == null or not is_instance_valid(player):
		return
	var wm: WeaponManager = player.weapon_manager
	if wm == null:
		return
	var interval := wm.current_interval()
	var rate := wm.crit_rate_for()
	if not force and wm.current_index == _weapon_index and absf(interval - _weapon_interval) < 0.001 \
			and absf(rate - _weapon_crit_rate) < 0.0005:
		return
	var w := wm.get_current()
	if w == null:
		return
	_weapon_index = wm.current_index
	_weapon_interval = interval
	_weapon_crit_rate = rate
	weapon_label.text = "武器 %s · %s · %d 伤害 / %.2fs (右键/Q)" % [
		w.display_name, _kind_cn(w.weapon_type), player.weapon_damage_for(w.damage), interval]
	weapon_label.modulate = w.icon_color.lightened(0.25)
	# v7.6 当前武器的暴击面板（刀 20%/3.0、弓与激光 5%/2.0、1.5）
	crit_label.text = "暴击 %d%% ×%.1f" % [int(round(rate * 100.0)), wm.crit_mult_for()]
	crit_label.modulate = Color(1.0, 0.85, 0.35) if rate > 0.0 else Color(0.66, 0.7, 0.78)

func _kind_cn(weapon_type: String) -> String:
	match weapon_type:
		"Bow":
			return "中远程"
		"Laser":
			return "远程"
		_:
			return "近战"

func _set_auto_label(enabled: bool) -> void:
	auto_label.text = "自动战斗: %s (F)" % ("开" if enabled else "关")
	auto_label.modulate = Color(0.5, 1.0, 0.7) if enabled else Color(0.85, 0.88, 0.95)

func _on_souls_changed(souls: int) -> void:
	soul_label.text = "灵魂 %d" % souls

## 波次/精英/Boss 横幅（缩放 + 渐隐，可指定文本颜色）
func show_banner(text: String, color: Color = Color(1, 1, 1)) -> void:
	banner.text = text
	banner.modulate = Color(color.r, color.g, color.b, 0.0)
	banner.scale = Vector2(0.85, 0.85)
	banner.pivot_offset = banner.size * 0.5
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_property(banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.chain().tween_property(banner, "modulate:a", 0.0, 0.5).set_delay(1.1)

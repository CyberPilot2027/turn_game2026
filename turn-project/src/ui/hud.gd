extends CanvasLayer
## HUD：生命 / 波次 / 金币 / 灵魂 / 敌人数量 / 自动战斗状态 + 波次横幅

@onready var hp_bar: ProgressBar = $TopLeft/Panel/VBox/HPBar
@onready var hp_label: Label = $TopLeft/Panel/VBox/HPLabel
@onready var wave_label: Label = $TopLeft/Panel/VBox/WaveLabel
@onready var coin_label: Label = $TopLeft/Panel/VBox/CoinLabel
@onready var soul_label: Label = $TopLeft/Panel/VBox/SoulLabel
@onready var enemy_label: Label = $TopLeft/Panel/VBox/EnemyLabel
@onready var auto_label: Label = $TopLeft/Panel/VBox/AutoLabel
@onready var banner: Label = $Banner
@onready var tips: Label = $Tips

var player: PlayerUnit = null
var _count_accum: float = 0.0
var _enemy_count: int = 0
var _banner_tween: Tween = null

func _ready() -> void:
	GameManager.souls_changed.connect(_on_souls_changed)
	GameManager.coins_changed.connect(set_coins)
	soul_label.text = "灵魂 %d" % GameManager.souls
	coin_label.text = "金币 0"
	wave_label.text = "波次 1"
	enemy_label.text = "场上敌人 0"
	auto_label.text = "自动战斗: 关 (F)"
	banner.modulate.a = 0.0
	tips.text = "WASD 移动　Shift 冲刺　F 自动战斗　1/2/3 购买升级　ESC 暂停"

func bind_player(p: PlayerUnit) -> void:
	player = p
	if player:
		hp_bar.max_value = float(player.max_hp)
		hp_bar.value = float(player.current_hp)
		_set_auto_label(player.auto_battle)

func _process(delta: float) -> void:
	if player and is_instance_valid(player):
		hp_bar.max_value = float(player.max_hp)
		hp_bar.value = float(player.current_hp)
		hp_label.text = "生命 %d / %d" % [player.current_hp, player.max_hp]
		_set_auto_label(player.auto_battle)
	_count_accum += delta
	if _count_accum >= 0.25:
		_count_accum = 0.0
		_enemy_count = 0
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e):
				_enemy_count += 1
		enemy_label.text = "场上敌人 %d" % _enemy_count

func set_wave(wave: int) -> void:
	wave_label.text = "波次 %d" % wave

func set_coins(coins: int) -> void:
	coin_label.text = "金币 %d" % coins

func set_enemy_count(n: int) -> void:
	_enemy_count = n
	enemy_label.text = "场上敌人 %d" % n

func _set_auto_label(enabled: bool) -> void:
	auto_label.text = "自动战斗: %s (F)" % ("开" if enabled else "关")
	auto_label.modulate = Color(0.5, 1.0, 0.7) if enabled else Color(0.85, 0.88, 0.95)

func _on_souls_changed(souls: int) -> void:
	soul_label.text = "灵魂 %d" % souls

## 波次横幅（缩放 + 渐隐）
func show_banner(text: String) -> void:
	banner.text = text
	banner.modulate = Color(1, 1, 1, 0)
	banner.scale = Vector2(0.85, 0.85)
	banner.pivot_offset = banner.size * 0.5
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.set_parallel(true)
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_property(banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_banner_tween.chain().tween_property(banner, "modulate:a", 0.0, 0.5).set_delay(1.1)

extends Node2D
## 主场景：波次生成、经济结算、面板编排。
## 子节点全部在代码里创建，.tscn 只保留一个挂脚本的根节点，减少手写场景出错的可能。

const PLAYER_SCENE := preload("res://scenes/units/player.tscn")
const ENEMY_SCENE := preload("res://scenes/units/enemy.tscn")

var player: PlayerUnit = null

var _enemies_root: Node2D
var _pickups_root: Node2D
var _fx_root: Node2D
var _hud: Hud
var _upgrade_panel: UpgradePanel
var _game_over_panel: GameOverPanel
var _spawn_timer: Timer

var _rng := RandomNumberGenerator.new()
var _spawn_left: int = 0
var _wave_running: bool = false
var _run_over: bool = false
var _pending_offers: Array[UpgradeData] = []


func _ready() -> void:
	_rng.randomize()
	GameManager.start_run()
	_build_layers()
	_spawn_player()
	_build_ui()
	_start_wave(1)


func _build_layers() -> void:
	_pickups_root = Node2D.new()
	_pickups_root.name = "Pickups"
	_pickups_root.z_index = 1
	add_child(_pickups_root)

	_enemies_root = Node2D.new()
	_enemies_root.name = "Enemies"
	_enemies_root.z_index = 2
	add_child(_enemies_root)

	_fx_root = Node2D.new()
	_fx_root.name = "Fx"
	_fx_root.z_index = 6
	add_child(_fx_root)

	_spawn_timer = Timer.new()
	_spawn_timer.name = "SpawnTimer"
	_spawn_timer.one_shot = false
	_spawn_timer.wait_time = 0.45
	_spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	add_child(_spawn_timer)


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate() as PlayerUnit
	if player == null:
		push_error("玩家场景加载失败：res://scenes/units/player.tscn")
		return
	player.position = get_viewport_rect().size * 0.5
	player.z_index = 3
	player.died.connect(_on_player_died)
	add_child(player)


func _build_ui() -> void:
	_hud = Hud.new()
	add_child(_hud)
	_hud.upgrade_requested.connect(_on_upgrade_requested)

	_upgrade_panel = UpgradePanel.new()
	add_child(_upgrade_panel)
	_upgrade_panel.option_chosen.connect(_on_upgrade_option_chosen)
	_upgrade_panel.dismissed.connect(_on_upgrade_dismissed)

	_game_over_panel = GameOverPanel.new()
	add_child(_game_over_panel)
	_game_over_panel.restart_requested.connect(_on_restart_requested)

	Events.damage_dealt.connect(_on_damage_dealt)


# ---------------------------------------------------------------- 波次
func _start_wave(wave_number: int) -> void:
	if _run_over:
		return
	_wave_running = true
	GameManager.wave = wave_number
	Events.wave_changed.emit(wave_number)

	var first := GameManager.balance_value("wave_first_count", 4.0)
	var growth := GameManager.balance_value("wave_count_growth", 2.0)
	var cap := int(GameManager.balance_value("wave_max_count", 26.0))
	var count := int(round(first + float(wave_number - 1) * growth))
	_spawn_left = clampi(count, 1, cap)

	_spawn_timer.wait_time = maxf(GameManager.balance_value("wave_spawn_interval", 0.45), 0.05)
	_spawn_timer.start()
	_hud.show_banner("第 %d 波" % wave_number)


func _on_spawn_timer_timeout() -> void:
	if _run_over:
		return
	if _spawn_left <= 0:
		_spawn_timer.stop()
		return
	_spawn_left -= 1
	_spawn_enemy()
	if _spawn_left <= 0:
		_spawn_timer.stop()


func _spawn_enemy() -> void:
	var stats := EnemyLibrary.pick(_rng, GameManager.wave)
	if stats == null:
		push_warning("没有可用的敌人原型，请检查 data/enemies/*.tres")
		return
	var enemy := ENEMY_SCENE.instantiate() as EnemyUnit
	if enemy == null:
		push_error("敌人场景加载失败：res://scenes/units/enemy.tscn")
		return
	enemy.configure(stats, GameManager.wave)

	var margin := GameManager.balance_value("spawn_margin", 60.0)
	var half := get_viewport_rect().size * 0.5
	var angle := _rng.randf_range(0.0, TAU)
	var dir := Vector2(cos(angle), sin(angle))
	# 沿方向取"屏幕矩形边框 + 余量"上的交点，敌人始终从画面外走进来。
	var limit_x := (half.x + margin) / maxf(absf(dir.x), 0.001)
	var limit_y := (half.y + margin) / maxf(absf(dir.y), 0.001)
	enemy.position = half + dir * minf(limit_x, limit_y)
	enemy.z_index = 2
	enemy.died.connect(_on_enemy_died)
	_enemies_root.add_child(enemy)


func _alive_enemy_count() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		if node.get("_dead") == true:
			continue
		count += 1
	return count


func _on_enemy_died(unit: Unit) -> void:
	if unit == null:
		return
	GameManager.kills += 1
	_drop_coin(unit.global_position, unit.gold_reward)
	_check_wave_cleared()


func _check_wave_cleared() -> void:
	if not _wave_running or _run_over:
		return
	if _spawn_left > 0 or _alive_enemy_count() > 0:
		return

	_wave_running = false
	var base := GameManager.balance_value("wave_clear_gold_base", 5.0)
	var growth := GameManager.balance_value("wave_clear_gold_growth", 2.0)
	var bonus := int(round(base + float(GameManager.wave) * growth))
	GameManager.add_gold(bonus)
	Events.wave_cleared.emit(GameManager.wave, bonus)
	_hud.show_banner("第 %d 波清除　+%d 金币" % [GameManager.wave, bonus])

	await get_tree().create_timer(GameManager.balance_value("wave_break_time", 1.6)).timeout
	# 玩家可能在波次间歇打开升级面板（树被暂停），等恢复后再开下一波。
	while get_tree().paused:
		await get_tree().create_timer(0.2).timeout
	if _run_over:
		return
	_start_wave(GameManager.wave + 1)


# ---------------------------------------------------------------- 掉落与飘字
func _drop_coin(pos: Vector2, value: int) -> void:
	var coin := CoinPickup.new()
	coin.value = maxi(value, 1)
	coin.position = pos + Vector2(_rng.randf_range(-12.0, 12.0), _rng.randf_range(-12.0, 12.0))
	_pickups_root.add_child(coin)


func _on_damage_dealt(world_position: Vector2, amount: float, is_crit: bool) -> void:
	if _fx_root == null:
		return
	var number := DamageNumber.new()
	number.position = world_position + Vector2(_rng.randf_range(-9.0, 9.0), 0.0)
	number.setup(amount, is_crit)
	_fx_root.add_child(number)


# ---------------------------------------------------------------- 升级
func _on_upgrade_requested() -> void:
	if _run_over or _upgrade_panel.is_open():
		return
	var offers := UpgradeLibrary.roll(_rng, 3)
	if offers.is_empty():
		push_warning("升级池为空，请检查 data/upgrades/*.tres")
		return
	_pending_offers = offers
	_upgrade_panel.open(_pending_offers, GameManager.upgrade_cost(), GameManager.gold)
	get_tree().paused = true


func _on_upgrade_option_chosen(index: int) -> void:
	if index < 0 or index >= _pending_offers.size():
		return
	var price := GameManager.upgrade_cost()
	if not GameManager.try_spend_gold(price):
		_close_upgrade_panel()
		return
	GameManager.register_upgrade_purchase()
	if player != null and is_instance_valid(player):
		player.apply_upgrade(_pending_offers[index])
	_hud.show_banner(_pending_offers[index].title)
	_close_upgrade_panel()


func _on_upgrade_dismissed() -> void:
	_close_upgrade_panel()


func _close_upgrade_panel() -> void:
	_upgrade_panel.close()
	_pending_offers.clear()
	get_tree().paused = false
	_hud.refresh()


# ---------------------------------------------------------------- 结算
func _on_player_died(_unit: Unit) -> void:
	if _run_over:
		return
	_run_over = true
	_wave_running = false
	_spawn_timer.stop()

	var summary := GameManager.end_run()
	_game_over_panel.open(summary)
	_hud.show_banner("你倒下了……")
	get_tree().paused = true


func _on_restart_requested() -> void:
	get_tree().paused = false
	GameManager.start_run()
	get_tree().reload_current_scene()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_SPACE or key_event.keycode == KEY_U:
		_on_upgrade_requested()
		get_viewport().set_input_as_handled()


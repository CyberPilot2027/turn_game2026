extends Node
## 无头冒烟测试：波次推进 → 购买升级 → 玩家死亡结算 → 存档落盘。
## 用法：Godot --headless --path <项目目录> res://tests/smoke_test.tscn
## 它把 Main 作为子节点跑起来，因此自动加载（Events / GameManager）依然有效。

const MAIN_SCENE := preload("res://scenes/main/main.tscn")

var _main: Node
var _damage_events: int = 0


func _ready() -> void:
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	Events.damage_dealt.connect(_on_damage_dealt)
	_run()


func _on_damage_dealt(_world_position: Vector2, _amount: float, _is_crit: bool) -> void:
	_damage_events += 1


func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	_dump("开局 3 秒")

	await get_tree().create_timer(8.0).timeout
	_dump("开局 11 秒（自动攻击应已发生）")

	# 1) 直接清场，验证"敌人清空 → 波次奖励 → 下一波"
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.take_damage(99999.0)
	await get_tree().create_timer(2.6).timeout
	_dump("清场 2.6 秒后")

	# 2) 验证三选一升级面板与扣费
	GameManager.add_gold(999)
	_main.call("_on_upgrade_requested")
	var panel = _main.get("_upgrade_panel")
	print("[SMOKE] 升级面板打开=%s 暂停=%s" % [panel.is_open(), get_tree().paused])
	var gold_before := GameManager.gold
	_main.call("_on_upgrade_option_chosen", 0)
	var player := _main.get("player") as PlayerUnit
	print("[SMOKE] 升级后 金币 %d -> %d, 攻击=%.1f 攻速=%.2f 范围=%.0f 暴击=%.0f%% 生命=%.1f/%s" % [
		gold_before,
		GameManager.gold,
		player.damage,
		player.attack_interval,
		player.attack_range,
		player.crit_chance * 100.0,
		player.current_hp,
		str(ceil(player.max_hp)),
	])
	print("[SMOKE] 关闭后暂停=%s" % get_tree().paused)

	# 3) 验证死亡结算与存档
	if player != null and is_instance_valid(player):
		player.take_damage(999999.0)
	await get_tree().create_timer(0.4).timeout
	print("[SMOKE] 结算：run_active=%s 暂停=%s 结晶=%d 最佳波次=%d" % [
		GameManager.run_active,
		get_tree().paused,
		GameManager.crystals,
		GameManager.best_wave,
	])
	print("[SMOKE] 存档存在=%s" % FileAccess.file_exists(GameManager.SAVE_PATH))
	print("[SMOKE] DONE")
	get_tree().quit()


func _dump(tag: String) -> void:
	var player := get_tree().get_first_node_in_group("player") as PlayerUnit
	var hp_text := "-"
	if player != null and is_instance_valid(player):
		hp_text = "%.0f/%.0f" % [player.current_hp, player.max_hp]
	print("[SMOKE] %s | 波次=%d 金币=%d 击杀=%d 场上敌人=%d 玩家生命=%s 伤害事件=%d 暂停=%s" % [
		tag,
		GameManager.wave,
		GameManager.gold,
		GameManager.kills,
		get_tree().get_nodes_in_group("enemies").size(),
		hp_text,
		_damage_events,
		str(get_tree().paused),
	])

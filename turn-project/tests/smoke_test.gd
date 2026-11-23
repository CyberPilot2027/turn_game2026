extends Node
## 冒烟测试：加载 main.tscn，按秒推进并记录关键状态，验证"波次/战斗/购买/暂停/结算"闭环
## 运行：godot --headless --path . res://tests/smoke_test.tscn
## 日志：user://smoke_log.txt（逐行 flush，headless 下 stdout 是块缓冲，直接 print 看不到）
##
## 注意：process_mode = ALWAYS。玩家死亡时 main 会 get_tree().paused = true，
## 若测试节点是 PAUSABLE 就会被一起冻结、永远退不出去（这正是上一版"卡死"的原因）。

const MAIN_SCENE := "res://scenes/main.tscn"
const LOG_PATH := "user://smoke_log.txt"
const MAX_SECONDS := 65.0
const DEATH_WAIT := 2.5

var main: Node = null

var _log: FileAccess = null
var _elapsed: float = 0.0
var _accum: float = 0.0
var _step: int = 0

var _did_pause_check: bool = false
var _did_purchase: bool = false
var _did_auto_battle: bool = false
var _did_shake_check: bool = false
var _did_speed_check: bool = false
var _death_at: float = -1.0
var _finished: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(main)
	note("=== smoke test start ===")
	note("player scene loaded, wave=%d" % _wave())

func note(msg: String) -> void:
	var line := "[%5.1fs] %s" % [_elapsed, msg]
	print(line)
	if _log:
		_log.store_line(line)
		_log.flush()

func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if _elapsed >= MAX_SECONDS:
		note("watchdog: %.1fs 上限到达" % MAX_SECONDS)
		_finish("watchdog")
		return

	# 玩家死亡 → main 暂停整棵树并弹结算：这是预期行为，记录后收尾
	if get_tree().paused:
		if _death_at < 0.0:
			_death_at = _elapsed
			var rs: CanvasLayer = main.get("run_summary")
			note("检测到暂停（死亡结算） run_summary.visible=%s" % str(rs.visible))
			note("结算文本: %s" % _summary_text(rs))
			_check_meta_growth()
		elif _elapsed - _death_at >= DEATH_WAIT:
			_finish("player_died")
		return

	_accum += delta
	if _accum < 1.0:
		return
	_accum = 0.0
	_step += 1
	_report()
	_actions()
	if _step >= 60:
		_finish("max_steps")

# ------------------------------------------------------------
func _report() -> void:
	var enemies := 0
	var nearest := 999999.0
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e is UnitBase and (e as UnitBase).alive:
			enemies += 1
			var d: float = (e as UnitBase).global_position.distance_to(main.get("player").global_position)
			nearest = minf(nearest, d)
	var p = main.get("player")
	note("t=%2ds wave=%d pending=%d enemies=%d(最近%.0fpx) pickups=%d coins=%d kills=%d hp=%d/%d dmg=%d" % [
		_step, _wave(), int(main.get("pending_spawns")), enemies, nearest,
		get_tree().get_nodes_in_group("pickups").size(),
		GameManager.run_coins, GameManager.run_kills,
		p.current_hp, p.max_hp, p.damage,
	])

func _actions() -> void:
	# 暂停 / 恢复
	if _step == 2 and not _did_pause_check:
		_did_pause_check = true
		var pm = main.get("pause_manager")
		pm.pause_game()
		note("pause_game -> paused=%s menu_visible=%s bgm_ducked=%s vol=%.1fdB" % [
			str(get_tree().paused), str(main.get_node("PauseMenu").visible),
			str(SfxManager.is_bgm_ducked()), SfxManager.bgm_volume_db()])
		pm.resume_game()
		note("resume_game -> paused=%s menu_visible=%s bgm_ducked=%s vol=%.1fdB" % [
			str(get_tree().paused), str(main.get_node("PauseMenu").visible),
			str(SfxManager.is_bgm_ducked()), SfxManager.bgm_volume_db()])
	# 相机震动（打击感）验证：注入 trauma 后应看到非零 offset，并在约 1s 内衰减回 0
	if _step == 3 and not _did_shake_check:
		_did_shake_check = true
		_check_camera_shake()
	# 购买第一张升级卡
	if _step == 4 and not _did_purchase:
		_did_purchase = true
		GameManager.add_coins(60)
		var panel = main.get("upgrade_panel")
		var card: Dictionary = panel.card_at(0)
		note("购买前 coins=%d card=%s(%s) cost=%d" % [
			GameManager.run_coins, String(card.get("title", "?")),
			String(card.get("stat", "?")), panel.current_cost(card)])
		panel._on_card_pressed(0)
		note("购买后 coins=%d 玩家伤害=%d 已购升级=%d" % [
			GameManager.run_coins, main.get("player").damage,
			main.get("player").upgrades_taken])
	# 打开自动战斗，让角色自己跑，观察波次推进
	if _step == 6 and not _did_auto_battle:
		_did_auto_battle = true
		main.get("player").set_auto_battle(true)
		note("自动战斗已开启")
	# 同型敌人速度浮动 ±8% 验证（按 行为/碰撞半径/攻击距离 归组当作"同型"代理）
	if _step % 5 == 0 and not _did_speed_check:
		_did_speed_check = _check_speed_variance()

# ------------------------------------------------------------
## 相机震动：注入 trauma 后应立即产生非零 offset，并在 ~1s 内衰减归零
func _check_camera_shake() -> void:
	var p = main.get("player")
	var cam := p.get_node_or_null("Camera2D") as Camera2D
	if cam == null:
		note("相机震动: 未找到 Camera2D")
		return
	cam.shake(0.6)
	await get_tree().process_frame
	note("相机震动: shake(0.6) -> trauma=%.2f offset=(%.2f, %.2f)" % [
		cam.trauma, cam.offset.x, cam.offset.y])
	await get_tree().create_timer(1.0, true).timeout
	if is_instance_valid(cam):
		note("相机震动: 1s 后 trauma=%.3f offset=(%.2f, %.2f)" % [
			cam.trauma, cam.offset.x, cam.offset.y])

## 同型敌人速度浮动：同组内相对均值的离差应落在 ±8% 附近
func _check_speed_variance() -> bool:
	var groups := {}
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (is_instance_valid(e) and e is UnitBase):
			continue
		var u := e as UnitBase
		if not u.alive:
			continue
		var sig := "%s|%.0f|%.0f" % [u.behavior, u.body_radius, u.attack_range]
		if not groups.has(sig):
			groups[sig] = []
		(groups[sig] as Array).append(u.move_speed)
	var best: Array = []
	for _sig in groups:
		if (groups[_sig] as Array).size() > best.size():
			best = groups[_sig]
	if best.size() < 2:
		return false
	var lo := INF
	var hi := -INF
	var sum := 0.0
	for s in best:
		lo = minf(lo, float(s))
		hi = maxf(hi, float(s))
		sum += float(s)
	var mean := sum / float(best.size())
	note("同型敌人速度: n=%d min=%.1f max=%.1f 均值=%.1f 离差=%+.1f%%/%+.1f%% (预期 ±8%%)" % [
		best.size(), lo, hi, mean,
		(lo - mean) / mean * 100.0, (hi - mean) / mean * 100.0])
	return true

func _wave() -> int:
	return int(main.get("wave")) if main else 0

## 局外成长：确认灵魂入账、可购买、可持久化
func _check_meta_growth() -> void:
	note("局外: souls=%d attack_lv=%d hp_lv=%d 加成(atk/hp/spd)=%d/%d/%.0f 最佳波=%d 总局数=%d" % [
		GameManager.souls, GameManager.meta_attack_level, GameManager.meta_hp_level,
		GameManager.attack_bonus(), GameManager.hp_bonus(), GameManager.speed_bonus(),
		GameManager.best_wave, GameManager.total_runs,
	])
	var cost := GameManager.meta_cost("attack")
	if GameManager.meta_maxed("attack") or GameManager.souls < cost:
		note("局外购买跳过（attack 已满级或灵魂不足，需 %d）" % cost)
		return
	var lv := GameManager.meta_attack_level
	var ok := GameManager.buy_meta("attack")
	note("buy_meta('attack')=%s level %d->%d souls=%d 存档=%s" % [
		str(ok), lv, GameManager.meta_attack_level, GameManager.souls,
		str(FileAccess.file_exists(GameManager.SAVE_PATH)),
	])

func _summary_text(rs: CanvasLayer) -> String:
	var lbl := rs.get_node_or_null("Center/Panel/VBox/Stats") as Label
	return lbl.text.replace("\n", " | ") if lbl else "<none>"

func _finish(reason: String) -> void:
	if _finished:
		return
	_finished = true
	note("=== smoke test end (%s) ===" % reason)
	note("unpause=%s -> quit" % str(get_tree().paused))
	if _log:
		_log.flush()
		_log.close()
		_log = null
	get_tree().paused = false
	get_tree().quit()


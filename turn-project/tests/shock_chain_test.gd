extends Node
## 感电传导自检（v7.8）
## 运行：godot --headless --path . res://tests/shock_chain_test.tscn
## 退出码：0 = 全部通过，1 = 有断言失败
## 日志：user://shock_chain_test_log.txt
##
## 覆盖：
##   1. laser.tres 的 5 个感电字段
##   2. 概率 0 不感电 / 概率 1 感电 + 主目标电弧
##   3. 链几何：60px 内最近敌人，伤害 5 → 3 → 2
##   4. 链断裂 / 已感电跳过 / 最多 max_jumps 跳
##   5. Boss 链尾排除 + Boss 中间点时长 0.8 × 0.4
##   6. 电弧 FX 的 a/b 与真实起止点一致
##   7. 感电定身：单位 / 状态机 / 玩家武器入口
##   8. 武器伤害乘区不双乘（10 → 6 → 4）
##   9. 激光每个穿透目标各自起链（3 条链）

const MAIN_SCENE := "res://scenes/main.tscn"
const ENEMY_SCENE := "res://scenes/units/enemy.tscn"
const LOG_PATH := "user://shock_chain_test_log.txt"

var _log: FileAccess = null
var _fails: int = 0
var _main: Node = null
var _player: PlayerUnit = null
var _mgr: WeaponManager = null
var _laser: LaserWeapon = null
var _laser_saved: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	note("=== shock chain test start ===")

	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().physics_frame

	_player = _main.get("player") as PlayerUnit
	_mgr = _player.weapon_manager if _player != null else null
	_laser = _mgr.laser if _mgr != null else null
	ok(_player != null, "main 场景生成了玩家")
	ok(_mgr != null, "玩家身上有 WeaponManager")
	ok(_laser != null, "WeaponManager 装配了 LaserWeapon")
	_save_laser()
	await _freeze_combat()

	if _player != null and _mgr != null and _laser != null:
		_check_data()
		await _check_trigger()
		await _check_chain_geometry()
		await _check_chain_rules()
		await _check_boss()
		await _check_status()
		await _check_multiplier()
		await _check_laser_all()
		await _cleanup()

	note("=== shock chain test end：%s（失败 %d 项）===" % [
		"通过" if _fails == 0 else "失败", _fails])
	if _log != null:
		_log.flush()
		_log.close()
		_log = null
	_restore_laser()
	HitStop.reset()
	get_tree().paused = false
	get_tree().quit(0 if _fails == 0 else 1)

# ------------------------------------------------------------
func note(msg: String) -> void:
	print(msg)
	if _log != null:
		_log.store_line(msg)
		_log.flush()

func ok(cond: bool, msg: String) -> void:
	if cond:
		note("  [OK] " + msg)
		return
	_fails += 1
	note("  [FAIL] " + msg)

func _freeze_combat() -> void:
	var timer := _main.get_node_or_null("SpawnTimer") as Timer
	if timer != null:
		timer.stop()
	var brk := _main.get_node_or_null("BreakTimer") as Timer
	if brk != null:
		brk.stop()
	_player.set_auto_battle(false)
	_mgr.suppressed = false
	await _clear_enemies()

func _clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _units_root() -> Node2D:
	var root := _main.get("units_root") as Node2D
	if root == null:
		root = _main.get_node_or_null("Units") as Node2D
	return root

func _spawn_dummy(pos: Vector2, hp: int, boss: bool = false) -> UnitBase:
	var e: UnitBase = (load(ENEMY_SCENE) as PackedScene).instantiate()
	e.max_hp = hp
	e.damage = 0
	e.move_speed = 0.0
	e.attack_range = 1.0
	e.attack_cooldown = 999.0
	e.detect_range = 0.0
	e.body_radius = 24.0 if boss else 16.0
	e.is_boss = boss
	e.display_name = "测试Boss" if boss else "测试木桩"
	e.behavior = "melee"
	_units_root().add_child(e)
	e.global_position = pos
	e.set_physics_process(false)
	var sm := e.get_node_or_null("StateMachine") as UnitStateMachine
	if sm != null:
		sm.set_physics_process(false)
	return e

func _fx_group(group: String) -> Array:
	return get_tree().get_nodes_in_group(group)

func _fx_new(before: Array, group: String) -> Array:
	var out: Array = []
	for n in _fx_group(group):
		if not before.has(n):
			out.append(n)
	return out

func _save_laser() -> void:
	var d: WeaponData = WeaponManager.WEAPONS[2]
	_laser_saved = {
		"shock_chance": d.shock_chance,
		"shock_duration": d.shock_duration,
		"chain_radius": d.chain_radius,
		"chain_max_jumps": d.chain_max_jumps,
		"chain_falloff": d.chain_falloff,
	}

func _reset_laser() -> void:
	var d: WeaponData = WeaponManager.WEAPONS[2]
	d.shock_chance = float(_laser_saved.get("shock_chance", 0.25))
	d.shock_duration = float(_laser_saved.get("shock_duration", 0.8))
	d.chain_radius = float(_laser_saved.get("chain_radius", 60.0))
	d.chain_max_jumps = int(_laser_saved.get("chain_max_jumps", 2))
	d.chain_falloff = float(_laser_saved.get("chain_falloff", 0.6))
	_mgr.select_weapon(2)

func _restore_laser() -> void:
	_reset_laser()

func _reset_player_combat() -> void:
	# v7.6：链伤害做精确断言 —— 关掉武器暴击、局外 AD 归零
	CritSystem.enabled = false
	MetaAD.level = 0
	_player.clear_shock()
	_player.crit_chance = 0.0
	_player.lifesteal = 0.0
	_player.armor = 0.0
	_player.weapon_damage_bonus = 0
	_player.recoil = Vector2.ZERO
	_player.slow_mult = 1.0
	_player._slow_left = 0.0
	_player._apply_speed_cap()
	_mgr.damage_mult = 1.0
	_mgr.range_mult = 1.0
	_mgr.rate_bonus = 0.0
	_mgr.suppressed = false
	_mgr.set("_cooldown", 0.0)


# ------------------------------------------------------------
# 1. 数据
# ------------------------------------------------------------
func _check_data() -> void:
	var d: WeaponData = load("res://src/weapons/data/laser.tres")
	ok(d != null, "laser.tres 可加载")
	if d == null:
		return
	ok(is_equal_approx(d.shock_chance, 0.25), "shock_chance = 0.25（实际 %.2f）" % d.shock_chance)
	ok(is_equal_approx(d.shock_duration, 0.8), "shock_duration = 0.8（实际 %.2f）" % d.shock_duration)
	ok(is_equal_approx(d.chain_radius, 60.0), "chain_radius = 60（实际 %.1f）" % d.chain_radius)
	ok(d.chain_max_jumps == 2, "chain_max_jumps = 2（实际 %d）" % d.chain_max_jumps)
	ok(is_equal_approx(d.chain_falloff, 0.6), "chain_falloff = 0.6（实际 %.2f）" % d.chain_falloff)

# ------------------------------------------------------------
# 2. 概率触发
# ------------------------------------------------------------
func _check_trigger() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	var d: WeaponData = _mgr.get_current()
	d.chain_max_jumps = 0
	d.shock_chance = 0.0
	var dummy := _spawn_dummy(_player.global_position + Vector2(280.0, 0.0), 100)
	var fx0 := _fx_group("fx_zap")
	var hit0: bool = _laser._apply_shock(dummy, d, 5)
	ok(not hit0, "概率 0：_apply_shock 返回 false")
	ok(not dummy.is_shocked(), "概率 0：目标没有感电")
	ok(_fx_new(fx0, "fx_zap").is_empty(), "概率 0：没有主目标电弧")

	d.shock_chance = 1.0
	var fx1 := _fx_group("fx_zap")
	var hit1: bool = _laser._apply_shock(dummy, d, 5)
	ok(hit1, "概率 1：_apply_shock 返回 true")
	ok(dummy.is_shocked(), "概率 1：目标感电")
	ok(absf(dummy.shock_left - 0.8) < 0.001, "感电时长 = 0.8s（实际 %.2f）" % dummy.shock_left)
	ok(not _fx_new(fx1, "fx_zap").is_empty(), "概率 1：生成主目标电弧")
	dummy.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 3. 链几何 + 伤害衰减
# ------------------------------------------------------------
func _check_chain_geometry() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	var host := _units_root()
	var p := _player.global_position
	var from := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var b := _spawn_dummy(from.global_position + Vector2(50.0, 0.0), 100)
	var c := _spawn_dummy(b.global_position + Vector2(50.0, 0.0), 100)
	var fx0 := _fx_group("fx_zap_chain")
	var hits: Array[Vector2] = ShockStatus.chain(host, from, 5, _player, 60.0, 2, 0.6)
	ok(hits.size() == 2, "2 跳链命中 2 个目标（实际 %d）" % hits.size())
	ok(from.current_hp == 100, "起点不受伤（实际 %d/100）" % from.current_hp)
	ok(b.current_hp == 97, "第 1 跳 5 × 0.6 = 3 伤害（实际 %d/100）" % b.current_hp)
	ok(c.current_hp == 98, "第 2 跳 5 × 0.6² ≈ 2 伤害（实际 %d/100）" % c.current_hp)
	ok(b.is_shocked() and c.is_shocked(), "链上目标必定感电")
	ok(absf(b.shock_left - 0.8) < 0.001, "链目标感电时长 = 0.8s（实际 %.2f）" % b.shock_left)
	var chains := _fx_new(fx0, "fx_zap_chain")
	ok(chains.size() == 2, "生成 2 条链电弧（实际 %d）" % chains.size())

	# FX = 判定的回放：每条折线的 a/b 必须等于真实 from→b / b→c
	var host_2d := host as Node2D
	var matched := 0
	for fx in chains:
		var a: Vector2 = host_2d.to_global(fx.get("a"))
		var bp: Vector2 = host_2d.to_global(fx.get("b"))
		if a.distance_to(from.global_position) < 1.0 and bp.distance_to(b.global_position) < 1.0:
			matched += 1
		elif a.distance_to(b.global_position) < 1.0 and bp.distance_to(c.global_position) < 1.0:
			matched += 1
	ok(matched == 2, "电弧 a/b 与真实起止点一致（匹配 %d/2）" % matched)
	for e in [from, b, c]:
		e.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------
# 4. 链断裂 / 已感电跳过 / 最多跳数
# ------------------------------------------------------------
func _check_chain_rules() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	var host := _units_root()
	var p := _player.global_position

	var lone := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var fx0 := _fx_group("fx_zap_chain")
	var none: Array[Vector2] = ShockStatus.chain(host, lone, 5, _player, 60.0, 2, 0.6)
	ok(none.is_empty(), "60px 内无敌人：链立即断裂")
	ok(_fx_new(fx0, "fx_zap_chain").is_empty(), "链断裂不生成电弧")
	lone.queue_free()
	await get_tree().process_frame

	var from := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var shocked := _spawn_dummy(from.global_position + Vector2(30.0, 0.0), 100)
	var c := _spawn_dummy(from.global_position + Vector2(60.0, 0.0), 100)
	shocked.apply_shock(0.8)
	var hits1: Array[Vector2] = ShockStatus.chain(host, from, 5, _player, 60.0, 2, 0.6)
	ok(hits1.size() == 1, "已感电的敌人被跳过，链找到更远的 c（实际 %d 跳）" % hits1.size())
	ok(shocked.current_hp == 100, "已感电目标不重复受伤（实际 %d/100）" % shocked.current_hp)
	ok(c.current_hp == 97, "更远的 c 受到 3 伤害（实际 %d/100）" % c.current_hp)
	for e in [from, shocked, c]:
		e.queue_free()
	await get_tree().process_frame

	var from2 := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var b2 := _spawn_dummy(from2.global_position + Vector2(35.0, 0.0), 100)
	var c2 := _spawn_dummy(b2.global_position + Vector2(35.0, 0.0), 100)
	var d2 := _spawn_dummy(c2.global_position + Vector2(35.0, 0.0), 100)
	var hits2: Array[Vector2] = ShockStatus.chain(host, from2, 5, _player, 60.0, 2, 0.6)
	ok(hits2.size() == 2, "max_jumps=2 只打 2 个目标（实际 %d）" % hits2.size())
	ok(d2.current_hp == 100 and not d2.is_shocked(), "第 3 个目标在跳数上限外，完全安全")
	for e in [from2, b2, c2, d2]:
		e.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 5. Boss 链尾排除 / Boss 中间点时长
# ------------------------------------------------------------
func _check_boss() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	var host := _units_root()
	var p := _player.global_position

	var from := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var mid := _spawn_dummy(from.global_position + Vector2(40.0, 0.0), 100)
	var boss := _spawn_dummy(mid.global_position + Vector2(40.0, 0.0), 100, true)
	var hits: Array[Vector2] = ShockStatus.chain(host, from, 5, _player, 90.0, 2, 0.6)
	ok(hits.size() == 1, "Boss 不能作为链尾：链在 mid 后停止（实际 %d 跳）" % hits.size())
	ok(boss.current_hp == 100 and not boss.is_shocked(), "Boss 链尾未被伤害/感电")
	ok(mid.current_hp == 97, "中间的非 Boss 正常受 3 伤害（实际 %d/100）" % mid.current_hp)
	for e in [from, mid, boss]:
		e.queue_free()
	await get_tree().process_frame

	var from2 := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var boss2 := _spawn_dummy(from2.global_position + Vector2(40.0, 0.0), 100, true)
	var tail := _spawn_dummy(boss2.global_position + Vector2(40.0, 0.0), 100)
	var hits2: Array[Vector2] = ShockStatus.chain(host, from2, 5, _player, 90.0, 2, 0.6)
	ok(hits2.size() == 2, "Boss 可以作为中间点（实际 %d 跳）" % hits2.size())
	ok(boss2.current_hp == 97, "Boss 中间点受到 3 伤害（实际 %d/100）" % boss2.current_hp)
	ok(absf(boss2.shock_left - 0.32) < 0.01, "Boss 感电时长 = 0.8 × 0.4 = 0.32s（实际 %.2f）" % boss2.shock_left)
	ok(absf(tail.shock_left - 0.8) < 0.01, "Boss 后的普通目标仍为 0.8s（实际 %.2f）" % tail.shock_left)
	for e in [from2, boss2, tail]:
		e.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------
# 6. 感电定身：单位 tick / 状态机 / 玩家武器入口
# ------------------------------------------------------------
func _check_status() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	var e := _spawn_dummy(_player.global_position + Vector2(220.0, 0.0), 100)
	e.attack_time_left = 1.0
	e.velocity = Vector2(40.0, 0.0)
	e.recoil = Vector2(10.0, 0.0)
	e.apply_shock(0.2)
	ok(e.is_shocked(), "apply_shock 后 is_shocked = true")
	e._unit_tick(0.05)
	ok(e.velocity.length() < 0.01, "感电时 velocity 被清零")
	ok(e.recoil.length() < 0.01, "感电时 recoil 被清零")
	ok(is_equal_approx(e.attack_time_left, 1.0), "感电时攻击冷却冻结（仍为 1.0）")
	ok(not e.can_attack(), "感电时 can_attack = false")
	ok(absf(e.shock_left - 0.15) < 0.001, "感电倒计时按 delta 走（剩 %.2fs）" % e.shock_left)
	e._unit_tick(0.2)
	ok(not e.is_shocked(), "倒计时归零后自动解除感电")
	e.attack_time_left = 0.0
	ok(e.can_attack(), "解除后 can_attack 恢复 true")

	var sm := e.state_machine
	ok(sm != null, "木桩有 StateMachine")
	if sm != null:
		e.apply_shock(0.4)
		var t0: float = sm.state_time
		sm._physics_process(0.5)
		ok(is_equal_approx(sm.state_time, t0), "感电时状态机 state_time 冻结")
		e.clear_shock()

	_player.clear_shock()
	_player.apply_shock(0.2)
	_mgr.select_weapon(0)
	_mgr.set("_cooldown", 0.0)
	var tried: bool = _mgr.try_attack_at(_player.global_position + Vector2(20.0, 0.0))
	ok(not tried, "玩家感电时 try_attack_at 被拒绝")
	_player.velocity = Vector2(100.0, 0.0)
	_player._physics_process(0.1)
	ok(_player.velocity.length() < 0.01, "玩家感电时不能移动")
	_player.clear_shock()
	e.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 7. 武器乘区只乘一次
# ------------------------------------------------------------
func _check_multiplier() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	_mgr.damage_mult = 2.0
	var hit_damage: int = _mgr.damage_for(5.0)
	ok(hit_damage == 10, "damage_mult=2 时激光单发 = 10（实际 %d）" % hit_damage)
	var host := _units_root()
	var p := _player.global_position
	var from := _spawn_dummy(p + Vector2(260.0, 0.0), 100)
	var b := _spawn_dummy(from.global_position + Vector2(50.0, 0.0), 100)
	var c := _spawn_dummy(b.global_position + Vector2(50.0, 0.0), 100)
	var hits: Array[Vector2] = ShockStatus.chain(host, from, hit_damage, _player, 60.0, 2, 0.6)
	ok(hits.size() == 2, "10 伤害链命中 2 个目标（实际 %d）" % hits.size())
	ok(b.current_hp == 94, "10 × 0.6 = 6，不再乘 damage_mult（实际 %d/100）" % b.current_hp)
	ok(c.current_hp == 96, "6 × 0.6 ≈ 4，不再乘 damage_mult（实际 %d/100）" % c.current_hp)
	_mgr.damage_mult = 1.0
	for e in [from, b, c]:
		e.queue_free()
	await get_tree().process_frame


# ------------------------------------------------------------
# 8. 激光每个穿透目标各自起链
# ------------------------------------------------------------
func _check_laser_all() -> void:
	await _clear_enemies()
	_reset_laser()
	_reset_player_combat()
	var d: WeaponData = _mgr.get_current()
	d.shock_chance = 1.0
	d.shock_duration = 0.8
	d.chain_radius = 60.0
	d.chain_max_jumps = 1
	d.chain_falloff = 0.6
	_mgr.damage_mult = 1.0
	_player.weapon_damage_bonus = 0
	_player.crit_chance = 0.0

	var far := _clear_shot_target(320.0)
	var dir := (far - _player.global_position).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var direct: Array[UnitBase] = []
	var side: Array[UnitBase] = []
	for i in 3:
		var pos := _player.global_position + dir * (80.0 + float(i) * 70.0)
		direct.append(_spawn_dummy(pos, 100))
		side.append(_spawn_dummy(pos + perp * 50.0, 100))
	await get_tree().physics_frame
	await get_tree().physics_frame

	var before: Array[int] = []
	for e in direct:
		before.append(e.current_hp)
	var side_before: Array[int] = []
	for e in side:
		side_before.append(e.current_hp)
	var fx0 := _fx_group("fx_zap_chain")
	_laser.attack(d, _player.global_position, far)
	var chains := _fx_new(fx0, "fx_zap_chain")
	HitStop.reset()

	var direct_ok := true
	var direct_detail := ""
	for i in direct.size():
		var lost: int = before[i] - direct[i].current_hp
		if lost != 5:
			direct_ok = false
		direct_detail += "[%d]%d " % [i + 1, lost]
	ok(direct_ok, "3 个穿透直伤各 5（掉血 %s）" % direct_detail)

	var side_ok := true
	var side_detail := ""
	for i in side.size():
		var lost: int = side_before[i] - side[i].current_hp
		if lost != 3:
			side_ok = false
		side_detail += "[%d]%d " % [i + 1, lost]
	ok(side_ok, "每个直伤目标各自起链，3 个侧目标各受 3（掉血 %s）" % side_detail)
	ok(chains.size() == 3, "3 个穿透目标生成 3 条链电弧（实际 %d）" % chains.size())
	var all_shocked := true
	for e in direct:
		if not e.is_shocked():
			all_shocked = false
	for e in side:
		if not e.is_shocked():
			all_shocked = false
	ok(all_shocked, "直伤目标与链目标全部感电")

	for e in direct:
		e.queue_free()
	for e in side:
		e.queue_free()
	await get_tree().process_frame

## 收尾：先把木桩与 FX 全部 queue_free，再等两帧让它们真正离树，
## 否则 headless 退出时会报 ObjectDB instances leaked。
func _cleanup() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.queue_free()
	for group in ["fx_shock", "fx_zap", "fx_spark"]:
		for n in get_tree().get_nodes_in_group(group):
			if is_instance_valid(n):
				n.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## 找一个 320px 内不被墙/障碍挡住的射线方向（敌人已清空，不会干扰）
func _clear_shot_target(dist: float) -> Vector2:
	var space := _player.get_world_2d().direct_space_state
	for i in 16:
		var a := TAU * float(i) / 16.0
		var target := _player.global_position + Vector2(cos(a), sin(a)) * dist
		var query := PhysicsRayQueryParameters2D.create(
			_player.global_position, target, 36)   # 障碍物(4) + 竞技场墙(32)
		if space.intersect_ray(query).is_empty():
			return target
	return _player.global_position + Vector2(dist, 0.0)


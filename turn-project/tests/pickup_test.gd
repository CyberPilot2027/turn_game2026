extends Node
## 限时道具自检（v7.7）
## 运行：godot --headless --path . res://tests/pickup_test.tscn
## 退出码：0 = 全部通过，1 = 有断言失败
## 日志：user://pickup_test_log.txt（headless 下 stdout 可能是块缓冲）
##
## 覆盖：
##   1. data/pickups.json 的 5 个定义 + PickupArt 程序化图标
##   2. 视野门控：镜头外不倒数，进视野才开始；计时用 delta
##   3. 3.0s / 3.5s 到期消失；剩余 <1s 闪烁不崩
##   4. 同名只刷新时间不叠加；三种乘区从零重算
##   5. 到期只回收道具贡献：商店攻速 / 移速不受影响
##   6. 回血按最大生命比例、封顶不溢出
##   7. 刀真的按 WeaponManager.current_range() 判定（大剑化后同距离能砍到）
##   8. 同屏最多 3 个（按 timed_pickups 组计数）

const MAIN_SCENE := "res://scenes/main.tscn"
const PICKUP_SCENE := "res://scenes/items/timed_pickup.tscn"
const ENEMY_SCENE := "res://scenes/units/enemy.tscn"
const LOG_PATH := "user://pickup_test_log.txt"
const PICKUP_IDS := ["boots", "bolt", "swords", "heart", "big_heart"]

var _log: FileAccess = null
var _fails: int = 0
var _main: Node = null
var _player: PlayerUnit = null
var _mgr: WeaponManager = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	note("=== pickup test start ===")

	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().physics_frame

	_player = _main.get("player")
	_mgr = _player.weapon_manager if _player != null else null
	ok(_player != null, "main 场景生成了玩家")
	ok(_mgr != null, "玩家身上有 WeaponManager")
	ok(_main.get("pickup_spawner") != null, "main 场景装配了 PickupSpawner")
	_freeze_combat()
	# v7.6：精确伤害断言（道具倍率 / 射程）—— 关掉武器暴击与局外 AD
	CritSystem.enabled = false
	MetaAD.level = 0

	if _player != null and _mgr != null:
		_check_data()
		_check_art()
		await _check_view_gate()
		await _check_countdown()
		await _check_effects()
		await _check_refresh()
		_check_shop_independence()
		await _check_heal()
		await _check_weapon_reach()
		await _check_spawner_cap()

	note("=== pickup test end：%s（失败 %d 项）===" % ["通过" if _fails == 0 else "失败", _fails])
	if _log != null:
		_log.flush()
		_log.close()
		_log = null
	HitStop.reset()
	PickupEffects.reset()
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

## 停刷怪 / 清场：自检只测道具，不让小怪把玩家打死或干扰命中
func _freeze_combat() -> void:
	var timer := _main.get_node_or_null("SpawnTimer") as Timer
	if timer != null:
		timer.stop()
	var brk := _main.get_node_or_null("BreakTimer") as Timer
	if brk != null:
		brk.stop()
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.queue_free()

func _reset_buffs() -> void:
	PickupEffects.reset()
	_mgr.rate_bonus = 0.0
	_mgr.range_mult = 1.0
	_mgr.damage_mult = 1.0
	_player.speed_mult = 1.0
	_player._apply_speed_cap()
	if _player.pixel_visual != null:
		_player.pixel_visual.modulate = Color.WHITE

func _make_pickup(id: String, pos: Vector2) -> TimedPickup:
	var item := (load(PICKUP_SCENE) as PackedScene).instantiate() as TimedPickup
	item.setup(GameData.pickup_def(id), _player)
	_main.pickups_root.add_child(item)
	item.global_position = pos
	item.set_physics_process(false)   # 手动喂 delta，测试不依赖真实帧率
	item.monitoring = false           # 防止 body_entered 抢在手动 try_pickup 之前
	return item

func _clear_pickups() -> void:
	for n in get_tree().get_nodes_in_group("timed_pickups"):
		if is_instance_valid(n):
			n.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 1. 配置 + 程序化图标
# ------------------------------------------------------------
func _check_data() -> void:
	var cfg := GameData.pickups_config()
	var defs: Array = cfg.get("defs", [])
	ok(defs.size() == PICKUP_IDS.size(), "pickups.json 定义了 %d 个道具（预期 %d）" % [defs.size(), PICKUP_IDS.size()])
	for id in PICKUP_IDS:
		var d := GameData.pickup_def(id)
		ok(not d.is_empty(), "存在定义：%s" % id)
		if d.is_empty():
			continue
		ok(float(d.get("lifetime", 0.0)) >= 3.0, "%s 存在时间 %.1fs（≥3s）" % [id, float(d.get("lifetime", 0.0))])
	ok(GameData.pickup_def("nope").is_empty(), "未知道具返回空字典")
	ok(int(cfg.get("max_on_field", 0)) == 3, "同屏上限 = 3")
	for id in PICKUP_IDS:
		ok(GameData.load_sprite("items/%s.png" % id) != null, "%s 真素材 PNG 已导入" % id)

func _check_art() -> void:
	for id in PickupArt.ids():
		var tex := PickupArt.texture(id)
		ok(tex != null, "PickupArt 图标已生成：%s" % id)
		if tex == null:
			continue
		ok(tex.get_width() == 32 and tex.get_height() == 32, "%s 画布 32×32" % id)
		var img := tex.get_image()
		var opaque := 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.5:
					opaque += 1
		ok(opaque >= 60, "%s 不透明像素 %d（≥60）" % [id, opaque])

# ------------------------------------------------------------
# 2. 视野门控
# ------------------------------------------------------------
func _check_view_gate() -> void:
	_reset_buffs()
	var far := _make_pickup("boots", _player.global_position + Vector2(900.0, 0.0))
	ok(not far.in_player_view(), "900px 外不在玩家视野")
	far._physics_process(0.5)
	ok(not far.is_counting(), "视野外不倒计时")
	ok(is_equal_approx(far.remaining_left(), 3.0), "视野外剩余时间保持 3.0s（实际 %.2f）" % far.remaining_left())

	var near := _make_pickup("boots", _player.global_position + Vector2(0.0, -100.0))
	ok(near.in_player_view(), "玩家上方 100px 在视野内")
	near._physics_process(0.25)
	ok(near.is_counting(), "进入视野后开始倒计时")
	ok(near.remaining_left() < 3.0, "倒计时真的在走（剩余 %.2fs）" % near.remaining_left())
	await _clear_pickups()

# ------------------------------------------------------------
# 3. 3.0s / 3.5s 到期
# ------------------------------------------------------------
func _check_countdown() -> void:
	_reset_buffs()
	var heart := _make_pickup("heart", _player.global_position + Vector2(0.0, -120.0))
	heart._physics_process(0.1)             # 开始倒数 + 扣 0.1
	ok(heart.is_counting(), "红心进入视野开始倒数")
	ok(is_equal_approx(heart.remaining_left(), 3.4), "3.5s 道具首帧后剩 3.4s（实际 %.2f）" % heart.remaining_left())
	heart._physics_process(3.39)
	ok(not heart.is_queued_for_deletion(), "3.49s 时还在（剩 %.2fs）" % heart.remaining_left())
	heart._physics_process(0.02)
	ok(heart.is_queued_for_deletion(), "3.51s 到期消失")

	var boots := _make_pickup("boots", _player.global_position + Vector2(0.0, -120.0))
	boots._physics_process(0.1)
	ok(is_equal_approx(boots.remaining_left(), 2.9), "3.0s 道具首帧后剩 2.9s（实际 %.2f）" % boots.remaining_left())
	await _clear_pickups()

# ------------------------------------------------------------
# 4. 乘区 / 剩余 <1s 闪烁
# ------------------------------------------------------------
func _check_effects() -> void:
	_reset_buffs()
	var base_range := _mgr.current_range()
	var base_interval := _mgr.current_interval()
	var base_damage := _mgr.damage_for(10.0)
	var base_speed := _player.move_speed

	PickupEffects.apply(_mgr, GameData.pickup_def("swords"))
	ok(is_equal_approx(_mgr.range_mult, 1.5), "大剑化 range_mult = 1.5")
	ok(is_equal_approx(_mgr.damage_mult, 1.1), "大剑化 damage_mult = 1.1")
	ok(is_equal_approx(_mgr.current_range(), base_range * 1.5), "武器射程 ×1.5（%.1f → %.1f）" % [base_range, _mgr.current_range()])
	ok(_mgr.damage_for(10.0) == maxi(1, int(round(float(base_damage) * 1.1))),
		"武器伤害吃乘区（%d → %d）" % [base_damage, _mgr.damage_for(10.0)])

	PickupEffects.apply(_mgr, GameData.pickup_def("bolt"))
	ok(is_equal_approx(_mgr.rate_bonus, 0.35), "攻速狂潮 rate_bonus = 0.35")
	ok(_mgr.current_interval() < base_interval, "攻击间隔变短（%.3f → %.3f）" % [base_interval, _mgr.current_interval()])

	PickupEffects.apply(_mgr, GameData.pickup_def("boots"))
	ok(is_equal_approx(_player.speed_mult, 1.4), "疾跑靴 speed_mult = 1.4")
	ok(is_equal_approx(_player.steering.max_speed, base_speed * 1.4),
		"Steering 上限同步到 %.1f（move_speed %.1f × 1.4）" % [_player.steering.max_speed, base_speed])
	if _player.pixel_visual != null:
		var m := _player.pixel_visual.modulate
		ok(is_equal_approx(m.r, 1.0) and is_equal_approx(m.g, 0.82) and is_equal_approx(m.b, 0.78),
			"三种 buff 同时存在时染色取大剑化（%s）" % str(m))

	PickupEffects.tick(_mgr, 3.0)
	ok(PickupEffects.active_count() == 0, "3.0s 后全部到期")
	ok(is_equal_approx(_mgr.range_mult, 1.0) and is_equal_approx(_mgr.damage_mult, 1.0), "射程/伤害乘区复位")
	ok(is_equal_approx(_mgr.rate_bonus, 0.0), "攻速加成复位")
	ok(is_equal_approx(_player.speed_mult, 1.0), "移速系数复位")
	ok(is_equal_approx(_player.steering.max_speed, base_speed), "Steering 上限回到 %.1f" % base_speed)
	if _player.pixel_visual != null:
		ok(_player.pixel_visual.modulate.is_equal_approx(Color.WHITE), "染色恢复白色")

	# 剩余 <1s：闪烁 + 收缩，不应报错
	var last := _make_pickup("boots", _player.global_position + Vector2(0.0, -120.0))
	last._physics_process(2.6)
	ok(last.remaining_left() < 1.0, "剩余 %.2fs 进入闪烁阶段" % last.remaining_left())
	var icon := last.get_node_or_null("Icon") as Sprite2D
	ok(icon != null and icon.modulate.a < 1.0, "闪烁时透明度 <1（%.2f）" % (icon.modulate.a if icon != null else -1.0))
	await _clear_pickups()

# ------------------------------------------------------------
# 5. 同名刷新，不叠加
# ------------------------------------------------------------
func _check_refresh() -> void:
	_reset_buffs()
	PickupEffects.apply(_mgr, GameData.pickup_def("boots"))
	PickupEffects.tick(_mgr, 2.0)
	ok(is_equal_approx(PickupEffects.time_left("boots"), 1.0), "疾跑靴走掉 2s 后剩 1s")
	PickupEffects.apply(_mgr, GameData.pickup_def("boots"))
	ok(is_equal_approx(PickupEffects.time_left("boots"), 3.0), "同名再拾取刷新回 3s")
	ok(is_equal_approx(_player.speed_mult, 1.4), "同名不叠加：speed_mult 仍 1.4")
	ok(is_equal_approx(_player.steering.max_speed, _player.move_speed * 1.4), "刷新没有把移速叠成 1.8")
	PickupEffects.tick(_mgr, 3.0)
	await get_tree().process_frame

# ------------------------------------------------------------
# 6. 商店数值独立
# ------------------------------------------------------------
func _check_shop_independence() -> void:
	_reset_buffs()
	_player.apply_upgrade("attack_speed", 0.12)
	var shop_rate := _player.attack_rate_mult
	_player.apply_upgrade("move_speed", 20.0)
	var shop_speed := _player.move_speed

	PickupEffects.apply(_mgr, GameData.pickup_def("bolt"))
	PickupEffects.apply(_mgr, GameData.pickup_def("boots"))
	ok(is_equal_approx(_mgr.rate_bonus, 0.35), "道具攻速单独记在 rate_bonus")
	ok(is_equal_approx(_player.speed_mult, 1.4), "道具移速单独记在 speed_mult")
	PickupEffects.tick(_mgr, 3.0)
	ok(is_equal_approx(_player.attack_rate_mult, shop_rate),
		"到期不抹掉商店攻速（%.2f → %.2f）" % [shop_rate, _player.attack_rate_mult])
	ok(is_equal_approx(_player.move_speed, shop_speed),
		"到期不抹掉商店移速（%.1f → %.1f）" % [shop_speed, _player.move_speed])
	ok(is_equal_approx(_player.steering.max_speed, shop_speed), "Steering 上限 = 商店移速")
	ok(is_equal_approx(_mgr.rate_bonus, 0.0), "rate_bonus 归零")

# ------------------------------------------------------------
# 7. 回血
# ------------------------------------------------------------
func _check_heal() -> void:
	_reset_buffs()
	_player.current_hp = 40
	var amount := maxi(1, int(round(float(_player.max_hp) * 0.15)))
	var expect := mini(_player.max_hp, 40 + amount)
	var heart := _make_pickup("heart", _player.global_position)
	ok(heart.try_pickup(_player), "红心拾取成功")
	ok(_player.current_hp == expect, "回血 15%%：40 → %d（预期 %d）" % [_player.current_hp, expect])
	ok(heart.is_queued_for_deletion(), "拾取后道具立即消失")

	_player.current_hp = _player.max_hp - 5
	var big := _make_pickup("big_heart", _player.global_position)
	ok(big.try_pickup(_player), "大红心拾取成功")
	ok(_player.current_hp == _player.max_hp, "30%% 回血封顶不溢出（%d/%d）" % [_player.current_hp, _player.max_hp])

	var hidden := _make_pickup("heart", _player.global_position + Vector2(900.0, 0.0))
	ok(not hidden.try_pickup(_player), "视野外的道具不能被隔空拾取")
	await _clear_pickups()

# ------------------------------------------------------------
# 8. 武器真实判定走 current_range()
# ------------------------------------------------------------
func _check_weapon_reach() -> void:
	_reset_buffs()
	_mgr.select_weapon(0)   # 刀
	var base_range := _mgr.current_range()
	var dist := base_range * 1.35
	var enemy := (load(ENEMY_SCENE) as PackedScene).instantiate() as UnitBase
	enemy.max_hp = 1000
	enemy.damage = 0
	enemy.move_speed = 0.0
	enemy.body_radius = 16.0
	enemy.attack_cooldown = 999.0
	enemy.detect_range = 0.0
	_main.units_root.add_child(enemy)
	enemy.global_position = _player.global_position + Vector2(dist, 0.0)
	await get_tree().process_frame
	ok(is_equal_approx(float(enemy.current_hp), 1000.0), "木桩满血 1000")

	_player.facing_angle = 0.0
	_mgr.set("_cooldown", 0.0)
	_mgr.try_attack_at(enemy.global_position)
	ok(is_equal_approx(float(enemy.current_hp), 1000.0),
		"无 buff：距离 %.1f > 射程 %.1f + 体积 16，砍不到" % [dist, base_range])

	PickupEffects.apply(_mgr, GameData.pickup_def("swords"))
	_mgr.set("_cooldown", 0.0)
	var expect_damage := _mgr.damage_for(_mgr.get_current().damage)
	_mgr.try_attack_at(enemy.global_position)
	var lost := 1000 - enemy.current_hp
	ok(lost > 0, "大剑化后同距离能砍到（掉血 %d）" % lost)
	ok(lost == expect_damage, "伤害 = damage_for(%.0f) = %d（实际 %d）" % [
		_mgr.get_current().damage, expect_damage, lost])
	PickupEffects.tick(_mgr, 3.0)
	HitStop.reset()
	enemy.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 9. 同屏上限
# ------------------------------------------------------------
func _check_spawner_cap() -> void:
	await _clear_pickups()
	_reset_buffs()
	var spawner := _main.get("pickup_spawner") as PickupSpawner
	ok(spawner != null and spawner.defs_count() == PICKUP_IDS.size(),
		"spawner 读到 %d 个定义" % (spawner.defs_count() if spawner != null else -1))
	if spawner == null:
		return
	for i in 6:
		spawner.set("_timer", 0.0)
		spawner._physics_process(0.01)
	var n := 0
	for node in get_tree().get_nodes_in_group("timed_pickups"):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			n += 1
	ok(n == 3, "连续催刷 6 次后场上仍是 3 个（实际 %d）" % n)
	var min_d := 999999.0
	for node in get_tree().get_nodes_in_group("timed_pickups"):
		if node is Node2D and is_instance_valid(node):
			min_d = minf(min_d, (node as Node2D).global_position.distance_to(_player.global_position))
	ok(min_d >= 290.0, "最近道具距玩家 %.0fpx（≥300 环形，允许贴墙夹取误差）" % min_d)
	await _clear_pickups()

# ------------------------------------------------------------



extends Node
## 局外 AD / 武器差异化暴击自检（v7.6）
## 运行：godot --headless --path . res://tests/crit_meta_test.tscn
## 退出码：0 = 全部通过，1 = 有断言失败
## 日志：user://crit_meta_test_log.txt
##
## 覆盖：
##   1. data/meta.json：刀 20%/3.0、弓 5%/2.0、激光 5%/1.5、AD 1000 级
##   2. AD 软衰减公式：0 / 100 / 500 / 1000 级 → 0 / 150 / 450 / 825
##   3. AD 成本曲线 + 购买（满级买不动 / 灵魂不足买不动）
##   4. 三把武器强制暴击的伤害倍率；d20 自然概率（±4σ）
##   5. 局外 AD 真的并入局内伤害（刀 30 + 450 = 480）
##   6. 弓溅射 / 感电链永不暴击（旧版共享 strike() 会跟着暴击的 bug）
##   7. HUD 的 AD / 暴击标签存在
##
## 注意：会把 MetaAD.level / 灵魂临时改掉，结束时写回原值并存档。

const MAIN_SCENE := "res://scenes/main.tscn"
const ENEMY_SCENE := "res://scenes/units/enemy.tscn"
const LOG_PATH := "user://crit_meta_test_log.txt"

var _log: FileAccess = null
var _fails: int = 0
var _main: Node = null
var _player: PlayerUnit = null
var _mgr: WeaponManager = null
var _saved_ad_level: int = 0
var _saved_souls: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	note("=== crit / meta AD test start ===")

	_saved_ad_level = MetaAD.level
	_saved_souls = GameManager.souls

	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().physics_frame

	_player = _main.get("player") as PlayerUnit
	_mgr = _player.weapon_manager if _player != null else null
	ok(_player != null, "main 场景生成了玩家")
	ok(_mgr != null, "玩家身上有 WeaponManager")
	await _freeze_combat()
	_sanitize()

	if _player != null and _mgr != null:
		_check_config()
		_check_ad_math()
		_check_ad_cost_and_buy()
		_check_crit_roll()
		await _check_melee_crit()
		await _check_bow_crit()
		await _check_laser_crit()
		await _check_ad_in_run()
		await _check_aoe_no_crit()
		await _check_chain_no_crit()
		_check_hud()

	await _cleanup()

	note("=== crit / meta AD test end：%s（失败 %d 项）===" % [
		"通过" if _fails == 0 else "失败", _fails])
	if _log != null:
		_log.flush()
		_log.close()
		_log = null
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

func _sanitize() -> void:
	CritSystem.enabled = true
	CritSystem.force_roll = -1
	CritSystem.debug_crit_count = 0
	MetaAD.level = 0
	_player.crit_chance = 0.0
	_player.lifesteal = 0.0
	_player.weapon_damage_bonus = 0
	_player.attack_rate_mult = 1.0
	_player.clear_shock()
	_mgr.range_mult = 1.0
	_mgr.damage_mult = 1.0
	_mgr.rate_bonus = 0.0
	_mgr.reset_weapon_goods()
	_mgr.set("_cooldown", 0.0)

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

func _spawn_dummy(pos: Vector2, hp: int) -> UnitBase:
	var e: UnitBase = (load(ENEMY_SCENE) as PackedScene).instantiate()
	e.max_hp = hp
	e.current_hp = hp
	e.damage = 0
	e.move_speed = 0.0
	e.attack_range = 1.0
	e.attack_cooldown = 999.0
	e.detect_range = 0.0
	e.body_radius = 16.0
	e.behavior = "melee"
	_units_root().add_child(e)
	e.global_position = pos
	e.set_physics_process(false)
	var sm := e.get_node_or_null("StateMachine") as UnitStateMachine
	if sm != null:
		sm.set_physics_process(false)
	return e

## 找一个从玩家出发、到目标点之间没有障碍物/墙的方向（箭矢/激光用）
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

# ------------------------------------------------------------
# 1. 配置
# ------------------------------------------------------------
func _check_config() -> void:
	note("[1] data/meta.json 配置")
	var melee := GameData.crit_cfg("Melee")
	var bow := GameData.crit_cfg("Bow")
	var laser := GameData.crit_cfg("Laser")
	ok(is_equal_approx(float(melee.get("rate", 0.0)), 0.20), "刀暴击率 20%")
	ok(is_equal_approx(float(melee.get("damage_mult", 0.0)), 3.0), "刀暴击 3.0×")
	ok(is_equal_approx(float(bow.get("rate", 0.0)), 0.05), "弓暴击率 5%")
	ok(is_equal_approx(float(bow.get("damage_mult", 0.0)), 2.0), "弓暴击 2.0×")
	ok(is_equal_approx(float(laser.get("rate", 0.0)), 0.05), "激光暴击率 5%")
	ok(is_equal_approx(float(laser.get("damage_mult", 0.0)), 1.5), "激光暴击 1.5×")
	ok(MetaAD.max_level() == 1000, "AD 等级上限 1000")
	ok(is_equal_approx(MetaAD.per_level(), 1.5), "AD 每级 +1.5")
	ok(MetaAD.softcap_level() == 100, "AD 软衰减从 100 级开始")

# ------------------------------------------------------------
# 2. AD 数学
# ------------------------------------------------------------
func _check_ad_math() -> void:
	note("[2] AD 软衰减公式")
	ok(is_equal_approx(MetaAD.total_ad_for(0), 0.0), "0 级 → 0 AD")
	ok(is_equal_approx(MetaAD.total_ad_for(100), 150.0), "100 级 → 150 AD")
	ok(is_equal_approx(MetaAD.total_ad_for(500), 450.0), "500 级 → 450 AD（软衰减后）")
	ok(is_equal_approx(MetaAD.total_ad_for(1000), 825.0), "1000 级 → 825 AD（软衰减后）")
	ok(MetaAD.total_ad_for(2000) == MetaAD.total_ad_for(1000), "超过 1000 级不再增长")
	ok(MetaAD.total_ad_for(-5) == 0.0, "负等级按 0 处理")
	MetaAD.level = 250
	ok(is_equal_approx(MetaAD.total_ad(), 262.5), "total_ad() 读当前等级：250 → 262.5")
	MetaAD.level = 0

# ------------------------------------------------------------
# 3. 成本与购买
# ------------------------------------------------------------
func _check_ad_cost_and_buy() -> void:
	note("[3] AD 成本 / 购买")
	MetaAD.level = 0
	ok(GameManager.meta_cost("ad") == 5, "Lv.0 成本 5")
	MetaAD.level = 100
	ok(GameManager.meta_cost("ad") == 15, "Lv.100 成本 15")
	MetaAD.level = 999
	ok(GameManager.meta_cost("ad") == 104, "Lv.999 成本 104")
	MetaAD.level = 1000
	ok(GameManager.meta_maxed("ad"), "Lv.1000 已满级")
	ok(not GameManager.buy_meta("ad"), "满级后买不动")

	GameManager.souls = 100
	MetaAD.level = 0
	ok(GameManager.buy_meta("ad"), "100 灵魂能买 Lv.1")
	ok(MetaAD.level == 1, "买完等级 = 1")
	ok(GameManager.souls == 95, "扣费后灵魂 = 95")

	GameManager.souls = 0
	MetaAD.level = 0
	ok(not GameManager.buy_meta("ad"), "灵魂不足买不动")
	ok(MetaAD.level == 0, "失败不涨等级")

	# 立刻还原，后续伤害测试从 Lv.0 / 原灵魂开始
	MetaAD.level = 0
	GameManager.souls = _saved_souls

# ------------------------------------------------------------
# 4. 掷点：倍率 / 开关 / 自然概率
# ------------------------------------------------------------
func _check_crit_roll() -> void:
	note("[4] 掷点倍率 / 开关 / 概率")
	CritSystem.enabled = true
	CritSystem.force_roll = 1
	var r := CritSystem.roll(_mgr, "Melee", 30)
	ok(int(r[0]) == 90 and bool(r[1]), "刀 30 → 暴击 90")
	r = CritSystem.roll(_mgr, "Bow", 15)
	ok(int(r[0]) == 30 and bool(r[1]), "弓 15 → 暴击 30")
	r = CritSystem.roll(_mgr, "Laser", 5)
	ok(int(r[0]) == 8 and bool(r[1]), "激光 5 → 暴击 8（round(7.5)）")

	CritSystem.force_roll = 0
	r = CritSystem.roll(_mgr, "Melee", 30)
	ok(int(r[0]) == 30 and not bool(r[1]), "强制不暴击：30 → 30")

	CritSystem.force_roll = 1
	CritSystem.enabled = false
	r = CritSystem.roll(_mgr, "Melee", 30)
	ok(int(r[0]) == 30 and not bool(r[1]), "全局关闭时即使强制也不暴击")
	CritSystem.enabled = true

	# 自然概率：4000 次采样，±4σ
	CritSystem.force_roll = -1
	var melee_crits := 0
	for _i in 4000:
		if bool(CritSystem.roll_values(0.20, 3.0, 10)[1]):
			melee_crits += 1
	ok(melee_crits >= 700 and melee_crits <= 900,
		"刀 20%% 自然概率：4000 次暴击 %d 次（预期 700~900）" % melee_crits)
	var bow_crits := 0
	for _i in 4000:
		if bool(CritSystem.roll_values(0.05, 2.0, 10)[1]):
			bow_crits += 1
	ok(bow_crits >= 145 and bow_crits <= 255,
		"弓 5%% 自然概率：4000 次暴击 %d 次（预期 145~255）" % bow_crits)

	# 商店通用暴击与武器基线相加，且封顶 100%
	_player.crit_chance = 0.08
	ok(absf(_mgr.crit_rate_for("Melee") - 0.28) < 0.0001, "刀 20% + 商店 8% = 28%")
	_player.crit_chance = 0.95
	ok(absf(_mgr.crit_rate_for("Laser") - 1.0) < 0.0001, "暴击率封顶 100%")
	_player.crit_chance = 0.0
	ok(_mgr.crit_mult_for("Melee") == 3.0, "crit_mult_for 刀 = 3.0")
	ok(_mgr.crit_mult_for("Laser") == 1.5, "crit_mult_for 激光 = 1.5")
	CritSystem.force_roll = -1

# ------------------------------------------------------------
# 5~8. 实战：三把武器强制暴击 + AD 并入
# ------------------------------------------------------------
func _check_melee_crit() -> void:
	note("[5] 刀：实战暴击 3.0×")
	await _clear_enemies()
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)
	CritSystem.force_roll = 1
	var data := _mgr.weapon_data_for("Melee")
	var expect := _mgr.damage_for(data.damage, "Melee")
	var dummy := _spawn_dummy(_player.global_position + Vector2(26, 0), 600)
	await get_tree().physics_frame
	var before := dummy.current_hp
	var c0 := CritSystem.debug_crit_count
	ok(_mgr.try_attack_at(dummy.global_position), "刀攻击命中")
	await get_tree().process_frame
	var lost := before - dummy.current_hp
	ok(lost == expect * 3, "刀暴击伤害 %d（预期 %d）" % [lost, expect * 3])
	ok(CritSystem.debug_crit_count == c0 + 1, "暴击计数 +1（实际 +%d）" % [CritSystem.debug_crit_count - c0])
	dummy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _check_bow_crit() -> void:
	note("[6] 弓：实战暴击 2.0×")
	await _clear_enemies()
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(1)
	CritSystem.force_roll = 1
	var data := _mgr.weapon_data_for("Bow")
	var expect := _mgr.damage_for(data.damage, "Bow")
	var target := _clear_shot_target(150.0)
	var dummy := _spawn_dummy(target, 600)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var before := dummy.current_hp
	ok(_mgr.try_attack_at(target), "弓发射成功")
	await get_tree().create_timer(0.35).timeout
	var lost := before - dummy.current_hp
	ok(lost == expect * 2, "弓暴击伤害 %d（预期 %d）" % [lost, expect * 2])
	dummy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _check_laser_crit() -> void:
	note("[7] 激光：实战暴击 1.5×")
	await _clear_enemies()
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(2)
	CritSystem.force_roll = 1
	var data := _mgr.weapon_data_for("Laser")
	var expect := _mgr.damage_for(data.damage, "Laser")
	var crit_expect := int(round(float(expect) * _mgr.crit_mult_for("Laser")))
	var target := _clear_shot_target(180.0)
	var dummy := _spawn_dummy(target, 600)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var before := dummy.current_hp
	ok(_mgr.try_attack_at(target), "激光发射成功")
	await get_tree().process_frame
	var lost := before - dummy.current_hp
	ok(lost == crit_expect, "激光暴击伤害 %d（预期 %d）" % [lost, crit_expect])
	dummy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _check_ad_in_run() -> void:
	note("[8] 局外 AD 真的进局内伤害（非暴击）")
	await _clear_enemies()
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)
	CritSystem.force_roll = 0
	MetaAD.level = 500
	var data := _mgr.weapon_data_for("Melee")
	var base := int(round(data.damage))
	var expect := _mgr.damage_for(data.damage, "Melee")
	ok(expect == base + 450, "AD Lv.500：刀 %d → %d（+450）" % [base, expect])
	var dummy := _spawn_dummy(_player.global_position + Vector2(26, 0), 3000)
	await get_tree().physics_frame
	var before := dummy.current_hp
	ok(_mgr.try_attack_at(dummy.global_position), "AD 测试刀攻击命中")
	await get_tree().process_frame
	var lost := before - dummy.current_hp
	ok(lost == expect, "实战伤害含 AD：%d（预期 %d）" % [lost, expect])
	MetaAD.level = 0
	dummy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

# ------------------------------------------------------------
# 9~10. AOE：溅射 / 电链永不暴击
# ------------------------------------------------------------
func _check_aoe_no_crit() -> void:
	note("[9] 弓爆裂：主目标暴击、溅射不暴击")
	await _clear_enemies()
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(1)
	MetaAD.level = 0
	CritSystem.force_roll = 1
	var data := _mgr.weapon_data_for("Bow")
	var dmg := _mgr.damage_for(data.damage, "Bow")
	var target := _clear_shot_target(140.0)
	var primary := _spawn_dummy(target, 900)
	var dir := (target - _player.global_position).normalized()
	var side := _spawn_dummy(target + dir.orthogonal() * 40.0, 900)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pb := primary.current_hp
	var sb := side.current_hp
	var c0 := CritSystem.debug_crit_count
	ok(_mgr.try_attack_at(target), "暴击弓发射成功")
	await get_tree().create_timer(0.30).timeout
	var splash_expect := maxi(1, int(round(float(dmg) * 0.40)))
	ok(pb - primary.current_hp == dmg * 2, "主目标吃箭暴击 2.0×：%d（预期 %d）" % [
		pb - primary.current_hp, dmg * 2])
	ok(sb - side.current_hp == splash_expect, "溅射不暴击：%d（预期 %d）" % [
		sb - side.current_hp, splash_expect])
	ok(CritSystem.debug_crit_count == c0 + 1, "只有主目标那一下计入暴击（+%d）" % [
		CritSystem.debug_crit_count - c0])
	primary.queue_free()
	side.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout

func _check_chain_no_crit() -> void:
	note("[10] 感电链：伤害不暴击")
	await _clear_enemies()
	MetaAD.level = 0
	CritSystem.force_roll = 1
	var host := _units_root()
	var a := _spawn_dummy(_player.global_position + Vector2(80, 0), 900)
	var b := _spawn_dummy(_player.global_position + Vector2(110, 0), 900)
	await get_tree().physics_frame
	var before_b := b.current_hp
	var c0 := CritSystem.debug_crit_count
	var hit := ShockStatus.chain(host, a, 10, _player, 60.0, 2, 0.6)
	ok(hit.size() >= 1, "感电链至少跳到 1 个目标（实际 %d）" % hit.size())
	ok(before_b - b.current_hp == 6, "链伤害不吃暴击：%d（预期 6）" % [before_b - b.current_hp])
	ok(CritSystem.debug_crit_count == c0, "链伤害不增加暴击计数")
	a.queue_free()
	b.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

# ------------------------------------------------------------
# 11. HUD
# ------------------------------------------------------------
func _check_hud() -> void:
	note("[11] HUD 标签")
	var hud := _main.get_node_or_null("HUD")
	ok(hud != null, "main 装配了 HUD")
	if hud == null:
		return
	var ad_label := hud.get_node_or_null("TopLeft/Panel/VBox/ADLabel") as Label
	ok(ad_label != null, "HUD 有 ADLabel")
	if ad_label != null:
		ok(ad_label.text.contains("AD"), "ADLabel 文本：%s" % ad_label.text)
	var crit_label := hud.get_node_or_null("TopLeft/Panel/VBox/CritLabel") as Label
	ok(crit_label != null, "HUD 有 CritLabel")
	if crit_label != null:
		ok(crit_label.text.contains("暴击"), "CritLabel 文本：%s" % crit_label.text)

# ------------------------------------------------------------
# 收尾：还原局外状态（别污染玩家存档）
# ------------------------------------------------------------
func _cleanup() -> void:
	CritSystem.force_roll = -1
	CritSystem.enabled = true
	CritSystem.debug_crit_count = 0
	MetaAD.level = _saved_ad_level
	GameManager.souls = _saved_souls
	GameManager.save_meta()
	note("[收尾] 已还原：AD Lv.%d / 灵魂 %d" % [_saved_ad_level, _saved_souls])




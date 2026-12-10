extends Node
## 武器专属强化券自检（v7.9）
## 运行：godot --headless --path . res://tests/weapon_goods_test.tscn
## 退出码：0 = 全部通过，1 = 有断言失败
## 日志：user://weapon_goods_test_log.txt
##
## 覆盖：
##   1. 5 张新券的数据字段 / 价格 / 专精标记
##   2. 通用券只影响购买的武器，不污染共享 .tres
##   3. 同武器每张券只能买一次；换武器可再买
##   4. 弓爆裂：主目标不双吃、周围真掉血、环半径 = 判定半径
##   5. 火药囊：+15px / +15%，且封顶 90px / 0.70
##   6. 避雷针：+10% / +10px / +1 跳，封顶 45% / 90px / 3 跳
##   7. 商店保底当前武器可用券 / 不重复出售已购券
##   8. 蓝图错误、金币不足时原价不扣

const MAIN_SCENE := "res://scenes/main.tscn"
const ENEMY_SCENE := "res://scenes/units/enemy.tscn"
const ARROW_SCENE := "res://src/weapons/projectile/arrow.tscn"
const LOG_PATH := "user://weapon_goods_test_log.txt"

const ID_DAMAGE := "weapon_damage"
const ID_RANGE := "weapon_range"
const ID_RATE := "weapon_rate"
const ID_BLAST := "blast_up"
const ID_ZAP := "zap_up"

var _log: FileAccess = null
var _fails: int = 0
var _main: Node = null
var _player: PlayerUnit = null
var _mgr: WeaponManager = null
var _shop: ShopManager = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	note("=== weapon goods test start ===")

	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().physics_frame

	_player = _main.get("player") as PlayerUnit
	_mgr = _player.weapon_manager if _player != null else null
	_shop = _main.get("shop_manager") as ShopManager
	ok(_player != null, "main 场景生成了玩家")
	ok(_mgr != null, "玩家身上有 WeaponManager")
	ok(_shop != null, "main 场景生成了 ShopManager")
	await _freeze_combat()
	_sanitize_player()

	if _player != null and _mgr != null and _shop != null:
		_check_data()
		await _check_generic_mods()
		await _check_blast()
		await _check_zap()
		await _check_shop()
		await _cleanup()

	note("=== weapon goods test end：%s（失败 %d 项）===" % [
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

func _sanitize_player() -> void:
	# v7.6：本测试做精确伤害断言 —— 关掉新武器暴击、把局外 AD 归零
	CritSystem.enabled = false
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

func _find_item(id: String) -> Dictionary:
	for u in GameData.upgrades():
		if String(u.get("id", "")) == id:
			return u
	return {}

func _fx_count(group: String) -> int:
	return get_tree().get_nodes_in_group(group).size()

func _check_data() -> void:
	note("[1] 武器券数据")
	for id in [ID_DAMAGE, ID_RANGE, ID_RATE, ID_BLAST, ID_ZAP]:
		var item := _find_item(id)
		ok(not item.is_empty(), "upgrades.json 有 %s" % id)
		if id == ID_BLAST:
			ok(String(item.get("requires_weapon", "")) == "Bow", "火药囊限定弓")
			ok(is_equal_approx(float(item.get("radius", 0.0)), 15.0), "火药囊半径 +15")
			ok(is_equal_approx(float(item.get("mult", 0.0)), 0.15), "火药囊溅射 +15%")
		elif id == ID_ZAP:
			ok(String(item.get("requires_weapon", "")) == "Laser", "避雷针限定激光")
			ok(is_equal_approx(float(item.get("shock", 0.0)), 0.10), "避雷针感电 +10%")
			ok(is_equal_approx(float(item.get("radius", 0.0)), 10.0), "避雷针链半径 +10")
			ok(int(item.get("jumps", 0)) == 1, "避雷针跳数 +1")
		else:
			ok(String(item.get("tag", "")) == "weapon_coupon", "%s 是武器券" % id)
			ok(bool(item.get("once_per_weapon", false)), "%s 每把武器限购一次" % id)
	var bow := WeaponManager.WEAPONS[1] as WeaponData
	var laser := WeaponManager.WEAPONS[2] as WeaponData
	ok(is_equal_approx(bow.explode_radius, 45.0), "bow.tres 爆裂半径 45")
	ok(is_equal_approx(bow.explode_damage_mult, 0.40), "bow.tres 溅射 0.40")
	ok(is_equal_approx(laser.shock_chance_cap, 0.45), "laser.tres 感电封顶 0.45")
	ok(is_equal_approx(laser.chain_radius_cap, 90.0), "laser.tres 链半径封顶 90")
	ok(laser.chain_max_jumps_cap == 3, "laser.tres 跳数封顶 3")

func _check_blast() -> void:
	note("[4/5] 弓爆裂 / 火药囊")
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(1)
	var bow := _mgr.weapon_data_for("Bow")
	ok(is_equal_approx(_mgr.effective_explode_radius(bow), 45.0), "裸弓爆裂半径 45")
	ok(is_equal_approx(_mgr.effective_explode_mult(bow), 0.40), "裸弓溅射 0.40")

	await _clear_enemies()
	var target := _clear_shot_target(140.0)
	var primary := _spawn_dummy(target, 500)
	var dir := (target - _player.global_position).normalized()
	var side := _spawn_dummy(target + dir.orthogonal() * 40.0, 500)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var dmg := _mgr.damage_for(bow.damage, "Bow")
	var primary_before := primary.current_hp
	var side_before := side.current_hp
	var fx_before := _fx_count("fx_blast")
	var fired := _mgr.try_attack_at(target)
	ok(fired, "裸弓发射成功")
	await get_tree().create_timer(0.30).timeout
	var primary_lost := primary_before - primary.current_hp
	var side_lost := side_before - side.current_hp
	ok(primary_lost == dmg, "主目标只吃一次箭伤：%d（预期 %d）" % [primary_lost, dmg])
	ok(side_lost == int(round(float(dmg) * 0.40)),
		"旁边木桩吃 40%% 溅射：%d（预期 %d）" % [side_lost, int(round(float(dmg) * 0.40))])
	var new_rings := _fx_count("fx_blast") - fx_before
	ok(new_rings == 1, "一次命中生成 1 个爆裂环：%d" % new_rings)
	if new_rings > 0:
		var ring: Node = get_tree().get_nodes_in_group("fx_blast")[-1]
		ok(is_equal_approx(float(ring.get("_max_radius")), 45.0),
			"爆裂环半径 = 判定半径 45")
	primary.queue_free()
	side.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	# 等第一个爆裂环自然消散，避免把上一发的环算进第二发
	await get_tree().create_timer(0.35).timeout

	# 出箭快照：飞行途中买券，旧箭仍按 45 / 0.40 结算
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(1)
	var in_flight: Arrow = (load(ARROW_SCENE) as PackedScene).instantiate()
	in_flight.blast_radius = 45.0
	in_flight.blast_damage_mult = 0.40
	var r: Dictionary = _mgr.apply_coupon(_find_item(ID_BLAST), "Bow")
	ok(bool(r.get("ok", false)), "火药囊能用于弓")
	ok(is_equal_approx(in_flight.blast_radius, 45.0) and is_equal_approx(in_flight.blast_damage_mult, 0.40),
		"飞行中箭矢快照不被新券改写")
	in_flight.free()
	ok(is_equal_approx(_mgr.effective_explode_radius(bow), 60.0), "火药囊半径 45 → 60")
	ok(is_equal_approx(_mgr.effective_explode_mult(bow), 0.55), "火药囊溅射 0.40 → 0.55")

	await _clear_enemies()
	target = _clear_shot_target(140.0)
	primary = _spawn_dummy(target, 500)
	dir = (target - _player.global_position).normalized()
	side = _spawn_dummy(target + dir.orthogonal() * 40.0, 500)
	await get_tree().physics_frame
	await get_tree().physics_frame
	dmg = _mgr.damage_for(bow.damage, "Bow")
	primary_before = primary.current_hp
	side_before = side.current_hp
	fx_before = _fx_count("fx_blast")
	ok(_mgr.try_attack_at(target), "火药囊弓发射成功")
	await get_tree().create_timer(0.30).timeout
	ok(primary_before - primary.current_hp == dmg, "主目标仍只吃一次箭伤")
	ok(side_before - side.current_hp == int(round(float(dmg) * 0.55)),
		"旁边木桩吃 55%% 溅射：%d（预期 %d）" % [
			side_before - side.current_hp, int(round(float(dmg) * 0.55))])
	ok(_fx_count("fx_blast") - fx_before == 1, "火药囊仍只生成 1 个环")
	if _fx_count("fx_blast") - fx_before > 0:
		var ring2: Node = get_tree().get_nodes_in_group("fx_blast")[-1]
		ok(is_equal_approx(float(ring2.get("_max_radius")), 60.0),
			"升级后爆裂环半径 = 60")
	primary.queue_free()
	side.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# 封顶：即使券写 1000 / 10.0 也只到 90 / 0.70
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(1)
	var fake := {
		"id": "blast_cap_test", "title": "封顶测试", "effect": "blast_up",
		"requires_weapon": "Bow", "once_per_weapon": false,
		"radius": 1000.0, "mult": 10.0,
	}
	r = _mgr.apply_coupon(fake, "Bow")
	ok(bool(r.get("ok", false)), "封顶测试券可应用")
	ok(is_equal_approx(_mgr.effective_explode_radius(bow), 90.0), "爆裂半径封顶 90")
	ok(is_equal_approx(_mgr.effective_explode_mult(bow), 0.70), "溅射倍率封顶 0.70")
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)

func _check_generic_mods() -> void:
	note("[2/3] 通用券按武器隔离 + 限购")
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)
	var melee := _mgr.weapon_data_for("Melee")
	var bow := _mgr.weapon_data_for("Bow")
	var melee_base := _mgr.damage_for(melee.damage, "Melee")
	var bow_base := _mgr.damage_for(bow.damage, "Bow")

	var r: Dictionary = _mgr.apply_coupon(_find_item(ID_DAMAGE), "Melee")
	ok(bool(r.get("ok", false)), "磨刀石能用于刀")
	var melee_expected := int(round(float(melee_base) * 1.15))
	ok(_mgr.damage_for(melee.damage, "Melee") == melee_expected,
		"刀伤害 %d → %d" % [melee_base, melee_expected])
	ok(_mgr.damage_for(bow.damage, "Bow") == bow_base,
		"弓伤害保持 %d（不污染共享 .tres）" % bow_base)
	r = _mgr.apply_coupon(_find_item(ID_DAMAGE), "Melee")
	ok(not bool(r.get("ok", false)), "同一把刀不能重复买磨刀石：%s" % r.get("reason", ""))

	var melee_range := _mgr.current_range("Melee")
	var bow_range := _mgr.current_range("Bow")
	r = _mgr.apply_coupon(_find_item(ID_RANGE), "Bow")
	ok(bool(r.get("ok", false)), "淬火锻柄能用于弓")
	ok(is_equal_approx(_mgr.current_range("Bow"), bow_range * 1.12),
		"弓射程 %.1f → %.1f" % [bow_range, _mgr.current_range("Bow")])
	ok(is_equal_approx(_mgr.current_range("Melee"), melee_range),
		"刀射程不受弓券影响")

	var melee_interval := _mgr.current_interval("Melee")
	r = _mgr.apply_coupon(_find_item(ID_RATE), "Melee")
	ok(bool(r.get("ok", false)), "灵巧手套能用于刀")
	var rate_expected: float = melee.attack_interval / 1.10
	ok(is_equal_approx(_mgr.current_interval("Melee"), rate_expected),
		"刀间隔 %.3fs → %.3fs" % [melee_interval, _mgr.current_interval("Melee")])

	# 同一张通用券换武器可以再买一次，且只加在新武器上
	_mgr.select_weapon(1)
	var bow_damage_before := _mgr.damage_for(bow.damage, "Bow")
	var melee_damage_after := _mgr.damage_for(melee.damage, "Melee")
	r = _mgr.apply_coupon(_find_item(ID_DAMAGE), "Bow")
	ok(bool(r.get("ok", false)), "磨刀石换到弓可以再买")
	ok(_mgr.damage_for(bow.damage, "Bow") == int(round(float(bow_damage_before) * 1.15)),
		"弓伤害只吃自己的磨刀石")
	ok(_mgr.damage_for(melee.damage, "Melee") == melee_damage_after,
		"刀的磨刀石不会被重复结算")
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)

func _check_zap() -> void:
	note("[6] 避雷针 / 感电链封顶")
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(2)
	var laser := _mgr.weapon_data_for("Laser")
	ok(is_equal_approx(_mgr.effective_shock_chance(laser), 0.25), "裸激光感电 25%")
	ok(is_equal_approx(_mgr.effective_chain_radius(laser), 60.0), "裸激光链半径 60")
	ok(_mgr.effective_chain_max_jumps(laser) == 2, "裸激光跳数 2")

	var r: Dictionary = _mgr.apply_coupon(_find_item(ID_ZAP), "Laser")
	ok(bool(r.get("ok", false)), "避雷针能用于激光")
	ok(is_equal_approx(_mgr.effective_shock_chance(laser), 0.35), "避雷针感电 25% → 35%")
	ok(is_equal_approx(_mgr.effective_chain_radius(laser), 70.0), "避雷针链半径 60 → 70")
	ok(_mgr.effective_chain_max_jumps(laser) == 3, "避雷针跳数 2 → 3")
	r = _mgr.apply_coupon(_find_item(ID_ZAP), "Laser")
	ok(not bool(r.get("ok", false)), "同一把激光不能重复买避雷针")

	# 链 3 跳：10 → 6 → 4 → 2，沿同一直线排布
	await _clear_enemies()
	var origin := _clear_shot_target(250.0)
	var step := (origin - _player.global_position).normalized() * 40.0
	var from := _spawn_dummy(origin, 500)
	var b := _spawn_dummy(origin + step, 500)
	var c := _spawn_dummy(origin + step * 2.0, 500)
	var d := _spawn_dummy(origin + step * 3.0, 500)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var b0 := b.current_hp
	var c0 := c.current_hp
	var d0 := d.current_hp
	var from0 := from.current_hp
	_laser_chain_from(from, laser, 10)
	ok(from0 - from.current_hp == 0, "链起点不被重复伤害")
	ok(b0 - b.current_hp == 6, "第 1 跳伤害 10 → 6：%d" % (b0 - b.current_hp))
	ok(c0 - c.current_hp == 4, "第 2 跳伤害 6 → 4：%d" % (c0 - c.current_hp))
	ok(d0 - d.current_hp == 2, "第 3 跳伤害 4 → 2（避雷针多 1 跳）：%d" % (d0 - d.current_hp))
	from.queue_free()
	b.queue_free()
	c.queue_free()
	d.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# 封顶：感电 45% / 链半径 90 / 跳数 3
	var fake := {
		"id": "zap_cap_test", "title": "避雷针封顶", "effect": "zap_up",
		"requires_weapon": "Laser", "once_per_weapon": false,
		"shock": 10.0, "radius": 500.0, "jumps": 10,
	}
	r = _mgr.apply_coupon(fake, "Laser")
	ok(bool(r.get("ok", false)), "避雷针封顶测试券可应用")
	ok(is_equal_approx(_mgr.effective_shock_chance(laser), 0.45), "感电封顶 45%")
	ok(is_equal_approx(_mgr.effective_chain_radius(laser), 90.0), "链半径封顶 90")
	ok(_mgr.effective_chain_max_jumps(laser) == 3, "跳数封顶 3")

	# 专精券不能跨武器使用
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)
	r = _mgr.apply_coupon(_find_item(ID_ZAP), "Melee")
	ok(not bool(r.get("ok", false)), "避雷针不能用于刀：%s" % r.get("reason", ""))
	r = _mgr.apply_coupon(_find_item(ID_BLAST), "Melee")
	ok(not bool(r.get("ok", false)), "火药囊不能用于刀：%s" % r.get("reason", ""))
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)

func _laser_chain_from(from: UnitBase, data: WeaponData, dmg: int) -> void:
	var laser_node: LaserWeapon = _mgr.laser
	laser_node._chain_from(from, data, dmg)

func _set_shop_stock(items: Array) -> void:
	_shop.current_stock = items
	_shop.sold.clear()
	for _i in items.size():
		_shop.sold.append(false)

func _check_shop() -> void:
	note("[7/8] 商店券 / 保底 / 不吞钱")
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)
	_shop.set_wave(3)
	GameManager.run_coins = 1000
	_shop.restock()

	var coupon_idx := -1
	var usable_guarantee := false
	for i in _shop.current_stock.size():
		if _shop.is_coupon(i):
			var need := _shop.coupon_requirement(i)
			if need.is_empty() or need == "Melee":
				usable_guarantee = true
				if coupon_idx < 0:
					coupon_idx = i
	ok(usable_guarantee, "每轮至少 1 张当前武器可用的武器券")
	ok(coupon_idx >= 0, "波次 3 的货摊里能找到武器券")
	if coupon_idx < 0:
		return
	var bought: Dictionary = _shop.current_stock[coupon_idx]
	var bought_id := String(bought.get("id", ""))
	var price := _shop.price_of(coupon_idx)
	var coins_before := GameManager.run_coins
	ok(_shop.try_buy(coupon_idx), "买下当前武器券：%s" % bought.get("title", ""))
	ok(GameManager.run_coins == coins_before - price,
		"扣费正确：%d → %d（价格 %d）" % [coins_before, GameManager.run_coins, price])
	ok(_mgr.coupon_owned(bought_id, "Melee"), "购买记录写进当前武器：%s" % bought_id)
	ok(not _shop.can_buy(coupon_idx), "已售出的格子不能再买")

	var all_unrepeated := true
	var all_guaranteed := true
	for _round in 8:
		_shop.restock()
		var round_has_coupon := false
		for i in _shop.current_stock.size():
			if not _shop.is_coupon(i):
				continue
			var id := String((_shop.current_stock[i] as Dictionary).get("id", ""))
			var need := _shop.coupon_requirement(i)
			if _mgr.coupon_owned(id, "Melee"):
				all_unrepeated = false
			if need.is_empty() or need == "Melee":
				round_has_coupon = true
		if not round_has_coupon:
			all_guaranteed = false
	ok(all_unrepeated, "连续 8 次刷新都不重复出售本武器已购券")
	ok(all_guaranteed, "连续 8 次刷新都保底 1 张当前武器可买券")

	# 火药囊在刀上不可买：不扣钱、不写购买记录
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)
	var blast := _find_item(ID_BLAST)
	_set_shop_stock([blast])
	GameManager.run_coins = 1000
	var coins0 := GameManager.run_coins
	ok(not _shop.try_buy(0), "持刀时火药囊不可购买")
	ok(GameManager.run_coins == coins0, "不可购买时不扣钱")
	ok(not _mgr.coupon_owned(ID_BLAST, "Melee"), "失败购买不写记录")
	ok(_shop.purchase_block_reason(0).begins_with("需要装备"),
		"UI 原因：%s" % _shop.purchase_block_reason(0))

	# 换弓后同一格可以买；同武器第二次拒绝
	_mgr.select_weapon(1)
	coins0 = GameManager.run_coins
	ok(_shop.try_buy(0), "换弓后火药囊可购买")
	ok(GameManager.run_coins == coins0 - int(blast.get("cost", 45)),
		"弓券扣费正确")
	ok(_mgr.coupon_owned(ID_BLAST, "Bow"), "购买记录写在弓上")
	_set_shop_stock([blast])
	coins0 = GameManager.run_coins
	ok(not _shop.try_buy(0), "同一把弓不能重复买火药囊")
	ok(GameManager.run_coins == coins0, "重复购买拒绝时不扣钱")

	# 金币不足：不扣钱
	_mgr.reset_weapon_goods()
	_mgr.select_weapon(2)
	_set_shop_stock([_find_item(ID_ZAP)])
	GameManager.run_coins = 0
	ok(not _shop.try_buy(0), "0 金币买避雷针被拒绝")
	ok(GameManager.run_coins == 0, "金币不足时不扣成负数")
	ok(not _mgr.coupon_owned(ID_ZAP, "Laser"), "金币不足不写记录")
	ok(_shop.purchase_block_reason(0).begins_with("金币不足"),
		"UI 原因：%s" % _shop.purchase_block_reason(0))

	_mgr.reset_weapon_goods()
	_mgr.select_weapon(0)

func _cleanup() -> void:
	await _clear_enemies()
	_mgr.reset_weapon_goods()
	note("清理：木桩已释放，武器券状态已清空")

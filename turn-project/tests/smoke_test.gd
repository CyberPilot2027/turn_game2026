extends Node
## 冒烟测试：加载 main.tscn，按秒推进并记录关键状态
## 覆盖：波次（普通/精英/Boss）、三武器切换与命中、暴击/打击感、暂停、购买、死亡结算、局外成长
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
var _did_weapon_check: bool = false
var _did_elite_check: bool = false
var _did_boss_check: bool = false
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
	var elites := 0
	var bosses := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e is UnitBase and (e as UnitBase).alive:
			enemies += 1
			var u := e as UnitBase
			if u.is_elite:
				elites += 1
			if u.is_boss:
				bosses += 1
			var d: float = u.global_position.distance_to(main.get("player").global_position)
			nearest = minf(nearest, d)
	var p = main.get("player")
	note("t=%2ds wave=%d(%s) pending=%d enemies=%d(精英%d/Boss%d 最近%.0fpx) pickups=%d coins=%d kills=%d hp=%d/%d dmg=%d" % [
		_step, _wave(), String(main.get("wave_kind")), int(main.get("pending_spawns")),
		enemies, elites, bosses, nearest,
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
		# 三武器：切换循环 + 三种攻击各自命中木桩
		_did_weapon_check = true
		_check_weapons()
	# 相机震动（打击感）验证：注入 trauma 后应看到非零 offset，并在约 1s 内衰减回 0
	if _step == 3 and not _did_shake_check:
		_did_shake_check = true
		_check_camera_shake()
	# 固定商人：购买第一件货物 + 付费刷新（自动验证扣费/属性/涨价曲线）
	if _step == 4 and not _did_purchase:
		_did_purchase = true
		GameManager.add_coins(60)
		var shop = main.get("shop_manager")
		var item: Dictionary = shop.current_stock[0] if shop.current_stock.size() > 0 else {}
		note("购买前 coins=%d 货物=%s(%s) 价格=%d 刷新价=%d" % [
			GameManager.run_coins, String(item.get("title", "?")),
			String(item.get("stat", "?")), shop.price_of(0), shop.get_refresh_cost()])
		var bought: bool = shop.try_buy(0)
		note("购买后 coins=%d ok=%s 玩家伤害=%d 已购升级=%d 已售罄=%s" % [
			GameManager.run_coins, str(bought), main.get("player").damage,
			main.get("player").upgrades_taken, str(shop.is_sold(0))])
		shop.try_refresh()
		note("刷新后 coins=%d 刷新价=%d 货物=%d 件" % [
			GameManager.run_coins, shop.get_refresh_cost(), shop.current_stock.size()])
	# 精英波（第 3 波）：规则判定 + 精英数量/外观/血条
	if _step == 5 and not _did_elite_check:
		_did_elite_check = true
		_check_elite_wave()
	# Boss 波（第 5 波）：Boss 生成 + 半血狂暴
	if _step == 6 and not _did_boss_check:
		_did_boss_check = true
		_check_boss_wave()
	# 打开自动战斗，让角色自己跑，观察波次推进
	if _step == 7 and not _did_auto_battle:
		_did_auto_battle = true
		_check_auto_battle()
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

# ------------------------------------------------------------
# 三武器：切换循环 + 每种武器命中木桩（木桩冻结 AI，避免干扰）
# ------------------------------------------------------------
func _check_weapons() -> void:
	var p: PlayerUnit = main.get("player")
	var wm: WeaponManager = p.weapon_manager
	if wm == null:
		note("武器: 未找到 WeaponManager（FAIL）")
		return
	var names: Array[String] = []
	for _i in 3:
		var w: WeaponData = wm.get_current()
		names.append("%s(%s)" % [w.display_name, w.weapon_type])
		wm.switch_weapon()
	note("武器: 循环切换 %s → 回到 %s" % [" → ".join(names), wm.get_current().display_name])
	var hud_label := main.get_node_or_null("HUD/TopLeft/Panel/VBox/WeaponLabel") as Label
	if hud_label:
		note("武器: HUD 标签 = %s" % hud_label.text)

	# 刀：近战扇形
	while wm.current_index != 0:
		wm.switch_weapon()
	var melee_dummy := _spawn_dummy(p.global_position + Vector2(26, 0), 500)
	var melee_before := melee_dummy.current_hp
	wm.try_attack_at(melee_dummy.global_position)
	var melee_dmg := melee_before - melee_dummy.current_hp
	note("武器[刀]: 26px 命中 伤害=%d（基础 15 + 攻击加成 %d）" % [melee_dmg, p.weapon_damage_bonus])
	melee_dummy.queue_free()
	# queue_free 在本帧末尾才真正移除：必须等两帧，否则箭矢/射线会先命中这块木桩
	await get_tree().process_frame
	await get_tree().process_frame

	# 弓：发射箭矢，等它飞到 180px 外的木桩
	var bow_target := _clear_shot_target(p, 180.0)
	var bow_dummy := _spawn_dummy(bow_target, 500)
	var bow_before := bow_dummy.current_hp
	wm.switch_weapon()  # 刀 → 弓（切枪清冷却）
	wm.try_attack_at(bow_dummy.global_position)
	await get_tree().create_timer(0.6).timeout
	var bow_dmg := bow_before - bow_dummy.current_hp
	note("武器[弓]: 180px 箭矢命中 伤害=%d（基础 9）" % bow_dmg)
	bow_dummy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# 激光：即时射线（280px 内确保无障碍物遮挡）
	var laser_target := _clear_shot_target(p, 280.0)
	var laser_dummy := _spawn_dummy(laser_target, 500)
	# 刚生成的碰撞体要等物理帧刷入 space state，射线才查得到
	await get_tree().physics_frame
	await get_tree().physics_frame
	var laser_before := laser_dummy.current_hp
	wm.switch_weapon()  # 弓 → 激光
	wm.try_attack_at(laser_dummy.global_position)
	var laser_dmg := laser_before - laser_dummy.current_hp
	note("武器[激光]: 280px 射线命中 伤害=%d（基础 5）" % laser_dmg)
	laser_dummy.queue_free()
	wm.switch_weapon()  # 激光 → 刀
	await _check_fx_sync()

# ------------------------------------------------------------
# v7.1 特效 = 判定的回放：火花数必须 == 真实受伤数，弧几何必须来自命中点
# ------------------------------------------------------------
func _check_fx_sync() -> void:
	var p: PlayerUnit = main.get("player")
	var wm: WeaponManager = p.weapon_manager
	if wm == null or wm.melee == null:
		note("特效同步: FAIL 未找到 WeaponManager / MeleeWeapon")
		return
	wm.select_weapon(0)
	var knife: WeaponData = wm.get_current()
	var melee: MeleeWeapon = wm.melee

	# ---------- ① 刀·命中：两只木桩分居挥砍扇区左右、距离不同 ----------
	var a_pos := p.global_position + Vector2(22.0, -16.0)
	var b_pos := p.global_position + Vector2(32.0, 18.0)
	var dummy_a := _spawn_dummy(a_pos, 500)
	var dummy_b := _spawn_dummy(b_pos, 500)
	await get_tree().physics_frame
	var snap_a := _enemy_snapshot()
	var sparks0 := _fx_group("fx_spark")
	var slashes0 := _fx_group("fx_slash")
	wm.try_attack_at((a_pos + b_pos) * 0.5)
	var sparks_a := _fx_new(sparks0, "fx_spark")
	var slashes_a := _fx_new(slashes0, "fx_slash")
	var hurt_a := _damaged_since(snap_a)
	note("特效同步[刀·命中]: 木桩掉血 %d/%d 真实受伤 %d 个 → 火花 %d 个 / 新增弧 %d 条（火花必须 == 受伤数）" % [
		500 - dummy_a.current_hp, 500 - dummy_b.current_hp, hurt_a.size(),
		sparks_a.size(), slashes_a.size()])
	if hurt_a.is_empty():
		note("特效同步[刀·命中]: FAIL 扇形内的木桩没被判定命中")
	if sparks_a.size() != hurt_a.size():
		note("特效同步[刀·命中]: FAIL 火花数(%d) != 真实受伤数(%d)" % [sparks_a.size(), hurt_a.size()])
	var arc := _nearest_fx(slashes_a, p.global_position) as Node2D
	if arc == null:
		note("特效同步[刀·命中]: FAIL 玩家位置没有生成弧光")
	else:
		var half: float = float(arc.get("arc_half"))
		var radius: float = float(arc.get("arc_radius"))
		var center: float = float(arc.get("arc_center"))
		var alpha: float = float(arc.get("arc_alpha"))
		var max_dist := 0.0
		var overflow := 0.0
		for s in sparks_a:
			var to: Vector2 = (s as Node2D).global_position - p.global_position
			max_dist = maxf(max_dist, to.length())
			overflow = maxf(overflow, absf(angle_difference(center, to.angle())) - half)
		var radius_ok: bool = absf(radius - (max_dist + MeleeWeapon.ARC_PAD)) <= 0.6
		note("特效同步[刀·命中]: 弧 中心=%+.1f° 半角=%.1f° 半径=%.1f 最远命中=%.1f 透明度=%.2f 罩住全部火花=%s" % [
			rad_to_deg(center), rad_to_deg(half), radius, max_dist, alpha, str(overflow <= 0.02)])
		note("特效同步[刀·命中]: 半径 = 最远命中 + %.0f → %s（实测 %.1f）" % [
			MeleeWeapon.ARC_PAD, "对" if radius_ok else "FAIL", radius])
		if overflow > 0.02:
			note("特效同步[刀·命中]: FAIL 弧没罩住全部命中点（越界 %.2f°）" % rad_to_deg(overflow))
		if not radius_ok:
			note("特效同步[刀·命中]: FAIL 弧半径不是「最远命中 + 余量」")

	# ---------- ② 刀·落空：半径 = reach 的半透明弱弧，且没有火花 ----------
	var far := Vector2(8000.0, 8000.0)
	var sparks1 := _fx_group("fx_spark")
	var slashes1 := _fx_group("fx_slash")
	melee.attack(knife, far, far + Vector2(knife.range_length, 0.0))
	var sparks_b := _fx_new(sparks1, "fx_spark")
	var slashes_b := _fx_new(slashes1, "fx_slash")
	var miss_arc := _nearest_fx(slashes_b, far) as Node2D
	if miss_arc == null:
		note("特效同步[刀·落空]: FAIL 没有生成弱弧")
	else:
		var m_alpha: float = float(miss_arc.get("arc_alpha"))
		var m_radius: float = float(miss_arc.get("arc_radius"))
		note("特效同步[刀·落空]: 火花=%d（必须 0） 弱弧透明度=%.2f 半径=%.1f（= reach %.0f）" % [
			sparks_b.size(), m_alpha, m_radius, knife.range_length])
		if sparks_b.size() != 0:
			note("特效同步[刀·落空]: FAIL 落空仍然生成火花")
		if absf(m_alpha - MeleeWeapon.MISS_ALPHA) > 0.01:
			note("特效同步[刀·落空]: FAIL 落空弧透明度不是 %.2f" % MeleeWeapon.MISS_ALPHA)
		if absf(m_radius - knife.range_length) > 0.01:
			note("特效同步[刀·落空]: FAIL 落空弧半径不是 reach")

	# ---------- ③ 弓：火花只在真实命中处（火花 0.15s 就散，逐帧收集） ----------
	dummy_a.queue_free()
	dummy_b.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var bow_target := _clear_shot_target(p, 150.0)
	var bow_dummy := _spawn_dummy(bow_target, 500)
	await get_tree().physics_frame
	var snap_bow := _enemy_snapshot()
	var bow_sparks0 := _fx_group("fx_spark")
	wm.select_weapon(1)
	wm.try_attack_at(bow_dummy.global_position)
	var seen: Array = []
	var t_left := 0.9
	while t_left > 0.0:
		await get_tree().process_frame
		t_left -= get_process_delta_time()
		for n in _fx_group("fx_spark"):
			if not bow_sparks0.has(n) and not seen.has(n):
				seen.append(n)
	var hurt_bow := _damaged_since(snap_bow)
	note("特效同步[弓]: 箭矢真实命中 %d 个 → 火花 %d 个（逐帧收集） 木桩掉血 %d" % [
		hurt_bow.size(), seen.size(), 500 - bow_dummy.current_hp])
	if seen.size() != hurt_bow.size():
		note("特效同步[弓]: FAIL 火花数 != 真实受伤数")

	# ---------- ④ 激光：光束终点 = 真实命中点，火花同步 ----------
	bow_dummy.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var laser_target := _clear_shot_target(p, 260.0)
	var laser_dummy := _spawn_dummy(laser_target, 500)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var snap_laser := _enemy_snapshot()
	var laser_sparks0 := _fx_group("fx_spark")
	wm.select_weapon(2)
	wm.try_attack_at(laser_dummy.global_position)
	var laser_sparks := _fx_new(laser_sparks0, "fx_spark")
	var hurt_laser := _damaged_since(snap_laser)
	var spark_to_dummy := -1.0
	if not laser_sparks.is_empty():
		spark_to_dummy = (laser_sparks[0] as Node2D).global_position.distance_to(
			laser_dummy.global_position)
	note("特效同步[激光]: 真实受伤 %d 个 → 火花 %d 个 火花到木桩圆心=%.1fpx（贴体表 ≤ 半径+2）" % [
		hurt_laser.size(), laser_sparks.size(), spark_to_dummy])
	if laser_sparks.size() != hurt_laser.size():
		note("特效同步[激光]: FAIL 火花数 != 真实受伤数")
	if laser_sparks.is_empty() or spark_to_dummy > laser_dummy.body_radius + 2.0:
		note("特效同步[激光]: FAIL 火花不在真实命中点")

	laser_dummy.queue_free()
	wm.select_weapon(0)

## 场景里所有 FX 节点（按组取）
func _fx_group(group: String) -> Array:
	return get_tree().get_nodes_in_group(group)

## 本次操作新增的 FX 节点（快照差集，不会把敌人挥砍的弧算进来）
func _fx_new(before: Array, group: String) -> Array:
	var out: Array = []
	for n in _fx_group(group):
		if not before.has(n):
			out.append(n)
	return out

## 离指定坐标最近的 FX 节点（世界里同时可能有别的弧，按位置挑自己那条）
func _nearest_fx(nodes: Array, pos: Vector2) -> Node:
	var best: Node = null
	var best_d := INF
	for n in nodes:
		if not (is_instance_valid(n) and n is Node2D):
			continue
		var d: float = (n as Node2D).global_position.distance_to(pos)
		if d < best_d:
			best_d = d
			best = n
	return best

## 敌人血量+坐标快照：用来算"这一下到底谁掉了血"
func _enemy_snapshot() -> Array:
	var out: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (is_instance_valid(e) and e is UnitBase):
			continue
		var u := e as UnitBase
		out.append({"node": u, "hp": u.current_hp, "pos": u.global_position})
	return out

## 对比快照：返回所有"掉过血"的坐标（含被一击打死、节点已释放的）
func _damaged_since(snap: Array) -> Array:
	var out: Array = []
	for rec in snap:
		var n: Variant = rec["node"]
		if not is_instance_valid(n):
			out.append(rec["pos"])
		elif (n as UnitBase).current_hp < int(rec["hp"]):
			out.append(rec["pos"])
	return out

## 生成一个冻结 AI 的高血量木桩（用于确定性地验证武器伤害）
func _spawn_dummy(pos: Vector2, hp: int) -> UnitBase:
	var scene: PackedScene = load("res://scenes/units/enemy.tscn")
	var e: UnitBase = scene.instantiate()
	e.max_hp = hp
	e.damage = 1
	e.move_speed = 0.0
	e.attack_range = 1.0
	e.attack_cooldown = 999.0
	e.body_radius = 16.0
	e.body_color = Color(0.72, 0.74, 0.8)
	e.behavior = "melee"
	(main.get_node("Units") as Node2D).add_child(e)
	e.global_position = pos
	# 只停逻辑处理，保留物理体：PROCESS_MODE_DISABLED 会让木桩从物理空间里消失，
	# 导致箭矢 body_entered / 激光 RayCast 都检测不到它
	e.set_physics_process(false)
	var sm: UnitStateMachine = e.get_node_or_null("StateMachine") as UnitStateMachine
	if sm != null:
		sm.set_physics_process(false)
	return e

## 找一个 280px 内不被障碍物挡住的方向（避免武器测试被岩石干扰）
func _clear_shot_target(p: Node2D, dist: float) -> Vector2:
	var space := p.get_world_2d().direct_space_state
	for i in 12:
		var a := TAU * float(i) / 12.0
		var target: Vector2 = p.global_position + Vector2(cos(a), sin(a)) * dist
		var query := PhysicsRayQueryParameters2D.create(p.global_position, target, 4)
		var hit := space.intersect_ray(query)
		if hit.is_empty() and bool(main.call("_is_free_point", target)):
			return target
	return p.global_position + Vector2(dist, 0)

# ------------------------------------------------------------
# 自动战斗（F）：与手动共用 WeaponManager 冷却 + 当前武器，suppressed 时禁火
# ------------------------------------------------------------
func _check_auto_battle() -> void:
	var p: PlayerUnit = main.get("player")
	var wm: WeaponManager = p.weapon_manager
	if wm == null:
		note("自动战斗: FAIL 未找到 WeaponManager")
		return
	wm.select_weapon(0)  # 刀：瞬时判定，便于确定性验证
	var dummy := _spawn_dummy(p.global_position + Vector2(26, 0), 500)
	p.target = dummy
	# suppressed 是硬闸：商店/结算等全屏 UI 打开时任何入口都不能开火
	wm.suppressed = true
	var before_block := dummy.current_hp
	var block_allowed := wm.try_attack_at(dummy.global_position)
	var block_dmg := before_block - dummy.current_hp
	wm.suppressed = false
	note("自动战斗[suppressed]: try_attack_at=%s 伤害=%d（预期 false / 0）" % [
		"漏放" if block_allowed else "被拒", block_dmg])

	# 自动开火：一次 _auto_fire_tick 应按当前武器伤害命中，且立刻进入冷却
	p.set_auto_battle(true)
	var before_auto := dummy.current_hp
	wm._auto_fire_tick()
	var auto_dmg := before_auto - dummy.current_hp
	var manual_blocked := not wm.try_attack_at(dummy.global_position)
	note("自动战斗[开火]: auto_fire=%s 武器=%s 间隔=%.2fs 射程=%.0fpx 伤害=%d（基础 15 + 加成 %d）与手动共用冷却=%s" % [
		str(wm.auto_fire), wm.get_current().display_name, wm.current_interval(), wm.current_range(),
		auto_dmg, p.weapon_damage_bonus, str(manual_blocked)])
	note("自动战斗已开启（当前武器自动索敌）")
	dummy.queue_free()

# ------------------------------------------------------------
# 精英波 / Boss 波
# ------------------------------------------------------------
func _check_elite_wave() -> void:
	var kinds: Array[String] = []
	for n in [1, 3, 5, 6, 10, 15]:
		kinds.append("%d:%s" % [n, String(main.call("wave_kind_for", n))])
	note("波次规则(3/5取模): %s" % "  ".join(kinds))

	main.call("debug_start_wave", 3)
	var elites: Array[UnitBase] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e is UnitBase and (e as UnitBase).is_elite and (e as UnitBase).alive:
			elites.append(e)
	if elites.is_empty():
		note("精英波: FAIL 未找到精英")
		return
	var e := elites[0]
	var bar := e.get_node_or_null("HPBar") as ProgressBar
	var name_label := e.get_node_or_null("NameLabel") as Label
	note("精英波: wave=%d kind=%s 数量=%d 名称=%s 半径=%.0f HP=%d/%d 血条可见=%s 尺寸=%.0fx%.0f 名字可见=%s 金币=%d" % [
		_wave(), String(main.get("wave_kind")), elites.size(), e.display_name, e.body_radius,
		e.current_hp, e.max_hp,
		str(bar.visible) if bar else "无",
		bar.size.x if bar else 0.0, bar.size.y if bar else 0.0,
		str(name_label.visible) if name_label else "无",
		e.coin_value,
	])

func _check_boss_wave() -> void:
	main.call("debug_start_wave", 5)
	var boss: UnitBase = null
	var guards := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (is_instance_valid(e) and e is UnitBase):
			continue
		var u := e as UnitBase
		if not u.alive:
			continue
		if u.is_boss:
			boss = u
		elif not u.is_elite:
			guards += 1
	if boss == null:
		note("Boss 波: FAIL 未找到 Boss")
		return
	var bar := boss.get_node_or_null("HPBar") as ProgressBar
	var speed_before := boss.move_speed
	var rate_before := boss.attack_rate_mult
	var hp_before := boss.current_hp
	# 打到 55%（越过 50% 阈值），验证狂暴只触发一次且属性生效
	boss.take_damage(int(ceil(float(boss.max_hp) * 0.55)))
	note("Boss 波: wave=%d kind=%s 名称=%s 半径=%.0f 护卫=%d HP=%d→%d/%d 血条可见=%s max=%.0f 尺寸=%.0fx%.0f" % [
		_wave(), String(main.get("wave_kind")), boss.display_name, boss.body_radius, guards,
		hp_before, boss.current_hp, boss.max_hp,
		str(bar.visible) if bar else "无",
		bar.max_value if bar else 0.0,
		bar.size.x if bar else 0.0, bar.size.y if bar else 0.0,
	])
	note("Boss 狂暴: enraged=%s 速度 %.0f→%.0f 攻速倍率 %.2f→%.2f 颜色=%s" % [
		str(boss.enraged), speed_before, boss.move_speed, rate_before, boss.attack_rate_mult,
		str(boss.body_color),
	])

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


extends Node
## 像素立绘自检（v6.0 起；v7.6 补「武器三件套 + 竞技场地砖」）：
##   程序化贴图 / 地砖 / 背景接线 / 数据映射 / 注入链路 / 玩家立绘 / 手持武器 / 死亡分裂
## 运行：godot --headless --path . res://tests/pixel_art_test.tscn
## 退出码：0 = 全部通过，1 = 有断言失败
## 日志：user://pixel_art_test_log.txt（headless 下 stdout 是块缓冲，直接 print 看不到）
##
## 与 smoke_test 的分工：smoke_test 跑玩法长流程，本测试只盯像素美术这条新链路——
##   PixelArt 生成 → GameData 解析（Mod 真素材优先）→ UnitBase.PixelVisual 注入 → 分裂子代
## 因为它能在 2 秒内跑完，适合改完美术/图标后立刻回归。
## 注意：断言写成"有真素材就用真素材、没有就回落程序化"，这样往 assets/pixel_mod/ 里
## 丢 PNG 之后本测试不会误报失败。

const LOG_PATH := "user://pixel_art_test_log.txt"
const ENEMY_SCENE := "res://scenes/units/enemy.tscn"
const MAIN_SCENE := "res://scenes/main.tscn"
## 立绘至少要有这么多不透明像素，否则说明画布全空 / 只画了点轮廓
const MIN_OPAQUE := 80

var _log: FileAccess = null
var _fails: int = 0
var _main: Node = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_log = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	note("=== pixel art test start ===")
	_check_procedural()
	_check_arena_art()
	await _check_background_wiring()

	_check_data_mapping()
	await _check_binding()
	await _check_player()
	await _check_weapon_visual()
	await _check_split()
	note("=== pixel art test end：%s（失败 %d 项）===" % ["通过" if _fails == 0 else "失败", _fails])
	if _log != null:
		_log.flush()
		_log.close()
		_log = null
	get_tree().paused = false
	get_tree().quit(0 if _fails == 0 else 1)

# ------------------------------------------------------------
func note(msg: String) -> void:
	print(msg)
	if _log != null:
		_log.store_line(msg)
		_log.flush()

## 断言：条件为假只记账不中断，最后统一给退出码
func ok(cond: bool, msg: String) -> void:
	if cond:
		note("  [OK] " + msg)
		return
	_fails += 1
	note("  [FAIL] " + msg)

# ------------------------------------------------------------
# 1. 程序化贴图
# ------------------------------------------------------------
func _check_procedural() -> void:
	var ids := PixelArt.ids()
	ok(ids.size() >= 13, "登记立绘 %d 张：%s" % [ids.size(), ", ".join(ids)])
	var differ := 0
	for id_v in ids:
		var id := String(id_v)
		var size := PixelArt.canvas_size(id)
		var idle := PixelArt.texture(id)
		var atk := PixelArt.texture(id, "attack")
		ok(idle != null and atk != null, "%s 待机/攻击帧已生成" % id)
		if idle == null or atk == null:
			continue
		ok(idle.get_width() == size and idle.get_height() == size,
			"%s 画布 = %dx%d" % [id, idle.get_width(), idle.get_height()])
		var n := _opaque(idle)
		ok(n >= MIN_OPAQUE, "%s 不透明像素 = %d（阈值 %d）" % [id, n, MIN_OPAQUE])
		var diff := _diff_pixels(idle.get_image(), atk.get_image())
		note("    攻击帧：不透明像素 %d，与待机帧差异 %d 像素" % [_opaque(atk), diff])
		if diff > 0:
			differ += 1
		ok(PixelArt.texture(id) == idle, "%s 命中静态缓存（同实例）" % id)
	ok(differ >= ids.size(), "%d 张立绘都有独立攻击帧（实际 %d 张）" % [ids.size(), differ])
	ok(PixelArt.texture("not_an_art") == null, "未登记 id 返回 null（回落几何体）")
	ok(PixelArt.canvas_size("not_an_art") == 32, "未登记 id 画布默认 32")

## 两帧之间颜色不同的像素数：判断攻击帧是否有"看得见"的形变
func _diff_pixels(a: Image, b: Image) -> int:
	if a == null or b == null or a.get_size() != b.get_size():
		return -1
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			if not a.get_pixel(x, y).is_equal_approx(b.get_pixel(x, y)):
				n += 1
	return n

func _opaque(tex: Texture2D) -> int:
	var img := tex.get_image()
	if img == null:
		return -1
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				n += 1
	return n

# ------------------------------------------------------------
# 2. 数据映射：JSON 敌人 → 立绘 id / 贴图 / 像素高
# ------------------------------------------------------------
func _check_data_mapping() -> void:
	var all := GameData.enemies()
	note("敌人原型 %d 个，PIXEL_MOD_DIR = %s" % [all.size(), GameData.PIXEL_MOD_DIR])
	ok(GameData.load_sprite("enemies/blue_soldier.png") == null
			or GameData.load_sprite("enemies/blue_soldier.png") is Texture2D,
		"Mod 素材通道可用（有 png 就用真素材，没有就程序化兜底）")
	var with_art := 0
	var handmade := 0
	for key_v in all:
		var key := String(key_v)
		var d: Dictionary = all[key]
		var art := GameData.enemy_art(d)
		if bool(d.get("hide_base_visual", false)):
			handmade += 1
			ok(art.is_empty(), "%s 自带手绘外观，不注入像素立绘（art='%s'）" % [key, art])
			continue
		ok(not art.is_empty(), "%s → 立绘 id '%s'" % [key, art])
		if art.is_empty():
			continue
		with_art += 1
		var rank := String(d.get("rank", "minion"))
		ok(GameData.sprite_for(art, rank) != null, "%s 待机贴图已解析（%s）" % [key, rank])
		var sub := String(GameData.PIXEL_SIDE_DIR.get(rank, "enemies/"))
		var has_mod := GameData.load_sprite("%s%s.png" % [sub, art]) != null
		var h := GameData.sprite_height(art, rank)
		ok(h == 0.0 if has_mod else is_equal_approx(h, float(PixelArt.canvas_size(art))),
			"%s 原始像素高 = %.0f（%s）" % [key, h, "Mod 素材自身高度" if has_mod else "程序化画布"])
	note("映射统计：像素立绘 %d 个 / 手绘 Boss %d 个" % [with_art, handmade])
	ok(with_art >= 10, "像素立绘覆盖的敌人原型 ≥ 10（实际 %d）" % with_art)
	GameData.clear_sprite_cache()
	ok(GameData.sprite_for("blue_soldier", "minion") != null, "clear_sprite_cache 后可重新解析")

# ------------------------------------------------------------
# 3. 注入链路：enemy.tscn + pixel_* 字段 → PixelVisual
# ------------------------------------------------------------
func _check_binding() -> void:
	var scene: PackedScene = load(ENEMY_SCENE)
	var e: UnitBase = scene.instantiate()
	e.max_hp = 100
	e.damage = 1
	e.move_speed = 0.0
	e.attack_cooldown = 999.0
	e.body_radius = 24.0
	e.display_name = "测试铁甲蟹"
	e.pixel_idle = GameData.sprite_for("yellow_crab", "minion")
	e.pixel_attack = GameData.sprite_for("yellow_crab", "minion", true)
	e.pixel_height = GameData.sprite_height("yellow_crab", "minion")
	e.pixel_art_scale = 1.15
	add_child(e)
	e.global_position = Vector2.ZERO
	await get_tree().process_frame

	ok(e.has_pixel_sprite(), "注入后 has_pixel_sprite() = true")
	var pv := e.pixel_visual
	var spr := pv.get_node_or_null("Sprite") as Sprite2D
	ok(spr != null and spr.texture == e.pixel_idle, "Sprite2D 用了注入的待机贴图")
	ok(spr.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "放大过滤 = NEAREST（像素不糊）")
	var expect_scale := 24.0 * 2.0 / e.pixel_height * 1.15
	ok(absf(spr.scale.x - expect_scale) < 0.01,
		"体型缩放 = %.3f（body_radius*2/像素高 %.0f*art_scale，预期 %.3f）" % [
			spr.scale.x, e.pixel_height, expect_scale])
	var expect_top := 24.0 * 1.15
	ok(absf(pv.visual_top_offset() - expect_top) < 1.5,
		"立绘顶端 = %.1fpx（预期 %.1f，= body_radius*art_scale）" % [pv.visual_top_offset(), expect_top])

	# 朝向：不用负 scale，只翻 flip_h
	pv.set_facing(Vector2.LEFT)
	ok(spr.flip_h and pv.scale.x > 0.0, "向左时 flip_h=true 且 scale 保持正数")
	pv.set_facing(Vector2.RIGHT)
	ok(not spr.flip_h, "向右时 flip_h=false")

	# 攻击帧：播放 → 到点自动回待机
	pv.play_attack(1.0)
	ok(spr.texture == e.pixel_attack, "play_attack 切到攻击帧")
	pv._process(1.0)
	ok(spr.texture == e.pixel_idle and not pv.is_attacking(), "攻击帧结束后自动回待机帧")

	# 受击白闪 / 狂暴染色都只动 Sprite2D.modulate
	pv.flash()
	ok(spr.modulate.r > 1.5, "flash 立刻提亮（modulate.r = %.2f）" % spr.modulate.r)
	pv.set_enraged(true)
	ok(spr.modulate.g < 0.8, "狂暴泛红（modulate = %s）" % str(spr.modulate))
	pv.set_enraged(false)
	pv._process(0.5)

	# 精英血条：顶到立绘上方，而不是按碰撞半径硬算
	e.is_elite = true
	var bar := e.get_node_or_null("HPBar") as ProgressBar
	e.apply_special_visuals(1)
	ok(bar != null and bar.visible, "精英血条可见")
	var expect_bar_top := -(pv.visual_top_offset() + 12.0)
	ok(bar != null and is_equal_approx(bar.offset_top, expect_bar_top),
		"精英血条顶在立绘上方：offset_top = %.1f（预期 %.1f，几何体公式本会算 %.1f）" % [
			bar.offset_top if bar != null else 0.0, expect_bar_top, -(e.body_radius + 32.0)])

	e.queue_free()
	await get_tree().process_frame

	# 反例：没有贴图的老敌人必须回落几何体（smoke_test 的木桩就靠这条）
	var plain: UnitBase = scene.instantiate()
	plain.max_hp = 10
	plain.body_radius = 16.0
	add_child(plain)
	await get_tree().process_frame
	ok(not plain.has_pixel_sprite(), "未注入贴图 → has_pixel_sprite() = false（几何体兜底）")
	plain.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 4. 玩家：hero 立绘优先级（Mod → 程序化）与外观注入
# ------------------------------------------------------------
func _check_player() -> void:
	var mod_hero := GameData.load_sprite("player/hero.png")
	note("Mod 玩家素材：%s" % ("已找到 player/hero.png" if mod_hero != null else "无（用程序化 hero）"))
	var h := GameData.sprite_height("hero", "player")
	if mod_hero == null:
		ok(is_equal_approx(h, float(PixelArt.canvas_size("hero"))),
			"无 Mod 素材时像素高 = 程序化画布 %d" % PixelArt.canvas_size("hero"))
	else:
		ok(h == 0.0, "有 Mod 素材时像素高交给贴图自身高度（0）")
	var resolved := GameData.sprite_for("hero", "player")
	ok(resolved != null, "玩家立绘已解析（%s）" % ("Mod 真素材" if mod_hero != null else "程序化 hero"))
	ok(mod_hero == null or resolved == mod_hero, "有 Mod 素材时优先用真素材")
	var scene: PackedScene = load("res://scenes/units/player.tscn")
	var p: PlayerUnit = scene.instantiate()
	add_child(p)
	await get_tree().process_frame
	ok(p.has_pixel_sprite(), "玩家 PlayerUnit 已挂上像素立绘")
	ok(p.pixel_visual.get_node("Sprite").texture == resolved,
		"玩家 Sprite2D 用的是解析结果（hero）")
	ok(p.pixel_idle != GameData.sprite_for("blue_soldier", "minion"),
		"玩家立绘与蓝甲兵不同（避免混在杂兵里认不出）")
	p.queue_free()
	await get_tree().process_frame

# ------------------------------------------------------------
# 5. 死亡分裂：绿僵 → 2 只小僵尸（血量按 split_hp_scale 缩小）
# ------------------------------------------------------------
func _check_split() -> void:
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await get_tree().process_frame

	var data: Dictionary = GameData.enemies()["green_splitter"]
	var parent: UnitBase = _main.call("_spawn_from_data", data)
	if parent == null:
		ok(false, "无法生成绿僵（_spawn_from_data 返回 null）")
		return
	var parent_hp := parent.max_hp
	var pos := parent.global_position
	var expect_hp := maxi(1, int(round(float(parent_hp) * parent.split_hp_scale)))
	note("绿僵 hp=%d split=%d×%.2f → 子代理应 hp=%d" % [
		parent_hp, parent.split_count, parent.split_hp_scale, expect_hp])
	ok(parent.split_count == 2 and parent.split_enemy_id == "zombie_spawn",
		"绿僵分裂字段来自 JSON（%d 只 / %s）" % [parent.split_count, parent.split_enemy_id])

	parent.take_damage(parent_hp * 2)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame

	var kids: Array[UnitBase] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if not (is_instance_valid(n) and n is UnitBase):
			continue
		var u := n as UnitBase
		if not u.alive or u == parent:
			continue
		# 子代判定：血量正好是按比例缩小的那份，且贴着父体倒下
		if u.max_hp == expect_hp and u.global_position.distance_to(pos) <= 40.0:
			kids.append(u)
	ok(kids.size() == 2, "绿僵死亡分裂出 %d 只小僵尸（预期 2）" % kids.size())
	for k in kids:
		ok(k.coin_value == 1, "子代掉落压到 1 金币")
		ok(k.split_count == 0, "子代不会再分裂（防无限裂）")
		ok(k.has_pixel_sprite(), "子代也带像素立绘（%s）" % ("green_zombie" if k.pixel_idle != null else "无"))
		ok(is_equal_approx(k.hp_bar.max_value, float(expect_hp)), "子代血条 max = %.0f 与血量一致" % k.hp_bar.max_value)


# ------------------------------------------------------------
# 6. 手持武器（v6.9）：品红魔焰刃 —— 单帧甩动 + 刀柄支点 + 荧光拖尾
# ------------------------------------------------------------
func _check_weapon_visual() -> void:
	# 三把武器都要有持握配置 + 贴图（v7.6：弓 / 激光不再"切枪即隐藏"）
	for t in ["Melee", "Bow", "Laser"]:
		ok(WeaponSprite.has_art(t), "%s 登记了持握配置" % t)
		ok(WeaponSprite.resolve_texture(t) != null, "%s 贴图已解析" % t)
	note("刀贴图来源：%s" % ("真素材 res://assets/weapons/weapon_knife.png" if WeaponSprite.mod_texture("Melee") != null else "程序化品红魔焰刃（WeaponArt）"))

	var real := WeaponSprite.mod_texture("Melee")
	var tex := WeaponSprite.resolve_texture("Melee")
	ok(real == null or tex == real, "有真素材时优先用真素材")
	if real == null and tex != null:
		ok(tex.get_width() == WeaponArt.canvas_size(), "程序化刀画布 = %d×%d" % [tex.get_width(), tex.get_height()])
		var img := tex.get_image()
		ok(img.get_pixel(int(WeaponArt.HILT.x), int(WeaponArt.HILT.y)).a > 0.0, "刀柄像素不透明")
		ok(img.get_pixel(int(WeaponArt.TIP.x), int(WeaponArt.TIP.y)).a > 0.0, "刀尖像素不透明")

	# 弓 / 激光：画布、握把支点、枪口像素（闪光落点）都必须有像素
	_check_weapon_art("Bow", WeaponArt.ART_BOW, WeaponArt.BOW_GRIP, WeaponArt.BOW_MUZZLE, WeaponArt.BOW_CANVAS)
	_check_weapon_art("Laser", WeaponArt.ART_LASER, WeaponArt.LASER_GRIP, WeaponArt.LASER_MUZZLE, WeaponArt.LASER_CANVAS)

	# 弧光 / HUD 文本 / 枪口闪光 同一色系
	var knife: WeaponData = load("res://src/weapons/data/knife.tres")
	ok(knife.icon_color.r > 0.9 and knife.icon_color.g < 0.45 and knife.icon_color.b > 0.7,
		"knife.tres icon_color 是品红 %s（弧光/HUD/飘字一起变）" % str(knife.icon_color))
	ok(knife.icon_color.is_equal_approx(WeaponArt.MAGENTA), "tres 品红与 WeaponArt.MAGENTA 一致")
	var bow_data: WeaponData = load("res://src/weapons/data/bow.tres")
	ok(bow_data.icon_color.is_equal_approx(WeaponArt.BOW_ACCENT), "bow.tres icon_color = 弓身金饰色")
	var laser_data: WeaponData = load("res://src/weapons/data/laser.tres")
	ok(laser_data.icon_color.is_equal_approx(WeaponArt.LASER_CYAN), "laser.tres icon_color = 枪身青色")

	var scene: PackedScene = load("res://scenes/units/player.tscn")
	var p: PlayerUnit = scene.instantiate()
	add_child(p)
	await get_tree().process_frame
	var wv: WeaponSprite = p.weapon_visual
	p.set_physics_process(false)
	ok(wv != null, "玩家身上挂了 WeaponVisual")
	if wv == null:
		p.queue_free()
		return
	ok(wv.has_visual() and wv.current_type() == "Melee", "默认武器（刀）已显形")
	ok(wv.trail_enabled(), "刀记荧光拖尾（弓/激光关掉，免得和箭/光束重复）")
	var spr := wv.sprite()
	ok(spr.texture == tex, "Sprite2D 用了解析后的刀贴图")
	ok(spr.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "刀放大过滤 = NEAREST（不糊）")
	ok(spr.z_index > 0, "刀画在人物之上（z_index=%d）" % spr.z_index)

	# 支点：offset 必须把纹理原点挪到刀柄，甩刀才是“握刀挥”
	var expect_off: Vector2 = -(wv.hilt_uv() - Vector2(0.5, 0.5)) * Vector2(spr.texture.get_size())
	ok(spr.offset.distance_to(expect_off) < 0.51,
		"支点落在刀柄：offset=%s（预期 %s）" % [str(spr.offset), str(expect_off)])

	# 甩刀：出手角 → 峰值 → 回弹，同时记拖尾
	var rest := spr.rotation
	wv.play_attack()
	ok(wv.is_swinging(), "出手进入挥砍状态")
	await get_tree().create_timer(0.04).timeout
	var swung := absf(angle_difference(spr.rotation, rest))
	ok(swung > 0.2, "0.04s 已开始甩刀（Δ=%.2f rad ≈ %.0f°）" % [swung, rad_to_deg(swung)])
	ok(wv.trail_point_count() >= 2, "荧光拖尾已记录 %d 个点" % wv.trail_point_count())
	await get_tree().create_timer(0.35).timeout
	ok(not wv.is_swinging(), "甩刀 + 回弹结束（总时长 %.2fs）" % (wv.swing_time + wv.return_time))
	ok(absf(angle_difference(spr.rotation, wv.rest_angle())) < 0.12, "收刀回到待机角")
	ok(wv.trail_point_count() == 0, "拖尾淡出后已清空")

	# 镜像：面朝左时整把武器翻过去，握把仍在原点
	p.facing_angle = PI
	await get_tree().process_frame
	await get_tree().process_frame
	ok(spr.scale.x < 0.0, "面朝左时镜像（scale.x=%.2f）" % spr.scale.x)
	p.facing_angle = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	ok(spr.scale.x > 0.0, "面朝右时 scale.x 为正")

	# 切枪（v7.6）：弓 / 激光也显形 —— 换的是"手里的模型"，不是把武器藏起来
	for item in [[1, "Bow", WeaponArt.ART_BOW], [2, "Laser", WeaponArt.ART_LASER], [0, "Melee", WeaponArt.ART_KNIFE]]:
		p.weapon_manager.select_weapon(int(item[0]))
		await get_tree().process_frame
		ok(wv.has_visual(), "切到 %s → 手持模型显形" % item[1])
		ok(wv.current_type() == String(item[1]), "当前武器 = %s" % item[1])
		if WeaponSprite.mod_texture(String(item[1])) == null:
			ok(spr.texture == WeaponArt.texture(String(item[2])), "%s 用程序化贴图 %s" % [item[1], item[2]])
		ok(wv.trail_enabled() == (String(item[1]) == "Melee"), "%s 的拖尾开关正确" % item[1])

	# 枪口闪光：三把都有一瞬，且落在枪口 / 箭台（有像素的地方）
	for item in [[1, "弓"], [2, "激光"], [0, "刀"]]:
		p.weapon_manager.select_weapon(int(item[0]))
		await get_tree().process_frame
		var muzzle: Vector2 = wv.muzzle_position()
		wv.play_attack()
		ok(wv.flash_visible(), "%s 出手有枪口闪光" % item[1])
		ok(wv.flash_position().distance_to(muzzle) < 2.0,
			"%s 闪光落在枪口（差 %.2f px）" % [item[1], wv.flash_position().distance_to(muzzle)])
		await get_tree().create_timer(wv.flash_time + 0.06).timeout
		ok(not wv.flash_visible(), "%s 闪光 %.2fs 后自动收起" % [item[1], wv.flash_time])

	# 整链路：真实开火（fired 信号）→ 甩动 / 后坐
	p.weapon_manager.select_weapon(0)
	await get_tree().process_frame
	var fired := p.weapon_manager.try_attack_at(p.global_position + Vector2(40, 0))
	ok(fired and wv.is_swinging(), "开火信号已接到手持表现（玩家 → WeaponManager → WeaponVisual）")
	await get_tree().create_timer(0.3).timeout

	p.queue_free()
	await get_tree().process_frame
# ------------------------------------------------------------
# 7. 武器贴图（v7.6：刀 / 弓 / 激光三件套）
# ------------------------------------------------------------
## 单把武器的美术硬指标：画布 / 握把像素 / 枪口像素 / 不透明覆盖率 / 静态缓存
func _check_weapon_art(type: String, art_id: String, pivot: Vector2, muzzle: Vector2, canvas: Vector2i) -> void:
	if WeaponSprite.mod_texture(type) != null:
		note("%s 用真素材，跳过程序化断言" % type)
		return
	var tex := WeaponArt.texture(art_id)
	ok(tex != null, "%s 程序化贴图已生成（%s）" % [type, art_id])
	if tex == null:
		return
	ok(tex.get_width() == canvas.x and tex.get_height() == canvas.y,
		"%s 画布 = %d×%d" % [type, tex.get_width(), tex.get_height()])
	var img := tex.get_image()
	ok(img.get_pixel(int(pivot.x), int(pivot.y)).a > 0.0, "%s 握把像素不透明（支点不悬空）" % type)
	ok(img.get_pixel(int(muzzle.x), int(muzzle.y)).a > 0.0, "%s 枪口像素不透明（闪光有落点）" % type)
	var n := _opaque(tex)
	ok(n >= MIN_OPAQUE, "%s 不透明像素 = %d（阈值 %d）" % [type, n, MIN_OPAQUE])
	ok(WeaponArt.texture(art_id) == tex, "%s 命中静态缓存（同实例）" % type)

# ------------------------------------------------------------
# 8. 竞技场地砖（ArenaArt）+ main.tscn 的背景接线
# ------------------------------------------------------------
func _check_arena_art() -> void:
	var tex := ArenaArt.tile()
	ok(tex != null, "程序化地砖已生成（ArenaArt）")
	if tex == null:
		return
	ok(tex.get_width() == ArenaArt.tile_size() and tex.get_height() == ArenaArt.tile_size(),
		"地砖画布 = %d×%d" % [tex.get_width(), tex.get_height()])
	ok(_opaque(tex) == ArenaArt.tile_size() * ArenaArt.tile_size(), "地砖整块不透明（平铺不留洞）")
	ok(ArenaArt.tile() == tex, "地砖命中静态缓存（同实例）")

## 端到端：main.tscn 起来后真的有一张平铺背景（v7.5 钩子 + v7.6 兜底）
func _check_background_wiring() -> void:
	var m: Node = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	await get_tree().process_frame
	var bg := m.get_node_or_null("Background") as Sprite2D
	ok(bg != null, "main.tscn 挂了 Background 精灵（地面不再是一块纯色矩形）")
	if bg != null:
		ok(bg.texture_repeat == CanvasItem.TEXTURE_REPEAT_ENABLED, "背景开启重绘平铺（不是拉伸糊成一片）")
		ok(bg.region_enabled and bg.region_rect.size.length() > 100.0,
			"背景区域覆盖整个竞技场（%s）" % str(bg.region_rect.size))
		ok(bg.z_index < 0, "背景压在角色下面（z_index=%d）" % bg.z_index)
		note("地面来源：%s" % ("真素材 res://assets/pixel_mod/world/background.png" if bool(m.get("_bg_from_mod"))
			else "程序化 ArenaArt 地砖（%d×%d，导出后同一张 PNG）" % [ArenaArt.tile_size(), ArenaArt.tile_size()]))
	m.queue_free()
	await get_tree().process_frame


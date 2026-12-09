extends Node2D
## ============================================================
## 主场景：波次生成 / 战利品掉落 / 固定商人商店装配 / 结算 / 各系统装配
## ============================================================

const PLAYER_SCENE := preload("res://scenes/units/player.tscn")
const ENEMY_SCENE := preload("res://scenes/units/enemy.tscn")
const PICKUP_SCENE := preload("res://scenes/units/pickup.tscn")
const OBSTACLE_SCENE := preload("res://scenes/world/obstacle.tscn")
const OCTO_MEOW_SCENE := preload("res://scenes/enemies/octo_meow.tscn")
const ABYSS_OVERLORD_SCENE := preload("res://scenes/enemies/abyss_overlord.tscn")
## v7.4 新 Boss 链（40 波起，每 5 波一个，循环使用）
const EYE_PALM_SCENE := preload("res://scenes/enemies/eye_palm.tscn")
const FILTH_GOLEM_SCENE := preload("res://scenes/enemies/filth_golem.tscn")
const RAGING_BRAIN_SCENE := preload("res://scenes/enemies/raging_brain.tscn")
## 新 Boss 链起点：文档里的 38/43/48/53 对齐到本工程的 boss_every = 5 → 40/45/50/55
const NEW_BOSS_START_WAVE := 40
const NEW_BOSS_CHAIN: Array[String] = [
	"plague_skull", "eye_palm", "filth_golem", "raging_brain",
]

## Boss 数据兜底：data/enemies.json 被改坏/缺条目时仍能正常开局
const OCTO_MEOW_FALLBACK := {
	"name": "章鱼喵",
	"max_hp": 300.0,
	"damage": 14.0,
	"speed": 96.0,
	"attack_range": 110.0,
	"attack_cooldown": 1.4,
	"body_radius": 40.0,
	"color": "#ff5f6d",
	"shape": "circle",
	"behavior": "melee",
	"preferred_distance": 0.0,
	"coin_value": 40,
	"is_boss": true,
	"hide_base_visual": true,
}
const ABYSS_OVERLORD_FALLBACK := {
	"name": "深渊督军",
	"max_hp": 300.0,
	"damage": 8.0,
	"speed": 76.0,
	"attack_range": 300.0,
	"attack_cooldown": 3.2,
	"body_radius": 30.0,
	"color": "#a76bff",
	"shape": "triangle",
	"behavior": "ranged",
	"preferred_distance": 260.0,
	"coin_value": 40,
	"is_boss": true,
	"hide_base_visual": true,
}
## v7.4 四个新 Boss 的兜底数值。**故意不抄文档里的绝对血量**：
## 本工程的 EnemyScaler 是二次曲线（1 + 0.2w + 0.015w²），40 波时 ×33、
## 55 波时 ×57。文档的 560/620/900/480 在 40 波会变成 18k+，直接变成"打不动的墙"。
## 这里给的是"和章鱼喵（300）同一量级"的基数，成长交给曲线。
const PLAGUE_SKULL_FALLBACK := {
	"name": "瘟疫骷髅",
	"max_hp": 310.0,
	"damage": 16.0,
	"speed": 92.0,
	"attack_range": 58.0,
	"attack_cooldown": 1.15,
	"body_radius": 34.0,
	"color": "#8fd46a",
	"shape": "circle",
	"behavior": "melee",
	"preferred_distance": 0.0,
	"coin_value": 40,
	"is_boss": true,
	"art": "plague_skull",
}
const EYE_PALM_FALLBACK := {
	"name": "百目魔掌",
	"max_hp": 340.0,
	"damage": 10.0,
	"speed": 84.0,
	"attack_range": 300.0,
	"attack_cooldown": 2.6,
	"body_radius": 32.0,
	"color": "#c05a9e",
	"shape": "circle",
	"behavior": "ranged",
	"preferred_distance": 250.0,
	"coin_value": 40,
	"is_boss": true,
	"art": "eye_palm",
}
const FILTH_GOLEM_FALLBACK := {
	"name": "腐泥巨怪",
	"max_hp": 500.0,
	"damage": 20.0,
	"speed": 66.0,
	"attack_range": 66.0,
	"attack_cooldown": 1.5,
	"body_radius": 46.0,
	"color": "#8a7a4e",
	"shape": "square",
	"behavior": "melee",
	"preferred_distance": 0.0,
	"coin_value": 40,
	"is_boss": true,
	"art": "filth_golem",
}
const RAGING_BRAIN_FALLBACK := {
	"name": "暴走脑髓",
	"max_hp": 265.0,
	"damage": 11.0,
	"speed": 88.0,
	"attack_range": 340.0,
	"attack_cooldown": 2.8,
	"body_radius": 30.0,
	"color": "#e66094",
	"shape": "circle",
	"behavior": "ranged",
	"preferred_distance": 260.0,
	"coin_value": 40,
	"is_boss": true,
	"art": "raging_brain",
}

@export var arena_size := Vector2(2200, 1400)
@export var wave_break_time := 4.0
@export var max_alive := 46
@export var obstacle_count := 16
@export var elite_every := 3   ## 每 3 波出精英（第 3/6/9... 波）
@export var boss_every := 5    ## 每 5 波出 Boss（第 5/10/15... 波）
@export var boss_first_wave := 5   ## 首个 Boss 波（须与 boss_every 对齐）
## 前 boss_ranged_switch 个 Boss 波是章鱼喵（近战横扫 · 走位教学），
## 之后换成深渊督军（扇形齐射 + 追踪弹 · 骗弹道教学）
@export var boss_ranged_switch := 3

@onready var units_root: Node2D = $Units
@onready var pickups_root: Node2D = $Pickups
@onready var obstacles_root: Node2D = $Obstacles
@onready var walls_root: Node2D = $Walls
@onready var spawn_timer: Timer = $SpawnTimer
@onready var break_timer: Timer = $BreakTimer
@onready var hud: CanvasLayer = $HUD
@onready var shop_ui: CanvasLayer = $ShopUI
@onready var shop_manager: ShopManager = $ShopUI/ShopManager
@onready var pause_manager: PauseManager = $PauseManager
@onready var pause_menu: CanvasLayer = $PauseMenu
@onready var run_summary: CanvasLayer = $RunSummary

var player: PlayerUnit = null
var pickup_spawner: PickupSpawner = null
var wave: int = 1
var wave_kind: String = "Normal"
var pending_spawns: int = 0
var wave_running: bool = false
var run_over: bool = false
## v7.5：是否已经用背景贴图（决定 _draw 还画不画程序化地砖 + 网格）
var _has_bg_texture: bool = false
## v7.6：地面是美术真素材（true）还是 ArenaArt 程序化地砖（false）——调试/测试用
var _bg_from_mod: bool = false

func _ready() -> void:
	randomize()
	SfxManager.set_bgm_ducked(false)
	GameManager.start_run()
	# v7.7：清空上一局可能残留的道具 buff（静态状态跨场景重载）
	PickupEffects.reset()
	_setup_background()
	_build_walls()
	_scatter_obstacles()
	_spawn_player()
	# 限时道具生成器：玩家就绪后再建，位置依赖 player 与竞技场
	pickup_spawner = PickupSpawner.new()
	pickup_spawner.name = "PickupSpawner"
	add_child(pickup_spawner)
	pickup_spawner.setup(player, pickups_root, obstacles_root, arena_size)

	spawn_timer.timeout.connect(_on_spawn_tick)
	break_timer.timeout.connect(_on_break_over)
	pause_manager.pause_menu = pause_menu
	pause_manager.shop_ui = shop_ui
	shop_manager.bind_player(player)

	hud.bind_player(player)
	hud.set_wave(wave, wave_kind)
	queue_redraw()
	start_wave()

# ============================================================
# 场景构建
# ============================================================
## v7.5 背景贴图钩子 + v7.6 程序化地砖兜底：
## res://assets/pixel_mod/world/background.png 存在就用真素材，没有就用 ArenaArt
## 生成的 64×64 无缝地砖。两条路都走同一条"平铺 Sprite2D"，所以：
##   - 美术把图丢进目录 → 立刻换地面，不改一行代码
##   - 仓库里没有 PNG 时也不会退化成一块纯色矩形（v7.5 的缺口）
## 贴图按重绘平铺（TEXTURE_REPEAT）而不是拉伸：32×32 的地砖拉成 2200px 会糊成一片
func _setup_background() -> void:
	var tex: Texture2D = GameData.load_sprite("world/background.png")
	_bg_from_mod = tex != null
	if tex == null:
		tex = ArenaArt.tile()
	if tex == null:
		return  # 连程序化地砖都拿不到：保留 _draw() 里那套纯色地面 + 网格
	var sprite := Sprite2D.new()
	sprite.name = "Background"
	sprite.texture = tex
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	sprite.region_enabled = true
	sprite.region_rect = Rect2(Vector2.ZERO, arena_size)
	sprite.position = -arena_size * 0.5
	sprite.z_index = -10
	add_child(sprite)
	_has_bg_texture = true
	queue_redraw()

func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.name = "ArenaWalls"
	body.collision_layer = 32
	body.collision_mask = 0
	walls_root.add_child(body)
	var half := arena_size * 0.5
	var t := 60.0
	var specs := [
		[Vector2(0, -half.y - t * 0.5), Vector2(arena_size.x + t * 2.0, t)],
		[Vector2(0, half.y + t * 0.5), Vector2(arena_size.x + t * 2.0, t)],
		[Vector2(-half.x - t * 0.5, 0), Vector2(t, arena_size.y + t * 2.0)],
		[Vector2(half.x + t * 0.5, 0), Vector2(t, arena_size.y + t * 2.0)],
	]
	for spec in specs:
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = spec[1]
		cs.shape = rs
		cs.position = spec[0]
		body.add_child(cs)

func _draw() -> void:
	var half := arena_size * 0.5
	var rect := Rect2(-half, arena_size)
	# 有背景贴图就不再画地砖/网格（否则会把贴图整块盖掉）
	if not _has_bg_texture:
		draw_rect(rect, Color(0.075, 0.085, 0.115), true)
		# 网格
		var step := 160.0
		var grid_color := Color(0.13, 0.15, 0.2, 0.7)
		var x := -half.x
		while x <= half.x:
			draw_line(Vector2(x, -half.y), Vector2(x, half.y), grid_color, 1.0)
			x += step
		var y := -half.y
		while y <= half.y:
			draw_line(Vector2(-half.x, y), Vector2(half.x, y), grid_color, 1.0)
			y += step
	# 竞技场边框始终画在最上层：有没有背景贴图都要看得清"墙在哪"
	draw_rect(rect, Color(0.24, 0.55, 0.68, 0.55), false, 3.0)

func _scatter_obstacles() -> void:
	var half := arena_size * 0.5
	var placed: Array[Vector2] = []
	var attempts := 0
	while placed.size() < obstacle_count and attempts < obstacle_count * 24:
		attempts += 1
		var p := Vector2(
			randf_range(-half.x + 140.0, half.x - 140.0),
			randf_range(-half.y + 140.0, half.y - 140.0)
		)
		if p.length() < 300.0:
			continue  # 出生点周围留空
		var ok := true
		for q in placed:
			if p.distance_to(q) < 210.0:
				ok = false
				break
		if not ok:
			continue
		var o := OBSTACLE_SCENE.instantiate()
		o.radius = randf_range(34.0, 62.0)
		o.position = p
		obstacles_root.add_child(o)
		placed.append(p)

func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	units_root.add_child(player)
	player.global_position = Vector2.ZERO
	player.died.connect(_on_player_died)
	var cam: Camera2D = player.get_node_or_null("Camera2D")
	if cam:
		var half := arena_size * 0.5
		cam.limit_left = int(-half.x)
		cam.limit_top = int(-half.y)
		cam.limit_right = int(half.x)
		cam.limit_bottom = int(half.y)
		cam.make_current()


# ============================================================
# 波次流程
# ============================================================
func start_wave() -> void:
	wave_kind = wave_kind_for(wave)
	wave_running = true
	pending_spawns = _pending_spawns_for(wave_kind, wave)
	GameManager.set_wave(wave)
	hud.set_wave(wave, wave_kind)
	match wave_kind:
		"Boss":
			hud.show_banner("第 %d 波 · ⚠ BOSS" % wave, Color(1.0, 0.48, 0.42))
		"Elite":
			hud.show_banner("第 %d 波 · ⚠ 精英" % wave, Color(1.0, 0.74, 0.34))
		_:
			hud.show_banner("第 %d 波" % wave)
	SfxManager.play("wave", 0.04, -8.0)
	shop_manager.on_wave_started(wave)
	spawn_timer.wait_time = maxf(0.15, 0.72 - float(wave) * 0.024)
	spawn_timer.start()
	# 精英/Boss 在开波瞬间登场（压迫感），小怪仍按计时器逐步刷出
	if wave_kind == "Boss":
		_spawn_boss_for_wave(wave)
	elif wave_kind == "Elite":
		_spawn_rank("elite", randi_range(1, 2))

## 波次类型：Boss 优先于精英（如第 15 波同时满足 3 与 5，出 Boss）
func wave_kind_for(w: int) -> String:
	if boss_every > 0 and w % boss_every == 0:
		return "Boss"
	if elite_every > 0 and w % elite_every == 0:
		return "Elite"
	return "Normal"

func _pending_spawns_for(kind: String, w: int) -> int:
	match kind:
		"Boss":
			return 2  # Boss + 2 个护卫
		"Elite":
			return maxi(3, int(round(float(_wave_size(w)) * 0.6)))
		_:
			return _wave_size(w)

func _wave_size(w: int) -> int:
	return clampi(4 + w * 2, 4, 44)

func _on_spawn_tick() -> void:
	if run_over:
		spawn_timer.stop()
		return
	if pending_spawns <= 0:
		spawn_timer.stop()
		_check_wave_clear()
		return
	if _alive_enemies() >= max_alive:
		return
	_spawn_enemy()
	pending_spawns -= 1
	if pending_spawns <= 0:
		spawn_timer.stop()
		_check_wave_clear()

func _spawn_enemy() -> void:
	var data: Dictionary = GameData.roll_enemy(wave)
	if data.is_empty():
		return
	_spawn_from_data(data)

## 投放精英/Boss：登场横幅 + 镜头震动（奖励与狂暴分别在 _on_enemy_died / UnitBase 中）
func _spawn_rank(rank: String, count: int) -> void:
	var data: Dictionary = GameData.rank_config(rank)
	if data.is_empty():
		push_warning("找不到阶级敌人配置: %s" % rank)
		return
	for _i in count:
		var e := _spawn_from_data(data)
		if e == null:
			continue
		var label := "BOSS" if e.is_boss else "精英"
		hud.show_banner("⚠ %s %s 出现！" % [label, e.display_name], e.body_color)
		CameraShake.add_trauma(0.5 if e.is_boss else 0.18)
		SfxManager.play("wave", 0.03, -3.0)

## 统一按 JSON 原型生成敌人（小怪/精英/Boss 共用）
## 属性必须在 add_child 前写入：_ready() 会据此初始化碰撞/外观/血条/Steering
func _spawn_from_data(data: Dictionary) -> UnitBase:
	var rank := String(data.get("rank", "minion"))
	var is_rank := rank != "minion"
	var hp_growth := 0.22 if is_rank else 0.16
	var scale_hp: float = 1.0 + float(wave - 1) * hp_growth
	var scale_dmg: float = 1.0 + float(wave - 1) * 0.09
	var e: UnitBase = ENEMY_SCENE.instantiate()
	e.max_hp = int(round(float(data.get("max_hp", 26)) * scale_hp))
	e.damage = int(round(float(data.get("damage", 5)) * scale_dmg))
	e.move_speed = float(data.get("speed", 95.0)) \
		* (1.0 + minf(float(wave - 1) * 0.02, 0.45)) \
		* randf_range(0.92, 1.08)  # 同型敌人速度 ±8% 浮动，单体手感不重复
	e.attack_range = float(data.get("attack_range", 36.0))
	e.attack_cooldown = float(data.get("attack_cooldown", 1.0))
	e.body_radius = float(data.get("body_radius", 14.0))
	e.behavior = String(data.get("behavior", "melee"))
	e.preferred_distance = float(data.get("preferred_distance", 0.0))
	var coin_mult := 4 if rank == "boss" else (2 if rank == "elite" else 1)
	e.coin_value = int(data.get("coin_value", 2)) * coin_mult
	e.body_color = Color(String(data.get("color", "#e0574c")))
	e.shape_kind = String(data.get("shape", "circle"))
	e.is_elite = rank == "elite"
	e.is_boss = rank == "boss"
	e.display_name = String(data.get("name", ""))
	e.detect_range = 2600.0
	e.split_count = int(data.get("split_count", 0))
	e.split_hp_scale = float(data.get("split_hp_scale", 0.3))
	e.split_enemy_id = String(data.get("split_enemy", ""))
	_apply_pixel_look(e, data, rank)
	units_root.add_child(e)
	e.global_position = _pick_spawn_point(560.0, 780.0) if is_rank else _pick_spawn_point()
	e.died.connect(_on_enemy_died)
	return e

## v6.0 像素立绘注入：JSON 的 art / art_scale → 真素材优先，缺失用程序化占位。
## 必须在 add_child 之前写入（_ready 里会据此创建 PixelVisual 并算体型）。
## 没有 art 的敌人（章鱼喵 / 深渊督军自带手绘外观）自动跳过。
func _apply_pixel_look(e: UnitBase, data: Dictionary, rank: String) -> void:
	var art := GameData.enemy_art(data)
	if art.is_empty():
		return
	e.pixel_idle = GameData.sprite_for(art, rank)
	e.pixel_attack = GameData.sprite_for(art, rank, true)
	e.pixel_height = GameData.sprite_height(art, rank)
	e.pixel_art_scale = float(data.get("art_scale", 1.15))

func _pick_spawn_point(min_dist: float = 440.0, max_dist: float = 700.0) -> Vector2:
	var center: Vector2 = player.global_position if (player and is_instance_valid(player)) else Vector2.ZERO
	var half := arena_size * 0.5
	for _attempt in 16:
		var a := randf() * TAU
		var p := center + Vector2(cos(a), sin(a)) * randf_range(min_dist, max_dist)
		p.x = clampf(p.x, -half.x + 90.0, half.x - 90.0)
		p.y = clampf(p.y, -half.y + 90.0, half.y - 90.0)
		if _is_free_point(p):
			return p
	return center + Vector2(randf_range(-320.0, 320.0), randf_range(-320.0, 320.0))

func _is_free_point(p: Vector2) -> bool:
	for o in obstacles_root.get_children():
		if o is Node2D:
			var r: float = 40.0
			if o.get("radius") != null:
				r = float(o.get("radius"))
			if p.distance_to((o as Node2D).global_position) < r + 70.0:
				return false
	return true

func _alive_enemies() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and e is UnitBase and (e as UnitBase).alive:
			n += 1
	return n

func _check_wave_clear() -> void:
	if run_over or not wave_running:
		return
	if pending_spawns > 0 or _alive_enemies() > 0:
		return
	wave_running = false
	var bonus := 3 + wave
	match wave_kind:
		"Boss":
			bonus += 20
		"Elite":
			bonus += 8
	GameManager.add_coins(bonus)
	shop_manager.on_wave_cleared()
	var label := "第 %d 波清空" % wave
	if wave_kind == "Boss":
		label = "BOSS 波清空"
	elif wave_kind == "Elite":
		label = "精英波清空"
	hud.show_banner("%s　+%d 金币" % [label, bonus])
	SfxManager.play("coin", 0.05, -6.0)
	break_timer.wait_time = wave_break_time
	break_timer.start()

func _on_break_over() -> void:
	if run_over:
		return
	wave += 1
	start_wave()

## 调试/自动化测试：立刻切到指定波次（跳过清场判定与间歇倒计时）
func debug_start_wave(target_wave: int) -> void:
	if run_over:
		return
	wave = maxi(1, target_wave)
	spawn_timer.stop()
	break_timer.stop()
	wave_running = false
	start_wave()

# ============================================================
# Boss 分派（v5.2 → v7.4）
# 5/10/15   → 章鱼喵（近战横扫 · 走位教学）
# 20..35    → 深渊督军（扇形齐射 + 追踪弹 · 骗弹道教学）
# 40 起每 5 波 → 四个新 Boss 循环（瘟疫骷髅 → 百目魔掌 → 腐泥巨怪 → 暴走脑髓）
# 全部复用 enemy.tscn 骨架，只换脚本与外观，波次/掉落/结算逻辑完全共用。
# ============================================================
func _spawn_boss_for_wave(w: int) -> void:
	# 新链条必须先判断：否则 40 波会落进"深渊督军"的 else 分支
	if w >= NEW_BOSS_START_WAVE:
		var step := int(maxf(0.0, float(w - NEW_BOSS_START_WAVE) / float(maxi(1, boss_every))))
		var id: String = NEW_BOSS_CHAIN[step % NEW_BOSS_CHAIN.size()]
		match id:
			"plague_skull":
				_spawn_plague_skull(w)
			"eye_palm":
				_spawn_eye_palm(w)
			"filth_golem":
				_spawn_filth_golem(w)
			_:
				_spawn_raging_brain(w)
		return
	if w < boss_first_wave + boss_ranged_switch * boss_every:
		_spawn_octo_meow(w)
	else:
		_spawn_abyss_overlord(w)

## v7.4 新 Boss 通用装配（顺序不能改）：
## _apply_boss_stats → 分裂字段 → _apply_pixel_look（必须在 add_child 之前，
## _ready 会据此建 PixelVisual 并算体型）→ add_child → 位置 → apply_special_visuals
func _spawn_new_boss(scene: PackedScene, id: String, fallback: Dictionary, w: int,
		is_ranged: bool, hint: String) -> UnitBase:
	var data := _boss_data(id, fallback)
	var e := scene.instantiate() as UnitBase
	var stats := _apply_boss_stats(e, data, w, is_ranged)
	e.split_count = int(data.get("split_count", 0))
	e.split_hp_scale = float(data.get("split_hp_scale", 0.3))
	e.split_enemy_id = String(data.get("split_enemy", ""))
	_apply_pixel_look(e, data, "boss")
	units_root.add_child(e)
	e.global_position = _pick_spawn_point(580.0, 800.0)
	e.apply_special_visuals(w)
	e.died.connect(_on_enemy_died)
	hud.show_banner("%s 出现！%s · 强度 ×%.1f"
		% [String(data.get("name", id)), hint, float(stats["multiplier"])], e.body_color)
	SfxManager.play("wave", 0.10, -3.0)
	CameraShake.add_trauma(0.28)
	return e

## 瘟疫骷髅：纯数据 Boss（死亡分裂用的 _spawn_split_children 在 v6.9 就有了）
func _spawn_plague_skull(w: int) -> void:
	var e := _spawn_new_boss(
		ENEMY_SCENE, "plague_skull", PLAGUE_SKULL_FALLBACK, w, false, "碎裂疫骨 · 死亡分裂")
	# 疫绿光环：和它的病毒孢子同色系（狂暴时 UnitBase._enrage 会改成红色）
	e.aura_color = Color(0.56, 0.90, 0.42, 0.55)

func _spawn_eye_palm(w: int) -> void:
	var e := _spawn_new_boss(
		EYE_PALM_SCENE, "eye_palm", EYE_PALM_FALLBACK, w, true, "凝视减速 · 扇形点射")
	if e is EyePalm:
		(e as EyePalm).wave_bonus = w

func _spawn_filth_golem(w: int) -> void:
	_spawn_new_boss(FILTH_GOLEM_SCENE, "filth_golem", FILTH_GOLEM_FALLBACK, w,
		false, "泥沼减速 · 重击")

func _spawn_raging_brain(w: int) -> void:
	var e := _spawn_new_boss(
		RAGING_BRAIN_SCENE, "raging_brain", RAGING_BRAIN_FALLBACK, w, true, "追踪碎片 · 环形冲击")
	if e is RagingBrain:
		(e as RagingBrain).wave_bonus = w


## Boss 属性写入：必须在 add_child 之前调用（_ready 会据此建碰撞/外观/状态机）
func _apply_boss_stats(
	e: UnitBase, data: Dictionary, w: int, is_ranged: bool
) -> Dictionary:
	var stats := EnemyScaler.get_scaled_stats(data, w)
	e.max_hp = maxi(1, int(round(float(stats["hp"]))))
	e.damage = maxi(1, int(round(float(stats["damage"]))))
	e.move_speed = float(stats["speed"])
	e.body_radius = float(stats["size"])
	e.attack_range = float(data.get("attack_range", 120.0))
	e.attack_cooldown = float(data.get("attack_cooldown", 1.4))
	e.behavior = "ranged" if is_ranged else String(data.get("behavior", "melee"))
	e.preferred_distance = float(data.get("preferred_distance", 0.0))
	e.coin_value = int(data.get("coin_value", 40))
	e.body_color = Color(String(data.get("color", "#ff5f6d")))
	e.shape_kind = String(data.get("shape", "circle"))
	e.hide_base_visual = bool(data.get("hide_base_visual", false))
	e.display_name = String(data.get("name", ""))
	e.detect_range = 2600.0
	e.is_boss = true
	e.is_elite = false
	e.strength_mult = float(stats["multiplier"])
	e.aura_color = EnemyScaler.get_aura_color(w, true)
	return stats

## 数据表条目；缺失/为空时回退内置默认（避免 GameData 的 warning 噪音）
func _boss_data(id: String, fallback: Dictionary) -> Dictionary:
	var entry: Variant = GameData.enemies().get(id)
	if entry is Dictionary and not (entry as Dictionary).is_empty():
		return entry
	push_warning("敌人数据缺少 %s，使用内置兜底数值" % id)
	return fallback

func _spawn_octo_meow(w: int) -> void:
	var data := _boss_data("octo_meow", OCTO_MEOW_FALLBACK)
	var e := OCTO_MEOW_SCENE.instantiate() as OctoMeow
	var stats := _apply_boss_stats(e, data, w, false)
	units_root.add_child(e)
	e.global_position = _pick_spawn_point(560.0, 780.0)
	e.apply_special_visuals(w)
	e.died.connect(_on_enemy_died)
	hud.show_banner("%s 出现！近战横扫 · 强度 ×%.1f"
		% [String(data.get("name", "章鱼喵")), float(stats["multiplier"])],
		Color(1.0, 0.48, 0.42))
	SfxManager.play("wave", 0.12, -2.0)
	CameraShake.add_trauma(0.26)

func _spawn_abyss_overlord(w: int) -> void:
	var data := _boss_data("abyss_overlord", ABYSS_OVERLORD_FALLBACK)
	var e := ABYSS_OVERLORD_SCENE.instantiate() as AbyssOverlord
	var stats := _apply_boss_stats(e, data, w, true)
	e.wave_bonus = w
	units_root.add_child(e)
	e.global_position = _pick_spawn_point(620.0, 820.0)
	# 督军是紫色系：光环跟着主体走（狂暴时 UnitBase._enrage 会改成红色）
	e.aura_color = Color(0.72, 0.46, 1.0, 0.55).lerp(
		Color(1.0, 0.40, 0.92, 0.78), clampf(float(w) / 40.0, 0.0, 1.0))
	e.apply_special_visuals(w)
	e.died.connect(_on_enemy_died)
	hud.show_banner("%s 出现！远程弹幕 · 强度 ×%.1f"
		% [String(data.get("name", "深渊督军")), float(stats["multiplier"])],
		Color(0.72, 0.52, 1.0))
	SfxManager.play("shoot", 0.10, -2.0)
	CameraShake.add_trauma(0.26)

# ============================================================
# 死亡 / 掉落 / 拾取
# ============================================================
func _on_enemy_died(unit: UnitBase) -> void:
	GameManager.register_kill()
	CameraShake.add_trauma(0.07)
	var drops := clampi(int(round(float(unit.coin_value) * 0.5)), 1, 3)
	if unit.is_elite:
		drops = 4
	elif unit.is_boss:
		drops = 8
	var per := maxi(1, int(round(float(unit.coin_value) / float(drops))))
	for _i in drops:
		var p := PICKUP_SCENE.instantiate()
		p.value = per
		p.position = unit.global_position + Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0))
		pickups_root.add_child(p)
	if unit.is_boss:
		hud.show_banner("BOSS 已击杀！", Color(1.0, 0.85, 0.4))
		SfxManager.play("wave", 0.02, 0.0)
	elif unit.is_elite:
		hud.show_banner("精英已击杀", Color(1.0, 0.8, 0.42))
	# 分裂：绿僵被打碎后裂成小僵尸。必须在 _check_wave_clear 之前生成，
	# 否则"最后一只怪死了"会先判定清场，子代凭空冒出来却不计入本波
	if unit.split_count > 0 and not unit.split_enemy_id.is_empty():
		_spawn_split_children(unit)
	call_deferred("_check_wave_clear")

## 死亡分裂：子代沿用父体位置，血量按 split_hp_scale 缩小，掉落压到 1 金币
func _spawn_split_children(unit: UnitBase) -> void:
	var data: Variant = GameData.enemies().get(unit.split_enemy_id)
	if not (data is Dictionary) or (data as Dictionary).is_empty():
		push_warning("分裂子代原型不存在: %s" % unit.split_enemy_id)
		return
	var hp := maxi(1, int(round(float(unit.max_hp) * unit.split_hp_scale)))
	for i in unit.split_count:
		var child := _spawn_from_data(data)
		if child == null:
			continue
		child.max_hp = hp
		child.current_hp = hp
		child.coin_value = 1
		child.refresh_hp_bar()
		var angle := TAU * float(i) / float(maxi(1, unit.split_count))
		child.global_position = unit.global_position + Vector2(cos(angle), sin(angle)) * 22.0

# ============================================================
# 结算
# ============================================================
func _on_player_died(_unit: UnitBase) -> void:
	if run_over:
		return
	run_over = true
	wave_running = false
	spawn_timer.stop()
	break_timer.stop()
	pause_manager.blocked = true
	var summary: Dictionary = GameManager.finish_run(wave)
	# 冻结战场；结算面板 process_mode = ALWAYS，仍可交互
	get_tree().paused = true
	SfxManager.set_bgm_ducked(true)
	run_summary.show_summary(summary)

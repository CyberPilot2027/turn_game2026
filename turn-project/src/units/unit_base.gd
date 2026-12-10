class_name UnitBase
extends CharacterBody2D
## ============================================================
## 单位基类：血量 / 阵营 / 目标感知 / 攻击调度 / 受击反馈
## 玩家与敌人共用；差异来自 faction / behavior 与子脚本
## ============================================================

signal died(unit: UnitBase)
signal damaged(unit: UnitBase, amount: int, is_crit: bool)

const PROJECTILE_PATH := "res://scenes/units/projectile.tscn"
const SHOCK_COLOR := Color(1.0, 0.86, 0.25)

@export_group("属性")
@export var max_hp: int = 50
@export var damage: int = 5
@export var move_speed: float = 110.0
@export var attack_range: float = 36.0
@export var attack_cooldown: float = 0.8
@export var body_radius: float = 15.0
@export var faction: String = "enemies"
@export var detect_range: float = 1100.0
@export var behavior: String = "melee"  # melee / ranged / coward
@export var preferred_distance: float = 230.0
@export var coin_value: int = 2

@export_group("外观")
@export var body_color: Color = Color(0.88, 0.34, 0.30)
@export_enum("circle", "square", "diamond", "triangle") var shape_kind: String = "circle"
## 使用精灵贴图的单位（如章鱼喵）关掉程序化几何体，只保留精英 / Boss 光环
@export var hide_base_visual: bool = false

@export_group("像素立绘")
## 立绘由 main.gd / 子类在 add_child 之前注入；为空 = 该单位不用像素外观（回落几何体）
@export var pixel_idle: Texture2D = null
@export var pixel_attack: Texture2D = null
## 程序化立绘的原始像素高（0 = 用贴图自身高度；真素材请留 0）
@export var pixel_height: float = 0.0
## 立绘相对碰撞圈的放大倍率。必须显式配置：48px 立绘按半径缩放会小于判定圈
@export var pixel_art_scale: float = 1.0

@export_group("分裂")
## 死亡后分裂出的子代数量 / 子代血量比例（绿僵用，在 main._on_enemy_died 里生成）
@export var split_count: int = 0
@export var split_hp_scale: float = 0.3
## 子代原型 id（data/enemies.json 的 key）；为空表示不分裂
@export var split_enemy_id: String = ""

@export_group("阶级")
## 精英/Boss 由波次系统（main.gd）在 add_child 前写入，用于外观强化与血条
@export var is_elite: bool = false
@export var is_boss: bool = false
@export var display_name: String = ""

@export_group("调试")
## 打开后在单位上画出 velocity 箭头 / 分离半径 / 障碍探测射线（第五章 5.6 建议）
@export var debug_steering: bool = false

var current_hp: int = 0
var alive: bool = true
var attack_time_left: float = 0.0
var attack_rate_mult: float = 1.0
var facing_angle: float = 0.0
var target: UnitBase = null
var peers: Array = []
var hostile_group: String = "players"
## Boss 专属：血量低于 50% 后进入狂暴（移速/攻速提升），只触发一次
var enraged: bool = false
## 精英 / Boss 光环颜色：main.gd 在 add_child 之后按波次写入（EnemyScaler.get_aura_color）
var aura_color: Color = Color(0, 0, 0, 0)
## 强度倍率：main.gd 写入，仅用于横幅 / 调试展示
var strength_mult: float = 1.0
## 武器伤害加成：玩家升级/局外攻击力成长后由 PlayerUnit 同步（基础伤害 8 之外的增量）
var weapon_damage_bonus: int = 0

# 战斗附加属性（敌人默认 0，玩家通过升级获得）
var crit_chance: float = 0.0
var crit_mult: float = 1.9
var lifesteal: float = 0.0
var armor: float = 0.0
var regen: float = 0.0

## v7.4 减速：1.0 = 正常，0.45 = 只剩 45% 速度（腐泥巨怪的泥沼）
## 只改 steering.max_speed，玩家与敌人的移动都走同一个上限，不必各自实现
var slow_mult: float = 1.0
var _slow_left: float = 0.0
## v7.7 限时道具加速：1.0 = 正常，1.4 = 疾跑靴。
## 与 slow_mult 分开存：到期只回收道具那一份，商店买的 move_speed 不受影响
var speed_mult: float = 1.0

## v7.2 后坐力（弓射击时把玩家往后推）：逐帧衰减的一次性速度增量（px/s）
var recoil: Vector2 = Vector2.ZERO
## 后坐力衰减速度（px/s²）：26px/s 推力在 0.08s 内归零
const RECOIL_DECAY := 325.0

## v7.8 感电：>0 时单位被定身，攻击冷却与移动一起冻结。
## 具体规则（Boss 时长 / 跳链）在 ShockStatus 里；本类只负责状态与表现。
var shock_left: float = 0.0
var _shock_fx: Node2D = null

var _scan_accum: float = 0.0
var _regen_accum: float = 0.0

@onready var steering: SteeringComponent = get_node_or_null("SteeringComponent")
@onready var shape_cast: ShapeCast2D = get_node_or_null("ShapeCast2D")
@onready var hp_bar: ProgressBar = get_node_or_null("HPBar")
@onready var name_label: Label = get_node_or_null("NameLabel")
@onready var visual: Node2D = get_node_or_null("Visual")
@onready var pixel_visual: PixelSpriteVisual = get_node_or_null("PixelVisual")

@onready var collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
@onready var state_machine: UnitStateMachine = get_node_or_null("StateMachine")

func _ready() -> void:
	add_to_group("units")
	add_to_group(faction)
	hostile_group = "enemies" if faction == "players" else "players"
	# 允许用命令行临时打开转向调试可视化：Godot.exe --path <proj> -- --debug-steering
	if OS.get_cmdline_user_args().has("--debug-steering"):
		debug_steering = true
	max_hp = maxi(1, max_hp)
	current_hp = max_hp
	_setup_shapes()
	_apply_rank_look()
	_setup_pixel_visual()
	_update_hp_bar()
	if steering:
		steering.max_speed = move_speed
		steering.acceleration = maxf(420.0, move_speed * 7.0)
	if state_machine:
		state_machine.boot(self)

func _physics_process(delta: float) -> void:
	_unit_tick(delta)

## 基础心跳：攻击冷却 / 再生 / 每 0.15s 刷新感知
func _unit_tick(delta: float) -> void:
	if not alive:
		return
	# 感电期间：移动 / 后坐 / 攻击冷却全部冻结；状态机另有 gate 兜底
	if tick_shock(delta):
		velocity = Vector2.ZERO
		recoil = Vector2.ZERO
		return
	attack_time_left = maxf(0.0, attack_time_left - delta)
	if regen > 0.0 and current_hp < max_hp:
		_regen_accum += regen * delta
		if _regen_accum >= 1.0:
			heal(int(_regen_accum))
			_regen_accum = 0.0
	# v7.4 减速倒计时：归零后恢复原始速度上限
	if _slow_left > 0.0:
		_slow_left = maxf(0.0, _slow_left - delta)
		if _slow_left <= 0.0:
			slow_mult = 1.0
			_apply_speed_cap()
	# v7.2 后坐力线性衰减（推力 26 → 0.08s 归零）
	if recoil != Vector2.ZERO:
		recoil = recoil.move_toward(Vector2.ZERO, RECOIL_DECAY * delta)

	if shape_cast:
		shape_cast.rotation = facing_angle
	_scan_accum += delta
	if _scan_accum >= 0.15:
		_scan_accum = 0.0
		_refresh_perception()
	_sync_pixel_visual()

## 像素立绘每帧同步：体型（Boss 随波次变大）+ 朝向（flip_h）
func _sync_pixel_visual() -> void:
	if pixel_visual == null or not pixel_visual.has_sprite():
		return
	pixel_visual.sync_scale(body_radius)
	pixel_visual.set_facing(Vector2.RIGHT.rotated(facing_angle))

# ============================================================
# 减速 / 后坐力（v7.2 / v7.4）
# ============================================================
## 施加减速：mult 越小越慢（0.45 = 45%），duration 秒后自动恢复。
## 多次命中取"更慢的那个 + 更长的那个时长"，不叠加成 0（防冻结）
func apply_slow(mult: float, duration: float) -> void:
	if not alive or duration <= 0.0:
		return
	slow_mult = minf(slow_mult, clampf(mult, 0.1, 1.0))
	_slow_left = maxf(_slow_left, duration)
	_apply_speed_cap()

## 速度上限 = move_speed × 当前减速系数。玩家与敌人的移动都走 steering.max_speed，
## 因此一处生效、两边通用（没有 steering 的单位退化成直接读 move_speed）
func _apply_speed_cap() -> void:
	if steering:
		steering.max_speed = move_speed * slow_mult * speed_mult

## 后坐：一次性把单位往 dir 方向推一把（弓射击的"手感"来源）
## 注意不能直接改 velocity —— 下一帧会被 steering.update_velocity() 覆盖掉
func add_recoil(dir: Vector2, force: float) -> void:
	if force <= 0.0 or dir.length() < 0.001:
		return
	recoil += dir.normalized() * force

# ============================================================
# 感电 / 定身（v7.8）
# ============================================================
## 施感电：多次命中取更长的剩余时间，不叠加成永久定身。
## 光环挂在单位自己身上，单位移动/死亡时跟着走，不会留下孤儿特效。
func apply_shock(duration: float) -> void:
	if not alive or duration <= 0.0:
		return
	shock_left = maxf(shock_left, duration)
	velocity = Vector2.ZERO
	recoil = Vector2.ZERO
	if _shock_fx != null and is_instance_valid(_shock_fx) \
			and not _shock_fx.is_queued_for_deletion():
		if _shock_fx.has_method("refresh"):
			_shock_fx.call("refresh", shock_left, body_radius + 4.0)
	else:
		_shock_fx = CombatFx.shock_aura(self, shock_left, SHOCK_COLOR, body_radius + 4.0)

## 每帧倒计时；返回"本帧是否仍处于感电"。
## 归零的那一帧返回 false，让攻击冷却/感知正常恢复。
func tick_shock(delta: float) -> bool:
	if shock_left <= 0.0:
		return false
	shock_left = maxf(0.0, shock_left - delta)
	if shock_left <= 0.0:
		_clear_shock_visual()
		return false
	velocity = Vector2.ZERO
	recoil = Vector2.ZERO
	return true

func is_shocked() -> bool:
	return alive and shock_left > 0.0

func clear_shock() -> void:
	shock_left = 0.0
	_clear_shock_visual()

func _clear_shock_visual() -> void:
	if _shock_fx != null and is_instance_valid(_shock_fx):
		_shock_fx.queue_free()
	_shock_fx = null

## 形状按 body_radius 实例化，避免同场景多实例共享同一个 shape 资源
func _setup_shapes() -> void:
	if collision_shape and collision_shape.shape is CircleShape2D:
		var cs: CircleShape2D = collision_shape.shape.duplicate()
		cs.radius = body_radius
		collision_shape.shape = cs
	if shape_cast:
		var rs := RectangleShape2D.new()
		rs.size = Vector2(body_radius * 1.6, body_radius * 2.4)
		shape_cast.shape = rs
		shape_cast.target_position = Vector2(body_radius * 2.2, 0.0)

## 精英/Boss 外观强化：更大更显眼的顶部血条 + 名字标签（小怪保持原样）
func _apply_rank_look() -> void:
	if not (is_elite or is_boss):
		return
	var bar_w := 110.0 if is_elite else 180.0
	var bar_h := 12.0 if is_elite else 16.0
	# 圆角 + 外描边 + 投影：Boss 血条是场上最大的 UI 元素，
	# 直角纯色条会像"贴图"一样廉价（v5.3 美化）
	var radius := 4 if is_elite else 6
	if hp_bar != null:
		hp_bar.size = Vector2(bar_w, bar_h)
		hp_bar.position = Vector2(-bar_w * 0.5, -(body_radius + bar_h + 22.0))
		hp_bar.modulate = Color.WHITE
		var fill := hp_bar.get_theme_stylebox("fill")
		if fill is StyleBoxFlat:
			var sf: StyleBoxFlat = (fill as StyleBoxFlat).duplicate()
			sf.bg_color = Color(1.0, 0.62, 0.16) if is_elite else Color(1.0, 0.22, 0.22)
			sf.corner_radius_top_left = radius
			sf.corner_radius_top_right = radius
			sf.corner_radius_bottom_left = radius
			sf.corner_radius_bottom_right = radius
			hp_bar.add_theme_stylebox_override("fill", sf)
		var bg := hp_bar.get_theme_stylebox("background")
		if bg is StyleBoxFlat:
			var sb: StyleBoxFlat = (bg as StyleBoxFlat).duplicate()
			sb.bg_color = Color(0.06, 0.03, 0.04, 0.92)
			sb.corner_radius_top_left = radius + 1
			sb.corner_radius_top_right = radius + 1
			sb.corner_radius_bottom_left = radius + 1
			sb.corner_radius_bottom_right = radius + 1
			var bw := 1 if is_elite else 2
			sb.border_width_left = bw
			sb.border_width_top = bw
			sb.border_width_right = bw
			sb.border_width_bottom = bw
			sb.border_color = Color(1.0, 0.8, 0.45, 0.55) if is_elite else Color(1.0, 0.35, 0.3, 0.7)
			sb.shadow_size = 0 if is_elite else 5
			sb.shadow_color = Color(0.0, 0.0, 0.0, 0.0 if is_elite else 0.5)
			hp_bar.add_theme_stylebox_override("background", sb)
	if name_label != null:
		name_label.text = display_name if display_name != "" else ("精英" if is_elite else "BOSS")
		# Boss 血条带 5px 投影，名字要和它拉开一点，否则小屏下会贴在一起
		name_label.position = Vector2(-bar_w * 0.5, -(body_radius + bar_h + (50.0 if is_boss else 44.0)))
		name_label.size = Vector2(bar_w, 20.0)
		name_label.add_theme_color_override("font_color",
			Color(1.0, 0.78, 0.36) if is_elite else Color(1.0, 0.42, 0.36))
		name_label.visible = true

# ============================================================
# 像素立绘（v6.0）
# ============================================================
## 有贴图才算"像素单位"：UnitVisual 与血条据此切换绘制策略
func has_pixel_sprite() -> bool:
	return pixel_visual != null and pixel_visual.has_sprite()

## 贴图注入后建/绑定 PixelVisual。必须在 _ready 里调用（此时 body_radius 已定）
func _setup_pixel_visual() -> void:
	if pixel_idle == null:
		if pixel_visual != null:
			pixel_visual.visible = false
		return
	if pixel_visual == null:
		var node := PixelSpriteVisual.new()
		node.name = "PixelVisual"
		add_child(node)
		pixel_visual = node
	pixel_visual.visible = true
	pixel_visual.bind(pixel_idle, pixel_attack, pixel_height, pixel_art_scale)
	pixel_visual.sync_scale(body_radius)
	pixel_visual.set_facing(Vector2.RIGHT.rotated(facing_angle))

# ============================================================
# 精英 / Boss 外观（在 add_child 之后调用）
# ============================================================
## 分组登记 + 血条加宽加深。子类（如章鱼喵）可覆写后 super(wave)，
## 再按自己的精灵尺寸把血条顶到头顶（visual_top_offset）。
func apply_special_visuals(_wave: int) -> void:
	if not (is_elite or is_boss):
		return
	if is_boss:
		add_to_group("bosses")
	elif is_elite:
		add_to_group("elites")
	if hp_bar != null:
		var w: float = maxf(64.0, body_radius * 3.0)
		if is_boss:
			w = maxf(w, 150.0)
		hp_bar.offset_left = -w * 0.5
		hp_bar.offset_right = w * 0.5
		var top: float = -(body_radius + 32.0)
		# 像素立绘比碰撞圈高（美术留白 + art_scale）：血条必须顶到立绘上方
		if has_pixel_sprite():
			top = -(pixel_visual.visual_top_offset() + 12.0)

		hp_bar.offset_top = top
		hp_bar.offset_bottom = top + (13.0 if is_boss else 9.0)
		if is_boss:
			hp_bar.modulate = Color(1.0, 0.82, 0.55)
		hp_bar.visible = alive
	queue_redraw()

func _update_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.max_value = float(max_hp)
	hp_bar.value = float(current_hp)
	if is_elite or is_boss:
		hp_bar.visible = current_hp > 0
	else:
		hp_bar.visible = current_hp > 0 and current_hp < max_hp

## 外部改过 max_hp / current_hp 后刷新（分裂子代、波次缩放、调试木桩都用它）
func refresh_hp_bar() -> void:
	_update_hp_bar()

## 感知：找最近的敌对单位 + 缓存同阵营同伴（供 Separation 使用）
func _refresh_perception() -> void:
	var best_dist := detect_range * detect_range
	var best: UnitBase = null
	for u in get_tree().get_nodes_in_group(hostile_group):
		if not (u is UnitBase):
			continue
		var other: UnitBase = u
		if not other.alive:
			continue
		var d := global_position.distance_squared_to(other.global_position)
		if d < best_dist:
			best_dist = d
			best = other
	target = best
	if state_machine:
		state_machine.set_target(best)

	peers.clear()
	for u in get_tree().get_nodes_in_group(faction):
		if u != self and u is Node2D:
			peers.append(u)

# ============================================================
# 攻击
# ============================================================
func can_attack() -> bool:
	return alive and not is_shocked() and attack_time_left <= 0.0

## 攻击冷却：统一按攻速倍率换算。
## 子类覆写 perform_attack() 时必须自己调用本方法，否则会绕过狂暴攻速加成。
func _begin_attack_cooldown() -> void:
	attack_time_left = attack_cooldown / maxf(0.2, attack_rate_mult)

## 攻击入口：由状态机（AttackState / RepositionState）调用
func perform_attack(target_unit: Node2D) -> void:
	if not can_attack() or target_unit == null:
		return
	_begin_attack_cooldown()
	if behavior == "ranged":
		_fire_projectile(target_unit)
	else:
		_melee_strike(target_unit)

## 近战：以朝向为中心的扇形范围伤害（可命中多个目标）
func _melee_strike(target_unit: Node2D) -> void:
	facing_angle = (target_unit.global_position - global_position).angle()
	CombatFx.slash(get_parent(), global_position, facing_angle, body_radius + 14.0, body_color)
	SfxManager.play("attack", 0.12, -10.0)

	var hit := false
	for u in get_tree().get_nodes_in_group(hostile_group):
		if not (u is UnitBase):
			continue
		var victim: UnitBase = u
		if not victim.alive:
			continue
		var to: Vector2 = victim.global_position - global_position
		if to.length() > attack_range + victim.body_radius * 0.6:
			continue
		if absf(angle_difference(facing_angle, to.angle())) > deg_to_rad(70.0):
			continue
		_apply_hit(victim)
		hit = true
	if not hit and faction == "players":
		SfxManager.play("attack", 0.2, -16.0)

## 远程：生成弹丸
func _fire_projectile(target_unit: Node2D) -> void:
	facing_angle = (target_unit.global_position - global_position).angle()
	var scene: PackedScene = load(PROJECTILE_PATH)
	if scene == null:
		return
	var p = scene.instantiate()
	p.global_position = global_position
	get_parent().add_child(p)
	p.global_position = global_position
	p.launch(Vector2.RIGHT.rotated(facing_angle), damage, hostile_group, body_color)
	SfxManager.play("shoot", 0.12, -12.0)

func _apply_hit(victim: UnitBase) -> void:
	strike(victim, damage)

## v7.4 Boss 弹幕：生成一枚弹丸（方向/伤害/速度/颜色可调，可选追踪）
## source 必须传 null：Projectile 用 source 推断命中层，传 self 会得到错误 mask
## （与 AbyssOverlord._spawn_bullet 同一套用法，集中到这里供新 Boss 复用）
func spawn_bullet(dir: Vector2, dmg: int, speed: float, color: Color,
		tracked: bool = false, turn_rate: float = 1.8) -> Node:
	if dir.length() < 0.001 or not is_inside_tree():
		return null
	var scene: PackedScene = load(PROJECTILE_PATH)
	if scene == null:
		return null
	var host := get_parent()
	if host == null or not is_instance_valid(host):
		return null
	var d := dir.normalized()
	var p = scene.instantiate()
	host.add_child(p)
	p.global_position = global_position + d * (body_radius + 6.0)
	p.speed = speed
	p.launch(d, dmg, hostile_group, color)
	if tracked:
		p.set_meta("is_tracked", true)
		p.set_meta("turn_rate", turn_rate)
	return p

## 外部伤害入口（武器系统 / 箭矢）：保留旧签名 —— 通用暴击掷点后交给 strike_with
func strike(victim: UnitBase, base_damage: int) -> void:
	if victim == null or not is_instance_valid(victim) or not victim.alive:
		return
	var is_crit := randf() < crit_chance
	var dmg := base_damage
	if is_crit:
		dmg = maxi(1, int(round(float(base_damage) * crit_mult)))
	strike_with(victim, dmg, is_crit)

## 已算好暴击结果的结算入口（v7.6）：武器侧掷点，这里不再掷，避免双暴击。
## damage 是最终伤害（已含暴击倍率）；is_crit 只影响表现（金色数字 / 音效 / 火花 / 震屏）。
func strike_with(victim: UnitBase, damage: int, is_crit: bool = false) -> void:
	if victim == null or not is_instance_valid(victim) or not victim.alive:
		return
	var dmg := maxi(1, damage)
	if is_crit:
		CameraShake.add_trauma(0.16)
		CritSystem.debug_crit_count += 1
		var host := victim.get_parent()
		if host != null:
			CritSystem.crit_fx(host, victim.global_position)
	victim.take_damage(dmg, is_crit)
	if lifesteal > 0.0:
		heal(int(ceil(float(dmg) * lifesteal)))

## 武器基础伤害 → 实际伤害：叠加局内升级、局外攻击力成长与局外 AD（v7.6，加法区）
## AD 在这里并入，因此暴击 / 武器券 / 道具乘区都会对 AD 一起放大（先加后乘）。
func weapon_damage_for(base_damage: float) -> int:
	return maxi(1, int(round(base_damage)) + weapon_damage_bonus + int(round(MetaAD.total_ad())))

# ============================================================
# 受伤 / 治疗 / 死亡
# ============================================================
func take_damage(amount: int, is_crit: bool = false) -> void:
	if not alive:
		return
	var final := amount
	if armor > 0.0:
		final = maxi(1, int(round(float(amount) * (1.0 - clampf(armor, 0.0, 0.8)))))
	current_hp -= final
	_update_hp_bar()
	_flash()
	CombatFx.damage_number(get_parent(), global_position + Vector2(0, -body_radius - 10.0), final, is_crit)
	if faction == "players":
		SfxManager.play("hurt", 0.06, -4.0)
		CameraShake.add_trauma(0.32)
	else:
		SfxManager.play("crit" if is_crit else "hit", 0.1, -14.0)
	damaged.emit(self, final, is_crit)
	if current_hp <= 0:
		die()
		return
	# Boss 半血狂暴：只触发一次
	if is_boss and not enraged and current_hp <= int(max_hp * 0.5):
		_enrage()

## Boss 狂暴：提速 + 攻速提升 + 泛红 + 横幅级反馈
func _enrage() -> void:
	enraged = true
	move_speed *= 1.5
	_apply_speed_cap()
	attack_rate_mult *= 1.35
	body_color = Color(1.0, 0.30, 0.24)
	aura_color = Color(1.0, 0.16, 0.12, 0.95)
	if pixel_visual != null:
		pixel_visual.set_enraged(true)
	CombatFx.popup_text(get_parent(), global_position + Vector2(0, -body_radius - 32.0),
		"狂暴！", Color(1.0, 0.42, 0.3))
	SfxManager.play("wave", 0.03, -3.0)
	CameraShake.add_trauma(0.45)
	_flash()

func heal(amount: int) -> void:
	if not alive or amount <= 0:
		return
	var before := current_hp
	current_hp = mini(max_hp, current_hp + amount)
	if current_hp != before:
		_update_hp_bar()

func die() -> void:
	if not alive:
		return
	alive = false
	var burst_scale := 1.7 if is_boss else (1.3 if is_elite else 1.0)
	CombatFx.death_burst(get_parent(), global_position, body_color, body_radius * burst_scale)
	if is_boss:
		CombatFx.death_burst(get_parent(), global_position + Vector2(0, -18.0), Color(1.0, 0.82, 0.35), body_radius)
		CameraShake.add_trauma(0.55)
	elif is_elite:
		CameraShake.add_trauma(0.18)
	SfxManager.play("die", 0.12, -10.0)
	died.emit(self)
	queue_free()

## 受击白闪
func _flash() -> void:
	# 像素单位：白闪交给子精灵的 modulate（父 Visual 的留给几何体 / 光环）
	if pixel_visual != null and pixel_visual.has_sprite():
		pixel_visual.flash()
	if visual == null:
		return

	visual.modulate = Color(2.2, 2.2, 2.2)
	var tw := create_tween()
	tw.tween_property(visual, "modulate", Color.WHITE, 0.16)

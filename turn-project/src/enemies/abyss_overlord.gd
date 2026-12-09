class_name AbyssOverlord
extends UnitBase
## ============================================================
## 深渊督军（远程弹幕 Boss，v5.2）
## 弹幕 A：7 发扇形齐射，出弹瞬间锁方向 → 靠"绕圈/卡边"躲
## 弹幕 B：单发慢速追踪弹，turn_rate 受限 → 靠"垂直变向"甩掉
## 设计意图：两种弹幕迫使玩家用不同走位，而不是单纯拼血量。
## 注意：本类覆写了 perform_attack()，必须自己调用 _begin_attack_cooldown()
## ============================================================

const BULLET_SCENE := preload("res://scenes/units/projectile.tscn")

@export_group("弹幕：扇形齐射")
@export var barrage_count: int = 7
## 每发间隔角度（度）：7 发 × 15° = 90° 扇形
@export var barrage_spread_deg: float = 15.0
@export var barrage_damage: int = 8
@export var barrage_speed: float = 420.0
## 常态齐射周期（秒）；实际周期再除以攻速倍率
@export var barrage_interval: float = 2.2

@export_group("弹幕：追踪弹")
@export var tracked_shot_damage: int = 14
@export var tracked_shot_speed: float = 260.0
## 转向速率（rad/s）：1.8 ≈ 103°/s，玩家横移即可拉开
@export var tracked_turn_rate: float = 1.8

@export_group("成长")
## 由 main.gd 在 spawn 时写入当前波次，用于弹幕伤害成长
@export var wave_bonus: int = 1
## 每波给齐射加多少伤害（12 波后 +4，避免"数值不涨"）
@export var damage_per_wave: float = 0.35

var _barrage_timer: float = 0.0
var _visual: AbyssOverlordVisual = null

func _ready() -> void:
	super()
	behavior = "ranged"
	# 督军是"炮台"，必须拉开距离：绕行半径不小于远程射程的 0.85
	preferred_distance = maxf(preferred_distance, 260.0)
	# 首次齐射给玩家一个 0.5 周期的反应窗口（不许开局秒杀）
	_barrage_timer = barrage_interval * 0.5
	_bind_visual()

func _bind_visual() -> void:
	if visual == null:
		return
	_visual = visual.get_node_or_null("OverlordArt") as AbyssOverlordVisual
	if _visual:
		_visual.bind_unit(self)
		_visual.sync_facing(Vector2.RIGHT.rotated(facing_angle))

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if not alive:
		return
	# v7.8 感电定身：独立齐射计时器也冻结
	if is_shocked():
		return
	_sync_visual()
	# 齐射走独立计时器：不在状态机里，围攻/绕行时也能持续压制
	_barrage_timer += delta
	var interval := barrage_interval / maxf(0.2, attack_rate_mult)
	if _barrage_timer >= interval:
		_barrage_timer = 0.0
		_fire_barrage()

## 视觉同步：朝向镜像 + 血条顶到斗篷/兜帽上方
func _sync_visual() -> void:
	if _visual == null:
		return
	_visual.sync_scale(body_radius)
	_visual.sync_facing(Vector2.RIGHT.rotated(facing_angle))
	_lift_hp_bar()

## 精灵含兜帽/弯角，比碰撞圈高：血条必须顶到外观上方（基类只按 body_radius 算）
func apply_special_visuals(wave: int) -> void:
	super(wave)
	_lift_hp_bar()

func _lift_hp_bar() -> void:
	if hp_bar == null or _visual == null:
		return
	var top: float = -(_visual.visual_top_offset() + 8.0)
	hp_bar.offset_top = top
	hp_bar.offset_bottom = top + 13.0

## 状态机入口：追踪弹（与齐射错开节奏）
func perform_attack(target_unit: Node2D) -> void:
	if not can_attack() or target_unit == null:
		return
	var victim := target_unit as UnitBase
	if victim == null or not victim.alive:
		return
	_begin_attack_cooldown()
	facing_angle = (victim.global_position - global_position).angle()
	_fire_tracked_shot(victim)

# ============================================================
# 弹幕实现
# ============================================================
func _fire_barrage() -> void:
	var target: Node2D = null
	if state_machine:
		target = state_machine.get_current_target()

	var base_dir := Vector2.RIGHT.rotated(facing_angle)
	if target != null and is_instance_valid(target):
		var to := target.global_position - global_position
		if to.length() > 1.0:
			base_dir = to.normalized()
			facing_angle = base_dir.angle()   # 出弹瞬间朝向锁定

	var dmg := _barrage_damage_now()
	var center := (float(barrage_count) - 1.0) * 0.5
	var spread := deg_to_rad(barrage_spread_deg)
	for i in barrage_count:
		var offset := (float(i) - center) * spread
		_spawn_bullet(base_dir.rotated(offset), dmg, barrage_speed, false)

	if _visual:
		_visual.pulse(1.0)
	SfxManager.play("shoot", 0.16, -6.0)

func _fire_tracked_shot(victim: Node2D) -> void:
	var to := victim.global_position - global_position
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT.rotated(facing_angle)
	_spawn_bullet(dir, _tracked_damage_now(), tracked_shot_speed, true)
	if _visual:
		_visual.pulse(0.55)
	SfxManager.play("shoot", 0.10, -4.0)

## 弹幕伤害 = 基础 + 波次成长（直接读 stats["damage"] 会在后期变成"挠痒",
## 而用最大生命比例又会秒杀玩家，取中间的"每波固定加成"最可控）
func _barrage_damage_now() -> int:
	return maxi(1, barrage_damage + int(round(float(wave_bonus) * damage_per_wave)))

func _tracked_damage_now() -> int:
	return maxi(1, tracked_shot_damage + int(round(float(wave_bonus) * damage_per_wave)))

## 生成弹丸。source 必须传 null：Projectile 用 source 推断命中层，
## 传 self 会得到 mask=38（敌人层），弹幕会从玩家身上直接穿过去。
## 注：projectile.gd 未声明 class_name（沿用全局鸭子类型约定），
## 因此这里用无类型局部变量，直接调用 launch()。
func _spawn_bullet(dir: Vector2, dmg: int, speed: float, tracked: bool) -> Node:
	var host := get_parent()
	if host == null or not is_instance_valid(host):
		return null
	var p = BULLET_SCENE.instantiate()
	host.add_child(p)
	p.global_position = global_position + dir * (body_radius + 6.0)
	p.speed = speed
	p.launch(dir, dmg, "players", Color(0.78, 0.42, 1.0))
	if tracked:
		p.set_meta("is_tracked", true)
		p.set_meta("turn_rate", tracked_turn_rate)
	return p

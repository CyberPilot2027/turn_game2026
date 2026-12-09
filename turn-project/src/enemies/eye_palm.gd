class_name EyePalm
extends UnitBase
## ============================================================
## 百目魔掌（v7.4 第 2 个新 Boss，远程 · 控制型）
## ------------------------------------------------------------
## 两套节奏，逼玩家在"绕后"和"卡视线"之间切换：
##   A. 凝视：每 gaze_interval 秒锁定最近的玩家。**必须有视线**（隔着岩石就凝不到），
##      命中后挂减速 + 画一条预警光束 —— 被盯上时立刻知道要拉开距离
##   B. 点射：状态机 perform_attack → 5 发小扇形，压制直线走位
## 设计意图：这是第一个"用减速惩罚站桩"的 Boss，而不是又一根血条。
## 注意：本类覆写了 perform_attack()，必须自己调用 _begin_attack_cooldown()
## ============================================================

## 复用激光的渐隐光束做"凝视预警"，不额外造一套特效
const LASER_FX := preload("res://src/weapons/laser_fx.gd")
## 视线阻挡层：岩石(4) + 竞技场墙(32) —— 隔着挡板凝不到人
const SIGHT_MASK := 36

@export_group("凝视")
@export var gaze_interval: float = 4.0
@export var gaze_range: float = 460.0
@export var gaze_damage: int = 12
## 被凝视时的移速倍率（0.55 = 只剩一半多）与持续时间
@export var gaze_slow_mult: float = 0.55
@export var gaze_slow_time: float = 1.8

@export_group("点射")
@export var fan_count: int = 5
@export var fan_spread_deg: float = 12.0
@export var fan_damage: int = 9
@export var fan_speed: float = 380.0

@export_group("成长")
## main.gd 在 spawn 时写入当前波次（与深渊督军同一套成长方式）
@export var wave_bonus: int = 1
@export var damage_per_wave: float = 0.30

var _gaze_timer: float = 0.0

func _ready() -> void:
	super()
	behavior = "ranged"
	# 开局先走半个周期：不许一落地就凝视（给玩家反应窗口）
	_gaze_timer = gaze_interval * 0.5

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if not alive:
		return
	# v7.8 感电定身：凝视计时器冻结
	if is_shocked():
		return
	_gaze_timer += delta
	if _gaze_timer >= gaze_interval / maxf(0.2, attack_rate_mult):
		_gaze_timer = 0.0
		cast_gaze()

## 凝视：视线内的最近玩家 → 减速 + 预警光束 + 小额伤害
## 返回是否真的凝到了（测试与调试用）
func cast_gaze() -> bool:
	if not alive or is_shocked():
		return false
	var victim := _nearest_player()
	if victim == null:
		return false
	var to: Vector2 = victim.global_position - global_position
	if to.length() > gaze_range:
		return false
	if not _has_line_of_sight(victim):
		return false
	victim.apply_slow(gaze_slow_mult, gaze_slow_time)
	strike(victim, _gaze_damage_now())
	_spawn_gaze_fx(victim)
	CameraShake.add_trauma(0.12)
	SfxManager.play("shoot", 0.10, -8.0)
	return true

func _gaze_damage_now() -> int:
	return maxi(1, gaze_damage + int(round(float(wave_bonus) * damage_per_wave)))

func _has_line_of_sight(victim: UnitBase) -> bool:
	var space := get_world_2d().direct_space_state
	if space == null:
		return true
	var query := PhysicsRayQueryParameters2D.create(
		global_position, victim.global_position, SIGHT_MASK)
	return space.intersect_ray(query).is_empty()

func _nearest_player() -> UnitBase:
	if target != null and is_instance_valid(target) and target.alive:
		return target
	var best: UnitBase = null
	var best_d := INF
	for u in get_tree().get_nodes_in_group("players"):
		if not (u is UnitBase):
			continue
		var other := u as UnitBase
		if not other.alive:
			continue
		var d := global_position.distance_squared_to(other.global_position)
		if d < best_d:
			best_d = d
			best = other
	return best

## 预警光束 + 命中火花：位置就是真实的"被凝视的玩家"，不是随手画一条线
func _spawn_gaze_fx(victim: UnitBase) -> void:
	var host := get_parent()
	if host == null or not is_instance_valid(host):
		return
	var fx: Node2D = LASER_FX.new()
	host.add_child(fx)
	fx.setup(global_position, victim.global_position, Color(1.0, 0.78, 0.36))
	CombatFx.hit_spark(host, victim.global_position, Color(1.0, 0.78, 0.36))

## 状态机入口：5 发小扇形点射
func perform_attack(target_unit: Node2D) -> void:
	if not can_attack() or target_unit == null:
		return
	var victim := target_unit as UnitBase
	if victim == null or not victim.alive:
		return
	_begin_attack_cooldown()
	var to: Vector2 = victim.global_position - global_position
	facing_angle = to.angle()
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT.rotated(facing_angle)
	var dmg := maxi(1, fan_damage + int(round(float(wave_bonus) * damage_per_wave)))
	var center := (float(fan_count) - 1.0) * 0.5
	for i in fan_count:
		var offset := deg_to_rad((float(i) - center) * fan_spread_deg)
		spawn_bullet(dir.rotated(offset), dmg, fan_speed, body_color)
	SfxManager.play("shoot", 0.14, -8.0)

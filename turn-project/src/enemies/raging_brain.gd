class_name RagingBrain
extends UnitBase
## ============================================================
## 暴走脑髓（v7.4 第 4 个新 Boss，远程 · 骚扰型）
## ------------------------------------------------------------
## 它不靠一口气打死你，而是让你"永远在被追"：
##   A. 精神碎片：每 orb_interval 发射慢速追踪弹（转向速率低 → 垂直变向就能甩掉）
##   B. 精神冲击：每 scream_interval 原地炸出 ring_count 发环形弹幕，
##      并把贴身的玩家震开（击退走 UnitBase.recoil，不打乱 steering）
## 设计意图：给"贴脸绕圈"这套万能解法一个反制 —— 贴太近会被冲击波震飞。
## 注意：本类覆写了 perform_attack()，必须自己调用 _begin_attack_cooldown()
## ============================================================

@export_group("精神碎片（追踪弹）")
@export var orb_interval: float = 2.4
## 每次齐射几发（两发错开角度，逼迫左右移动而不是原地绕）
@export var orb_count: int = 2
@export var orb_damage: int = 9
@export var orb_speed: float = 250.0
## 转向速率（rad/s）：1.1 ≈ 63°/s，比督军的追踪弹更迟钝 → 更容易甩
@export var orb_turn_rate: float = 1.1

@export_group("精神冲击（环形弹幕）")
@export var scream_interval: float = 6.0
@export var scream_count: int = 10
@export var scream_damage: int = 11
@export var scream_speed: float = 300.0
## 冲击波只在这个半径内生效（远了就只有环形弹幕，没有击退）
@export var scream_range: float = 220.0
## 贴身击退力（px/s，走 recoil：2 秒内线性衰减）
@export var scream_knockback: float = 320.0

@export_group("成长")
@export var wave_bonus: int = 1
@export var damage_per_wave: float = 0.30

var _orb_timer: float = 0.0
var _scream_timer: float = 0.0

func _ready() -> void:
	super()
	behavior = "ranged"
	preferred_distance = maxf(preferred_distance, 240.0)
	_orb_timer = orb_interval * 0.5
	_scream_timer = scream_interval * 0.6

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if not alive:
		return
	# v7.8 感电定身：碎片 / 冲击两个独立计时器都冻结
	if is_shocked():
		return
	_orb_timer += delta
	if _orb_timer >= orb_interval / maxf(0.2, attack_rate_mult):
		_orb_timer = 0.0
		_fire_orbs()
	_scream_timer += delta
	if _scream_timer >= scream_interval / maxf(0.2, attack_rate_mult):
		_scream_timer = 0.0
		scream()

## 精神碎片：朝当前目标发 orb_count 发慢速追踪弹（左右各偏 12°）
func _fire_orbs() -> void:
	var victim := _nearest_player()
	if victim == null:
		return
	var to: Vector2 = victim.global_position - global_position
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT.rotated(facing_angle)
	facing_angle = dir.angle()
	var dmg := maxi(1, orb_damage + int(round(float(wave_bonus) * damage_per_wave)))
	var center := (float(orb_count) - 1.0) * 0.5
	for i in orb_count:
		var offset := deg_to_rad((float(i) - center) * 12.0)
		spawn_bullet(dir.rotated(offset), dmg, orb_speed, Color(0.92, 0.42, 0.62),
			true, orb_turn_rate)
	SfxManager.play("shoot", 0.12, -12.0)

## 精神冲击：360° 环形弹幕 + 贴身击退。命中判定交给弹丸，本函数只负责"震"。
func scream() -> void:
	if not alive or is_shocked():
		return
	var dmg := maxi(1, scream_damage + int(round(float(wave_bonus) * damage_per_wave)))
	for i in scream_count:
		var a := TAU * float(i) / float(maxi(1, scream_count))
		spawn_bullet(Vector2.RIGHT.rotated(a), dmg, scream_speed, Color(1.0, 0.46, 0.56))
	# 贴身震退：把玩家推离自己（不直接改 velocity，否则会被 steering 覆盖）
	for u in get_tree().get_nodes_in_group("players"):
		if not (u is UnitBase):
			continue
		var other := u as UnitBase
		if not other.alive:
			continue
		var away: Vector2 = other.global_position - global_position
		if away.length() > scream_range + other.body_radius:
			continue
		other.add_recoil(away, scream_knockback)
		other.apply_slow(0.7, 0.8)
	if pixel_visual != null:
		pixel_visual.play_attack(1.0)
	CameraShake.add_trauma(0.20)
	SfxManager.play("wave", 0.14, -10.0)

## 状态机入口：单发追踪弹（与环形冲击错开节奏，避免同一帧两套弹幕糊脸）
func perform_attack(target_unit: Node2D) -> void:
	if not can_attack() or target_unit == null:
		return
	var victim := target_unit as UnitBase
	if victim == null or not victim.alive:
		return
	_begin_attack_cooldown()
	var to: Vector2 = victim.global_position - global_position
	var dir := to.normalized() if to.length() > 1.0 else Vector2.RIGHT.rotated(facing_angle)
	facing_angle = dir.angle()
	spawn_bullet(dir, maxi(1, orb_damage + int(round(float(wave_bonus) * damage_per_wave))),
		orb_speed, Color(0.92, 0.42, 0.62), true, orb_turn_rate)
	SfxManager.play("shoot", 0.12, -12.0)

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

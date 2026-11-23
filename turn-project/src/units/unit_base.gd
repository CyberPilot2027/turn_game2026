class_name UnitBase
extends CharacterBody2D
## ============================================================
## 单位基类：血量 / 阵营 / 目标感知 / 攻击调度 / 受击反馈
## 玩家与敌人共用；差异来自 faction / behavior 与子脚本
## ============================================================

signal died(unit: UnitBase)
signal damaged(unit: UnitBase, amount: int, is_crit: bool)

const PROJECTILE_PATH := "res://scenes/units/projectile.tscn"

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

# 战斗附加属性（敌人默认 0，玩家通过升级获得）
var crit_chance: float = 0.0
var crit_mult: float = 1.9
var lifesteal: float = 0.0
var armor: float = 0.0
var regen: float = 0.0

var _scan_accum: float = 0.0
var _regen_accum: float = 0.0

@onready var steering: SteeringComponent = get_node_or_null("SteeringComponent")
@onready var shape_cast: ShapeCast2D = get_node_or_null("ShapeCast2D")
@onready var hp_bar: ProgressBar = get_node_or_null("HPBar")
@onready var visual: Node2D = get_node_or_null("Visual")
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
	attack_time_left = maxf(0.0, attack_time_left - delta)
	if regen > 0.0 and current_hp < max_hp:
		_regen_accum += regen * delta
		if _regen_accum >= 1.0:
			heal(int(_regen_accum))
			_regen_accum = 0.0
	if shape_cast:
		shape_cast.rotation = facing_angle
	_scan_accum += delta
	if _scan_accum >= 0.15:
		_scan_accum = 0.0
		_refresh_perception()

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

func _update_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.max_value = float(max_hp)
	hp_bar.value = float(current_hp)
	hp_bar.visible = current_hp > 0 and current_hp < max_hp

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
	return alive and attack_time_left <= 0.0

## 攻击入口：由状态机（AttackState / RepositionState）调用
func perform_attack(target_unit: Node2D) -> void:
	if not can_attack() or target_unit == null:
		return
	attack_time_left = attack_cooldown / maxf(0.2, attack_rate_mult)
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
	var is_crit := randf() < crit_chance
	var dmg := damage
	if is_crit:
		dmg = maxi(1, int(round(float(damage) * crit_mult)))
		CameraShake.add_trauma(0.16)
	victim.take_damage(dmg, is_crit)
	if lifesteal > 0.0:
		heal(int(ceil(float(dmg) * lifesteal)))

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
	CombatFx.death_burst(get_parent(), global_position, body_color, body_radius)
	SfxManager.play("die", 0.12, -10.0)
	died.emit(self)
	queue_free()

## 受击白闪
func _flash() -> void:
	if visual == null:
		return
	visual.modulate = Color(2.2, 2.2, 2.2)
	var tw := create_tween()
	tw.tween_property(visual, "modulate", Color.WHITE, 0.16)

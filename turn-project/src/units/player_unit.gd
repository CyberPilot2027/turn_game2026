class_name PlayerUnit
extends UnitBase
## 玩家单位：WASD 移动（Steering 平滑加速 + 分离 + 避障）
## 战斗：鼠标左键用当前武器攻击（刀/弓/激光），右键或 Q 切换；F 自动战斗
## 自动战斗沿用地基类近战，手动武器走 WeaponManager（两套互不干扰）

signal auto_battle_changed(enabled: bool)
signal weapon_changed(weapon: WeaponData)

const BASE_DAMAGE := 8  ## 与 player.tscn 的 damage 初始值一致，用于换算武器加成

@export var dash_speed: float = 660.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 1.1

var auto_battle: bool = false
var upgrades_taken: int = 0
var upgrade_history: Dictionary = {}

var _dash_left: float = 0.0
var _dash_cd: float = 0.0
var _dash_dir: Vector2 = Vector2.RIGHT
var _base_attack_cooldown: float = 0.8
var _base_move_speed: float = 110.0

@onready var camera: Camera2D = get_node_or_null("Camera2D")
@onready var weapon_manager: WeaponManager = get_node_or_null("WeaponManager")

func _ready() -> void:
	# 先叠上"局外成长"，再走基类初始化（基类会用 max_hp 回满血）
	max_hp += GameManager.hp_bonus()
	damage += GameManager.attack_bonus()
	move_speed += GameManager.speed_bonus()
	super()
	_base_attack_cooldown = attack_cooldown
	_base_move_speed = move_speed
	weapon_damage_bonus = damage - BASE_DAMAGE
	if weapon_manager:
		weapon_manager.weapon_changed.connect(_on_weapon_changed)
	weapon_changed.emit(current_weapon())

## 当前武器（HUD 绑定/测试用）
func current_weapon() -> WeaponData:
	return weapon_manager.get_current() if weapon_manager else null

func _on_weapon_changed(weapon: WeaponData) -> void:
	weapon_changed.emit(weapon)

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if not alive:
		return

	_dash_cd = maxf(0.0, _dash_cd - delta)
	if _dash_left > 0.0:
		_dash_left -= delta
		velocity = _dash_dir * dash_speed
		move_and_slide()
		return

	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if auto_battle and dir.length() < 0.1:
		dir = _auto_direction()

	# 冲刺
	if Input.is_action_just_pressed("dash") and _dash_cd <= 0.0:
		_dash_dir = dir.normalized() if dir.length() > 0.1 else Vector2.RIGHT.rotated(facing_angle)
		_dash_left = dash_duration
		_dash_cd = dash_cooldown
		facing_angle = _dash_dir.angle()
		SfxManager.play("ui", 0.15, -8.0)

	if dir.length() > 0.1:
		facing_angle = dir.angle()

	# 期望速度 + 分离 + 避障，交给 Steering 平滑
	var desired := dir.limit_length(1.0) * move_speed
	if steering:
		var sep := steering.separation(global_position, peers) * 0.7
		var avoid := Vector2.ZERO
		if shape_cast:
			var look := desired.normalized() if desired.length() > 1.0 else Vector2.RIGHT.rotated(facing_angle)
			avoid = steering.avoid_obstacle(global_position, look, shape_cast)
		velocity = steering.update_velocity(global_position, desired, sep, avoid, delta)
	else:
		velocity = desired
	move_and_slide()

	# 自动攻击：任何模式下都会攻击射程内最近目标
	_try_auto_attack()

## 自动战斗方向：进入攻击距离就停下，否则 Seek 过去
func _auto_direction() -> Vector2:
	if target == null or not is_instance_valid(target) or not target.alive:
		return Vector2.ZERO
	var to: Vector2 = target.global_position - global_position
	if to.length() <= attack_range * 0.75:
		return Vector2.ZERO
	if steering:
		return steering.seek(target.global_position, global_position).normalized()
	return to.normalized()

func _try_auto_attack() -> void:
	if not can_attack():
		return
	if target == null or not is_instance_valid(target) or not target.alive:
		return
	var to: Vector2 = target.global_position - global_position
	if to.length() > attack_range:
		return
	facing_angle = to.angle()
	perform_attack(target)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_auto"):
		set_auto_battle(not auto_battle)

func set_auto_battle(enabled: bool) -> void:
	auto_battle = enabled
	auto_battle_changed.emit(auto_battle)
	SfxManager.play("ui", 0.05, -6.0)

# ============================================================
# 局内增量升级
# ============================================================
func apply_upgrade(stat: String, value: float) -> void:
	match stat:
		"damage":
			damage += int(round(value))
			weapon_damage_bonus = damage - BASE_DAMAGE
		"attack_speed":
			attack_rate_mult += value
		"max_hp":
			max_hp += int(round(value))
			heal(int(round(value)))
			_update_hp_bar()
		"move_speed":
			move_speed += value
			if steering:
				steering.max_speed = move_speed
		"crit":
			crit_chance = minf(0.75, crit_chance + value)
		"lifesteal":
			lifesteal = minf(0.5, lifesteal + value)
		"armor":
			armor = minf(0.7, armor + value)
		"regen":
			regen += value
		"heal":
			heal(int(round(value)))
		"dash":
			dash_cooldown = maxf(0.3, dash_cooldown * (1.0 - value))
		_:
			pass
	upgrades_taken += 1
	upgrade_history[stat] = int(upgrade_history.get(stat, 0)) + 1

func dash_cooldown_left() -> float:
	return _dash_cd

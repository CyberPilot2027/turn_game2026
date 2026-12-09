class_name PlayerUnit
extends UnitBase
## 玩家单位：WASD 移动（Steering 平滑加速 + 分离 + 避障）
## 战斗：鼠标左键用当前武器攻击（刀/弓/激光），右键或 Q 切换
## F 自动战斗：WeaponManager 自动索敌并用当前武器开火（冷却与手动一致）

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
@onready var weapon_visual: WeaponSprite = get_node_or_null("WeaponVisual")
@onready var weapon_manager: WeaponManager = get_node_or_null("WeaponManager")

func _ready() -> void:
	# v6.0 像素立绘：真素材优先，缺失则用程序化占位（必须在 super() 之前注入）
	_setup_pixel_look()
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
		weapon_manager.fired.connect(_on_weapon_fired)
		weapon_manager.auto_fire = auto_battle
	_sync_weapon_visual(current_weapon())
	weapon_changed.emit(current_weapon())

## 玩家立绘解析：res://assets/pixel_mod/player/hero.png（+ _attack 帧）→ 程序化占位
## 走 GameData 统一入口，才能让 Mod 换图与缓存逻辑跟敌人共用一套
func _setup_pixel_look() -> void:
	pixel_idle = GameData.sprite_for("hero", "player")
	pixel_attack = GameData.sprite_for("hero", "player", true)
	pixel_height = GameData.sprite_height("hero", "player")
	pixel_art_scale = 1.15

## 每次开火播一次攻击帧（三把武器共用，冷却由 WeaponManager 管）
func _on_weapon_fired(_weapon: WeaponData) -> void:
	if pixel_visual != null and pixel_visual.has_sprite():
		pixel_visual.play_attack(attack_rate_mult)
	if weapon_visual != null:
		weapon_visual.play_attack()

## 当前武器（HUD 绑定/测试用）
func current_weapon() -> WeaponData:
	return weapon_manager.get_current() if weapon_manager else null

func _on_weapon_changed(weapon: WeaponData) -> void:
	weapon_changed.emit(weapon)
	_sync_weapon_visual(weapon)

func _physics_process(delta: float) -> void:
	_unit_tick(delta)
	if not alive:
		return
	# v7.8 感电定身：不能移动 / 冲刺 / 转向；取消进行中的冲刺，避免解控后"补冲"
	if is_shocked():
		_dash_left = 0.0
		velocity = Vector2.ZERO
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

	# 手动瞄准：面向鼠标（自动战斗时由 WeaponManager 瞄准当前目标）
	if weapon_manager != null and not auto_battle and not weapon_manager.suppressed:
		var to_mouse: Vector2 = get_global_mouse_position() - global_position
		if to_mouse.length() > 12.0:
			facing_angle = to_mouse.angle()

	# 期望速度 + 分离 + 避障，交给 Steering 平滑
	# v7.2：+ recoil（弓的后坐推力，按真实时间衰减）；× slow_mult（腐泥泥沼之类）
	# v7.7：× speed_mult（疾跑靴；与 slow_mult 分开，到期只回收道具那份）
	var desired := dir.limit_length(1.0) * (move_speed * slow_mult * speed_mult) + recoil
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

## 自动战斗方向：进入当前武器射程就停下，否则 Seek 过去
func _auto_direction() -> Vector2:
	if target == null or not is_instance_valid(target) or not target.alive:
		return Vector2.ZERO
	var to: Vector2 = target.global_position - global_position
	# 贴身（刀）留在近处，弓/激光保持中远距离，避免自动战斗"拿弓贴脸"
	var engage: float = attack_range * 0.75
	if weapon_manager != null:
		engage = clampf(weapon_manager.current_range() * 0.78, 26.0, 260.0)
	if to.length() <= engage:
		return Vector2.ZERO
	if steering:
		return steering.seek(target.global_position, global_position).normalized()
	return to.normalized()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_auto"):
		set_auto_battle(not auto_battle)

func set_auto_battle(enabled: bool) -> void:
	auto_battle = enabled
	if weapon_manager != null:
		weapon_manager.auto_fire = enabled  # 自动索敌 + 当前武器开火，共用一套冷却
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
			_apply_speed_cap()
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

## 手持武器外观（v6.9）：刀显形，弓/激光隐藏（本工程没有它们的手持表现）
## 注意：WeaponManager 在子节点 _ready 时就 emit 过 weapon_changed，
## 那时玩家还没连上信号，所以 _ready() 里必须再主动同步一次
func _sync_weapon_visual(weapon: WeaponData) -> void:
	if weapon_visual == null:
		return
	weapon_visual.set_weapon("" if weapon == null else weapon.weapon_type)

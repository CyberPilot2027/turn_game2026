class_name Arrow
extends Area2D
## 弓箭投射物：直线飞行，命中敌人结算伤害（走攻击者的 strike_with，含暴击/吸血）
## 命中障碍物/墙则立即消失；超过最大射程自动回收
##
## v7.2：命中框 ×1.5（视觉只有 16×5，判定太细会出现"箭头明明插进怪里却没伤害"）
## v7.6：暴击率 / 倍率在出箭瞬间由 BowWeapon 快照进来 —— 飞行途中换武器或
##       重买券都不会改写这支箭；爆裂溅射永远不暴击（显式传 false）。

## 命中框放大倍率（RectangleShape2D 16×5 → 24×7.5）
const HITBOX_MULT := 1.5

@export var speed: float = 775.0
@export var max_range: float = 220.0
@export var damage: int = 15
@export var color: Color = Color(0.95, 0.72, 0.32)

## v7.6 出箭快照：基础 5% / 2.0×（data/meta.json），玩家通用暴击在发射时已并入
@export var crit_rate: float = 0.0
@export var crit_mult: float = 2.0

## v7.9 爆裂：命中主目标后对周围敌人造成 damage × blast_damage_mult 的溅射。
## 0 表示不爆裂（出箭瞬间由 BowWeapon 从 WeaponManager 的有效值快照进来）。
@export var blast_radius: float = 0.0
@export var blast_damage_mult: float = 0.0
@export var blast_color: Color = Color(1.0, 0.62, 0.30)

## 爆裂溅射的火花统一用金色，和暖橙爆裂环区分开
const BLAST_SPARK_COLOR := Color(1.0, 0.84, 0.32)

var direction: Vector2 = Vector2.RIGHT
var attacker: UnitBase = null

var _travelled: float = 0.0
var _hit: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_setup_hitbox()
	rotation = direction.angle()
	z_index = 9
	queue_redraw()

## 场景里的 shape 是所有箭矢共享的 sub-resource：必须 duplicate 再改，
## 否则每射一箭就把同一份资源再放大 1.5 倍（几分钟后整屏都是判定框）
func _setup_hitbox() -> void:
	var cs := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs == null or cs.shape == null:
		return
	cs.shape = cs.shape.duplicate()
	if cs.shape is RectangleShape2D:
		(cs.shape as RectangleShape2D).size *= HITBOX_MULT
	elif cs.shape is CircleShape2D:
		(cs.shape as CircleShape2D).radius *= HITBOX_MULT

func _physics_process(delta: float) -> void:
	if _hit:
		return
	var step := direction * speed * delta
	global_position += step
	_travelled += step.length()
	if _travelled >= max_range:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if _hit:
		return
	if body.is_in_group("enemies") and body.has_method("take_damage"):
		_hit = true
		var victim := body as UnitBase
		if victim != null and victim.alive:
			var hit_pos: Vector2 = victim.global_position
			if attacker != null and is_instance_valid(attacker):
				# v7.6：箭矢自己按快照掷暴击（5% / 2.0×），不再走通用暴击
				var res: Array = CritSystem.roll_values(crit_rate, crit_mult, damage)
				attacker.strike_with(victim, int(res[0]), bool(res[1]))
			else:
				victim.take_damage(damage, false)
			# v7.1：火花只在"真受伤"的这一下生成，位置 = 受害者本体
			CombatFx.hit_spark(get_parent(), hit_pos, color)
			# v7.9：主目标结算后爆炸；主目标不会吃第二次伤害
			_explode(victim, hit_pos)
			# v7.2/v7.3：箭是"重击"，给一点震屏 + 极短顿帧（打墙没有）
			CameraShake.add_trauma(0.06)
			HitStop.freeze(0.03)
		queue_free()
		return
	# 障碍物 / 竞技场墙：箭矢直接消失（避免穿模后继续飞）
	# v7.1：撞墙没有伤害，所以也**不生成**命中火花（不给"打中了"的假反馈）
	var static_body := body as StaticBody2D
	if static_body != null and (static_body.collision_layer & 4) != 0:
		_hit = true
		queue_free()

## 爆裂结算：主目标已被箭矢结算，这里只打周围其他敌人（含 Boss）。
## 特效 = 判定回放：圆环按真实 blast_radius 画，火花只给真正掉血的溅射目标。
func _explode(primary: UnitBase, center: Vector2) -> void:
	if blast_radius <= 0.0 or blast_damage_mult <= 0.0:
		return
	var host := get_parent()
	if host == null:
		return
	CombatFx.blast_ring(host, center, blast_color, blast_radius)
	var splash_damage := maxi(1, int(round(float(damage) * blast_damage_mult)))
	var splashed := 0
	for node in get_tree().get_nodes_in_group("enemies"):
		if not (node is UnitBase):
			continue
		var enemy := node as UnitBase
		if enemy == primary or not is_instance_valid(enemy) or not enemy.alive:
			continue
		if center.distance_to(enemy.global_position) > blast_radius + enemy.body_radius:
			continue
		var before := enemy.current_hp
		if attacker != null and is_instance_valid(attacker):
			# v7.6：溅射刻意不吃暴击（is_crit = false），否则一箭能秒一片
			attacker.strike_with(enemy, splash_damage, false)
		else:
			enemy.take_damage(splash_damage, false)
		var lost := before - enemy.current_hp
		if lost > 0:
			splashed += 1
			CombatFx.hit_spark(host, enemy.global_position, BLAST_SPARK_COLOR)
	if splashed > 0:
		CameraShake.add_trauma(0.03)

func _draw() -> void:
	var c := color.lightened(0.15)
	draw_line(Vector2(-11.0, 0.0), Vector2(6.0, 0.0), c, 2.5)
	draw_colored_polygon(PackedVector2Array([
		Vector2(10.0, 0.0), Vector2(3.0, -4.0), Vector2(3.0, 4.0)
	]), c.lightened(0.3))
	draw_line(Vector2(-11.0, 0.0), Vector2(-15.0, -3.5), c.darkened(0.2), 1.8)
	draw_line(Vector2(-11.0, 0.0), Vector2(-15.0, 3.5), c.darkened(0.2), 1.8)

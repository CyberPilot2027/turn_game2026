class_name Arrow
extends Area2D
## 弓箭投射物：直线飞行，命中敌人结算伤害（走攻击者的 strike，含暴击/吸血）
## 命中障碍物/墙则立即消失；超过最大射程自动回收
##
## v7.2：命中框 ×1.5（视觉只有 16×5，判定太细会出现"箭头明明插进怪里却没伤害"）

## 命中框放大倍率（RectangleShape2D 16×5 → 24×7.5）
const HITBOX_MULT := 1.5

@export var speed: float = 775.0
@export var max_range: float = 220.0
@export var damage: int = 15
@export var color: Color = Color(0.95, 0.72, 0.32)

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
			if attacker != null and is_instance_valid(attacker):
				attacker.strike(victim, damage)
			else:
				victim.take_damage(damage, false)
			# v7.1：火花只在"真受伤"的这一下生成，位置 = 受害者本体
			CombatFx.hit_spark(get_parent(), victim.global_position, color)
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

func _draw() -> void:
	var c := color.lightened(0.15)
	draw_line(Vector2(-11.0, 0.0), Vector2(6.0, 0.0), c, 2.5)
	draw_colored_polygon(PackedVector2Array([
		Vector2(10.0, 0.0), Vector2(3.0, -4.0), Vector2(3.0, 4.0)
	]), c.lightened(0.3))
	draw_line(Vector2(-11.0, 0.0), Vector2(-15.0, -3.5), c.darkened(0.2), 1.8)
	draw_line(Vector2(-11.0, 0.0), Vector2(-15.0, 3.5), c.darkened(0.2), 1.8)

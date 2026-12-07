class_name Arrow
extends Area2D
## 弓箭投射物：直线飞行，命中敌人结算伤害（走攻击者的 strike，含暴击/吸血）
## 命中障碍物/墙则立即消失；超过最大射程自动回收

@export var speed: float = 620.0
@export var max_range: float = 220.0
@export var damage: int = 9
@export var color: Color = Color(0.95, 0.72, 0.32)

var direction: Vector2 = Vector2.RIGHT
var attacker: UnitBase = null

var _travelled: float = 0.0
var _hit: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	rotation = direction.angle()
	z_index = 9
	queue_redraw()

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

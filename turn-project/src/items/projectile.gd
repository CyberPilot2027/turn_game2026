extends Area2D
## 敌方弹丸：直线飞行，命中玩家或障碍物即消失
## 注意：这里用鸭子类型（has_method）而不是写死 UnitBase，
## 避免与 unit_base.gd 形成脚本循环引用

@export var speed: float = 340.0
@export var lifetime: float = 2.4

var _dir: Vector2 = Vector2.RIGHT
var _damage: int = 8
var _life: float = 0.0
var _color: Color = Color(0.5, 0.9, 1.0)

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	z_index = 10

## 由 UnitBase._fire_projectile 调用
func launch(dir: Vector2, dmg: int, _hostile_group: String, color: Color) -> void:
	_dir = dir.normalized()
	_damage = dmg
	_color = color.lightened(0.35)
	rotation = _dir.angle()
	queue_redraw()

func _physics_process(delta: float) -> void:
	_apply_tracking(delta)
	global_position += _dir * speed * delta
	_life += delta
	if _life >= lifetime:
		queue_free()

## 追踪弹（v5.2）：每帧朝最近的玩家转向，但**单帧转角受 turn_rate（rad/s）限制**
## 限制转向速率才是"可绕开但有威胁"的关键：玩家垂直走位时弹道追不上，
## 站着不动或绕小圈则会被咬住。
## 由发射方 set_meta("is_tracked", true) + set_meta("turn_rate", 1.8) 开启。
func _apply_tracking(delta: float) -> void:
	if not has_meta("is_tracked"):
		return
	var rate := float(get_meta("turn_rate", 0.0))
	if rate <= 0.0:
		return
	var target := get_tree().get_first_node_in_group("players") as Node2D
	if target == null or not is_instance_valid(target):
		return
	if target.has_method("take_damage") and target.get("alive") == false:
		return
	var desired := (target.global_position - global_position).angle()
	_dir = _dir.rotated(
		clampf(angle_difference(_dir.angle(), desired), -rate * delta, rate * delta))
	rotation = _dir.angle()

func _on_body_entered(body: Node) -> void:
	if body.has_method("take_damage"):
		body.take_damage(_damage, false)
		CombatFx.popup_text(get_parent(), global_position, "·", Color(0.6, 0.9, 1.0))
	queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 5.0, _color)
	draw_circle(Vector2(-7.0, 0.0), 3.0, Color(_color.r, _color.g, _color.b, 0.4))

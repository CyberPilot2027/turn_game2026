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
	global_position += _dir * speed * delta
	_life += delta
	if _life >= lifetime:
		queue_free()

func _on_body_entered(body: Node) -> void:
	if body.has_method("take_damage"):
		body.take_damage(_damage, false)
		CombatFx.popup_text(get_parent(), global_position, "·", Color(0.6, 0.9, 1.0))
	queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 5.0, _color)
	draw_circle(Vector2(-7.0, 0.0), 3.0, Color(_color.r, _color.g, _color.b, 0.4))

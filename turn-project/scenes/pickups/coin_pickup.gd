class_name CoinPickup
extends Node2D
## 金币掉落物：进入磁吸半径后自动飞向玩家并结算。

const MAGNET_RADIUS := 300.0
const PICKUP_RADIUS := 18.0
## 磁吸范围外也缓慢靠近，保证远距离掉落不会永远捡不到（增量游戏不该让玩家丢钱）。
const DRIFT_SPEED := 45.0

var value: int = 1

var _life: float = 20.0
var _body: Polygon2D
var _target: Node2D = null


func _ready() -> void:
	z_index = 1
	_body = Polygon2D.new()
	_body.polygon = PackedVector2Array([
		Vector2(-6.0, -6.0),
		Vector2(6.0, -6.0),
		Vector2(6.0, 6.0),
		Vector2(-6.0, 6.0),
	])
	_body.color = Color(1.0, 0.82, 0.25)
	_body.rotation = PI * 0.25
	add_child(_body)

	var pulse := create_tween().set_loops()
	pulse.tween_property(_body, "scale", Vector2(1.25, 1.25), 0.35)
	pulse.tween_property(_body, "scale", Vector2(0.9, 0.9), 0.35)


func _process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0:
		queue_free()
		return

	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group("player")
	if _target == null:
		return

	var to_target := _target.global_position - global_position
	var dist := to_target.length()
	if dist <= PICKUP_RADIUS:
		GameManager.add_gold(value)
		queue_free()
		return

	var speed := DRIFT_SPEED
	if dist < MAGNET_RADIUS:
		speed = 170.0 + (MAGNET_RADIUS - dist) * 3.0
	global_position += to_target.normalized() * speed * delta

extends Area2D
## 金币掉落：玩家靠近时自动吸附并拾取（增量资源来源）

@export var value: int = 1
@export var magnet_radius: float = 170.0
@export var max_magnet_speed: float = 620.0

var _magnet_speed: float = 0.0
var _life: float = 0.0
const MAX_LIFE := 30.0

func _ready() -> void:
	add_to_group("pickups")
	body_entered.connect(_on_body_entered)
	z_index = 8

func _physics_process(delta: float) -> void:
	_life += delta
	if _life >= MAX_LIFE:
		queue_free()
		return

	var players := get_tree().get_nodes_in_group("players")
	if players.is_empty():
		return
	var p := players[0] as Node2D
	if p == null:
		return
	var to := p.global_position - global_position
	var dist := to.length()
	if dist <= 14.0:
		_collect()
		return
	if dist < magnet_radius:
		_magnet_speed = minf(max_magnet_speed, _magnet_speed + 1400.0 * delta)
		global_position += to.normalized() * _magnet_speed * delta

func _on_body_entered(body: Node) -> void:
	if body.is_in_group("players"):
		_collect()

func _collect() -> void:
	GameManager.add_coins(value)
	SfxManager.play("coin", 0.14, -12.0)
	CombatFx.popup_text(get_parent(), global_position, "+%d" % value, Color(1.0, 0.86, 0.35))
	queue_free()

func _draw() -> void:
	var pulse: float = 1.0 + 0.12 * sin(_life * 6.0)
	draw_circle(Vector2.ZERO, 7.0 * pulse, Color(1.0, 0.82, 0.28, 0.95))
	draw_circle(Vector2.ZERO, 4.2 * pulse, Color(1.0, 0.95, 0.65))
	draw_arc(Vector2.ZERO, 10.0 * pulse, 0.0, TAU, 16, Color(1.0, 0.85, 0.4, 0.35), 1.5, true)

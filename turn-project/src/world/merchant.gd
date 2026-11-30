class_name Merchant
extends StaticBody2D
## ============================================================
## 固定商人（v5.0）：站在营地光圈里，玩家靠近按 E 打开商店
## 商店打开时世界暂停（由 ShopUI 负责），关闭后恢复
## ============================================================

@export var interact_range: float = 92.0
@export var shop_ui_path: NodePath = NodePath("")

@onready var interact_area: Area2D = $InteractArea
@onready var hint: Label = $InteractHint

var shop_ui = null
var _player_near: bool = false
var _time: float = 0.0

func _ready() -> void:
	add_to_group("merchant")
	collision_layer = 4
	collision_mask = 0
	shop_ui = get_node_or_null(shop_ui_path)
	if shop_ui == null:
		shop_ui = get_tree().get_first_node_in_group("shop_ui")
	interact_area.body_entered.connect(_on_body_entered)
	interact_area.body_exited.connect(_on_body_exited)
	_setup_area()
	hint.visible = false
	queue_redraw()

func _setup_area() -> void:
	var cs := interact_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs == null:
		return
	var circle := CircleShape2D.new()
	circle.radius = interact_range
	cs.shape = circle

func _process(delta: float) -> void:
	_time += delta
	if hint.visible:
		hint.modulate.a = 0.65 + 0.35 * sin(_time * 4.0)
	queue_redraw()

func _on_body_entered(body: Node) -> void:
	if body is UnitBase and (body as UnitBase).faction == "players":
		_player_near = true
		hint.visible = true

func _on_body_exited(body: Node) -> void:
	if body is UnitBase and (body as UnitBase).faction == "players":
		_player_near = false
		hint.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact"):
		return
	if get_tree().paused or not _player_near or shop_ui == null:
		return
	var p := get_tree().get_first_node_in_group("players") as PlayerUnit
	if p == null:
		return
	shop_ui.open(p)
	get_viewport().set_input_as_handled()

# ============================================================
# 程序化绘制：光圈 + 摊位 + 斗篷商人
# ============================================================
func _draw() -> void:
	var pulse := 0.18 + 0.10 * sin(_time * 2.5)
	draw_circle(Vector2.ZERO, interact_range, Color(1.0, 0.84, 0.42, pulse * 0.5))
	draw_arc(Vector2.ZERO, interact_range, 0.0, TAU, 48, Color(1.0, 0.84, 0.42, 0.45), 2.0, true)
	# 摊位底座
	draw_colored_polygon(PackedVector2Array([
		Vector2(-28, 14), Vector2(28, 14), Vector2(22, 26), Vector2(-22, 26)
	]), Color(0.30, 0.22, 0.16))
	# 斗篷
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, -18), Vector2(19, 18), Vector2(-19, 18)
	]), Color(0.52, 0.34, 0.60))
	# 头 / 尖帽
	draw_circle(Vector2(0, -24), 8.0, Color(0.96, 0.84, 0.68))
	draw_colored_polygon(PackedVector2Array([
		Vector2(-12, -30), Vector2(12, -30), Vector2(0, -48)
	]), Color(0.34, 0.20, 0.42))
	draw_circle(Vector2(-3, -24), 1.5, Color(0.1, 0.08, 0.12))
	draw_circle(Vector2(3, -24), 1.5, Color(0.1, 0.08, 0.12))
	# 环绕的金币光点
	var t := _time * 2.0
	for i in 3:
		var a := t + float(i) * TAU / 3.0
		draw_circle(Vector2(cos(a), sin(a)) * 36.0 + Vector2(0, -6), 2.5,
			Color(1.0, 0.86, 0.4, 0.85))

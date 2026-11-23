class_name UnitVisual
extends Node2D
## 单位外观：用代码绘制几何体，无需美术素材
## 形状/颜色/朝向都读自宿主 UnitBase；受击白闪由宿主改 modulate

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var u := get_parent() as UnitBase
	if u == null:
		return
	var r: float = u.body_radius
	var col: Color = u.body_color
	var pts := _shape_points(u.shape_kind, r)
	if pts.size() < 3:
		return

	# 主体
	draw_colored_polygon(pts, col)
	# 轮廓
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, col.darkened(0.6), 2.0, true)
	# 内核高光
	draw_circle(Vector2.ZERO, r * 0.4, col.lightened(0.45))

	# 朝向指示（喙状三角）
	var dir := Vector2.RIGHT.rotated(u.facing_angle)
	var tip := dir * (r + 6.0)
	var left := dir.rotated(2.45) * (r * 0.62)
	var right := dir.rotated(-2.45) * (r * 0.62)
	draw_colored_polygon(PackedVector2Array([tip, left, right]), col.lightened(0.7))

	# 玩家额外光环，易于辨认
	if u.faction == "players":
		draw_arc(Vector2.ZERO, r + 8.0, 0.0, TAU, 32, Color(0.6, 0.95, 1.0, 0.55), 2.0, true)

	# 转向调试可视化（UnitBase.debug_steering，或命令行 --debug-steering）
	if u.debug_steering:
		_draw_steering_debug(u)

func _draw_steering_debug(u: UnitBase) -> void:
	var st: SteeringComponent = u.steering
	if st == null:
		return
	# 实际速度箭头（红）
	draw_line(Vector2.ZERO, st.velocity * 0.35, Color(1.0, 0.36, 0.30, 0.9), 2.0)
	draw_circle(st.velocity * 0.35, 3.0, Color(1.0, 0.36, 0.30, 0.9))
	# 分离半径（青）
	draw_arc(Vector2.ZERO, st.separation_radius, 0.0, TAU, 40, Color(0.25, 0.95, 1.0, 0.30), 1.5, true)
	# 障碍探测射线（黄）
	var sc: ShapeCast2D = u.shape_cast
	if sc:
		draw_line(Vector2.ZERO, sc.target_position.rotated(u.facing_angle), Color(1.0, 0.9, 0.3, 0.45), 1.5)

func _shape_points(kind: String, r: float) -> PackedVector2Array:
	match kind:
		"square":
			var s := r * 0.92
			return PackedVector2Array([
				Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)
			])
		"diamond":
			return PackedVector2Array([
				Vector2(0, -r * 1.15), Vector2(r * 0.85, 0), Vector2(0, r * 1.15), Vector2(-r * 0.85, 0)
			])
		"triangle":
			var tri := PackedVector2Array()
			for i in 3:
				var a: float = -PI * 0.5 + float(i) * TAU / 3.0
				tri.append(Vector2(cos(a), sin(a)) * r * 1.15)
			return tri
		_:
			var circle := PackedVector2Array()
			for i in 18:
				var a: float = float(i) * TAU / 18.0
				circle.append(Vector2(cos(a), sin(a)) * r)
			return circle

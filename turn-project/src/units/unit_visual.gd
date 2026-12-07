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
	# 精灵单位（章鱼喵 / 深渊督军）：几何体与光环都交给自己的立绘。
	# 这里若再叠"精英/Boss 光环"，那几圈线会横切在立绘上（放大后尤其明显），
	# 反而把美术糊掉，因此只保留转向调试可视化。
	if u.hide_base_visual:
		if u.debug_steering:
			_draw_steering_debug(u)
		return
	var col: Color = u.body_color
	# 像素立绘单位（v6.0）：几何体全部短路，只保留玩家阵营环 / 精英光环 / 调试可视化。
	# 立绘本身画在 PixelVisual 里（同级节点，在 Visual 之后 add，天然盖在光环上方）。
	if u.has_pixel_sprite():
		if u.faction == "players":
			# 立绘比碰撞圈大，阵营环必须跟着放大，否则被立绘盖住
			draw_arc(Vector2.ZERO, r * u.pixel_art_scale + 6.0, 0.0, TAU, 32,
				Color(0.6, 0.95, 1.0, 0.55), 2.0, true)
		if u.is_elite or u.is_boss:
			_draw_special_aura(u, r)
		if u.debug_steering:
			_draw_steering_debug(u)
		return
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

	# 精英/Boss：外圈发光轮廓（Boss 更粗 + 狂暴红晕）
	if u.is_elite or u.is_boss:
		_draw_special_aura(u, r)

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

func _draw_special_aura(u: UnitBase, r: float) -> void:
	if not (u.is_elite or u.is_boss):
		return
	var t := Time.get_ticks_msec() * 0.001
	# 光环颜色由 main.gd 按波次写入（随波次由橙转红），未写入时按阶级取默认色
	var base: Color = u.aura_color
	if base.a <= 0.01:
		base = Color(1.0, 0.62, 0.22, 0.5) if u.is_elite else Color(1.0, 0.35, 0.25, 0.6)
	var rings: int = 3 if u.is_boss else 2
	for i in rings:
		var k := float(i) / float(rings)
		var radius: float = r * (1.30 + k * 0.5) + sin(t * 2.6 + k * 2.0) * 2.5
		var a: float = base.a * (0.80 - k * 0.22)
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 44,
			Color(base.r, base.g, base.b, a), maxf(1.0, 3.0 - k * 1.2), true)
	if u.enraged:
		draw_circle(Vector2.ZERO, r * 1.15, Color(1.0, 0.10, 0.08, 0.16))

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

extends SceneTree
## ============================================================
## 白底抠图工具（v6.9「品红魔焰刃」这类大图的预处理）
## ------------------------------------------------------------
## 为什么不用 PS 手抠：出手甩刀要求“刀柄/刀尖”位置精确，抠图后还要裁到
## 内容边界、去掉白边残留（白边一放大就是一圈灰毛）。这些都能脚本一次做完。
##
## 用法（工程根目录）：
##   godot --headless --path . --script res://tools/white_bg_to_alpha.gd -- ^
##       --in=D:\art\weapon_knife_src.png ^
##       --out=res://assets/weapons/weapon_knife.png ^
##       --crop=60,20,1150,1200 ^
##       --max=512 --pad=2 --thresh=235
##
## 参数：
##   --in       源图（必填）。支持绝对路径 / res:// / 相对工程根的路径
##   --out      产物 PNG，默认 res://assets/weapons/weapon_knife.png
##   --crop     x,y,w,h 先裁掉画布外的空白/水印（可选）
##   --max      长边上限，超过就等比缩小（0 = 不缩，默认 0）
##   --thresh   判定“白”的门槛，0~255，默认 235；底不纯白就往下调（220/200）
##   --tol      低饱和容忍度，默认 26（保证品红刀身不会被当背景吃掉）
##   --pad      内容边界外留多少透明边，默认 2（给描边/辉光留气口）
##   --despill  1 = 去白边（默认 1），0 = 原样保留
##
## 做法：从四条边做**洪水填充**而不是全局“把白色变透明”——
## 刀身内部的高光/白点被不透明像素围着，填不进去，不会被抠成窟窿。
## ============================================================

const USAGE := """白底 → 透明 PNG
godot --headless --path . --script res://tools/white_bg_to_alpha.gd -- \
    --in=<源图> [--out=<产物>] [--crop=x,y,w,h] [--max=512] \
    [--thresh=235] [--tol=26] [--pad=2] [--despill=1]"""

var _data: PackedByteArray
var _w: int = 0
var _h: int = 0
var _thresh: int = 235
var _tol: int = 26

func _initialize() -> void:
	var a := _parse_args()
	if a.has("help") or not a.has("in"):
		print(USAGE)
		quit(0 if a.has("help") else 1)
		return
	var src := String(a["in"])
	var dst := String(a.get("out", "res://assets/weapons/weapon_knife.png"))
	_thresh = int(a.get("thresh", 235))
	_tol = int(a.get("tol", 26))
	var t0 := Time.get_ticks_msec()

	var img := _load_image(src)
	if img == null:
		printerr("读不到图片：", src)
		quit(1)
		return
	print("输入：%s（%d×%d）" % [src, img.get_width(), img.get_height()])

	var crop := _parse_rect(String(a.get("crop", "")))
	if crop.size.x > 0 and crop.size.y > 0:
		img = _apply_crop(img, crop)
		print("裁切：%s → %d×%d" % [str(crop), img.get_width(), img.get_height()])

	var max_size := int(a.get("max", 0))
	if max_size > 0 and maxi(img.get_width(), img.get_height()) > max_size:
		var k := float(max_size) / float(maxi(img.get_width(), img.get_height()))
		var nw := maxi(1, int(round(float(img.get_width()) * k)))
		var nh := maxi(1, int(round(float(img.get_height()) * k)))
		img.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
		print("缩放：→ %d×%d（长边 %d，NEAREST 放大也够清晰）" % [nw, nh, max_size])

	img.convert(Image.FORMAT_RGBA8)
	_w = img.get_width()
	_h = img.get_height()
	_data = img.get_data()

	var removed := _flood_bg()
	var ratio := 100.0 * float(removed) / float(maxi(1, _w * _h))
	print("抠白底：%d 像素 → alpha 0（占画面 %.1f%%）" % [removed, ratio])

	if int(a.get("despill", 1)) != 0:
		print("去白边：修了 %d 个半透明白边像素" % _despill())

	var box := _content_box(8)
	if box.size.x <= 0 or box.size.y <= 0:
		printerr("整张图都被当成背景了：把 --thresh 调低（当前 %d）后重试" % _thresh)
		quit(1)
		return
	var pad := maxi(0, int(a.get("pad", 2)))
	var trimmed := _expand(box, pad, _w, _h)
	img = Image.create_from_data(_w, _h, false, Image.FORMAT_RGBA8, _data)
	img = img.get_region(trimmed)
	print("裁到内容边界：%s → 输出 %d×%d" % [str(trimmed), img.get_width(), img.get_height()])

	var out_path := _abs_path(dst)
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var err := img.save_png(out_path)
	if err != OK:
		printerr("写不出去：%s（错误码 %d）" % [out_path, err])
		quit(1)
		return

	print("已输出：%s（%d×%d，用时 %.2fs）" % [out_path, img.get_width(), img.get_height(),
		float(Time.get_ticks_msec() - t0) / 1000.0])
	_print_uv_hint(img)
	img = null
	_data = PackedByteArray()
	quit(0)

# ============================================================
# 洪水填充：只从四边往里吃背景，刀身内部高光不受影响
# ============================================================
func _flood_bg() -> int:
	var total := _w * _h
	var seen := PackedByteArray()
	seen.resize(total)
	seen.fill(0)
	var stack := PackedInt32Array()
	for x in _w:
		stack.append(x)
		stack.append((_h - 1) * _w + x)
	for y in _h:
		stack.append(y * _w)
		stack.append(y * _w + _w - 1)
	var removed := 0
	while stack.size() > 0:
		var i := stack[stack.size() - 1]
		stack.remove_at(stack.size() - 1)
		if i < 0 or i >= total or seen[i] != 0:
			continue
		seen[i] = 1
		if not _is_bg(i):
			continue
		_data[i * 4 + 3] = 0
		removed += 1
		var x := i % _w
		var y := i / _w
		if x > 0:
			stack.append(i - 1)
		if x < _w - 1:
			stack.append(i + 1)
		if y > 0:
			stack.append(i - _w)
		if y < _h - 1:
			stack.append(i + _w)
	return removed

## 白 = 三通道都够亮 且 几乎无彩度（品红刀身彩度极高，永远进不来）
func _is_bg(i: int) -> bool:
	var p := i * 4
	var r := int(_data[p])
	var g := int(_data[p + 1])
	var b := int(_data[p + 2])
	if r < _thresh or g < _thresh or b < _thresh:
		return false
	var mx := maxi(r, maxi(g, b))
	var mn := mini(r, mini(g, b))
	return mx - mn <= _tol

# ============================================================
# 去白边：框选边缘那圈“白 + 刀身”的混色像素，
# 按 P = C*a + 白*(1-a) 反解出真实的 a 和 C，放大后不再有灰毛边
# ============================================================
func _despill() -> int:
	var total := _w * _h
	var hole := PackedByteArray()
	hole.resize(total)
	hole.fill(0)
	for i in total:
		if int(_data[i * 4 + 3]) == 0:
			hole[i] = 1
	var fixed := 0
	for y in _h:
		for x in _w:
			var i := y * _w + x
			var p := i * 4
			if int(_data[p + 3]) == 0:
				continue
			if not _near_hole(hole, x, y):
				continue
			var r := int(_data[p])
			var g := int(_data[p + 1])
			var b := int(_data[p + 2])
			var mn := mini(r, mini(g, b))
			if mn < 140:  # 已经很实的前景（深色/高饱和）不动
				continue
			var a := clampf(1.0 - float(mn) / 255.0, 0.0, 1.0)
			if a < 0.06:
				_data[p + 3] = 0
				fixed += 1
				continue
			for c in 3:
				var v := (float(_data[p + c]) - 255.0 * (1.0 - a)) / a
				_data[p + c] = int(clampf(v, 0.0, 255.0))
			_data[p + 3] = int(clampf(a * 255.0, 0.0, 255.0))
			fixed += 1
	return fixed

func _near_hole(hole: PackedByteArray, x: int, y: int) -> bool:
	for dy in range(-1, 2):
		var ny := y + dy
		if ny < 0 or ny >= _h:
			continue
		for dx in range(-1, 2):
			var nx := x + dx
			if nx < 0 or nx >= _w:
				continue
			if hole[ny * _w + nx] != 0:
				return true
	return false

# ============================================================
# 内容边界 / 工具函数
# ============================================================
func _content_box(alpha_min: int) -> Rect2i:
	var x0 := _w
	var y0 := _h
	var x1 := -1
	var y1 := -1
	for y in _h:
		for x in _w:
			if int(_data[(y * _w + x) * 4 + 3]) <= alpha_min:
				continue
			x0 = mini(x0, x)
			y0 = mini(y0, y)
			x1 = maxi(x1, x)
			y1 = maxi(y1, y)
	if x1 < x0 or y1 < y0:
		return Rect2i(0, 0, 0, 0)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

func _expand(box: Rect2i, pad: int, w: int, h: int) -> Rect2i:
	var x0 := maxi(0, box.position.x - pad)
	var y0 := maxi(0, box.position.y - pad)
	var x1 := mini(w - 1, box.position.x + box.size.x - 1 + pad)
	var y1 := mini(h - 1, box.position.y + box.size.y - 1 + pad)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)

## 把刀柄 / 刀尖的 UV 猜出来写进日志：WeaponSprite.CFG 里填这两个数，
## 甩刀才是“握刀挥”而不是“以图心转圈”。沿主对角线（左下→右上）取两端。
func _print_uv_hint(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var d := img.get_data()
	var hilt := Vector2i(-1, -1)
	var tip := Vector2i(-1, -1)
	var min_d := 1 << 30
	var max_d := -(1 << 30)
	for y in h:
		for x in w:
			if int(d[(y * w + x) * 4 + 3]) <= 8:
				continue
			# 主对角线度量：x - y 最小 = 左下（刀柄），最大 = 右上（刀尖）
			var k := x - y
			if k < min_d:
				min_d = k
				hilt = Vector2i(x, y)
			if k > max_d:
				max_d = k
				tip = Vector2i(x, y)
	if hilt.x < 0 or tip.x < 0:
		return
	print("支点参考（填进 WeaponSprite.CFG）：hilt_uv=%s  tip_uv=%s" % [
		_uv_str(hilt, w, h), _uv_str(tip, w, h)])

func _uv_str(p: Vector2i, w: int, h: int) -> String:
	return "(%.3f, %.3f)" % [(float(p.x) + 0.5) / float(maxi(1, w)),
		(float(p.y) + 0.5) / float(maxi(1, h))]

# ============================================================
# 参数 / 路径
# ============================================================
func _parse_args() -> Dictionary:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		var all := OS.get_cmdline_args()
		for i in all.size():
			if all[i] == "--":
				args = all.slice(i + 1)
				break
	var out: Dictionary = {}
	for raw in args:
		var a := String(raw)
		if a == "--help" or a == "-h":
			out["help"] = true
			continue
		if a.begins_with("--"):
			a = a.substr(2)
		var eq := a.find("=")
		if eq < 0:
			out[a] = "1"
		else:
			out[a.substr(0, eq)] = a.substr(eq + 1)
	return out

func _load_image(path: String) -> Image:
	var abs := _abs_path(path)
	if FileAccess.file_exists(abs):
		var img := Image.new()
		if img.load(abs) == OK:
			return img
	if path.begins_with("res://") and ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			return tex.get_image()
	return null

## res:// / user:// / 绝对路径 / 相对工程根 —— 统一成磁盘绝对路径
func _abs_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	var p := path.replace("\\", "/")
	if p.find(":") == 1:
		return p
	return ProjectSettings.globalize_path("res://").path_join(p).simplify_path()

func _apply_crop(img: Image, rect: Rect2i) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var x0 := clampi(rect.position.x, 0, maxi(0, w - 1))
	var y0 := clampi(rect.position.y, 0, maxi(0, h - 1))
	var x1 := clampi(rect.position.x + rect.size.x, x0 + 1, w)
	var y1 := clampi(rect.position.y + rect.size.y, y0 + 1, h)
	if x0 != rect.position.x or y0 != rect.position.y or x1 != rect.position.x + rect.size.x \
			or y1 != rect.position.y + rect.size.y:
		push_warning("crop 超出画布，已夹到 %d,%d,%d,%d" % [x0, y0, x1 - x0, y1 - y0])
	return img.get_region(Rect2i(x0, y0, x1 - x0, y1 - y0))

func _parse_rect(s: String) -> Rect2i:
	var parts := s.split(",", false)
	if parts.size() < 4:
		return Rect2i(0, 0, 0, 0)
	return Rect2i(int(parts[0].strip_edges()), int(parts[1].strip_edges()),
		int(parts[2].strip_edges()), int(parts[3].strip_edges()))

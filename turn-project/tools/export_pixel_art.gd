extends SceneTree
## ============================================================
## 把 PixelArt 的程序化像素立绘导出成 PNG（v6.0）
## ------------------------------------------------------------
## 用途：
##   1. 不用开游戏就能看图 / 挑图（4× 最近邻放大，直接用图片浏览器看）
##   2. 给美术当参照：按同名文件重画后丢进 res://assets/pixel_mod/ 即可替换
##   3. 代码评审时贴 build/pixel_art_preview/_sheet.png 一张拼图就够
##
## 运行：
##   godot --headless --path . --script res://tools/export_pixel_art.gd
##   或 powershell -ExecutionPolicy Bypass -File tools\run_tests.ps1 -Mode preview
##
## 产物（不入库，build/ 已在 .gitignore 里）：
##   build/pixel_art_preview/<id>_idle.png
##   build/pixel_art_preview/<id>_attack.png
##   build/pixel_art_preview/_sheet.png     ← 全部立绘两行拼图（上排待机 / 下排攻击）
## ============================================================

const OUT_DIR := "res://build/pixel_art_preview"
## 导出放大倍数：1px → ZOOM×ZOOM，肉眼才看得清 1px 描边
const ZOOM := 4
## 拼图单元格边长（按最大画布 48 算，留点空隙）
const CELL := 48 * ZOOM

func _initialize() -> void:
	var ids := PixelArt.ids()
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var sheet := Image.create_empty(CELL * ids.size(), CELL * 2, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.09, 0.10, 0.14))
	var saved := 0
	for i in ids.size():
		var id := String(ids[i])
		for row in 2:
			var variant := "idle" if row == 0 else "attack"
			var tex := PixelArt.texture(id, variant)
			if tex == null:
				print("跳过（无贴图）：%s / %s" % [id, variant])
				continue
			var img := tex.get_image()
			if img == null:
				continue
			img.resize(img.get_width() * ZOOM, img.get_height() * ZOOM, Image.INTERPOLATE_NEAREST)
			img.save_png("%s/%s_%s.png" % [dir, id, variant])
			saved += 1
			var ox := i * CELL + (CELL - img.get_width()) / 2
			var oy := row * CELL + (CELL - img.get_height()) / 2
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(ox, oy))
	sheet.save_png("%s/_sheet.png" % dir)
	print("像素立绘导出完成：%d 张（%d 个立绘 × 2 帧）→ %s" % [saved, ids.size(), dir])
	print("替换素材：把这些 png 按同名丢进 res://assets/pixel_mod/{enemies,bosses,player}/ 即可")
	quit(0)

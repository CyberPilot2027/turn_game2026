extends SceneTree
## ============================================================
## 把 PixelArt 的程序化像素立绘导出成 PNG（v6.0；v7.6 补武器 / 地砖）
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
##   build/pixel_art_preview/weapon_{knife,bow,laser}.png + _sheet_weapons.png  ← v7.6
##   build/pixel_art_preview/world_background.png                              ← v7.6
##   assets/pixel_mod/world/background.png  ← v7.6，**仅当缺失**时落盘（不盖美术的图）
## ============================================================

const OUT_DIR := "res://build/pixel_art_preview"
## 导出放大倍数：1px → ZOOM×ZOOM，肉眼才看得清 1px 描边
const ZOOM := 4
## 拼图单元格边长（按最大画布 48 算，留点空隙）
const CELL := 48 * ZOOM
## 武器导出文件名（按 WeaponSprite.CFG 的路径末段命名）：
## 这样导出物可以直接丢进 res://assets/pixel_mod/weapons/ 被游戏认出来，
## 不需要玩家自己想“art id ↔ 文件名”的对应关系
const WEAPON_FILES := {
	"magenta_flame_knife": "weapon_knife.png",
	"yew_longbow": "weapon_bow.png",
	"arc_laser": "weapon_laser.png",
}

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
	_export_weapons(dir)
	_export_world(dir)
	quit(0)

## v7.6：武器三件套（刀 / 弓 / 激光）导出成 4× 预览 —— 挑图、当美术参照
## 注意：武器是**运行时程序化**的，和刀一样不落盘；要换素材请把 PNG 丢进
## res://assets/pixel_mod/weapons/ 并在 WeaponSprite.CFG 里配 pivot_uv / muzzle_uv
func _export_weapons(dir: String) -> void:
	var ids := WeaponArt.ids()
	var cell := 40 * ZOOM
	var sheet := Image.create_empty(cell * ids.size(), cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.09, 0.10, 0.14))
	for i in ids.size():
		var id := String(ids[i])
		var tex := WeaponArt.texture(id)
		if tex == null:
			continue
		var img := tex.get_image()
		img.resize(img.get_width() * ZOOM, img.get_height() * ZOOM, Image.INTERPOLATE_NEAREST)
		# 文件名按 WeaponSprite.CFG 的路径末段（weapon_knife / weapon_bow / weapon_laser），
		# 导出物能直接丢进 res://assets/pixel_mod/weapons/
		var file := String(WEAPON_FILES.get(id, "weapon_%s.png" % id))
		img.save_png("%s/%s" % [dir, file])
		var ox := i * cell + (cell - img.get_width()) / 2
		var oy := (cell - img.get_height()) / 2
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(ox, oy))
	sheet.save_png("%s/_sheet_weapons.png" % dir)
	print("武器贴图导出：%d 把（刀 / 弓 / 激光）→ %s/weapon_{knife,bow,laser}.png" % [ids.size(), dir])
	print("换武器素材：把 weapon_{knife,bow,laser}.png 丢进 res://assets/pixel_mod/weapons/，")
	print("  并在 WeaponSprite.CFG 对应条目配 pivot_uv / muzzle_uv（握把 / 枪口，0~1）")

## v7.6：竞技场地砖 1× 落到 assets/pixel_mod/world/background.png
## （**仅当缺失**，免得覆盖美术换过的图），另外永远导一份 4× 预览到 build/
func _export_world(dir: String) -> void:
	var tex := ArenaArt.tile()
	if tex == null:
		return
	var src := tex.get_image()
	if src == null:
		return
	var install_path := ProjectSettings.globalize_path("res://assets/pixel_mod/world/background.png")
	if FileAccess.file_exists(install_path):
		print("地砖已存在，跳过写入：%s（要重新生成请先删掉它）" % install_path)
	else:
		DirAccess.make_dir_recursive_absolute(install_path.get_base_dir())
		src.save_png(install_path)
		print("地砖已落盘：%s（%d×%d 无缝四方连续）" % [install_path, src.get_width(), src.get_height()])
	var preview := src.duplicate() as Image
	if preview != null:
		preview.resize(preview.get_width() * ZOOM, preview.get_height() * ZOOM, Image.INTERPOLATE_NEAREST)
		preview.save_png("%s/world_background.png" % dir)
		print("地砖预览：%s/world_background.png（%d× 放大）" % [dir, ZOOM])

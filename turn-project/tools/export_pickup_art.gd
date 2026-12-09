extends SceneTree
## ============================================================
## 把限时道具图标导出成 PNG（v7.7）
## ------------------------------------------------------------
## 产物：res://assets/pixel_mod/items/{boots,bolt,swords,heart,big_heart}.png
## 游戏里 GameData.load_sprite("items/<id>.png") 会优先用这些真素材；
## 删掉 PNG 也不会坏，TimedPickup 会回落到 PickupArt 程序化图标。
##
## 运行：
##   godot --headless --path . --script res://tools/export_pickup_art.gd
## ============================================================

const OUT_DIR := "res://assets/pixel_mod/items"

func _initialize() -> void:
	var dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	var saved := 0
	for id_v in PickupArt.ids():
		var id := String(id_v)
		var img := PickupArt.image(id)
		if img == null:
			print("跳过（无图像）：%s" % id)
			continue
		var path := "%s/%s.png" % [dir, id]
		var err := img.save_png(path)
		if err != OK:
			push_error("保存失败（%d）：%s" % [err, path])
			continue
		saved += 1
		print("导出 %s → %s" % [id, path])
	print("限时道具图标导出完成：%d 张 → %s" % [saved, dir])
	quit(0 if saved == PickupArt.ids().size() else 1)

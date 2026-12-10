extends Control
## 主菜单：开始游戏 / 永久强化（局外增量） / 退出

@onready var start_btn: Button = $Center/VBox/StartButton
@onready var meta_btn: Button = $Center/VBox/MetaButton
@onready var quit_btn: Button = $Center/VBox/QuitButton
@onready var best_label: Label = $Center/VBox/BestLabel
@onready var meta_panel: PanelContainer = $MetaPanel
@onready var souls_label: Label = $MetaPanel/VBox/SoulsLabel
@onready var rows: VBoxContainer = $MetaPanel/VBox/Rows
@onready var close_btn: Button = $MetaPanel/VBox/CloseButton

const META_DEFS := [
	{ "kind": "ad", "title": "局外攻击 AD", "desc": "所有武器 +1.5 AD / 级（100 级后软衰减，1000 级封顶）" },
	{ "kind": "attack", "title": "永久攻击", "desc": "攻击力 +2 / 级" },
	{ "kind": "hp", "title": "永久生命", "desc": "生命上限 +12 / 级" },
	{ "kind": "speed", "title": "永久移速", "desc": "移动速度 +6 / 级" },
]

## AD 里程碑（只做视觉反馈，不加数值）
const AD_MILESTONES := [100, 300, 600, 1000]

var _row_widgets: Dictionary = {}
var _toast: Label = null

func _ready() -> void:
	start_btn.pressed.connect(_on_start)
	meta_btn.pressed.connect(_toggle_meta)
	quit_btn.pressed.connect(_on_quit)
	close_btn.pressed.connect(_toggle_meta)
	meta_panel.visible = false
	SfxManager.set_bgm_ducked(false)
	_build_meta_rows()
	GameManager.souls_changed.connect(func(_v): _refresh())
	_refresh()
	start_btn.grab_focus()

func _build_meta_rows() -> void:
	for def in META_DEFS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_font_size_override("font_size", 14)
		row.add_child(info)

		var buy := Button.new()
		buy.custom_minimum_size = Vector2(104, 36)
		buy.add_theme_font_size_override("font_size", 13)
		buy.pressed.connect(_on_buy.bind(String(def["kind"])))
		row.add_child(buy)

		rows.add_child(row)
		_row_widgets[String(def["kind"])] = { "info": info, "buy": buy }

func _refresh() -> void:
	souls_label.text = "灵魂 %d" % GameManager.souls
	best_label.text = "历史最佳波次：%d　　总局数：%d" % [GameManager.best_wave, GameManager.total_runs]
	for def in META_DEFS:
		var kind := String(def["kind"])
		var w: Dictionary = _row_widgets[kind]
		var lvl := GameManager.meta_level(kind)
		var info: Label = w["info"]
		var buy: Button = w["buy"]
		if kind == "ad":
			info.text = "%s Lv.%d/%d　+%.1f AD　%s" % [
				String(def["title"]), lvl, MetaAD.max_level(), MetaAD.total_ad(), _ad_badge(lvl)]
			info.tooltip_text = String(def["desc"])
		else:
			info.text = "%s（Lv.%d）　%s" % [String(def["title"]), lvl, String(def["desc"])]
		if GameManager.meta_maxed(kind):
			buy.text = "已满级"
			buy.disabled = true
		else:
			var cost := GameManager.meta_cost(kind)
			buy.text = "%d 灵魂" % cost
			buy.disabled = GameManager.souls < cost

## AD 里程碑徽章：★ 已达成 / ☆ 未达成（100 / 300 / 600 / 1000）
func _ad_badge(level: int) -> String:
	var marks: Array[String] = []
	for m in AD_MILESTONES:
		marks.append("★" if level >= int(m) else "☆")
	return "".join(marks)

func _milestone_hit(before: int, after: int) -> bool:
	for m in AD_MILESTONES:
		if before < int(m) and after >= int(m):
			return true
	return false

func _on_buy(kind: String) -> void:
	var before := GameManager.meta_level(kind)
	if GameManager.buy_meta(kind):
		SfxManager.play("buy", 0.05, -6.0)
		var after := GameManager.meta_level(kind)
		if kind == "ad" and _milestone_hit(before, after):
			_flash_row(kind)
			SfxManager.play("wave", 0.05, -4.0)
			_show_toast("AD 里程碑 Lv.%d：所有武器 +%.1f 伤害" % [after, MetaAD.total_ad()])
	else:
		SfxManager.play("ui", 0.2, -14.0)
	_refresh()

## 里程碑达成：把该行闪一下金色，再淡回白色
func _flash_row(kind: String) -> void:
	var w: Dictionary = _row_widgets.get(kind, {})
	var info: Label = w.get("info", null)
	if info == null:
		return
	info.modulate = Color(1.0, 0.86, 0.4)
	var tw := create_tween()
	tw.tween_property(info, "modulate", Color.WHITE, 0.9)

func _show_toast(text: String) -> void:
	if _toast == null or not is_instance_valid(_toast):
		_toast = Label.new()
		_toast.anchor_left = 0.5
		_toast.anchor_right = 0.5
		_toast.anchor_top = 1.0
		_toast.anchor_bottom = 1.0
		_toast.offset_left = -300.0
		_toast.offset_right = 300.0
		_toast.offset_top = -104.0
		_toast.offset_bottom = -64.0
		_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_toast.add_theme_font_size_override("font_size", 18)
		_toast.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
		_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_toast)
	_toast.text = text
	_toast.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(_toast, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.3)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.45)

func _toggle_meta() -> void:
	meta_panel.visible = not meta_panel.visible
	_refresh()

func _on_start() -> void:
	SfxManager.play("wave", 0.05, -8.0)
	GameManager.start_run()
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_quit() -> void:
	get_tree().quit()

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
	{ "kind": "attack", "title": "永久攻击", "desc": "攻击力 +2 / 级" },
	{ "kind": "hp", "title": "永久生命", "desc": "生命上限 +12 / 级" },
	{ "kind": "speed", "title": "永久移速", "desc": "移动速度 +6 / 级" },
]

var _row_widgets: Dictionary = {}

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
		info.text = "%s（Lv.%d）　%s" % [String(def["title"]), lvl, String(def["desc"])]
		if GameManager.meta_maxed(kind):
			buy.text = "已满级"
			buy.disabled = true
		else:
			var cost := GameManager.meta_cost(kind)
			buy.text = "%d 灵魂" % cost
			buy.disabled = GameManager.souls < cost

func _on_buy(kind: String) -> void:
	if GameManager.buy_meta(kind):
		SfxManager.play("buy", 0.05, -6.0)
	else:
		SfxManager.play("ui", 0.2, -14.0)
	_refresh()

func _toggle_meta() -> void:
	meta_panel.visible = not meta_panel.visible
	_refresh()

func _on_start() -> void:
	SfxManager.play("wave", 0.05, -8.0)
	GameManager.start_run()
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_quit() -> void:
	get_tree().quit()

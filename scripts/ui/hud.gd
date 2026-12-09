class_name GameHUD
extends Control

var money_label: Label
var time_label: Label
var status_badge: Label
var rating_label: Label
var comfort_label: Label
var queue_label: Label
var crosshair: ColorRect
var prompt_panel: PanelContainer
var prompt_label: Label
var secondary_label: Label
var carry_banner: PanelContainer
var carry_label: Label
var toast_vbox: VBoxContainer
var player_ref: PlayerController = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.rating_changed.connect(_on_rating_changed)
	EventBus.shop_open_changed.connect(_on_shop_open_changed)
	EventBus.comfort_changed.connect(_on_comfort_changed)
	EventBus.queue_changed.connect(_on_queue_changed)
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.time_updated.connect(_on_time_updated)
	EventBus.toast_requested.connect(_add_toast)
	_refresh_all()


func _process(_delta: float) -> void:
	if GameState.is_ui_open:
		crosshair.visible = false
		prompt_panel.visible = false
		carry_banner.visible = false
		return

	crosshair.visible = true
	if player_ref == null:
		player_ref = get_tree().get_first_node_in_group("player") as PlayerController
	if player_ref == null:
		return

	var is_carrying: bool = player_ref.placement.is_placing
	carry_banner.visible = is_carrying
	if is_carrying:
		carry_label.text = "SEDANG MEMBAWA: " + player_ref.placement.get_carrying_item_name()

	var has_prompt: bool = not player_ref.current_prompt.is_empty()
	prompt_panel.visible = has_prompt
	if has_prompt:
		prompt_label.text = player_ref.current_prompt
		secondary_label.visible = not player_ref.secondary_prompt.is_empty()
		secondary_label.text = player_ref.secondary_prompt
		crosshair.color = Color(0.25, 0.96, 0.45, 0.95)
	else:
		crosshair.color = Color(1.0, 1.0, 1.0, 0.75)


func _build_ui() -> void:
	# Top HUD bar
	var top_bar := PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 14
	top_bar.offset_right = -14
	top_bar.offset_top = 12
	top_bar.offset_bottom = 66
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color(0.08, 0.11, 0.16, 0.84)
	bar_style.corner_radius_top_left = 10
	bar_style.corner_radius_top_right = 10
	bar_style.corner_radius_bottom_left = 10
	bar_style.corner_radius_bottom_right = 10
	bar_style.content_margin_left = 16
	bar_style.content_margin_right = 16
	bar_style.content_margin_top = 8
	bar_style.content_margin_bottom = 8
	top_bar.add_theme_stylebox_override("panel", bar_style)
	add_child(top_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 24)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(hbox)

	time_label = _make_label("HARI 1 | 08:00", 18, Color(0.92, 0.96, 1.0))
	hbox.add_child(time_label)

	status_badge = _make_label("[ TUTUP ]", 16, Color(1.0, 0.35, 0.30))
	hbox.add_child(status_badge)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(spacer)

	money_label = _make_label("Rp 2.500.000", 22, Color(1.0, 0.86, 0.25))
	hbox.add_child(money_label)

	rating_label = _make_label("Rating 3.2/5", 16, Color(0.98, 0.78, 0.35))
	hbox.add_child(rating_label)

	comfort_label = _make_label("Nyaman 42%", 16, Color(0.55, 0.88, 0.98))
	hbox.add_child(comfort_label)

	queue_label = _make_label("Antre: 0", 16, Color(0.88, 0.92, 0.96))
	hbox.add_child(queue_label)

	# Quick Guide Box (Top-Left below bar)
	var guide_panel := PanelContainer.new()
	guide_panel.position = Vector2(14, 78)
	guide_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var g_style := bar_style.duplicate() as StyleBoxFlat
	g_style.bg_color = Color(0.08, 0.11, 0.16, 0.62)
	guide_panel.add_theme_stylebox_override("panel", g_style)
	add_child(guide_panel)

	var guide_lbl := _make_label(
		"PANDUAN CEPAT:\n1. Balik papan BUKA di pintu depan [E]\n2. Layani pelanggan di BillingIndo Pro (Meja Operator)\n3. Beli Part PC (Monitor/CPU/KB+Mouse/Kursi) di TokoNet.id\n4. Angkat kardus part di teras & pasang ke meja PC [E]\n5. Malam hari: tidur di kasur ruang belakang",
		13,
		Color(0.86, 0.92, 0.96, 0.92)
	)
	guide_panel.add_child(guide_lbl)

	# Crosshair
	crosshair = ColorRect.new()
	crosshair.size = Vector2(6, 6)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -3
	crosshair.offset_right = 3
	crosshair.offset_top = -3
	crosshair.offset_bottom = 3
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crosshair)

	# Bottom Interaction Prompt
	prompt_panel = PanelContainer.new()
	prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_panel.offset_left = -300
	prompt_panel.offset_right = 300
	prompt_panel.offset_top = -126
	prompt_panel.offset_bottom = -58
	prompt_panel.visible = false
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.add_theme_stylebox_override("panel", bar_style)
	add_child(prompt_panel)

	var pvbox := VBoxContainer.new()
	pvbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pvbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.add_child(pvbox)

	prompt_label = _make_label("", 17, Color(1.0, 1.0, 1.0))
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pvbox.add_child(prompt_label)

	secondary_label = _make_label("", 14, Color(0.75, 0.90, 1.0))
	secondary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pvbox.add_child(secondary_label)

	# Carried Item Banner (so player always clearly sees what box/part is in hand!)
	carry_banner = PanelContainer.new()
	carry_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	carry_banner.offset_left = -240
	carry_banner.offset_right = 240
	carry_banner.offset_top = 78
	carry_banner.offset_bottom = 116
	carry_banner.visible = false
	carry_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c_style := StyleBoxFlat.new()
	c_style.bg_color = Color(0.10, 0.36, 0.24, 0.92)
	c_style.border_color = Color(0.32, 0.96, 0.58)
	c_style.border_width_left = 2
	c_style.border_width_right = 2
	c_style.border_width_top = 2
	c_style.border_width_bottom = 2
	c_style.corner_radius_top_left = 8
	c_style.corner_radius_top_right = 8
	c_style.corner_radius_bottom_left = 8
	c_style.corner_radius_bottom_right = 8
	c_style.content_margin_left = 14
	c_style.content_margin_right = 14
	c_style.content_margin_top = 6
	c_style.content_margin_bottom = 6
	carry_banner.add_theme_stylebox_override("panel", c_style)
	add_child(carry_banner)

	carry_label = _make_label("", 16, Color(0.95, 1.0, 0.92))
	carry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	carry_banner.add_child(carry_label)

	# Bottom-Left Controls legend
	var ctrl_lbl := _make_label("WASD Jalan | Shift Lari | E Interaksi | G Pindah Furnitur | R Putar | ESC Kursor", 13, Color(0.92, 0.95, 0.98, 0.85))
	ctrl_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ctrl_lbl.offset_left = 16
	ctrl_lbl.offset_top = -34
	ctrl_lbl.offset_right = 680
	ctrl_lbl.offset_bottom = -10
	add_child(ctrl_lbl)

	# Top-Right Toast container
	toast_vbox = VBoxContainer.new()
	toast_vbox.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	toast_vbox.offset_left = -400
	toast_vbox.offset_right = -16
	toast_vbox.offset_top = 78
	toast_vbox.offset_bottom = 420
	toast_vbox.add_theme_constant_override("separation", 8)
	toast_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_vbox)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _refresh_all() -> void:
	_on_money_changed(GameState.money, 0)
	_on_rating_changed(GameState.rating)
	_on_shop_open_changed(GameState.is_shop_open)
	_on_comfort_changed(GameState.get_room_comfort())
	_on_queue_changed()
	_on_time_updated(TimeManager.get_hour(), TimeManager.get_minute(), TimeManager.get_day_progress())


func _on_money_changed(new_amount: int, _delta: int) -> void:
	money_label.text = ItemCatalog.format_rupiah(new_amount)


func _on_rating_changed(new_rating: float) -> void:
	rating_label.text = "Rating %.1f/5.0" % new_rating


func _on_shop_open_changed(is_open: bool) -> void:
	status_badge.text = "[ WARNET BUKA ]" if is_open else "[ TUTUP ]"
	status_badge.add_theme_color_override("font_color", Color(0.28, 0.95, 0.45) if is_open else Color(1.0, 0.36, 0.30))


func _on_comfort_changed(comfort: float) -> void:
	comfort_label.text = "Nyaman %d%%" % int(round(comfort))


func _on_queue_changed() -> void:
	var cnt: int = GameState.waiting_customers.size()
	queue_label.text = "Antre Kasir: %d" % cnt
	queue_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.25) if cnt > 0 else Color(0.82, 0.88, 0.92))


func _on_day_changed(_day: int) -> void:
	_on_time_updated(TimeManager.get_hour(), TimeManager.get_minute(), TimeManager.get_day_progress())


func _on_time_updated(_h: int, _m: int, _norm: float) -> void:
	time_label.text = "HARI %d  |  %s" % [GameState.day, TimeManager.get_time_string()]


func _add_toast(message: String, kind: String) -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	match kind:
		"success":
			style.bg_color = Color(0.08, 0.34, 0.18, 0.92)
		"warning":
			style.bg_color = Color(0.48, 0.30, 0.06, 0.92)
		"error":
			style.bg_color = Color(0.52, 0.10, 0.10, 0.92)
		_:
			style.bg_color = Color(0.10, 0.18, 0.28, 0.90)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)

	var lbl := _make_label(message, 14, Color(0.98, 0.98, 0.98))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(lbl)
	toast_vbox.add_child(panel)

	var tween := create_tween()
	tween.tween_interval(4.2)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)

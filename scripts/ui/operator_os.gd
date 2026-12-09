class_name OperatorOS
extends Control

# WarnetIndo Operator Workstation UI (BillingIndo 4.2 + TokoNet.id + Kas & ISP)
# Direction: User-requested tactile gradient game-PC UI, simplified workflow, 3D product photos
# Dial: ENERGY 2 / RHYTHM 2 / MOTION 1

const ProductPhotoStudioScript := preload("res://scripts/ui/product_photo_studio.gd")

var active_app: String = "billing" # "billing", "shop", "finance"
var pc_filter: String = "all" # "all", "active", "ready", "incomplete"
var shop_category: String = "all"
var dark_mode: bool = false
var selected_station: Node = null
var cart_items: Array[String] = []

var photo_studio: Node = null
var desktop_root: Control = null
var main_window: Control = null

# Header / Nav / Taskbar
var status_btn: Button
var theme_btn: Button
var nav_billing_btn: Button
var nav_shop_btn: Button
var nav_finance_btn: Button
var kpi_active_lbl: Label
var kpi_rev_lbl: Label
var kpi_cash_lbl: Label
var taskbar_tray_lbl: Label

# Screens
var page_billing: Control
var page_shop: Control
var page_finance: Control

# Billing screen refs
var billing_summary_lbl: Label
var filter_buttons: Dictionary = {}
var table_rows_vbox: VBoxContainer
var queue_count_lbl: Label
var queue_vbox: VBoxContainer
var inspector_title_lbl: Label
var inspector_vbox: VBoxContainer
var tx_log_vbox: VBoxContainer
var _live_station_widgets: Array[Dictionary] = []
var _live_queue_widgets: Array[Dictionary] = []

# Shop screen refs
var shop_cat_buttons: Dictionary = {}
var shop_grid: GridContainer
var cart_vbox: VBoxContainer
var cart_total_lbl: Label
var cart_after_lbl: Label
var cart_checkout_btn: Button

# Finance screen refs
var finance_left_vbox: VBoxContainer
var finance_right_vbox: VBoxContainer

var _grad_cache: Dictionary = {}
var _tick_accum: float = 0.0


func _ready() -> void:
	visible = false
	photo_studio = ProductPhotoStudioScript.new()
	photo_studio.name = "ProductPhotoStudio"
	add_child(photo_studio)
	photo_studio.photos_ready.connect(_on_photos_ready)
	photo_studio.start_capture()

	_rebuild_entire_desktop()

	EventBus.operator_os_requested.connect(_on_toggle_requested)
	EventBus.money_changed.connect(_on_money_or_state_changed)
	EventBus.shop_open_changed.connect(_on_shop_open_changed)
	EventBus.queue_changed.connect(_on_structural_change)
	EventBus.stations_changed.connect(_on_structural_change)
	EventBus.internet_upgraded.connect(func(_t): _on_structural_change())
	EventBus.time_updated.connect(func(_h, _m, _n): _refresh_taskbar())


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.is_echo():
		match event.physical_keycode:
			KEY_F1:
				_switch_app("billing")
				get_viewport().set_input_as_handled()
			KEY_F2:
				_switch_app("shop")
				get_viewport().set_input_as_handled()
			KEY_F3:
				_switch_app("finance")
				get_viewport().set_input_as_handled()
			KEY_F4:
				GameState.set_shop_open(not GameState.is_shop_open)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				EventBus.operator_os_requested.emit(false)
				get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_tick_accum += delta
	if _tick_accum >= 0.45:
		_tick_accum = 0.0
		_update_live_timers_in_place()
		_refresh_taskbar()


func _on_photos_ready() -> void:
	if visible and active_app == "shop":
		_refresh_shop()


func _on_toggle_requested(open: bool) -> void:
	if not open and not visible:
		return
	visible = open
	GameState.set_ui_open(open)
	if open:
		_ensure_valid_selection()
		_switch_app(active_app)
		_refresh_topbar()
		_refresh_taskbar()
		if is_instance_valid(nav_billing_btn):
			nav_billing_btn.grab_focus()


func _on_money_or_state_changed(_m: int, _d: int) -> void:
	if not visible:
		return
	_refresh_topbar()
	if active_app == "shop":
		_refresh_shop()
		_refresh_cart()
	elif active_app == "finance":
		_refresh_finance()
	elif active_app == "billing":
		_refresh_tx_log()


func _on_shop_open_changed(_is_open: bool) -> void:
	if not visible:
		return
	_refresh_topbar()
	if active_app == "billing":
		_refresh_queue_panel()


func _on_structural_change() -> void:
	if not visible:
		return
	_ensure_valid_selection()
	_refresh_topbar()
	if active_app == "billing":
		_refresh_billing_full()
	elif active_app == "finance":
		_refresh_finance()


func _ensure_valid_selection() -> void:
	if is_instance_valid(selected_station) and selected_station in GameState.stations:
		return
	selected_station = GameState.stations[0] if not GameState.stations.is_empty() else null


func _toggle_theme() -> void:
	dark_mode = not dark_mode
	_rebuild_entire_desktop()
	_switch_app(active_app)
	_refresh_topbar()
	_refresh_taskbar()


func _switch_app(app_id: String) -> void:
	active_app = app_id
	page_billing.visible = (app_id == "billing")
	page_shop.visible = (app_id == "shop")
	page_finance.visible = (app_id == "finance")
	_style_nav_tabs()
	if app_id == "billing":
		_refresh_billing_full()
	elif app_id == "shop":
		_refresh_shop()
		_refresh_cart()
	elif app_id == "finance":
		_refresh_finance()


# --- PALETTE & GRADIENT SYSTEM ---
# Purpose (R-01): Steel-blue + neutral slate gradients give classic Indonesian game-PC depth
# while preserving crisp WCAG AA text legibility in both Day (Terang) and Night (Malam) modes.

func _c(token: String) -> Color:
	if dark_mode:
		match token:
			"backdrop": return Color(0.02, 0.03, 0.06, 0.80)
			"canvas_top": return Color(0.11, 0.16, 0.24, 1.0)
			"canvas_bot": return Color(0.07, 0.10, 0.15, 1.0)
			"surface_top": return Color(0.15, 0.20, 0.28, 1.0)
			"surface_bot": return Color(0.12, 0.16, 0.22, 1.0)
			"surface_alt": return Color(0.17, 0.23, 0.31, 1.0)
			"surface_sel": return Color(0.15, 0.30, 0.48, 1.0)
			"header_top": return Color(0.15, 0.36, 0.62, 1.0)
			"header_bot": return Color(0.08, 0.20, 0.38, 1.0)
			"ribbon_top": return Color(0.13, 0.19, 0.27, 1.0)
			"ribbon_bot": return Color(0.10, 0.14, 0.20, 1.0)
			"table_head": return Color(0.17, 0.24, 0.34, 1.0)
			"border": return Color(0.27, 0.36, 0.48, 1.0)
			"border_strong": return Color(0.42, 0.64, 0.88, 1.0)
			"ink": return Color(0.94, 0.97, 1.0, 1.0)
			"ink_muted": return Color(0.70, 0.79, 0.89, 1.0)
			"ink_on_brand": return Color(1.0, 1.0, 1.0, 1.0)
			"brand_top": return Color(0.18, 0.46, 0.78, 1.0)
			"brand_bot": return Color(0.11, 0.30, 0.56, 1.0)
			"accent_top": return Color(0.12, 0.56, 0.34, 1.0)
			"accent_bot": return Color(0.08, 0.40, 0.24, 1.0)
			"accent_ink": return Color(0.46, 0.96, 0.68, 1.0)
			"warn_top": return Color(0.72, 0.40, 0.06, 1.0)
			"warn_bot": return Color(0.54, 0.28, 0.04, 1.0)
			"warn_ink": return Color(1.0, 0.78, 0.34, 1.0)
			"danger_top": return Color(0.76, 0.18, 0.18, 1.0)
			"danger_bot": return Color(0.56, 0.11, 0.11, 1.0)
			"btn_top": return Color(0.22, 0.28, 0.37, 1.0)
			"btn_bot": return Color(0.16, 0.21, 0.29, 1.0)
			"focus": return Color(0.46, 0.76, 1.0, 1.0)
			"taskbar_top": return Color(0.09, 0.14, 0.22, 1.0)
			"taskbar_bot": return Color(0.05, 0.08, 0.13, 1.0)
	else:
		match token:
			"backdrop": return Color(0.05, 0.09, 0.15, 0.72)
			"canvas_top": return Color(0.88, 0.92, 0.97, 1.0)
			"canvas_bot": return Color(0.79, 0.85, 0.92, 1.0)
			"surface_top": return Color(1.0, 1.0, 1.0, 1.0)
			"surface_bot": return Color(0.95, 0.97, 0.99, 1.0)
			"surface_alt": return Color(0.93, 0.96, 0.99, 1.0)
			"surface_sel": return Color(0.84, 0.91, 0.99, 1.0)
			"header_top": return Color(0.16, 0.40, 0.68, 1.0)
			"header_bot": return Color(0.09, 0.24, 0.44, 1.0)
			"ribbon_top": return Color(0.96, 0.98, 1.0, 1.0)
			"ribbon_bot": return Color(0.89, 0.92, 0.96, 1.0)
			"table_head": return Color(0.85, 0.90, 0.96, 1.0)
			"border": return Color(0.72, 0.79, 0.87, 1.0)
			"border_strong": return Color(0.12, 0.30, 0.54, 1.0)
			"ink": return Color(0.08, 0.12, 0.17, 1.0)
			"ink_muted": return Color(0.28, 0.35, 0.44, 1.0)
			"ink_on_brand": return Color(1.0, 1.0, 1.0, 1.0)
			"brand_top": return Color(0.16, 0.40, 0.68, 1.0)
			"brand_bot": return Color(0.10, 0.27, 0.49, 1.0)
			"accent_top": return Color(0.11, 0.54, 0.33, 1.0)
			"accent_bot": return Color(0.07, 0.39, 0.23, 1.0)
			"accent_ink": return Color(0.06, 0.40, 0.24, 1.0)
			"warn_top": return Color(0.72, 0.38, 0.04, 1.0)
			"warn_bot": return Color(0.56, 0.27, 0.02, 1.0)
			"warn_ink": return Color(0.58, 0.28, 0.02, 1.0)
			"danger_top": return Color(0.76, 0.16, 0.16, 1.0)
			"danger_bot": return Color(0.56, 0.10, 0.10, 1.0)
			"btn_top": return Color(0.96, 0.98, 1.0, 1.0)
			"btn_bot": return Color(0.87, 0.90, 0.95, 1.0)
			"focus": return Color(0.12, 0.44, 0.86, 1.0)
			"taskbar_top": return Color(0.12, 0.22, 0.36, 1.0)
			"taskbar_bot": return Color(0.07, 0.13, 0.22, 1.0)
	return Color.WHITE


func _grad_style(top_col: Color, bot_col: Color, pad_h: int = 8, pad_v: int = 6) -> StyleBoxTexture:
	var key: String = "%s_%s_%d_%d" % [top_col.to_html(), bot_col.to_html(), pad_h, pad_v]
	if _grad_cache.has(key):
		return _grad_cache[key]

	var grad := Gradient.new()
	grad.colors = PackedColorArray([top_col, bot_col])
	grad.offsets = PackedFloat32Array([0.0, 1.0])

	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 4
	gtex.height = 48
	gtex.fill_from = Vector2(0.0, 0.0)
	gtex.fill_to = Vector2(0.0, 1.0)

	var st := StyleBoxTexture.new()
	st.texture = gtex
	st.content_margin_left = pad_h
	st.content_margin_right = pad_h
	st.content_margin_top = pad_v
	st.content_margin_bottom = pad_v
	_grad_cache[key] = st
	return st


# --- DESKTOP SHELL (RESPONSIVE, STRICTLY BOUNDED INSIDE VIEWPORT) ---

func _rebuild_entire_desktop() -> void:
	if is_instance_valid(desktop_root):
		remove_child(desktop_root)
		desktop_root.queue_free()
	filter_buttons.clear()
	shop_cat_buttons.clear()
	_live_station_widgets.clear()
	_live_queue_widgets.clear()

	desktop_root = Control.new()
	desktop_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	desktop_root.clip_contents = true
	add_child(desktop_root)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = _c("backdrop")
	desktop_root.add_child(scrim)

	# Outer Window Container anchored strictly within viewport (never exceeds screen!)
	var win := Panel.new()
	win.set_anchors_preset(Control.PRESET_FULL_RECT)
	win.offset_left = 14
	win.offset_right = -14
	win.offset_top = 12
	win.offset_bottom = -12
	win.clip_contents = true
	var win_frame := _flat_style(Color.TRANSPARENT, _c("border_strong"), 2, 6, 0)
	win_frame.shadow_color = Color(0.0, 0.0, 0.0, 0.36)
	win_frame.shadow_size = 14
	win.add_theme_stylebox_override("panel", win_frame)
	desktop_root.add_child(win)
	main_window = win

	# Gradient Canvas Background inside window
	var canvas_bg := Panel.new()
	canvas_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas_bg.add_theme_stylebox_override("panel", _grad_style(_c("canvas_top"), _c("canvas_bot"), 0, 0))
	win.add_child(canvas_bg)

	var main_vb := VBoxContainer.new()
	main_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vb.add_theme_constant_override("separation", 0)
	win.add_child(main_vb)

	# 1. GRADIENT TITLEBAR (Game PC Workstation look)
	var titlebar := PanelContainer.new()
	titlebar.add_theme_stylebox_override("panel", _grad_style(_c("header_top"), _c("header_bot"), 12, 8))
	main_vb.add_child(titlebar)

	var tb_hb := HBoxContainer.new()
	tb_hb.add_theme_constant_override("separation", 8)
	titlebar.add_child(tb_hb)

	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", _grad_style(_c("accent_top"), _c("accent_bot"), 6, 3))
	badge.add_child(_lbl("BI", 13, _c("ink_on_brand")))
	tb_hb.add_child(badge)

	var title_l := _lbl("BillingIndo 4.2 - PC Operator", 15, _c("ink_on_brand"))
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.clip_text = true
	title_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tb_hb.add_child(title_l)

	theme_btn = _gbtn("Terang" if dark_mode else "Malam", Color(0.22, 0.46, 0.72), Color(0.14, 0.32, 0.54), _c("ink_on_brand"))
	theme_btn.custom_minimum_size = Vector2(78, 30)
	theme_btn.pressed.connect(_toggle_theme)
	tb_hb.add_child(theme_btn)

	status_btn = Button.new()
	status_btn.custom_minimum_size = Vector2(158, 30)
	status_btn.pressed.connect(func(): GameState.set_shop_open(not GameState.is_shop_open))
	tb_hb.add_child(status_btn)

	var close_btn := _gbtn("Tutup [ESC]", _c("danger_top"), _c("danger_bot"), _c("ink_on_brand"))
	close_btn.custom_minimum_size = Vector2(102, 30)
	close_btn.pressed.connect(func(): EventBus.operator_os_requested.emit(false))
	tb_hb.add_child(close_btn)

	# 2. GRADIENT NAV RIBBON & COMPACT KPI CHIPS (fits comfortably inside 1120px!)
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", _grad_style(_c("ribbon_top"), _c("ribbon_bot"), 10, 7))
	main_vb.add_child(ribbon)

	var rib_hb := HBoxContainer.new()
	rib_hb.add_theme_constant_override("separation", 6)
	ribbon.add_child(rib_hb)

	nav_billing_btn = Button.new()
	nav_billing_btn.custom_minimum_size = Vector2(138, 34)
	nav_billing_btn.pressed.connect(func(): _switch_app("billing"))
	rib_hb.add_child(nav_billing_btn)

	nav_shop_btn = Button.new()
	nav_shop_btn.custom_minimum_size = Vector2(154, 34)
	nav_shop_btn.pressed.connect(func(): _switch_app("shop"))
	rib_hb.add_child(nav_shop_btn)

	nav_finance_btn = Button.new()
	nav_finance_btn.custom_minimum_size = Vector2(132, 34)
	nav_finance_btn.pressed.connect(func(): _switch_app("finance"))
	rib_hb.add_child(nav_finance_btn)

	var rib_sp := Control.new()
	rib_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rib_hb.add_child(rib_sp)

	kpi_active_lbl = _chip(rib_hb, "PC: 0/0", _c("ink"))
	kpi_rev_lbl = _chip(rib_hb, "Omzet: Rp 0", _c("accent_ink"))
	kpi_cash_lbl = _chip(rib_hb, "Kas: Rp 4.000.000", _c("brand_top") if not dark_mode else Color(0.58, 0.84, 1.0))

	# 3. MAIN WORKSPACE CONTENT
	var ws_margin := MarginContainer.new()
	ws_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ws_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ws_margin.add_theme_constant_override("margin_left", 10)
	ws_margin.add_theme_constant_override("margin_right", 10)
	ws_margin.add_theme_constant_override("margin_top", 8)
	ws_margin.add_theme_constant_override("margin_bottom", 8)
	main_vb.add_child(ws_margin)

	_build_billing_screen(ws_margin)
	_build_shop_screen(ws_margin)
	_build_finance_screen(ws_margin)

	# 4. COMPACT GRADIENT TASKBAR (never clips at 1152px!)
	var taskbar := PanelContainer.new()
	taskbar.add_theme_stylebox_override("panel", _grad_style(_c("taskbar_top"), _c("taskbar_bot"), 10, 6))
	main_vb.add_child(taskbar)

	var t_hb := HBoxContainer.new()
	t_hb.add_theme_constant_override("separation", 8)
	taskbar.add_child(t_hb)

	var hint_l := _lbl("[F1] Billing  |  [F2] TokoNet.id  |  [F3] Kas & ISP  |  [F4] Buka/Tutup  |  [ESC] Keluar", 12, Color(0.84, 0.90, 0.96))
	hint_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_l.clip_text = true
	hint_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t_hb.add_child(hint_l)

	taskbar_tray_lbl = _lbl("Hari 1 | 08:00 | Rating 3.2 | Nyaman 42%", 12, Color(0.98, 0.99, 1.0))
	t_hb.add_child(taskbar_tray_lbl)


# --- SCREEN 1: BILLING CLIENT (SIMPLE, SCANNABLE TABLE + CASHIER) ---

func _build_billing_screen(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	parent.add_child(split)
	page_billing = split

	# LEFT 58%: PC Monitor Table
	var left_card := _surface_panel(1.42)
	split.add_child(left_card)

	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvb.add_theme_constant_override("separation", 6)
	left_card.add_child(lvb)

	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 6)
	lvb.add_child(toolbar)

	var title_vb := VBoxContainer.new()
	title_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vb.add_theme_constant_override("separation", 1)
	title_vb.add_child(_lbl("MONITOR BILIK PC", 14, _c("ink")))
	billing_summary_lbl = _lbl("Klik PC untuk detail", 11, _c("ink_muted"))
	billing_summary_lbl.clip_text = true
	billing_summary_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_vb.add_child(billing_summary_lbl)
	toolbar.add_child(title_vb)

	for f in [["all", "Semua"], ["active", "Aktif"], ["ready", "Kosong"], ["incomplete", "Rakit"]]:
		var key: String = f[0]
		var fb := _gbtn(f[1], _c("btn_top"), _c("btn_bot"), _c("ink"))
		fb.custom_minimum_size = Vector2(60, 28)
		fb.pressed.connect(func():
			pc_filter = key
			_refresh_billing_full()
		)
		toolbar.add_child(fb)
		filter_buttons[key] = fb

	# Compact Column Headers (strictly fits ~600px!)
	var thead := PanelContainer.new()
	thead.add_theme_stylebox_override("panel", _flat_style(_c("table_head"), _c("border"), 1, 3, 6))
	lvb.add_child(thead)

	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 6)
	thead.add_child(th)
	_col_lbl(th, "PC", 50, _c("ink"))
	_col_lbl(th, "STATUS", 84, _c("ink"))
	_col_lbl(th, "INFO / PELANGGAN", 0, _c("ink"), true)
	_col_lbl(th, "WAKTU", 72, _c("ink"))
	_col_lbl(th, "TARIF", 76, _c("ink"))
	_col_lbl(th, "AKSI", 64, _c("ink"))

	var t_scroll := _vscroll()
	lvb.add_child(t_scroll)
	table_rows_vbox = VBoxContainer.new()
	table_rows_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	table_rows_vbox.add_theme_constant_override("separation", 4)
	t_scroll.add_child(table_rows_vbox)

	# RIGHT 42%: Loket Kasir + Selected PC Detail + Short Receipt Log
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.0
	right_vb.add_theme_constant_override("separation", 8)
	split.add_child(right_vb)

	# 1) Cashier Queue
	var q_panel := _surface_panel(1.0, _c("accent_top"), 2)
	q_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q_panel.size_flags_stretch_ratio = 1.25
	right_vb.add_child(q_panel)

	var q_vb := VBoxContainer.new()
	q_vb.add_theme_constant_override("separation", 6)
	q_panel.add_child(q_vb)

	var q_head := HBoxContainer.new()
	q_vb.add_child(q_head)
	q_head.add_child(_lbl("LOKET KASIR", 14, _c("ink")))
	var qsp := Control.new()
	qsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_head.add_child(qsp)
	queue_count_lbl = _lbl("0 Antre", 12, _c("accent_ink"))
	q_head.add_child(queue_count_lbl)

	var q_scroll := _vscroll()
	q_vb.add_child(q_scroll)
	queue_vbox = VBoxContainer.new()
	queue_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_vbox.add_theme_constant_override("separation", 6)
	q_scroll.add_child(queue_vbox)

	# 2) Compact Selected PC Detail & Actions
	var insp_panel := _surface_panel(1.0)
	right_vb.add_child(insp_panel)
	var i_vb := VBoxContainer.new()
	i_vb.add_theme_constant_override("separation", 4)
	insp_panel.add_child(i_vb)
	inspector_title_lbl = _lbl("DETAIL BILIK", 13, _c("ink"))
	i_vb.add_child(inspector_title_lbl)
	inspector_vbox = VBoxContainer.new()
	inspector_vbox.add_theme_constant_override("separation", 4)
	i_vb.add_child(inspector_vbox)

	# 3) Compact Cashier Receipt Log
	var log_panel := _surface_panel(1.0)
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_panel.size_flags_stretch_ratio = 0.75
	right_vb.add_child(log_panel)
	var log_vb := VBoxContainer.new()
	log_vb.add_theme_constant_override("separation", 4)
	log_panel.add_child(log_vb)
	log_vb.add_child(_lbl("STRUK KASIR", 13, _c("ink")))
	var log_scroll := _vscroll()
	log_vb.add_child(log_scroll)
	tx_log_vbox = VBoxContainer.new()
	tx_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tx_log_vbox.add_theme_constant_override("separation", 3)
	log_scroll.add_child(tx_log_vbox)


# --- SCREEN 2: TOKONET.ID WITH REAL 3D PRODUCT PHOTOS ---

func _build_shop_screen(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	split.visible = false
	parent.add_child(split)
	page_shop = split

	# LEFT 67%: Photo Product Grid
	var left_panel := _surface_panel(1.95)
	split.add_child(left_panel)

	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvb.add_theme_constant_override("separation", 8)
	left_panel.add_child(lvb)

	var shop_head := HBoxContainer.new()
	shop_head.add_theme_constant_override("separation", 8)
	lvb.add_child(shop_head)
	shop_head.add_child(_lbl("TOKONET.ID", 15, _c("ink")))
	var sub_l := _lbl("Beli part PC lalu pasang di meja bilik (diantar ke Zona Kurir teras)", 12, _c("ink_muted"))
	sub_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_l.clip_text = true
	sub_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	shop_head.add_child(sub_l)

	var cat_row := HFlowContainer.new()
	cat_row.add_theme_constant_override("h_separation", 5)
	cat_row.add_theme_constant_override("v_separation", 5)
	lvb.add_child(cat_row)

	for tab in ItemCatalog.CATEGORY_TABS:
		var cid: String = tab["id"]
		var short_lbl: String = tab["label"].replace("Keyboard & Mouse", "KB & Mouse").replace("Meja Bilik", "Meja")
		var cb := _gbtn(short_lbl, _c("btn_top"), _c("btn_bot"), _c("ink"))
		cb.custom_minimum_size = Vector2(0, 28)
		cb.pressed.connect(func():
			shop_category = cid
			_refresh_shop()
		)
		cat_row.add_child(cb)
		shop_cat_buttons[cid] = cb

	var scroll := _vscroll()
	lvb.add_child(scroll)

	shop_grid = GridContainer.new()
	shop_grid.columns = 2
	shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_grid.add_theme_constant_override("h_separation", 8)
	shop_grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(shop_grid)

	# RIGHT 33%: Compact Cart Drawer (strictly fits without overflowing!)
	var right_panel := _surface_panel(1.0)
	split.add_child(right_panel)

	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_theme_constant_override("separation", 7)
	right_panel.add_child(rvb)

	rvb.add_child(_lbl("KERANJANG KURIR", 14, _c("ink")))
	var pr_hint := _lbl("Paket cepat 4 part (dikirim 4 kardus terpisah):", 11, _c("ink_muted"))
	pr_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rvb.add_child(pr_hint)

	var pr_row := HBoxContainer.new()
	pr_row.add_theme_constant_override("separation", 6)
	rvb.add_child(pr_row)

	var p_std := _gbtn("+4 Standar", _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
	p_std.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_std.custom_minimum_size = Vector2(0, 32)
	p_std.pressed.connect(func():
		for id in ["monitor_lcd_19", "cpu_office", "periph_std", "chair_plastik"]:
			cart_items.append(id)
		_refresh_cart()
		_refresh_topbar()
	)
	pr_row.add_child(p_std)

	var p_gam := _gbtn("+4 Gaming", _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
	p_gam.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_gam.custom_minimum_size = Vector2(0, 32)
	p_gam.pressed.connect(func():
		for id in ["monitor_gaming_27", "cpu_gaming_rgb", "periph_gaming", "chair_gaming"]:
			cart_items.append(id)
		_refresh_cart()
		_refresh_topbar()
	)
	pr_row.add_child(p_gam)

	rvb.add_child(HSeparator.new())

	var c_scroll := _vscroll()
	rvb.add_child(c_scroll)
	cart_vbox = VBoxContainer.new()
	cart_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cart_vbox.add_theme_constant_override("separation", 5)
	c_scroll.add_child(cart_vbox)

	rvb.add_child(HSeparator.new())
	cart_total_lbl = _lbl("Total (0): Rp 0", 15, _c("ink"))
	cart_total_lbl.clip_text = true
	rvb.add_child(cart_total_lbl)
	cart_after_lbl = _lbl("Sisa Kas: Rp 4.000.000", 12, _c("ink_muted"))
	cart_after_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rvb.add_child(cart_after_lbl)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	rvb.add_child(act_row)

	var clear_btn := _gbtn("Hapus", _c("btn_top"), _c("btn_bot"), _c("ink"))
	clear_btn.custom_minimum_size = Vector2(76, 36)
	clear_btn.pressed.connect(func():
		cart_items.clear()
		_refresh_cart()
		_refresh_topbar()
	)
	act_row.add_child(clear_btn)

	cart_checkout_btn = _gbtn("Bayar & Kirim", _c("accent_top"), _c("accent_bot"), _c("ink_on_brand"))
	cart_checkout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cart_checkout_btn.custom_minimum_size = Vector2(0, 36)
	cart_checkout_btn.pressed.connect(func():
		if GameState.order_cart(cart_items):
			cart_items.clear()
			_refresh_cart()
			_refresh_topbar()
	)
	act_row.add_child(cart_checkout_btn)


# --- SCREEN 3: KAS & ISP ---

func _build_finance_screen(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	split.visible = false
	parent.add_child(split)
	page_finance = split

	var lp := _surface_panel(1.0)
	split.add_child(lp)
	var ls := _vscroll()
	lp.add_child(ls)
	finance_left_vbox = VBoxContainer.new()
	finance_left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finance_left_vbox.add_theme_constant_override("separation", 8)
	ls.add_child(finance_left_vbox)

	var rp := _surface_panel(1.0)
	split.add_child(rp)
	var rs := _vscroll()
	rp.add_child(rs)
	finance_right_vbox = VBoxContainer.new()
	finance_right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	finance_right_vbox.add_theme_constant_override("separation", 8)
	rs.add_child(finance_right_vbox)


# --- LIVE REFRESHERS ---

func _refresh_topbar() -> void:
	var is_open: bool = GameState.is_shop_open
	status_btn.text = "WARNET: BUKA [F4]" if is_open else "WARNET: TUTUP [F4]"
	_apply_gbtn_style(
		status_btn,
		_c("accent_top") if is_open else _c("danger_top"),
		_c("accent_bot") if is_open else _c("danger_bot"),
		_c("ink_on_brand")
	)

	var q_cnt: int = GameState.waiting_customers.size()
	nav_billing_btn.text = "[F1] Billing" + (" (%d)" % q_cnt if q_cnt > 0 else "")
	nav_shop_btn.text = "[F2] TokoNet.id" + (" (%d)" % cart_items.size() if not cart_items.is_empty() else "")
	nav_finance_btn.text = "[F3] Kas & ISP"

	kpi_active_lbl.text = "PC %d/%d" % [GameState.get_active_station_count(), GameState.get_complete_station_count()]
	kpi_rev_lbl.text = "Omzet: " + ItemCatalog.format_rupiah(GameState.today_revenue)
	kpi_cash_lbl.text = "Kas: " + ItemCatalog.format_rupiah(GameState.money)


func _refresh_taskbar() -> void:
	if not is_instance_valid(taskbar_tray_lbl):
		return
	taskbar_tray_lbl.text = "Hari %d | %s WIB | Rating %.1f | Nyaman %d%%" % [
		GameState.day,
		TimeManager.get_time_string(),
		GameState.rating,
		int(round(GameState.get_room_comfort())),
	]


func _style_nav_tabs() -> void:
	var tabs: Array = [
		[nav_billing_btn, "billing"],
		[nav_shop_btn, "shop"],
		[nav_finance_btn, "finance"],
	]
	for t in tabs:
		var b: Button = t[0]
		if active_app == t[1]:
			_apply_gbtn_style(b, _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
		else:
			_apply_gbtn_style(b, _c("btn_top"), _c("btn_bot"), _c("ink"))


func _refresh_billing_full() -> void:
	for k in filter_buttons.keys():
		var b: Button = filter_buttons[k]
		if pc_filter == k:
			_apply_gbtn_style(b, _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
		else:
			_apply_gbtn_style(b, _c("btn_top"), _c("btn_bot"), _c("ink"))
	_refresh_station_table()
	_refresh_queue_panel()
	_refresh_inspector_panel()
	_refresh_tx_log()


func _refresh_station_table() -> void:
	for c in table_rows_vbox.get_children():
		c.queue_free()
	_live_station_widgets.clear()

	var total_pc: int = GameState.stations.size()
	var ready_pc: int = GameState.get_complete_station_count()
	billing_summary_lbl.text = "Total %d bilik | Siap %d | Perlu rakit %d" % [total_pc, ready_pc, total_pc - ready_pc]

	var shown: int = 0
	for st in GameState.stations:
		if not is_instance_valid(st):
			continue
		if pc_filter == "active" and not st.is_occupied:
			continue
		if pc_filter == "ready" and not st.is_available():
			continue
		if pc_filter == "incomplete" and st.is_complete():
			continue
		table_rows_vbox.add_child(_make_table_row(st, shown))
		shown += 1

	if shown == 0:
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", _flat_style(_c("surface_alt"), _c("border"), 1, 4, 12))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		box.add_child(vb)
		if total_pc == 0:
			var l := _lbl("Belum ada meja bilik PC. Beli Meja & 4 part di TokoNet.id.", 13, _c("ink"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(l)
			var b := _gbtn("Buka TokoNet.id [F2]", _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
			b.custom_minimum_size = Vector2(165, 32)
			b.pressed.connect(func(): _switch_app("shop"))
			vb.add_child(b)
		else:
			vb.add_child(_lbl("Tidak ada PC pada filter ini.", 13, _c("ink")))
			var rb := _gbtn("Tampilkan Semua", _c("btn_top"), _c("btn_bot"), _c("ink"))
			rb.custom_minimum_size = Vector2(140, 30)
			rb.pressed.connect(func():
				pc_filter = "all"
				_refresh_billing_full()
			)
			vb.add_child(rb)
		table_rows_vbox.add_child(box)


func _make_table_row(st: Node, idx: int) -> PanelContainer:
	var is_sel: bool = (selected_station == st)
	var bg: Color = _c("surface_sel") if is_sel else (_c("surface_top") if idx % 2 == 0 else _c("surface_alt"))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat_style(bg, _c("border_strong") if is_sel else _c("border"), 2 if is_sel else 1, 3, 6))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	panel.add_child(hb)

	_col_lbl(hb, st.station_code, 50, _c("ink"))

	var tag_top: Color = _c("warn_top")
	var tag_bot: Color = _c("warn_bot")
	var tag_txt: String = "RAKIT"
	if st.is_occupied:
		tag_top = _c("accent_top")
		tag_bot = _c("accent_bot")
		tag_txt = "AKTIF"
	elif st.is_complete():
		tag_top = _c("brand_top")
		tag_bot = _c("brand_bot")
		tag_txt = "KOSONG"

	var tag_p := PanelContainer.new()
	tag_p.custom_minimum_size = Vector2(84, 24)
	tag_p.add_theme_stylebox_override("panel", _grad_style(tag_top, tag_bot, 4, 3))
	var tag_l := _lbl(tag_txt, 11, _c("ink_on_brand"))
	tag_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag_p.add_child(tag_l)
	hb.add_child(tag_p)

	var mid_txt: String = ""
	var mid_col: Color = _c("ink")
	if not st.is_complete():
		mid_txt = "Kurang: " + ", ".join(st.get_missing_part_names())
		mid_col = _c("warn_ink")
	elif st.is_occupied:
		var cname: String = st.current_customer.customer_name if is_instance_valid(st.current_customer) else "Pelanggan"
		mid_txt = "%s (%s)" % [cname, st.current_package.get("label", "Billing")]
	else:
		mid_txt = "%s (%s / %s)" % [st.get_spec_badge(), _short_part(st.get_installed_part("monitor")), _short_part(st.get_installed_part("cpu"))]
	_col_lbl(hb, mid_txt, 0, mid_col, true)

	var time_vb := VBoxContainer.new()
	time_vb.custom_minimum_size = Vector2(72, 0)
	time_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	time_vb.add_theme_constant_override("separation", 2)
	var time_lbl := _lbl(_format_station_timer(st), 12, _c("accent_ink") if st.is_occupied else _c("ink_muted"))
	time_vb.add_child(time_lbl)
	if st.is_occupied:
		var pbar := ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = 100.0
		pbar.value = st.get_time_ratio() * 100.0
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(68, 5)
		time_vb.add_child(pbar)
		_live_station_widgets.append({"station": st, "label": time_lbl, "bar": pbar})
	hb.add_child(time_vb)

	_col_lbl(hb, ItemCatalog.format_rupiah(st.hourly_rate) if st.is_complete() else "-", 76, _c("ink"))

	var sel_b := _gbtn("Aktif" if is_sel else "Pilih", _c("brand_top") if is_sel else _c("btn_top"), _c("brand_bot") if is_sel else _c("btn_bot"), _c("ink_on_brand") if is_sel else _c("ink"))
	sel_b.custom_minimum_size = Vector2(64, 28)
	sel_b.pressed.connect(func():
		selected_station = st
		_refresh_billing_full()
	)
	hb.add_child(sel_b)
	return panel


func _refresh_queue_panel() -> void:
	for c in queue_vbox.get_children():
		c.queue_free()
	_live_queue_widgets.clear()

	var q_cnt: int = GameState.waiting_customers.size()
	queue_count_lbl.text = "%d Antre" % q_cnt
	var avail: Array[Node] = GameState.get_available_stations()

	if q_cnt == 0:
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		if not GameState.is_shop_open:
			var l := _lbl("Warnet masih TUTUP. Buka warnet agar pelanggan masuk.", 12, _c("ink_muted"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(l)
			var ob := _gbtn("Buka Warnet Sekarang [F4]", _c("accent_top"), _c("accent_bot"), _c("ink_on_brand"))
			ob.custom_minimum_size = Vector2(0, 34)
			ob.pressed.connect(func(): GameState.set_shop_open(true))
			vb.add_child(ob)
		else:
			var l := _lbl("Loket kasir kosong. Pelanggan yang datang otomatis muncul di sini.", 12, _c("ink_muted"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(l)
		queue_vbox.add_child(vb)
		return

	for npc in GameState.waiting_customers:
		if not is_instance_valid(npc):
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _flat_style(_c("surface_alt"), _c("border"), 1, 4, 8))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		card.add_child(vb)

		var top := HBoxContainer.new()
		vb.add_child(top)
		var nm := _lbl("%s (%s)" % [npc.customer_name, npc.archetype], 13, _c("ink"))
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top.add_child(nm)
		var wait_lbl := _lbl("%d dtk" % int(ceil(npc.wait_timer)), 12, _c("warn_ink"))
		top.add_child(wait_lbl)

		var pref: String = " | Minat Gaming" if npc.prefer_gaming else ""
		var pl := _lbl("%s%s" % [npc.requested_package["label"], pref], 12, _c("ink_muted"))
		pl.clip_text = true
		vb.add_child(pl)

		var wbar := ProgressBar.new()
		wbar.min_value = 0.0
		wbar.max_value = npc.max_wait_timer
		wbar.value = npc.wait_timer
		wbar.show_percentage = false
		wbar.custom_minimum_size = Vector2(0, 5)
		vb.add_child(wbar)
		_live_queue_widgets.append({"npc": npc, "label": wait_lbl, "bar": wbar})

		if avail.is_empty():
			var fl := _lbl("Semua bilik lengkap penuh!", 12, _c("warn_ink"))
			vb.add_child(fl)
		else:
			var target_st: Node = selected_station if (is_instance_valid(selected_station) and selected_station.is_available()) else GameState.find_best_station_for(npc.prefer_gaming)
			var price: int = ItemCatalog.calculate_package_price(target_st.hourly_rate, npc.requested_package)
			var go_b := _gbtn(
				"Terima -> %s (+%s)" % [target_st.station_code, ItemCatalog.format_rupiah(price)],
				_c("accent_top"),
				_c("accent_bot"),
				_c("ink_on_brand")
			)
			go_b.custom_minimum_size = Vector2(0, 34)
			go_b.pressed.connect(GameState.assign_customer_to_station.bind(npc, target_st))
			vb.add_child(go_b)

			if avail.size() > 1:
				var alt := HFlowContainer.new()
				alt.add_theme_constant_override("h_separation", 5)
				vb.add_child(alt)
				for st in avail:
					if st == target_st:
						continue
					var ap: int = ItemCatalog.calculate_package_price(st.hourly_rate, npc.requested_package)
					var ab := _gbtn("%s (%s)" % [st.station_code, ItemCatalog.format_rupiah(ap)], _c("btn_top"), _c("btn_bot"), _c("ink"))
					ab.custom_minimum_size = Vector2(0, 26)
					ab.pressed.connect(GameState.assign_customer_to_station.bind(npc, st))
					alt.add_child(ab)

		queue_vbox.add_child(card)


func _refresh_inspector_panel() -> void:
	for c in inspector_vbox.get_children():
		c.queue_free()

	if not is_instance_valid(selected_station):
		inspector_title_lbl.text = "DETAIL BILIK"
		inspector_vbox.add_child(_lbl("Pilih baris PC di sebelah kiri.", 12, _c("ink_muted")))
		return

	var st: Node = selected_station
	inspector_title_lbl.text = "%s (%s)" % [st.station_code, st.get_spec_badge()]

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 2)
	inspector_vbox.add_child(grid)

	for slot_key in ItemCatalog.SLOT_ORDER:
		var part_id: String = st.get_installed_part(slot_key)
		var sl: String = ItemCatalog.get_slot_name(slot_key).replace("Keyboard & Mouse", "KB/Mouse").replace("Unit CPU/PC", "CPU")
		var txt: String = "%s: %s" % [sl, _short_part(part_id) if not part_id.is_empty() else "KOSONG"]
		var l := _lbl(txt, 11, _c("warn_ink") if part_id.is_empty() else _c("ink"))
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		grid.add_child(l)

	if not st.is_complete():
		var sb := _gbtn("Beli Part Kurang di TokoNet.id", _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
		sb.custom_minimum_size = Vector2(0, 32)
		sb.pressed.connect(func(): _switch_app("shop"))
		inspector_vbox.add_child(sb)
	elif st.is_occupied:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		inspector_vbox.add_child(hb)

		var extra_p: int = ItemCatalog.calculate_package_price(st.hourly_rate, ItemCatalog.BILLING_PACKAGES[0])
		var add_b := _gbtn("+1 Jam (+%s)" % ItemCatalog.format_rupiah(extra_p), _c("accent_top"), _c("accent_bot"), _c("ink_on_brand"))
		add_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_b.custom_minimum_size = Vector2(0, 32)
		add_b.pressed.connect(GameState.add_extra_time_to_station.bind(st))
		hb.add_child(add_b)

		var stop_b := _gbtn("Stop Paksa", _c("danger_top"), _c("danger_bot"), _c("ink_on_brand"))
		stop_b.custom_minimum_size = Vector2(94, 32)
		stop_b.pressed.connect(st.force_stop_billing)
		hb.add_child(stop_b)
	else:
		inspector_vbox.add_child(_lbl("Tarif %s/jam | PLN %s/hari" % [ItemCatalog.format_rupiah(st.hourly_rate), ItemCatalog.format_rupiah(st.daily_power_cost)], 11, _c("accent_ink")))


func _refresh_tx_log() -> void:
	for c in tx_log_vbox.get_children():
		c.queue_free()

	if GameState.today_transactions.is_empty():
		tx_log_vbox.add_child(_lbl("Belum ada transaksi hari ini.", 11, _c("ink_muted")))
		return

	for tx in GameState.today_transactions:
		var hb := HBoxContainer.new()
		var left := _lbl("%s %s %s" % [tx["time"], tx["station"], tx["customer"]], 11, _c("ink"))
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.clip_text = true
		left.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		hb.add_child(left)
		hb.add_child(_lbl("+" + ItemCatalog.format_rupiah(int(tx["amount"])), 11, _c("accent_ink")))
		tx_log_vbox.add_child(hb)


func _update_live_timers_in_place() -> void:
	if active_app != "billing":
		return
	for w in _live_station_widgets:
		var st: Node = w["station"]
		var lbl: Label = w["label"]
		var bar: ProgressBar = w["bar"]
		if is_instance_valid(st) and is_instance_valid(lbl):
			lbl.text = _format_station_timer(st)
		if is_instance_valid(st) and is_instance_valid(bar):
			bar.value = st.get_time_ratio() * 100.0
	for qw in _live_queue_widgets:
		var npc: Node = qw["npc"]
		var lbl: Label = qw["label"]
		var bar: ProgressBar = qw["bar"]
		if is_instance_valid(npc) and is_instance_valid(lbl):
			lbl.text = "%d dtk" % int(ceil(npc.wait_timer))
		if is_instance_valid(npc) and is_instance_valid(bar):
			bar.value = npc.wait_timer


# --- SCREEN 2: TOKONET.ID PHOTO PRODUCT GRID ---

func _refresh_shop() -> void:
	for cid in shop_cat_buttons.keys():
		var b: Button = shop_cat_buttons[cid]
		if shop_category == cid:
			_apply_gbtn_style(b, _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
		else:
			_apply_gbtn_style(b, _c("btn_top"), _c("btn_bot"), _c("ink"))

	for c in shop_grid.get_children():
		c.queue_free()

	for item_id in ItemCatalog.ITEMS.keys():
		var item: Dictionary = ItemCatalog.ITEMS[item_id]
		if shop_category != "all" and item["category"] != shop_category:
			continue
		shop_grid.add_child(_make_product_photo_card(item_id, item))


func _make_product_photo_card(item_id: String, item: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.clip_contents = true
	card.add_theme_stylebox_override("panel", _flat_style(_c("surface_top"), _c("border"), 1, 5, 8))

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	# 1. REAL 3D STUDIO PHOTO CONTAINER
	var photo_frame := PanelContainer.new()
	photo_frame.custom_minimum_size = Vector2(0, 114)
	photo_frame.clip_contents = true
	photo_frame.add_theme_stylebox_override("panel", _flat_style(Color(0.12, 0.18, 0.27), _c("border"), 1, 4, 0))
	vb.add_child(photo_frame)

	var photo_tex: Texture2D = photo_studio.get_photo(item_id) if photo_studio != null else null
	if photo_tex != null:
		var tr := TextureRect.new()
		tr.texture = photo_tex
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		photo_frame.add_child(tr)
	else:
		var load_l := _lbl("Memotret 3D...", 12, Color(0.84, 0.90, 0.96))
		load_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		load_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		photo_frame.add_child(load_l)

	# Compact overlay tag showing exact installation target (Lantai vs Slot Bilik)
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 6)
	badge_margin.add_theme_constant_override("margin_top", 6)
	badge_margin.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge_margin.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	photo_frame.add_child(badge_margin)

	var is_slot: bool = (item["place_mode"] == "slot")
	var slot_badge := PanelContainer.new()
	slot_badge.add_theme_stylebox_override("panel", _grad_style(_c("brand_top") if is_slot else _c("warn_top"), _c("brand_bot") if is_slot else _c("warn_bot"), 6, 2))
	var sb_txt: String = "Part: " + ItemCatalog.get_slot_name(item["slot"]) if is_slot else "Furnitur Lantai"
	slot_badge.add_child(_lbl(sb_txt, 10, _c("ink_on_brand")))
	badge_margin.add_child(slot_badge)

	# 2. TITLE + PRICE ROW
	var nm := _lbl(item["name"], 13, _c("ink"))
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(nm)

	var pr_row := HBoxContainer.new()
	vb.add_child(pr_row)
	var price_int: int = int(item["price"])
	pr_row.add_child(_lbl(ItemCatalog.format_rupiah(price_int), 14, _c("accent_ink")))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pr_row.add_child(sp)

	var stat_short: String = ""
	if int(item.get("rate_bonus", 0)) > 0:
		stat_short = "+%s/jam" % ItemCatalog.format_rupiah(int(item["rate_bonus"]))
	elif float(item.get("comfort_bonus", 0.0)) > 0.0:
		stat_short = "+%d%% Nyaman" % int(item["comfort_bonus"])
	pr_row.add_child(_lbl(stat_short, 11, _c("ink_muted")))

	var desc := _lbl(item["description"], 11, _c("ink_muted"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(desc)

	# 3. ACTION BUTTONS
	var b_row := HBoxContainer.new()
	b_row.add_theme_constant_override("separation", 6)
	vb.add_child(b_row)

	var captured_id: String = item_id
	var add_b := _gbtn("+ Keranjang", _c("brand_top"), _c("brand_bot"), _c("ink_on_brand"))
	add_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_b.custom_minimum_size = Vector2(0, 30)
	add_b.pressed.connect(func():
		cart_items.append(captured_id)
		_refresh_cart()
		_refresh_topbar()
	)
	b_row.add_child(add_b)

	var can_afford: bool = GameState.money >= price_int
	var buy_b := _gbtn("Beli" if can_afford else "Kurang", _c("accent_top") if can_afford else _c("btn_top"), _c("accent_bot") if can_afford else _c("btn_bot"), _c("ink_on_brand") if can_afford else _c("ink_muted"))
	buy_b.disabled = not can_afford
	buy_b.custom_minimum_size = Vector2(68, 30)
	buy_b.pressed.connect(func():
		if GameState.order_item(captured_id):
			_refresh_topbar()
			_refresh_shop()
	)
	b_row.add_child(buy_b)

	return card


func _refresh_cart() -> void:
	for c in cart_vbox.get_children():
		c.queue_free()

	var total: int = 0
	if cart_items.is_empty():
		var l := _lbl("Keranjang kosong. Klik '+ Keranjang' atau tombol paket cepat di atas.", 12, _c("ink_muted"))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cart_vbox.add_child(l)
	else:
		for i in range(cart_items.size()):
			var id: String = cart_items[i]
			var item: Dictionary = ItemCatalog.get_item(id)
			total += int(item.get("price", 0))

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 5)
			var nm := _lbl(item.get("name", id), 12, _c("ink"))
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			row.add_child(nm)

			var pr := _lbl(ItemCatalog.format_rupiah(int(item.get("price", 0))), 11, _c("ink_muted"))
			row.add_child(pr)

			var del_b := _gbtn("X", _c("btn_top"), _c("danger_bot"), _c("ink"))
			del_b.custom_minimum_size = Vector2(28, 24)
			var idx: int = i
			del_b.pressed.connect(func():
				cart_items.remove_at(idx)
				_refresh_cart()
				_refresh_topbar()
			)
			row.add_child(del_b)
			cart_vbox.add_child(row)

	var after_cash: int = GameState.money - total
	cart_total_lbl.text = "Total (%d paket): %s" % [cart_items.size(), ItemCatalog.format_rupiah(total)]
	if after_cash < 0:
		cart_after_lbl.text = "Saldo kurang " + ItemCatalog.format_rupiah(absi(after_cash))
		cart_after_lbl.add_theme_color_override("font_color", _c("danger_top"))
	else:
		cart_after_lbl.text = "Sisa Kas: " + ItemCatalog.format_rupiah(after_cash)
		cart_after_lbl.add_theme_color_override("font_color", _c("ink_muted"))

	cart_checkout_btn.disabled = cart_items.is_empty() or after_cash < 0


# --- SCREEN 3: FINANCE & ISP ---

func _refresh_finance() -> void:
	for c in finance_left_vbox.get_children():
		c.queue_free()
	for c in finance_right_vbox.get_children():
		c.queue_free()

	finance_left_vbox.add_child(_lbl("PAKET INTERNET (ISP)", 14, _c("ink")))
	var isp_sub := _lbl("Koneksi lebih kencang mendatangkan pelanggan lebih cepat.", 12, _c("ink_muted"))
	isp_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	finance_left_vbox.add_child(isp_sub)

	for tier_info in ItemCatalog.INTERNET_TIERS:
		var t: int = int(tier_info["tier"])
		var is_cur: bool = (t == GameState.internet_tier)
		var is_owned: bool = (t <= GameState.internet_tier)

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _flat_style(_c("surface_sel") if is_cur else _c("surface_alt"), _c("accent_top") if is_cur else _c("border"), 2 if is_cur else 1, 4, 10))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var tag: String = " [AKTIF]" if is_cur else (" [SUDAH LEWAT]" if is_owned else "")
		vb.add_child(_lbl(tier_info["name"] + tag, 13, _c("accent_ink") if is_cur else _c("ink")))
		var dl := _lbl(tier_info["description"], 12, _c("ink_muted"))
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(dl)
		vb.add_child(_lbl("Biaya %s/hari  |  Ramai %.2fx" % [ItemCatalog.format_rupiah(int(tier_info["daily_cost"])), float(tier_info["spawn_mult"])], 12, _c("ink")))

		if t == GameState.internet_tier + 1:
			var up_p: int = int(tier_info["price"])
			var can_up: bool = GameState.money >= up_p
			var up_b := _gbtn(
				"Upgrade (%s)" % ItemCatalog.format_rupiah(up_p) if can_up else "Saldo Kurang (%s)" % ItemCatalog.format_rupiah(up_p),
				_c("accent_top") if can_up else _c("btn_top"),
				_c("accent_bot") if can_up else _c("btn_bot"),
				_c("ink_on_brand") if can_up else _c("ink_muted")
			)
			up_b.disabled = not can_up
			up_b.custom_minimum_size = Vector2(0, 34)
			up_b.pressed.connect(func():
				if GameState.upgrade_internet():
					_refresh_finance()
					_refresh_topbar()
			)
			vb.add_child(up_b)
		finance_left_vbox.add_child(card)

	finance_right_vbox.add_child(_lbl("BUKU KAS HARIAN", 14, _c("ink")))

	var pln: int = GameState.get_daily_electricity_cost()
	var inet: int = GameState.get_daily_internet_cost()
	var rent: int = GameState.daily_rent
	var total_fixed: int = pln + inet + rent
	var est_after: int = GameState.money - total_fixed

	var ledger := PanelContainer.new()
	ledger.add_theme_stylebox_override("panel", _flat_style(_c("surface_alt"), _c("border"), 1, 4, 10))
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 5)
	ledger.add_child(lvb)

	_ledger_row(lvb, "Omzet Billing Hari Ini", "+" + ItemCatalog.format_rupiah(GameState.today_revenue), _c("accent_ink"))
	_ledger_row(lvb, "Belanja Part & Barang", "-" + ItemCatalog.format_rupiah(GameState.today_expenses), _c("warn_ink"))
	_ledger_row(lvb, "Pelanggan Dilayani / Kabur", "%d / %d" % [GameState.today_customers_served, GameState.today_customers_missed], _c("ink"))
	lvb.add_child(HSeparator.new())
	_ledger_row(lvb, "Listrik PLN (%d PC, %d Pendingin)" % [GameState.stations.size(), GameState.cooling_units.size()], "-" + ItemCatalog.format_rupiah(pln), _c("ink"))
	_ledger_row(lvb, "Langganan Internet", "-" + ItemCatalog.format_rupiah(inet), _c("ink"))
	_ledger_row(lvb, "Sewa Ruko Harian", "-" + ItemCatalog.format_rupiah(rent), _c("ink"))
	lvb.add_child(HSeparator.new())
	_ledger_row(lvb, "Total Tagihan Tutup Hari", "-" + ItemCatalog.format_rupiah(total_fixed), _c("danger_top"))
	_ledger_row(lvb, "Estimasi Kas Akhir", ItemCatalog.format_rupiah(est_after), _c("accent_ink") if est_after >= 0 else _c("danger_top"))
	finance_right_vbox.add_child(ledger)

	var comf_card := PanelContainer.new()
	comf_card.add_theme_stylebox_override("panel", _flat_style(_c("surface_alt"), _c("border"), 1, 4, 10))
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 5)
	comf_card.add_child(cvb)
	var comf: float = GameState.get_room_comfort()
	cvb.add_child(_lbl("Kenyamanan Ruangan: %d%% (Sampah: %d)" % [int(round(comf)), GameState.trash_items.size()], 13, _c("ink")))
	var cbar := ProgressBar.new()
	cbar.min_value = 0.0
	cbar.max_value = 100.0
	cbar.value = comf
	cbar.custom_minimum_size = Vector2(0, 12)
	cvb.add_child(cbar)
	var tip := _lbl("Pasang Kipas Angin / AC Standing dan bersihkan sampah gelas es teh untuk menaikkan rating.", 11, _c("ink_muted"))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cvb.add_child(tip)
	finance_right_vbox.add_child(comf_card)


# --- HELPERS ---

func _surface_panel(stretch: float = 1.0, border_override: Color = Color.TRANSPARENT, border_w: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = stretch
	p.clip_contents = true
	var bc: Color = border_override if border_override.a > 0.01 else _c("border")
	p.add_theme_stylebox_override("panel", _flat_style(_c("surface_bot"), bc, border_w, 5, 10))
	return p


func _vscroll() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	return s


func _format_station_timer(st: Node) -> String:
	if not st.is_occupied:
		return "-"
	if is_instance_valid(st.current_customer) and not st.current_customer.is_playing():
		return "Menuju PC"
	var secs: int = int(ceil(st.remaining_seconds))
	@warning_ignore("integer_division")
	return "%02d:%02d" % [secs / 60, secs % 60]


func _short_part(part_id: String) -> String:
	match part_id:
		"monitor_lcd_19": return "19\" 60Hz"
		"monitor_gaming_27": return "27\" 165Hz"
		"cpu_office": return "i3/1050"
		"cpu_gaming_rgb": return "i7/RTX"
		"periph_std": return "Standar"
		"periph_gaming": return "Mech RGB"
		"chair_plastik": return "Kantor"
		"chair_gaming": return "Gaming"
		_: return "-"


func _chip(parent: Node, text: String, col: Color) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat_style(_c("surface_top"), _c("border"), 1, 3, 5))
	var l := _lbl(text, 12, col)
	p.add_child(l)
	parent.add_child(p)
	return l


func _ledger_row(parent: Node, left_txt: String, right_txt: String, right_col: Color) -> void:
	var hb := HBoxContainer.new()
	var l := _lbl(left_txt, 12, _c("ink"))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hb.add_child(l)
	hb.add_child(_lbl(right_txt, 12, right_col))
	parent.add_child(hb)


func _col_lbl(parent: Node, text: String, min_w: int, col: Color, expand: bool = false) -> Label:
	var l := _lbl(text, 11, col)
	if expand:
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		l.custom_minimum_size = Vector2(min_w, 0)
		l.clip_text = true
	parent.add_child(l)
	return l


func _lbl(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _gbtn(text: String, top_col: Color, bot_col: Color, fg: Color) -> Button:
	var b := Button.new()
	b.text = text
	_apply_gbtn_style(b, top_col, bot_col, fg)
	return b


func _apply_gbtn_style(b: Button, top_col: Color, bot_col: Color, fg: Color) -> void:
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)
	b.add_theme_color_override("font_pressed_color", fg)
	b.add_theme_color_override("font_focus_color", fg)
	b.add_theme_color_override("font_disabled_color", _c("ink_muted"))
	b.add_theme_stylebox_override("normal", _grad_style(top_col, bot_col, 8, 5))
	b.add_theme_stylebox_override("hover", _grad_style(top_col.lightened(0.10), bot_col.lightened(0.08), 8, 5))
	b.add_theme_stylebox_override("pressed", _grad_style(bot_col, top_col.darkened(0.10), 8, 5))
	b.add_theme_stylebox_override("disabled", _flat_style(_c("surface_alt"), _c("border"), 1, 3, 5))
	b.add_theme_stylebox_override("focus", _flat_style(top_col.lightened(0.08), _c("focus"), 2, 3, 5))


func _flat_style(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = border_w
	s.border_width_right = border_w
	s.border_width_top = border_w
	s.border_width_bottom = border_w
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad
	s.content_margin_bottom = pad
	return s

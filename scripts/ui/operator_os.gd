class_name OperatorOS
extends Control

var active_app: String = "billing" # "billing", "shop", "finance"
var pc_filter: String = "all" # "all", "ready", "active", "incomplete"
var shop_category: String = "all"
var selected_station: Node = null
var cart_items: Array[String] = []

# Dynamic UI refs
var status_btn: Button
var kpi_active_lbl: Label
var kpi_rev_lbl: Label
var kpi_cash_lbl: Label
var nav_billing_btn: Button
var nav_shop_btn: Button
var nav_finance_btn: Button
var taskbar_clock_lbl: Label

var page_billing: Control
var page_shop: Control
var page_finance: Control

var pc_grid: GridContainer
var queue_vbox: VBoxContainer
var tx_log_vbox: VBoxContainer
var selected_pc_hint: Label

var shop_grid: GridContainer
var cart_vbox: VBoxContainer
var cart_total_lbl: Label
var cart_checkout_btn: Button

var finance_left_vbox: VBoxContainer
var finance_right_vbox: VBoxContainer

var _refresh_accum: float = 0.0


func _ready() -> void:
	visible = false
	_build_desktop_ui()
	EventBus.operator_os_requested.connect(_on_toggle_requested)
	EventBus.money_changed.connect(func(_m, _d): _refresh_topbar())
	EventBus.shop_open_changed.connect(func(_o): _refresh_topbar())
	EventBus.queue_changed.connect(_on_live_data_changed)
	EventBus.stations_changed.connect(_on_live_data_changed)
	EventBus.internet_upgraded.connect(func(_t): _refresh_finance())
	EventBus.time_updated.connect(func(_h, _m, _n): _refresh_taskbar())


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_accum += delta
	if _refresh_accum >= 0.5:
		_refresh_accum = 0.0
		_refresh_topbar()
		_refresh_taskbar()
		if active_app == "billing":
			_refresh_billing()
		elif active_app == "finance":
			_refresh_finance()


func _on_live_data_changed() -> void:
	if not visible:
		return
	_refresh_topbar()
	if active_app == "billing":
		_refresh_billing()


func _on_toggle_requested(open: bool) -> void:
	if not open and not visible:
		return
	visible = open
	GameState.set_ui_open(open)
	if open:
		_switch_app(active_app)
		_refresh_topbar()
		_refresh_taskbar()


func _switch_app(app_id: String) -> void:
	active_app = app_id
	page_billing.visible = (app_id == "billing")
	page_shop.visible = (app_id == "shop")
	page_finance.visible = (app_id == "finance")
	_style_nav_buttons()
	if app_id == "billing":
		_refresh_billing()
	elif app_id == "shop":
		_refresh_shop()
		_refresh_cart()
	elif app_id == "finance":
		_refresh_finance()


# --- UI CONSTRUCTION ---

func _build_desktop_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.07, 0.78)
	add_child(backdrop)

	# Monitor Frame Window
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 36
	frame.offset_right = -36
	frame.offset_top = 24
	frame.offset_bottom = -24
	frame.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.11, 0.16, 0.99), Color(0.20, 0.34, 0.48), 2, 10, 0))
	add_child(frame)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 0)
	frame.add_child(root_vbox)

	# 1. WINDOW TITLEBAR (Real Windows Billing App Header)
	var titlebar := PanelContainer.new()
	titlebar.add_theme_stylebox_override("panel", _make_box_style(Color(0.07, 0.14, 0.25), Color.TRANSPARENT, 0, 0, 10))
	root_vbox.add_child(titlebar)

	var tb_hbox := HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 14)
	titlebar.add_child(tb_hbox)

	var app_title := _lbl("BILLINGINDO PRO v4.2  —  SERVER OPERATOR KASIR", 17, Color(0.92, 0.96, 1.0))
	tb_hbox.add_child(app_title)

	var tb_sp := Control.new()
	tb_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(tb_sp)

	status_btn = Button.new()
	status_btn.custom_minimum_size = Vector2(185, 34)
	status_btn.pressed.connect(func(): GameState.set_shop_open(not GameState.is_shop_open))
	tb_hbox.add_child(status_btn)

	var close_btn := _styled_btn("✕ Keluar PC [ESC]", Color(0.62, 0.16, 0.16), Color(0.76, 0.22, 0.22))
	close_btn.custom_minimum_size = Vector2(150, 34)
	close_btn.pressed.connect(func(): EventBus.operator_os_requested.emit(false))
	tb_hbox.add_child(close_btn)

	# 2. RIBBON / NAVIGATION BAR + KPI PILLS
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", _make_box_style(Color(0.11, 0.16, 0.23), Color(0.18, 0.26, 0.36), 1, 0, 10))
	root_vbox.add_child(ribbon)

	var rib_hbox := HBoxContainer.new()
	rib_hbox.add_theme_constant_override("separation", 10)
	ribbon.add_child(rib_hbox)

	nav_billing_btn = Button.new()
	nav_billing_btn.custom_minimum_size = Vector2(190, 38)
	nav_billing_btn.pressed.connect(func(): _switch_app("billing"))
	rib_hbox.add_child(nav_billing_btn)

	nav_shop_btn = Button.new()
	nav_shop_btn.custom_minimum_size = Vector2(215, 38)
	nav_shop_btn.pressed.connect(func(): _switch_app("shop"))
	rib_hbox.add_child(nav_shop_btn)

	nav_finance_btn = Button.new()
	nav_finance_btn.custom_minimum_size = Vector2(180, 38)
	nav_finance_btn.pressed.connect(func(): _switch_app("finance"))
	rib_hbox.add_child(nav_finance_btn)

	var rib_sp := Control.new()
	rib_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rib_hbox.add_child(rib_sp)

	kpi_active_lbl = _make_kpi_pill(rib_hbox, "PC Aktif: 0/0", Color(0.55, 0.88, 1.0))
	kpi_rev_lbl = _make_kpi_pill(rib_hbox, "Omzet: Rp 0", Color(0.42, 0.96, 0.60))
	kpi_cash_lbl = _make_kpi_pill(rib_hbox, "Kas: Rp 4.000.000", Color(1.0, 0.86, 0.28))

	# 3. MAIN WORKSPACE AREA
	var workspace := MarginContainer.new()
	workspace.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workspace.add_theme_constant_override("margin_left", 14)
	workspace.add_theme_constant_override("margin_right", 14)
	workspace.add_theme_constant_override("margin_top", 12)
	workspace.add_theme_constant_override("margin_bottom", 12)
	root_vbox.add_child(workspace)

	_build_billing_page(workspace)
	_build_shop_page(workspace)
	_build_finance_page(workspace)

	# 4. BOTTOM DESKTOP TASKBAR
	var taskbar := PanelContainer.new()
	taskbar.add_theme_stylebox_override("panel", _make_box_style(Color(0.05, 0.08, 0.13), Color(0.16, 0.22, 0.30), 1, 0, 8))
	root_vbox.add_child(taskbar)

	var task_hbox := HBoxContainer.new()
	taskbar.add_child(task_hbox)
	task_hbox.add_child(_lbl("⊞ WarnetOS Desktop  |  Tips: Klik kartu PC Kosong untuk memilih bilik tujuan secara manual, atau klik tombol hijau 1-Klik.", 13, Color(0.68, 0.78, 0.88)))
	var tsp := Control.new()
	tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	task_hbox.add_child(tsp)
	taskbar_clock_lbl = _lbl("Hari 1 | 08:00 WIB | Rating 3.2", 13, Color(0.86, 0.92, 0.98))
	task_hbox.add_child(taskbar_clock_lbl)


func _build_billing_page(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	parent.add_child(split)
	page_billing = split

	# LEFT 62%: PC CLIENT MONITOR GRID
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.55
	left_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.14), Color(0.18, 0.26, 0.36), 1, 8, 12))
	split.add_child(left_panel)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", 10)
	left_panel.add_child(left_vb)

	var fbar := HBoxContainer.new()
	fbar.add_theme_constant_override("separation", 8)
	left_vb.add_child(fbar)
	fbar.add_child(_lbl("MONITOR CLIENT BILIK PC", 15, Color(0.95, 0.88, 0.36)))
	var fsp := Control.new()
	fsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fbar.add_child(fsp)

	for f in [["all", "Semua"], ["ready", "Kosong"], ["active", "Aktif"], ["incomplete", "Perlu Rakit"]]:
		var fb := _styled_btn(f[1], Color(0.16, 0.22, 0.31), Color(0.22, 0.32, 0.46))
		var key: String = f[0]
		fb.pressed.connect(func():
			pc_filter = key
			_refresh_billing()
		)
		fbar.add_child(fb)

	selected_pc_hint = _lbl("Target PC otomatis (klik kartu PC Kosong untuk memilih manual)", 13, Color(0.66, 0.80, 0.92))
	left_vb.add_child(selected_pc_hint)

	var pc_scroll := ScrollContainer.new()
	pc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_vb.add_child(pc_scroll)

	pc_grid = GridContainer.new()
	pc_grid.columns = 2
	pc_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc_grid.add_theme_constant_override("h_separation", 10)
	pc_grid.add_theme_constant_override("v_separation", 10)
	pc_scroll.add_child(pc_grid)

	# RIGHT 38%: CASHIER QUEUE + LIVE TRANSACTION LOG
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 1.0
	right_vb.add_theme_constant_override("separation", 12)
	split.add_child(right_vb)

	# Top Right: Queue Drawer
	var q_panel := PanelContainer.new()
	q_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q_panel.size_flags_stretch_ratio = 1.35
	q_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.14), Color(0.20, 0.38, 0.32), 1, 8, 12))
	right_vb.add_child(q_panel)

	var q_inner := VBoxContainer.new()
	q_inner.add_theme_constant_override("separation", 8)
	q_panel.add_child(q_inner)
	q_inner.add_child(_lbl("LOKET KASIR — ANTREAN PELANGGAN", 15, Color(0.38, 0.96, 0.65)))

	var q_scroll := ScrollContainer.new()
	q_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q_inner.add_child(q_scroll)
	queue_vbox = VBoxContainer.new()
	queue_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_vbox.add_theme_constant_override("separation", 10)
	q_scroll.add_child(queue_vbox)

	# Bottom Right: Live Receipt / Transaction Log
	var log_panel := PanelContainer.new()
	log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_panel.size_flags_stretch_ratio = 0.85
	log_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.05, 0.08, 0.12), Color(0.18, 0.24, 0.34), 1, 8, 12))
	right_vb.add_child(log_panel)

	var log_inner := VBoxContainer.new()
	log_inner.add_theme_constant_override("separation", 6)
	log_panel.add_child(log_inner)
	log_inner.add_child(_lbl("RIWAYAT TRANSAKSI KASIR HARI INI", 14, Color(0.84, 0.90, 0.96)))

	var log_scroll := ScrollContainer.new()
	log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_inner.add_child(log_scroll)
	tx_log_vbox = VBoxContainer.new()
	tx_log_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tx_log_vbox.add_theme_constant_override("separation", 4)
	log_scroll.add_child(tx_log_vbox)


func _build_shop_page(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	split.visible = false
	parent.add_child(split)
	page_shop = split

	# LEFT: Marketplace Catalog
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.85
	left_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.14), Color(0.18, 0.28, 0.38), 1, 8, 12))
	split.add_child(left_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 10)
	left_panel.add_child(lvb)

	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", _make_box_style(Color(0.08, 0.22, 0.18), Color(0.18, 0.56, 0.42), 1, 6, 8))
	banner.add_child(_lbl("TOKONET.ID — Beli per-part! Taruh 1 Meja Bilik di lantai, lalu pasang Monitor + CPU + Keyboard/Mouse + Kursi di atas mejanya.", 13, Color(0.84, 0.98, 0.90)))
	lvb.add_child(banner)

	var cat_row := HFlowContainer.new()
	cat_row.add_theme_constant_override("h_separation", 6)
	cat_row.add_theme_constant_override("v_separation", 6)
	lvb.add_child(cat_row)

	for tab in ItemCatalog.CATEGORY_TABS:
		var cbtn := _styled_btn(tab["label"], Color(0.15, 0.22, 0.32), Color(0.22, 0.34, 0.48))
		var cid: String = tab["id"]
		cbtn.pressed.connect(func():
			shop_category = cid
			_refresh_shop()
		)
		cat_row.add_child(cbtn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lvb.add_child(scroll)

	shop_grid = GridContainer.new()
	shop_grid.columns = 2
	shop_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_grid.add_theme_constant_override("h_separation", 10)
	shop_grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(shop_grid)

	# RIGHT: Shopping Cart & Quick Assembly Presets
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_stretch_ratio = 0.95
	right_panel.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.14), Color(0.24, 0.46, 0.36), 1, 8, 12))
	split.add_child(right_panel)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 10)
	right_panel.add_child(rvb)
	rvb.add_child(_lbl("KERANJANG BELANJA", 16, Color(0.45, 0.95, 0.72)))

	# Quick Fill Cart Presets (still delivers 4 separate physical part boxes!)
	var preset_lbl := _lbl("Isi Cepat 4 Part PC (Tetap dirakit manual per-part):", 12, Color(0.72, 0.80, 0.88))
	rvb.add_child(preset_lbl)
	var pr_row := HBoxContainer.new()
	pr_row.add_theme_constant_override("separation", 6)
	rvb.add_child(pr_row)

	var p_std := _styled_btn("+ 4 Part Standar", Color(0.15, 0.32, 0.48), Color(0.20, 0.42, 0.62))
	p_std.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_std.pressed.connect(func():
		for id in ["monitor_lcd_19", "cpu_office", "periph_std", "chair_plastik"]:
			cart_items.append(id)
		_refresh_cart()
		_refresh_topbar()
	)
	pr_row.add_child(p_std)

	var p_gam := _styled_btn("+ 4 Part Gaming", Color(0.36, 0.18, 0.54), Color(0.48, 0.24, 0.70))
	p_gam.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p_gam.pressed.connect(func():
		for id in ["monitor_gaming_27", "cpu_gaming_rgb", "periph_gaming", "chair_gaming"]:
			cart_items.append(id)
		_refresh_cart()
		_refresh_topbar()
	)
	pr_row.add_child(p_gam)

	var c_scroll := ScrollContainer.new()
	c_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_child(c_scroll)
	cart_vbox = VBoxContainer.new()
	cart_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cart_vbox.add_theme_constant_override("separation", 6)
	c_scroll.add_child(cart_vbox)

	cart_total_lbl = _lbl("Total: Rp 0", 18, Color(1.0, 0.88, 0.28))
	rvb.add_child(cart_total_lbl)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	rvb.add_child(act_row)

	var clear_btn := _styled_btn("Kosongkan", Color(0.32, 0.16, 0.18), Color(0.46, 0.22, 0.24))
	clear_btn.pressed.connect(func():
		cart_items.clear()
		_refresh_cart()
		_refresh_topbar()
	)
	act_row.add_child(clear_btn)

	cart_checkout_btn = _styled_btn("Checkout & Kirim Kurir", Color(0.10, 0.52, 0.28), Color(0.14, 0.66, 0.36))
	cart_checkout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cart_checkout_btn.custom_minimum_size = Vector2(0, 42)
	cart_checkout_btn.pressed.connect(func():
		if GameState.order_cart(cart_items):
			cart_items.clear()
			_refresh_cart()
			_refresh_topbar()
	)
	act_row.add_child(cart_checkout_btn)


func _build_finance_page(parent: Control) -> void:
	var split := HBoxContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	split.visible = false
	parent.add_child(split)
	page_finance = split

	var lp := PanelContainer.new()
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.14), Color(0.18, 0.28, 0.40), 1, 8, 14))
	split.add_child(lp)
	finance_left_vbox = VBoxContainer.new()
	finance_left_vbox.add_theme_constant_override("separation", 12)
	lp.add_child(finance_left_vbox)

	var rp := PanelContainer.new()
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rp.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.09, 0.14), Color(0.18, 0.28, 0.40), 1, 8, 14))
	split.add_child(rp)
	finance_right_vbox = VBoxContainer.new()
	finance_right_vbox.add_theme_constant_override("separation", 12)
	rp.add_child(finance_right_vbox)


# --- LIVE REFRESHERS ---

func _refresh_topbar() -> void:
	var is_open: bool = GameState.is_shop_open
	status_btn.text = "● WARNET BUKA" if is_open else "● WARNET TUTUP (Klik Buka)"
	var s_col: Color = Color(0.12, 0.56, 0.28) if is_open else Color(0.68, 0.18, 0.18)
	var s_hov: Color = Color(0.16, 0.68, 0.34) if is_open else Color(0.80, 0.24, 0.24)
	status_btn.add_theme_stylebox_override("normal", _make_box_style(s_col, Color.TRANSPARENT, 0, 6, 6))
	status_btn.add_theme_stylebox_override("hover", _make_box_style(s_hov, Color.TRANSPARENT, 0, 6, 6))

	var q_cnt: int = GameState.waiting_customers.size()
	nav_billing_btn.text = "Billing Explorer" + ("  [%d Antre]" % q_cnt if q_cnt > 0 else "")
	nav_shop_btn.text = "TokoNet.id (Part PC)" + ("  [%d]" % cart_items.size() if not cart_items.is_empty() else "")
	nav_finance_btn.text = "ISP & Keuangan"

	kpi_active_lbl.text = "PC Aktif: %d / %d" % [GameState.get_active_station_count(), GameState.get_complete_station_count()]
	kpi_rev_lbl.text = "Omzet: " + ItemCatalog.format_rupiah(GameState.today_revenue)
	kpi_cash_lbl.text = "Kas: " + ItemCatalog.format_rupiah(GameState.money)


func _refresh_taskbar() -> void:
	taskbar_clock_lbl.text = "Hari %d  |  %s WIB  |  Rating %.1f/5  |  Nyaman %d%%" % [
		GameState.day,
		TimeManager.get_time_string(),
		GameState.rating,
		int(round(GameState.get_room_comfort())),
	]


func _style_nav_buttons() -> void:
	var pairs: Array = [
		[nav_billing_btn, "billing"],
		[nav_shop_btn, "shop"],
		[nav_finance_btn, "finance"],
	]
	for p in pairs:
		var btn: Button = p[0]
		var is_cur: bool = (active_app == p[1])
		var bg: Color = Color(0.14, 0.44, 0.36) if is_cur else Color(0.14, 0.19, 0.28)
		var border: Color = Color(0.32, 0.92, 0.72) if is_cur else Color(0.22, 0.28, 0.38)
		btn.add_theme_stylebox_override("normal", _make_box_style(bg, border, 2 if is_cur else 1, 6, 8))
		btn.add_theme_stylebox_override("hover", _make_box_style(bg.lightened(0.12), border, 2 if is_cur else 1, 6, 8))


func _refresh_billing() -> void:
	if is_instance_valid(selected_station) and not selected_station.is_available():
		selected_station = null

	if is_instance_valid(selected_station):
		selected_pc_hint.text = "Target Manual Dipilih: %s (%s/jam) — Klik pelanggan di kanan untuk memasukkan." % [
			selected_station.station_code, ItemCatalog.format_rupiah(selected_station.hourly_rate)
		]
		selected_pc_hint.add_theme_color_override("font_color", Color(0.35, 0.96, 0.75))
	else:
		selected_pc_hint.text = "Mode Otomatis: Klik tombol hijau pada pelanggan (atau klik kartu PC Kosong untuk pilih manual)."
		selected_pc_hint.add_theme_color_override("font_color", Color(0.68, 0.80, 0.92))

	# 1. Populate PC Grid Cards
	for c in pc_grid.get_children():
		c.queue_free()

	if GameState.stations.is_empty():
		pc_grid.add_child(_lbl("Belum ada meja bilik PC. Beli Meja Bilik di TokoNet.id!", 14, Color(0.85, 0.72, 0.45)))
	else:
		for st in GameState.stations:
			if not is_instance_valid(st):
				continue
			if pc_filter == "ready" and not st.is_available():
				continue
			if pc_filter == "active" and not st.is_occupied:
				continue
			if pc_filter == "incomplete" and st.is_complete():
				continue
			pc_grid.add_child(_make_pc_card(st))

	# 2. Populate Cashier Queue
	for c in queue_vbox.get_children():
		c.queue_free()

	var avail_list: Array[Node] = GameState.get_available_stations()
	if GameState.waiting_customers.is_empty():
		var hint: String = "Belum ada pelanggan di depan kasir." if GameState.is_shop_open else "Warnet sedang TUTUP.\nKlik tombol 'WARNET BUKA' di pojok kanan atas untuk mulai menerima pelanggan!"
		var l := _lbl(hint, 14, Color(0.70, 0.78, 0.86))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		queue_vbox.add_child(l)
	else:
		for npc in GameState.waiting_customers:
			if is_instance_valid(npc):
				queue_vbox.add_child(_make_customer_queue_card(npc, avail_list))

	# 3. Populate Cashier Transaction Log
	for c in tx_log_vbox.get_children():
		c.queue_free()

	if GameState.today_transactions.is_empty():
		tx_log_vbox.add_child(_lbl("Belum ada transaksi billing hari ini.", 13, Color(0.56, 0.64, 0.74)))
	else:
		for tx in GameState.today_transactions:
			var row := HBoxContainer.new()
			row.add_child(_lbl("[%s] %s — %s (%s)" % [tx["time"], tx["station"], tx["customer"], tx["label"]], 12, Color(0.82, 0.88, 0.94)))
			var sp := Control.new()
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(sp)
			row.add_child(_lbl("+" + ItemCatalog.format_rupiah(int(tx["amount"])), 12, Color(0.38, 0.95, 0.56)))
			tx_log_vbox.add_child(row)


func _make_pc_card(st: Node) -> PanelContainer:
	var is_sel: bool = (selected_station == st)
	var border_col: Color = Color(0.28, 0.96, 0.82) if is_sel else Color(0.20, 0.28, 0.38)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.14, 0.20), border_col, 2 if is_sel else 1, 8, 0))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	card.add_child(vb)

	# Colored Header Strip (Green = Active, Blue = Ready, Orange = Incomplete)
	var head_col: Color = Color(0.58, 0.30, 0.08)
	var status_txt: String = "PERLU RAKIT"
	if st.is_occupied:
		head_col = Color(0.10, 0.46, 0.26)
		status_txt = st.get_status_text()
	elif st.is_complete():
		head_col = Color(0.12, 0.32, 0.56)
		status_txt = "READY"

	var header := PanelContainer.new()
	header.add_theme_stylebox_override("panel", _make_box_style(head_col, Color.TRANSPARENT, 0, 6, 8))
	vb.add_child(header)
	var hh := HBoxContainer.new()
	header.add_child(hh)
	hh.add_child(_lbl("%s  [%s]" % [st.station_code, st.get_spec_badge()], 14, Color(1.0, 1.0, 1.0)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hh.add_child(sp)
	hh.add_child(_lbl(status_txt, 13, Color(0.95, 0.98, 1.0)))

	# Body
	var body_m := MarginContainer.new()
	body_m.add_theme_constant_override("margin_left", 10)
	body_m.add_theme_constant_override("margin_right", 10)
	body_m.add_theme_constant_override("margin_top", 8)
	body_m.add_theme_constant_override("margin_bottom", 8)
	vb.add_child(body_m)
	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 6)
	body_m.add_child(bvb)

	if not st.is_complete():
		var miss: String = ", ".join(st.get_missing_part_names())
		var ml := _lbl("Kurang part: " + miss, 13, Color(1.0, 0.68, 0.32))
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bvb.add_child(ml)
		var go_shop := _styled_btn("Beli Part di TokoNet.id →", Color(0.24, 0.34, 0.48), Color(0.32, 0.44, 0.62))
		go_shop.pressed.connect(func(): _switch_app("shop"))
		bvb.add_child(go_shop)
	elif st.is_occupied:
		var cname: String = st.current_customer.customer_name if is_instance_valid(st.current_customer) else "Pelanggan"
		var pkg_lbl: String = st.current_package.get("label", "Billing")
		bvb.add_child(_lbl("%s  •  %s  (%s/jam)" % [cname, pkg_lbl, ItemCatalog.format_rupiah(st.hourly_rate)], 13, Color(0.90, 0.96, 1.0)))

		var pbar := ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = 100.0
		pbar.value = st.get_time_ratio() * 100.0
		pbar.show_percentage = false
		pbar.custom_minimum_size = Vector2(0, 10)
		bvb.add_child(pbar)

		var act := HBoxContainer.new()
		act.add_theme_constant_override("separation", 6)
		bvb.add_child(act)
		var add_btn := _styled_btn("+1 Jam", Color(0.12, 0.44, 0.34), Color(0.16, 0.56, 0.44))
		add_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_btn.pressed.connect(GameState.add_extra_time_to_station.bind(st))
		act.add_child(add_btn)

		var stop_btn := _styled_btn("Stop Paksa", Color(0.54, 0.16, 0.16), Color(0.68, 0.22, 0.22))
		stop_btn.pressed.connect(st.force_stop_billing)
		act.add_child(stop_btn)
	else:
		bvb.add_child(_lbl("Tarif: %s / Jam  •  Listrik %s/hari" % [ItemCatalog.format_rupiah(st.hourly_rate), ItemCatalog.format_rupiah(st.daily_power_cost)], 13, Color(0.84, 0.90, 0.96)))
		var parts_summary := _lbl(
			"Mon: %s | CPU: %s" % [_short_part_name(st.installed_monitor), _short_part_name(st.installed_cpu)],
			12, Color(0.62, 0.72, 0.82)
		)
		bvb.add_child(parts_summary)
		var sel_btn := _styled_btn("✓ Terpilih untuk Transaksi" if is_sel else "Pilih PC Ini", Color(0.14, 0.48, 0.42) if is_sel else Color(0.16, 0.24, 0.36), Color(0.20, 0.58, 0.50))
		sel_btn.pressed.connect(func():
			selected_station = null if is_sel else st
			_refresh_billing()
		)
		bvb.add_child(sel_btn)

	return card


func _make_customer_queue_card(npc: Node, avail_list: Array[Node]) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.15, 0.22), Color(0.24, 0.36, 0.48), 1, 8, 10))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var top := HBoxContainer.new()
	vb.add_child(top)
	top.add_child(_lbl("%s (%s)" % [npc.customer_name, npc.archetype], 15, Color(1.0, 0.96, 0.82)))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	top.add_child(_lbl("%dd" % int(ceil(npc.wait_timer)), 13, Color(1.0, 0.82, 0.30) if npc.wait_timer > 15.0 else Color(1.0, 0.38, 0.32)))

	var pref_txt: String = "  •  ★ Minat PC Gaming" if npc.prefer_gaming else ""
	vb.add_child(_lbl("Pesanan: %s%s" % [npc.requested_package["label"], pref_txt], 13, Color(0.76, 0.90, 1.0)))

	# Patience Bar
	var wbar := ProgressBar.new()
	wbar.min_value = 0.0
	wbar.max_value = npc.max_wait_timer
	wbar.value = npc.wait_timer
	wbar.show_percentage = false
	wbar.custom_minimum_size = Vector2(0, 6)
	vb.add_child(wbar)

	if avail_list.is_empty():
		vb.add_child(_lbl("Semua bilik PC lengkap sedang penuh!", 13, Color(1.0, 0.44, 0.38)))
	else:
		var target_st: Node = selected_station if (is_instance_valid(selected_station) and selected_station.is_available()) else GameState.find_best_station_for(npc.prefer_gaming)
		var price: int = ItemCatalog.calculate_package_price(target_st.hourly_rate, npc.requested_package)
		var main_btn := _styled_btn(
			"⚡ Terima & Masuk %s (+%s)" % [target_st.station_code, ItemCatalog.format_rupiah(price)],
			Color(0.10, 0.54, 0.28),
			Color(0.15, 0.68, 0.36)
		)
		main_btn.custom_minimum_size = Vector2(0, 36)
		main_btn.pressed.connect(GameState.assign_customer_to_station.bind(npc, target_st))
		vb.add_child(main_btn)

		if avail_list.size() > 1:
			var alt_row := HFlowContainer.new()
			alt_row.add_theme_constant_override("h_separation", 6)
			vb.add_child(alt_row)
			for st in avail_list:
				if st == target_st:
					continue
				var ap: int = ItemCatalog.calculate_package_price(st.hourly_rate, npc.requested_package)
				var ab := _styled_btn("%s (+%s)" % [st.station_code, ItemCatalog.format_rupiah(ap)], Color(0.16, 0.24, 0.34), Color(0.24, 0.36, 0.50))
				ab.pressed.connect(GameState.assign_customer_to_station.bind(npc, st))
				alt_row.add_child(ab)

	return card


func _refresh_shop() -> void:
	for c in shop_grid.get_children():
		c.queue_free()

	for item_id in ItemCatalog.ITEMS.keys():
		var item: Dictionary = ItemCatalog.ITEMS[item_id]
		if shop_category != "all" and item["category"] != shop_category:
			continue

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.14, 0.20), Color(0.20, 0.30, 0.42), 1, 8, 12))

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var badge_txt: String = "PART BILIK (%s)" % ItemCatalog.get_slot_name(item["slot"]).to_upper() if item["place_mode"] == "slot" else "FURNITUR LANTAI"
		var badge_col: Color = Color(0.45, 0.88, 1.0) if item["place_mode"] == "slot" else Color(1.0, 0.82, 0.35)
		vb.add_child(_lbl(badge_txt, 11, badge_col))

		vb.add_child(_lbl(item["name"], 15, Color(0.98, 0.98, 1.0)))
		vb.add_child(_lbl(ItemCatalog.format_rupiah(int(item["price"])), 17, Color(1.0, 0.88, 0.26)))

		var stats_line: String = ""
		if int(item.get("rate_bonus", 0)) > 0:
			stats_line += "+Tarif %s/jam  |  " % ItemCatalog.format_rupiah(int(item["rate_bonus"]))
		if float(item.get("comfort_bonus", 0.0)) > 0.0:
			stats_line += "+%d%% Nyaman  |  " % int(item["comfort_bonus"])
		stats_line += "PLN %s/hari" % ItemCatalog.format_rupiah(int(item["daily_power_cost"]))
		vb.add_child(_lbl(stats_line, 12, Color(0.56, 0.92, 0.72)))

		var desc := _lbl(item["description"], 12, Color(0.74, 0.80, 0.88))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(desc)

		var btn_row := HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 6)
		vb.add_child(btn_row)

		var captured_id: String = item_id
		var add_cart := _styled_btn("+ Keranjang", Color(0.14, 0.34, 0.54), Color(0.20, 0.46, 0.72))
		add_cart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_cart.pressed.connect(func():
			cart_items.append(captured_id)
			_refresh_cart()
			_refresh_topbar()
		)
		btn_row.add_child(add_cart)

		var buy_now := _styled_btn("Beli Cepat", Color(0.12, 0.50, 0.28), Color(0.16, 0.64, 0.36))
		buy_now.pressed.connect(func():
			if GameState.order_item(captured_id):
				_refresh_topbar()
		)
		btn_row.add_child(buy_now)

		shop_grid.add_child(card)


func _refresh_cart() -> void:
	for c in cart_vbox.get_children():
		c.queue_free()

	var total: int = 0
	if cart_items.is_empty():
		cart_vbox.add_child(_lbl("Keranjang kosong.\nTambahkan Meja / Monitor / CPU / KB+Mouse / Kursi untuk kirim sekaligus!", 13, Color(0.64, 0.74, 0.84)))
	else:
		for i in range(cart_items.size()):
			var id: String = cart_items[i]
			var item: Dictionary = ItemCatalog.get_item(id)
			total += int(item.get("price", 0))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var nm := _lbl(item.get("name", id), 13, Color(0.92, 0.96, 1.0))
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			row.add_child(nm)
			row.add_child(_lbl(ItemCatalog.format_rupiah(int(item.get("price", 0))), 12, Color(1.0, 0.88, 0.34)))
			var del_b := _styled_btn("✕", Color(0.45, 0.14, 0.16), Color(0.64, 0.20, 0.22))
			var idx: int = i
			del_b.pressed.connect(func():
				cart_items.remove_at(idx)
				_refresh_cart()
				_refresh_topbar()
			)
			row.add_child(del_b)
			cart_vbox.add_child(row)

	cart_total_lbl.text = "Total (%d paket): %s" % [cart_items.size(), ItemCatalog.format_rupiah(total)]
	cart_checkout_btn.disabled = cart_items.is_empty()


func _refresh_finance() -> void:
	for c in finance_left_vbox.get_children():
		c.queue_free()
	for c in finance_right_vbox.get_children():
		c.queue_free()

	finance_left_vbox.add_child(_lbl("MANAJEMEN KONEKSI INTERNET (ISP)", 16, Color(0.42, 0.90, 1.0)))
	for tier_info in ItemCatalog.INTERNET_TIERS:
		var t: int = int(tier_info["tier"])
		var is_cur: bool = (t == GameState.internet_tier)
		var is_owned: bool = (t <= GameState.internet_tier)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _make_box_style(Color(0.10, 0.16, 0.24), Color(0.28, 0.88, 0.62) if is_cur else Color(0.20, 0.28, 0.38), 2 if is_cur else 1, 8, 12))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var status_tag: String = "  [AKTIF SEKARANG]" if is_cur else ("  [SUDAH LEWAT]" if is_owned else "")
		vb.add_child(_lbl(tier_info["name"] + status_tag, 15, Color(0.45, 0.96, 0.72) if is_cur else Color(0.95, 0.96, 1.0)))
		vb.add_child(_lbl(tier_info["description"], 13, Color(0.76, 0.84, 0.92)))
		vb.add_child(_lbl("Tagihan Harian: %s/hari  •  Ramai Pelanggan: %.2fx" % [ItemCatalog.format_rupiah(int(tier_info["daily_cost"])), float(tier_info["spawn_mult"])], 12, Color(0.98, 0.88, 0.36)))

		if t == GameState.internet_tier + 1:
			var up := _styled_btn("Upgrade Sekarang — Biaya Pasang " + ItemCatalog.format_rupiah(int(tier_info["price"])), Color(0.12, 0.50, 0.30), Color(0.16, 0.64, 0.38))
			up.pressed.connect(func():
				if GameState.upgrade_internet():
					_refresh_finance()
					_refresh_topbar()
			)
			vb.add_child(up)
		finance_left_vbox.add_child(card)

	# Right: Operational Finances & Comfort Breakdown
	finance_right_vbox.add_child(_lbl("LAPORAN OPERASIONAL & KENYAMANAN RUKO", 16, Color(1.0, 0.88, 0.32)))

	var pln: int = GameState.get_daily_electricity_cost()
	var inet: int = GameState.get_daily_internet_cost()
	var rent: int = GameState.daily_rent
	var total_fixed: int = pln + inet + rent

	var sum_card := PanelContainer.new()
	sum_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.13, 0.19), Color(0.22, 0.30, 0.42), 1, 8, 14))
	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 8)
	sum_card.add_child(svb)

	svb.add_child(_lbl("Pendapatan Billing Hari Ini : +%s" % ItemCatalog.format_rupiah(GameState.today_revenue), 15, Color(0.38, 0.96, 0.56)))
	svb.add_child(_lbl("Belanja Hardware Hari Ini   : -%s" % ItemCatalog.format_rupiah(GameState.today_expenses), 14, Color(0.95, 0.72, 0.40)))
	svb.add_child(_lbl("Pelanggan Dilayani / Kabur  : %d / %d" % [GameState.today_customers_served, GameState.today_customers_missed], 14, Color(0.86, 0.92, 0.98)))
	svb.add_child(HSeparator.new())
	svb.add_child(_lbl("Estimasi Tagihan Tutup Hari (dibayar saat tidur):", 14, Color(1.0, 0.86, 0.34)))
	svb.add_child(_lbl("  • Listrik PLN (%d Bilik, %d Pendingin) : %s" % [GameState.stations.size(), GameState.cooling_units.size(), ItemCatalog.format_rupiah(pln)], 13, Color(0.86, 0.90, 0.95)))
	svb.add_child(_lbl("  • Langganan Internet ISP               : %s" % ItemCatalog.format_rupiah(inet), 13, Color(0.86, 0.90, 0.95)))
	svb.add_child(_lbl("  • Sewa Ruko Harian                     : %s" % ItemCatalog.format_rupiah(rent), 13, Color(0.86, 0.90, 0.95)))
	svb.add_child(_lbl("Total Biaya Tetap Harian                 : %s" % ItemCatalog.format_rupiah(total_fixed), 15, Color(1.0, 0.48, 0.42)))
	finance_right_vbox.add_child(sum_card)

	var comf_card := PanelContainer.new()
	comf_card.add_theme_stylebox_override("panel", _make_box_style(Color(0.09, 0.13, 0.19), Color(0.22, 0.36, 0.46), 1, 8, 14))
	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 8)
	comf_card.add_child(cvb)
	var comf: float = GameState.get_room_comfort()
	cvb.add_child(_lbl("Indeks Kenyamanan Ruangan: %d%% (Sampah di ruangan: %d)" % [int(round(comf)), GameState.trash_items.size()], 14, Color(0.55, 0.90, 1.0)))
	var cbar := ProgressBar.new()
	cbar.min_value = 0.0
	cbar.max_value = 100.0
	cbar.value = comf
	cbar.custom_minimum_size = Vector2(0, 16)
	cvb.add_child(cbar)
	cvb.add_child(_lbl("Tips: Pasang Kipas Angin / AC Standing dan rajin bersihkan sampah gelas es teh agar rating warnet naik cepat!", 12, Color(0.72, 0.82, 0.90)))
	finance_right_vbox.add_child(comf_card)


# --- STYLING HELPERS ---

func _short_part_name(part_id: String) -> String:
	match part_id:
		"monitor_lcd_19":
			return "19\" 60Hz"
		"monitor_gaming_27":
			return "27\" 165Hz"
		"cpu_office":
			return "i3/1050"
		"cpu_gaming_rgb":
			return "i7/RTX RGB"
		_:
			return "-"


func _make_kpi_pill(parent: Node, text: String, col: Color) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _make_box_style(Color(0.06, 0.10, 0.16), Color(0.22, 0.30, 0.42), 1, 6, 6))
	var l := _lbl(text, 14, col)
	p.add_child(l)
	parent.add_child(p)
	return l


func _lbl(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _styled_btn(text: String, bg: Color, hover_bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_stylebox_override("normal", _make_box_style(bg, Color(1, 1, 1, 0.12), 1, 6, 6))
	b.add_theme_stylebox_override("hover", _make_box_style(hover_bg, Color(1, 1, 1, 0.25), 1, 6, 6))
	b.add_theme_stylebox_override("pressed", _make_box_style(bg.darkened(0.15), Color(1, 1, 1, 0.25), 1, 6, 6))
	return b


func _make_box_style(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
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

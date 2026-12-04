class_name DaySummaryUI
extends Control

var title_label: Label
var body_label: Label
var profit_label: Label


func _ready() -> void:
	visible = false
	_build_ui()
	EventBus.day_ended.connect(_on_day_ended)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.06, 0.85)
	add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 420)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.09, 0.13, 0.19, 0.98)
	st.border_width_left = 3
	st.border_width_right = 3
	st.border_width_top = 3
	st.border_width_bottom = 3
	st.border_color = Color(0.95, 0.78, 0.22)
	st.corner_radius_top_left = 12
	st.corner_radius_top_right = 12
	st.corner_radius_bottom_left = 12
	st.corner_radius_bottom_right = 12
	st.content_margin_left = 26
	st.content_margin_right = 26
	st.content_margin_top = 24
	st.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", st)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28))
	vb.add_child(title_label)

	body_label = Label.new()
	body_label.add_theme_font_size_override("font_size", 16)
	body_label.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98))
	vb.add_child(body_label)

	profit_label = Label.new()
	profit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	profit_label.add_theme_font_size_override("font_size", 20)
	vb.add_child(profit_label)

	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sp)

	var next_btn := Button.new()
	next_btn.text = "Lanjut Hari Berikutnya ->"
	next_btn.custom_minimum_size = Vector2(240, 48)
	next_btn.pressed.connect(func():
		visible = false
		GameState.start_next_day()
	)
	vb.add_child(next_btn)


func _on_day_ended(s: Dictionary) -> void:
	visible = true
	title_label.text = "REKAP HARIAN — HARI KE-%d" % int(s["day"])
	body_label.text = (
		"Pelanggan Dilayani : %d orang\n" +
		"Pelanggan Kabur    : %d orang\n" +
		"Sampah Dibersihkan : %d buah\n" +
		"Rating Warnet      : %.1f / 5.0\n\n" +
		"Pendapatan Billing : +%s\n" +
		"Tagihan Listrik PLN: -%s\n" +
		"Tagihan Internet   : -%s\n" +
		"Sewa Ruko Harian   : -%s\n" +
		"Saldo Akhir        : %s"
	) % [
		int(s["customers_served"]),
		int(s["customers_missed"]),
		int(s["trash_cleaned"]),
		float(s["rating"]),
		ItemCatalog.format_rupiah(int(s["revenue"])),
		ItemCatalog.format_rupiah(int(s["electricity"])),
		ItemCatalog.format_rupiah(int(s["internet"])),
		ItemCatalog.format_rupiah(int(s["rent"])),
		ItemCatalog.format_rupiah(int(s["ending_balance"])),
	]

	var net: int = int(s["net_profit"])
	profit_label.text = "Laba Bersih Operasional: " + ItemCatalog.format_rupiah(net)
	profit_label.add_theme_color_override("font_color", Color(0.32, 0.96, 0.48) if net >= 0 else Color(1.0, 0.35, 0.30))

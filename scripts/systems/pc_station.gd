@tool
class_name PCStation
extends StaticBody3D

@export_enum("desk_bilik_kayu", "desk_gaming_carbon") var item_id: String = "desk_bilik_kayu":
	set(value):
		item_id = value
		if is_inside_tree() and Engine.is_editor_hint():
			_rebuild_all_visuals()

@export_enum("none", "monitor_lcd_19", "monitor_gaming_27") var installed_monitor: String = "none":
	set(value):
		installed_monitor = value
		if is_inside_tree() and Engine.is_editor_hint():
			_rebuild_all_visuals()

@export_enum("none", "cpu_office", "cpu_gaming_rgb") var installed_cpu: String = "none":
	set(value):
		installed_cpu = value
		if is_inside_tree() and Engine.is_editor_hint():
			_rebuild_all_visuals()

@export_enum("none", "periph_std", "periph_gaming") var installed_peripherals: String = "none":
	set(value):
		installed_peripherals = value
		if is_inside_tree() and Engine.is_editor_hint():
			_rebuild_all_visuals()

@export_enum("none", "chair_plastik", "chair_gaming") var installed_chair: String = "none":
	set(value):
		installed_chair = value
		if is_inside_tree() and Engine.is_editor_hint():
			_rebuild_all_visuals()

var is_ghost_preview: bool = false
var studio_only_part_id: String = ""
var station_code: String = "PC-00"
var pc_tier: int = 1
var spec_score: int = 0
var hourly_rate: int = 4000
var daily_power_cost: int = 0
var comfort_bonus: float = 0.0

var is_occupied: bool = false
var current_customer: Node = null
var current_package: Dictionary = {}
var session_start_time: String = "-"
var remaining_seconds: float = 0.0
var total_seconds: float = 0.0
var paid_amount: int = 0

var visual_root: Node3D
var desk_root: Node3D
var slot_roots: Dictionary = {}
var slot_preview_root: Node3D = null
var _preview_cached_part: String = ""
var screen_mesh: MeshInstance3D = null
var status_label: Label3D
var seat_marker: Marker3D
var approach_marker: Marker3D
var desk_trash_marker: Marker3D


func configure_item(p_item_id: String) -> void:
	item_id = p_item_id


func _ready() -> void:
	if is_ghost_preview:
		if not studio_only_part_id.is_empty():
			_build_studio_single_part(studio_only_part_id)
		else:
			_rebuild_all_visuals()
		return

	_build_collision_and_markers()
	_rebuild_all_visuals()
	if Engine.is_editor_hint():
		station_code = "PC-PREVIEW"
		_recalculate_stats_editor()
		_refresh_display()
		return

	_recalculate_stats()
	station_code = GameState.register_station(self)
	_refresh_display()


func _exit_tree() -> void:
	if Engine.is_editor_hint() or is_ghost_preview:
		return
	GameState.unregister_station(self)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or is_ghost_preview:
		return
	if not is_occupied or GameState.is_ui_open:
		return
	if is_instance_valid(current_customer) and current_customer.is_playing():
		remaining_seconds = maxf(remaining_seconds - delta, 0.0)
		_refresh_display()
		if remaining_seconds <= 0.0:
			_complete_session()


# --- MODULAR PART API ---

func _is_part_empty(val: String) -> bool:
	return val.is_empty() or val == "none"


func get_installed_part(slot_key: String) -> String:
	var raw: String = ""
	match slot_key:
		"monitor":
			raw = installed_monitor
		"cpu":
			raw = installed_cpu
		"peripherals":
			raw = installed_peripherals
		"chair":
			raw = installed_chair
	return "" if _is_part_empty(raw) else raw


func set_installed_part_raw(slot_key: String, part_id: String) -> void:
	var normalized: String = "none" if _is_part_empty(part_id) else part_id
	match slot_key:
		"monitor":
			installed_monitor = normalized
		"cpu":
			installed_cpu = normalized
		"peripherals":
			installed_peripherals = normalized
		"chair":
			installed_chair = normalized


func install_part(part_id: String) -> Dictionary:
	# Returns { "ok": bool, "replaced": String, "reason": String }
	if is_occupied:
		return {"ok": false, "replaced": "", "reason": station_code + " sedang dipakai pelanggan!"}
	var info: Dictionary = ItemCatalog.get_item(part_id)
	if info.is_empty() or info.get("place_mode", "") != "slot":
		return {"ok": false, "replaced": "", "reason": "Barang ini bukan komponen meja PC."}

	var slot_key: String = info["slot"]
	var old_id: String = get_installed_part(slot_key)
	set_installed_part_raw(slot_key, part_id)
	_rebuild_slot_visual(slot_key)
	_recalculate_stats()
	_refresh_display()
	EventBus.stations_changed.emit()
	EventBus.comfort_changed.emit(GameState.get_room_comfort())
	return {"ok": true, "replaced": old_id, "reason": ""}


func is_complete() -> bool:
	return (
		not _is_part_empty(installed_monitor)
		and not _is_part_empty(installed_cpu)
		and not _is_part_empty(installed_peripherals)
		and not _is_part_empty(installed_chair)
	)


func get_missing_part_names() -> PackedStringArray:
	var missing := PackedStringArray()
	if _is_part_empty(installed_monitor):
		missing.append("Monitor")
	if _is_part_empty(installed_cpu):
		missing.append("CPU/PC")
	if _is_part_empty(installed_peripherals):
		missing.append("KB+Mouse")
	if _is_part_empty(installed_chair):
		missing.append("Kursi")
	return missing


func get_spec_badge() -> String:
	if not is_complete():
		return "BELUM LENGKAP"
	if spec_score >= 9:
		return "VIP GAMING"
	if spec_score >= 6:
		return "MID PRO"
	return "STANDAR"


func is_available() -> bool:
	return is_complete() and not is_occupied


func set_slot_highlight(slot_key: String, active: bool, focused: bool = true, preview_part_id: String = "") -> void:
	if not is_instance_valid(slot_preview_root):
		return
	if not active or preview_part_id.is_empty():
		clear_slot_highlights()
		return

	if _preview_cached_part != preview_part_id:
		for c in slot_preview_root.get_children():
			slot_preview_root.remove_child(c)
			c.queue_free()
		_preview_cached_part = preview_part_id
		match slot_key:
			"monitor":
				_build_monitor_visual(slot_preview_root, preview_part_id, true)
			"cpu":
				_build_cpu_visual(slot_preview_root, preview_part_id)
			"peripherals":
				_build_peripherals_visual(slot_preview_root, preview_part_id)
			"chair":
				_build_chair_visual(slot_preview_root, preview_part_id)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	if focused:
		mat.albedo_color = Color(0.10, 0.98, 0.42, 0.56)
		mat.emission = Color(0.10, 0.98, 0.42)
		mat.emission_energy_multiplier = 1.4
	else:
		mat.albedo_color = Color(0.22, 0.78, 1.0, 0.30)
		mat.emission = Color(0.20, 0.72, 1.0)
		mat.emission_energy_multiplier = 0.7

	for mesh_child in slot_preview_root.find_children("*", "MeshInstance3D", true, false):
		(mesh_child as MeshInstance3D).material_override = mat
	slot_preview_root.visible = true


func clear_slot_highlights() -> void:
	if is_instance_valid(slot_preview_root):
		slot_preview_root.visible = false


func _recalculate_stats() -> void:
	var ids: Array[String] = [
		item_id,
		get_installed_part("monitor"),
		get_installed_part("cpu"),
		get_installed_part("peripherals"),
		get_installed_part("chair"),
	]
	var total_rate: int = 0
	var total_power: int = 0
	var total_comfort: float = 0.0
	var total_score: int = 0

	for id in ids:
		if id.is_empty():
			continue
		var info: Dictionary = ItemCatalog.get_item(id)
		if info.is_empty():
			continue
		total_rate += int(info.get("rate_bonus", 0))
		total_power += int(info.get("daily_power_cost", 0))
		total_comfort += float(info.get("comfort_bonus", 0.0))
		total_score += int(info.get("spec_score", 1))

	hourly_rate = maxi(total_rate, 3500)
	daily_power_cost = total_power
	comfort_bonus = total_comfort
	spec_score = total_score
	pc_tier = 2 if spec_score >= 8 else 1


func _recalculate_stats_editor() -> void:
	pc_tier = 2 if (item_id == "desk_gaming_carbon" or installed_cpu == "cpu_gaming_rgb") else 1
	spec_score = 9 if pc_tier >= 2 else 5


# --- BILLING API ---

func start_billing(npc: Node, pkg: Dictionary, price: int) -> void:
	is_occupied = true
	current_customer = npc
	current_package = pkg
	session_start_time = TimeManager.get_time_string()
	total_seconds = float(pkg["real_seconds"])
	remaining_seconds = total_seconds
	paid_amount = price
	_refresh_display()


func extend_billing(extra_seconds: float, extra_paid: int) -> void:
	remaining_seconds += extra_seconds
	total_seconds += extra_seconds
	paid_amount += extra_paid
	_refresh_display()


func force_stop_billing() -> void:
	if not is_occupied:
		return
	_complete_session()


func force_clear() -> void:
	is_occupied = false
	current_customer = null
	current_package = {}
	session_start_time = "-"
	remaining_seconds = 0.0
	total_seconds = 0.0
	_refresh_display()


func _complete_session() -> void:
	var customer_ref: Node = current_customer
	is_occupied = false
	current_customer = null
	current_package = {}
	session_start_time = "-"
	remaining_seconds = 0.0
	total_seconds = 0.0
	_refresh_display()
	EventBus.stations_changed.emit()

	if is_instance_valid(customer_ref):
		if randf() < float(customer_ref.trash_chance):
			_spawn_desk_trash()
		customer_ref.finish_playing(self)


func _spawn_desk_trash() -> void:
	var trash_scene := load("res://scenes/props/trash_item.tscn") as PackedScene
	if trash_scene == null:
		return
	var trash := trash_scene.instantiate() as Node3D
	var props_parent: Node = get_tree().current_scene.get_node_or_null("PlacedProps")
	if props_parent == null:
		props_parent = get_tree().current_scene
	props_parent.add_child(trash)
	trash.global_position = desk_trash_marker.global_position


func get_seat_world_pos() -> Vector3:
	return seat_marker.global_position


func get_approach_world_pos() -> Vector3:
	return approach_marker.global_position


func get_seat_forward_yaw() -> float:
	return global_rotation.y + PI


func get_time_ratio() -> float:
	if total_seconds <= 0.01:
		return 0.0
	return clampf(remaining_seconds / total_seconds, 0.0, 1.0)


func get_status_text() -> String:
	if not is_complete():
		return "BELUM LENGKAP"
	if not is_occupied:
		return "KOSONG / READY"
	if is_instance_valid(current_customer) and not current_customer.is_playing():
		return "MENUJU BILIK..."
	var secs: int = int(ceil(remaining_seconds))
	@warning_ignore("integer_division")
	return "AKTIF (%02d:%02d)" % [secs / 60, secs % 60]


func can_relocate() -> bool:
	return not is_occupied


func get_interact_prompt() -> String:
	if Engine.is_editor_hint():
		return ""
	if not is_complete():
		var miss: String = ", ".join(get_missing_part_names())
		return "[E] %s — Belum Lengkap (Kurang: %s) | Beli Part di TokoNet.id" % [station_code, miss]
	if is_occupied and is_instance_valid(current_customer):
		return "%s [%s] — Dipakai %s (%s)" % [station_code, get_spec_badge(), current_customer.customer_name, get_status_text()]
	return "[E] Cek Spek %s [%s | %s/jam]" % [station_code, get_spec_badge(), ItemCatalog.format_rupiah(hourly_rate)]


func interact(_player: Node) -> void:
	if not is_complete():
		var miss: String = ", ".join(get_missing_part_names())
		EventBus.toast_requested.emit(
			"%s belum lengkap! Kurang: %s. Beli part di TokoNet.id lalu bawa ke meja ini." % [station_code, miss],
			"warning"
		)
	elif is_occupied and is_instance_valid(current_customer):
		EventBus.toast_requested.emit("%s sedang dipakai %s (%s)." % [station_code, current_customer.customer_name, get_status_text()], "info")
	else:
		EventBus.toast_requested.emit(
			"%s [%s] siap pakai! Tarif %s/jam. Kamu bisa ganti part dengan membawa kardus part baru." % [
				station_code, get_spec_badge(), ItemCatalog.format_rupiah(hourly_rate)
			],
			"info"
		)


func _refresh_display() -> void:
	if is_instance_valid(screen_mesh):
		if not is_complete():
			screen_mesh.material_override = ProceduralMaterials.get_screen_material("off")
		elif is_occupied and is_instance_valid(current_customer) and current_customer.is_playing():
			screen_mesh.material_override = ProceduralMaterials.get_screen_material("playing")
		else:
			screen_mesh.material_override = ProceduralMaterials.get_screen_material("idle")

	if is_instance_valid(status_label):
		if not is_complete():
			var miss: String = ", ".join(get_missing_part_names())
			status_label.text = "%s [PERLU RAKIT]\nKurang: %s" % [station_code, miss]
			status_label.modulate = Color(1.0, 0.62, 0.24)
		elif is_occupied and is_instance_valid(current_customer):
			status_label.text = "%s [%s]\n%s — %s" % [station_code, get_spec_badge(), current_customer.customer_name, get_status_text()]
			status_label.modulate = Color(0.28, 1.0, 0.48)
		else:
			status_label.text = "%s [%s]\nSIAP PAKAI" % [station_code, get_spec_badge()]
			status_label.modulate = Color(0.62, 0.90, 1.0)


# --- REALISTIC 3D MULTI-PART CONSTRUCTION ---

func _build_collision_and_markers() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.26, 1.28, 1.32)
	col.shape = shape
	col.position = Vector3(0.0, 0.64, 0.05)
	add_child(col)

	seat_marker = Marker3D.new()
	seat_marker.position = Vector3(0.0, 0.0, 0.58)
	add_child(seat_marker)

	approach_marker = Marker3D.new()
	approach_marker.position = Vector3(0.0, 0.0, 1.12)
	add_child(approach_marker)

	desk_trash_marker = Marker3D.new()
	desk_trash_marker.position = Vector3(-0.42, 0.77, 0.04)
	add_child(desk_trash_marker)

	status_label = Label3D.new()
	status_label.font_size = 30
	status_label.pixel_size = 0.004
	status_label.outline_size = 8
	status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_label.position = Vector3(0.0, 1.60, -0.18)
	add_child(status_label)


func _build_studio_single_part(part_id: String) -> void:
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)
	var info: Dictionary = ItemCatalog.get_item(part_id)
	var cat: String = info.get("category", "")
	match cat:
		"desk":
			item_id = part_id
			desk_root = Node3D.new()
			visual_root.add_child(desk_root)
			_build_desk_visual()
		"monitor":
			_build_monitor_visual(visual_root, part_id, true)
		"cpu":
			_build_cpu_visual(visual_root, part_id)
		"peripherals":
			_build_peripherals_visual(visual_root, part_id)
		"chair":
			_build_chair_visual(visual_root, part_id)


func _rebuild_all_visuals() -> void:
	if is_instance_valid(visual_root):
		remove_child(visual_root)
		visual_root.queue_free()
	screen_mesh = null
	slot_roots.clear()
	slot_preview_root = null
	_preview_cached_part = ""

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	desk_root = Node3D.new()
	desk_root.name = "DeskVisual"
	visual_root.add_child(desk_root)
	_build_desk_visual()

	for slot_key in ["monitor", "cpu", "peripherals", "chair"]:
		var sr := Node3D.new()
		sr.name = "Slot_" + slot_key
		visual_root.add_child(sr)
		slot_roots[slot_key] = sr
		_rebuild_slot_visual(slot_key)

	if not is_ghost_preview:
		slot_preview_root = Node3D.new()
		slot_preview_root.name = "SlotPreviewHologram"
		slot_preview_root.visible = false
		visual_root.add_child(slot_preview_root)


func _rebuild_slot_visual(slot_key: String) -> void:
	var sr: Node3D = slot_roots.get(slot_key)
	if not is_instance_valid(sr):
		return
	for c in sr.get_children():
		sr.remove_child(c)
		c.queue_free()
	if slot_key == "monitor":
		screen_mesh = null

	var part_id: String = get_installed_part(slot_key)
	if part_id.is_empty():
		return

	match slot_key:
		"monitor":
			_build_monitor_visual(sr, part_id, false)
		"cpu":
			_build_cpu_visual(sr, part_id)
		"peripherals":
			_build_peripherals_visual(sr, part_id)
		"chair":
			_build_chair_visual(sr, part_id)


func _build_desk_visual() -> void:
	var is_gaming_desk: bool = (item_id == "desk_gaming_carbon")
	var steel := ProceduralMaterials.get_brushed_metal("desk_steel", Color(0.18, 0.19, 0.21), 0.32, 0.78)
	var stop_kontak := ProceduralMaterials.get_solid("outlet_w", Color(0.92, 0.92, 0.90), 0.4)
	var red_sw := ProceduralMaterials.get_solid("outlet_sw", Color(0.95, 0.15, 0.12), 0.2, 0.0, Color(0.95, 0.15, 0.12), 1.8)

	if is_gaming_desk:
		var carbon := ProceduralMaterials.get_carbon_fiber()
		var dark_trim := ProceduralMaterials.get_brushed_metal("desk_gtrim", Color(0.10, 0.11, 0.14), 0.35, 0.6)
		var led := ProceduralMaterials.get_solid("desk_led_cyan", Color(0.10, 0.82, 1.0), 0.2, 0.0, Color(0.10, 0.82, 1.0), 2.4)

		# Sleek Carbon Fiber Tabletop with brushed metallic rim
		_box(desk_root, Vector3(0.0, 0.745, -0.16), Vector3(1.24, 0.042, 0.76), carbon)
		_box(desk_root, Vector3(0.0, 0.745, 0.225), Vector3(1.24, 0.036, 0.014), dark_trim)
		# Modern acoustic privacy dividers (lower & sleeker) + LED accent strip
		_box(desk_root, Vector3(-0.61, 0.98, -0.18), Vector3(0.032, 0.54, 0.74), dark_trim)
		_box(desk_root, Vector3(0.61, 0.98, -0.18), Vector3(0.032, 0.54, 0.74), dark_trim)
		_box(desk_root, Vector3(0.0, 0.98, -0.54), Vector3(1.24, 0.54, 0.036), dark_trim)
		_box(desk_root, Vector3(0.0, 1.24, -0.515), Vector3(1.18, 0.024, 0.02), led)
		# Heavy Steel Z-frame legs
		for sx in [-0.55, 0.55]:
			_box(desk_root, Vector3(sx, 0.03, -0.16), Vector3(0.06, 0.045, 0.68), steel)
			_box(desk_root, Vector3(sx, 0.38, -0.42), Vector3(0.055, 0.70, 0.055), steel)
			var diag := _box(desk_root, Vector3(sx, 0.38, -0.16), Vector3(0.05, 0.78, 0.055), steel)
			diag.rotation_degrees.x = 34.0
	else:
		var wood := ProceduralMaterials.get_plywood()
		var edge := ProceduralMaterials.get_solid("wood_edge", Color(0.30, 0.20, 0.12), 0.55)
		# Classic Indonesian Warnet Bilik Sekat Triplek with wooden edge-banding
		_box(desk_root, Vector3(0.0, 0.745, -0.17), Vector3(1.18, 0.045, 0.72), wood)
		_box(desk_root, Vector3(0.0, 0.745, 0.195), Vector3(1.18, 0.046, 0.014), edge)
		# High Bilik Partitions (privacy booths!)
		_box(desk_root, Vector3(-0.60, 0.64, -0.18), Vector3(0.036, 1.28, 0.76), wood)
		_box(desk_root, Vector3(0.60, 0.64, -0.18), Vector3(0.036, 1.28, 0.76), wood)
		_box(desk_root, Vector3(0.0, 0.64, -0.55), Vector3(1.22, 1.28, 0.036), wood)
		# Top protective edge trim on partitions
		_box(desk_root, Vector3(-0.60, 1.285, -0.18), Vector3(0.042, 0.022, 0.77), edge)
		_box(desk_root, Vector3(0.60, 1.285, -0.18), Vector3(0.042, 0.022, 0.77), edge)
		_box(desk_root, Vector3(0.0, 1.285, -0.55), Vector3(1.24, 0.022, 0.042), edge)
		# Footrest crossbar under desk
		_box(desk_root, Vector3(0.0, 0.22, -0.44), Vector3(1.16, 0.08, 0.04), steel)

	# Realistic 4-Outlet Power Strip (Stop Kontak) mounted under desk back wall!
	_box(desk_root, Vector3(-0.22, 0.64, -0.50), Vector3(0.26, 0.05, 0.045), stop_kontak)
	_box(desk_root, Vector3(-0.31, 0.64, -0.475), Vector3(0.022, 0.022, 0.015), red_sw)
	# Desk cable grommet circle
	_cyl(desk_root, Vector3(0.16, 0.77, -0.42), 0.032, 0.032, 0.01, steel)


func _build_monitor_visual(parent: Node3D, part_id: String, is_preview: bool = false) -> void:
	var is_gaming: bool = (part_id == "monitor_gaming_27")
	var bezel := ProceduralMaterials.get_solid("mon_bezel", Color(0.06, 0.065, 0.075), 0.30, 0.18)
	var metal := ProceduralMaterials.get_brushed_metal("mon_metal", Color(0.18, 0.19, 0.22), 0.28, 0.76)

	var x_pos: float = -0.10
	if is_gaming:
		# V-Shaped Brushed Metal Gaming Stand
		var leg_l := _box(parent, Vector3(x_pos - 0.11, 0.778, -0.31), Vector3(0.035, 0.016, 0.24), metal)
		leg_l.rotation_degrees.y = -32.0
		var leg_r := _box(parent, Vector3(x_pos + 0.11, 0.778, -0.31), Vector3(0.035, 0.016, 0.24), metal)
		leg_r.rotation_degrees.y = 32.0
		_box(parent, Vector3(x_pos, 0.94, -0.40), Vector3(0.055, 0.32, 0.038), metal)
		# Ultra-slim 27" frameless gaming monitor with subtle red/cyan rear glow & thin chin
		_box(parent, Vector3(x_pos, 1.03, -0.355), Vector3(0.64, 0.37, 0.022), bezel)
		_box(parent, Vector3(x_pos, 0.85, -0.348), Vector3(0.64, 0.022, 0.024), metal)
		var scr := _box(parent, Vector3(x_pos, 1.036, -0.341), Vector3(0.615, 0.34, 0.006), ProceduralMaterials.get_screen_material("idle"))
		if not is_preview:
			screen_mesh = scr
		# Rear LED ring accent
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.065
		tor.outer_radius = 0.08
		ring.mesh = tor
		ring.material_override = ProceduralMaterials.get_solid("mon_rgb", Color(0.95, 0.18, 0.32), 0.2, 0.0, Color(0.95, 0.18, 0.32), 2.0)
		ring.position = Vector3(x_pos, 1.03, -0.37)
		ring.rotation_degrees.x = 90.0
		parent.add_child(ring)
	else:
		# Classic 19" LED Monitor on rounded oval base
		_cyl(parent, Vector3(x_pos, 0.776, -0.35), 0.11, 0.12, 0.016, bezel)
		_cyl(parent, Vector3(x_pos, 0.86, -0.37), 0.020, 0.024, 0.18, metal)
		_box(parent, Vector3(x_pos, 1.00, -0.35), Vector3(0.47, 0.31, 0.030), bezel)
		var scr := _box(parent, Vector3(x_pos, 1.005, -0.332), Vector3(0.43, 0.265, 0.006), ProceduralMaterials.get_screen_material("idle"))
		if not is_preview:
			screen_mesh = scr


func _build_cpu_visual(parent: Node3D, part_id: String) -> void:
	var is_gaming: bool = (part_id == "cpu_gaming_rgb")
	var px: float = 0.41
	var pz: float = -0.22
	var case_blk := ProceduralMaterials.get_brushed_metal("pc_case_blk", Color(0.11, 0.12, 0.14), 0.34, 0.65)
	var grille := ProceduralMaterials.get_pc_mesh_grille()

	if is_gaming:
		var glass := ProceduralMaterials.get_tempered_glass()
		var mobo := ProceduralMaterials.get_solid("mobo_dark", Color(0.06, 0.07, 0.09), 0.45, 0.2)
		var gpu_mat := ProceduralMaterials.get_brushed_metal("rtx_body", Color(0.16, 0.17, 0.20), 0.25, 0.75)
		var rgb_cyan := ProceduralMaterials.get_solid("rgb_c", Color(0.12, 0.88, 1.0), 0.2, 0.0, Color(0.12, 0.88, 1.0), 2.8)
		var rgb_mag := ProceduralMaterials.get_solid("rgb_m", Color(0.88, 0.20, 0.96), 0.2, 0.0, Color(0.88, 0.20, 0.96), 2.5)

		# Open-sided Showcase Chassis (right wall, top, bottom, back, front mesh, left Tempered Glass!)
		_box(parent, Vector3(px + 0.095, 0.985, pz), Vector3(0.018, 0.43, 0.44), case_blk) # Right solid panel
		_box(parent, Vector3(px, 1.195, pz), Vector3(0.21, 0.018, 0.44), case_blk) # Top
		_box(parent, Vector3(px, 0.778, pz), Vector3(0.21, 0.022, 0.44), case_blk) # Bottom + PSU shroud
		_box(parent, Vector3(px, 0.835, pz), Vector3(0.19, 0.095, 0.41), mobo) # PSU Shroud
		_box(parent, Vector3(px, 0.985, pz - 0.21), Vector3(0.21, 0.43, 0.018), case_blk) # Back
		_box(parent, Vector3(px, 0.985, pz + 0.212), Vector3(0.205, 0.42, 0.016), grille) # Front perforated mesh

		# Visible Internal Hardware behind Tempered Glass!
		_box(parent, Vector3(px + 0.072, 1.02, pz - 0.02), Vector3(0.015, 0.26, 0.28), mobo) # Motherboard
		# Horizontal RTX Graphics Card + Glowing Side Logo!
		_box(parent, Vector3(px - 0.005, 0.945, pz - 0.02), Vector3(0.12, 0.048, 0.28), gpu_mat)
		_box(parent, Vector3(px - 0.068, 0.948, pz - 0.02), Vector3(0.008, 0.014, 0.16), rgb_cyan)
		# CPU AIO Pump Block + 2 Glowing RGB RAM Sticks
		_cyl(parent, Vector3(px + 0.032, 1.06, pz - 0.05), 0.032, 0.032, 0.045, rgb_mag, Vector3(0.0, 0.0, 90.0))
		_box(parent, Vector3(px + 0.042, 1.06, pz + 0.03), Vector3(0.036, 0.11, 0.009), rgb_cyan)
		_box(parent, Vector3(px + 0.042, 1.06, pz + 0.05), Vector3(0.036, 0.11, 0.009), rgb_mag)

		# 3 Front RGB Intake Fan Rings visible through front mesh!
		for fy in [0.87, 0.99, 1.11]:
			var ring := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.inner_radius = 0.042
			tor.outer_radius = 0.052
			ring.mesh = tor
			ring.material_override = rgb_cyan if fy != 0.99 else rgb_mag
			ring.position = Vector3(px, fy, pz + 0.195)
			ring.rotation_degrees.x = 90.0
			parent.add_child(ring)

		# Left Tempered Glass Side Panel (facing the user!)
		_box(parent, Vector3(px - 0.102, 0.985, pz), Vector3(0.010, 0.41, 0.42), glass)
	else:
		# Classic Office/Warnet Mid-Tower Case
		var front_trim := ProceduralMaterials.get_solid("pc_trim_g", Color(0.18, 0.20, 0.23), 0.45, 0.25)
		var pwr_led := ProceduralMaterials.get_solid("pc_pwr_b", Color(0.18, 0.65, 1.0), 0.2, 0.0, Color(0.18, 0.65, 1.0), 1.8)
		_box(parent, Vector3(px, 0.97, pz), Vector3(0.195, 0.40, 0.41), case_blk)
		_box(parent, Vector3(px, 0.97, pz + 0.206), Vector3(0.185, 0.38, 0.016), front_trim)
		_box(parent, Vector3(px, 0.89, pz + 0.215), Vector3(0.15, 0.18, 0.008), grille)
		# DVD slot & glowing power button
		_box(parent, Vector3(px, 1.11, pz + 0.216), Vector3(0.145, 0.036, 0.008), case_blk)
		_cyl(parent, Vector3(px - 0.05, 1.04, pz + 0.218), 0.012, 0.012, 0.008, pwr_led, Vector3(90.0, 0.0, 0.0))


func _build_peripherals_visual(parent: Node3D, part_id: String) -> void:
	var is_gaming: bool = (part_id == "periph_gaming")
	var matte_blk := ProceduralMaterials.get_solid("periph_blk", Color(0.08, 0.085, 0.095), 0.42, 0.1)
	var pad_mat := ProceduralMaterials.get_fabric("deskmat", Color(0.09, 0.10, 0.13))
	var key_mat := ProceduralMaterials.get_solid("key_dark", Color(0.14, 0.15, 0.17), 0.48)

	if is_gaming:
		var rgb := ProceduralMaterials.get_solid("kb_rgb_bar", Color(0.68, 0.18, 1.0), 0.2, 0.0, Color(0.68, 0.18, 1.0), 1.8)
		var rgb_edge := ProceduralMaterials.get_solid("mat_rgb", Color(0.10, 0.85, 1.0), 0.2, 0.0, Color(0.10, 0.85, 1.0), 1.6)
		# Wide XL Gaming Deskmat
		_box(parent, Vector3(-0.08, 0.770, -0.02), Vector3(0.76, 0.005, 0.30), pad_mat)
		_box(parent, Vector3(-0.08, 0.770, 0.132), Vector3(0.76, 0.005, 0.006), rgb_edge)

		# Mechanical Keyboard with sculpted key rows & RGB underglow
		var kb := _box(parent, Vector3(-0.14, 0.783, -0.02), Vector3(0.41, 0.020, 0.14), matte_blk)
		kb.rotation_degrees.x = 5.0
		_box(parent, Vector3(-0.14, 0.774, -0.02), Vector3(0.415, 0.006, 0.145), rgb)
		for row in range(4):
			_box(parent, Vector3(-0.14, 0.795 + float(row) * 0.002, 0.025 - float(row) * 0.028), Vector3(0.37, 0.011, 0.020), key_mat)

		# Ergonomic Gaming Mouse with RGB strip
		var mouse := _cap(parent, Vector3(0.18, 0.784, -0.01), 0.032, 0.11, matte_blk)
		mouse.rotation_degrees.x = 90.0
		mouse.scale = Vector3(1.0, 1.0, 0.65)
		_box(parent, Vector3(0.18, 0.798, -0.025), Vector3(0.008, 0.008, 0.024), rgb_edge)

		# Gaming Headset resting on brushed aluminum Headphone Stand on left!
		var stand_m := ProceduralMaterials.get_brushed_metal("hs_stand", Color(0.22, 0.24, 0.28), 0.25, 0.8)
		_cyl(parent, Vector3(-0.46, 0.776, -0.20), 0.055, 0.06, 0.012, stand_m)
		_cyl(parent, Vector3(-0.46, 0.895, -0.20), 0.010, 0.012, 0.23, stand_m)
		# Headband arch + Dual Earcups
		var arch := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.065
		tor.outer_radius = 0.082
		arch.mesh = tor
		arch.material_override = matte_blk
		arch.position = Vector3(-0.46, 0.94, -0.20)
		parent.add_child(arch)
		_cyl(parent, Vector3(-0.535, 0.89, -0.20), 0.044, 0.044, 0.042, matte_blk, Vector3(0.0, 0.0, 90.0))
		_cyl(parent, Vector3(-0.385, 0.89, -0.20), 0.044, 0.044, 0.042, matte_blk, Vector3(0.0, 0.0, 90.0))
		_cyl(parent, Vector3(-0.558, 0.89, -0.20), 0.026, 0.026, 0.006, rgb, Vector3(0.0, 0.0, 90.0))
	else:
		# Standard Warnet Membrane Keyboard + Small Mousepad + Optical Mouse
		_box(parent, Vector3(0.18, 0.770, -0.01), Vector3(0.22, 0.004, 0.19), pad_mat)
		_box(parent, Vector3(-0.14, 0.780, -0.02), Vector3(0.41, 0.016, 0.135), matte_blk)
		for row in range(3):
			_box(parent, Vector3(-0.14, 0.790, 0.022 - float(row) * 0.032), Vector3(0.37, 0.008, 0.022), key_mat)
		var mouse := _cap(parent, Vector3(0.18, 0.782, -0.01), 0.030, 0.10, matte_blk)
		mouse.rotation_degrees.x = 90.0
		mouse.scale = Vector3(1.0, 1.0, 0.62)


func _build_chair_visual(parent: Node3D, part_id: String) -> void:
	var is_gaming: bool = (part_id == "chair_gaming")
	var ch := Node3D.new()
	ch.position = Vector3(0.0, 0.0, 0.58)
	parent.add_child(ch)

	var metal := ProceduralMaterials.get_brushed_metal("chair_metal", Color(0.20, 0.21, 0.24), 0.30, 0.78)
	var wheel_mat := ProceduralMaterials.get_solid("chair_wheel", Color(0.08, 0.08, 0.09), 0.6)

	# 5-Star Caster Wheelbase + Wheels + Gas Lift Piston
	_cyl(ch, Vector3(0.0, 0.25, 0.0), 0.026, 0.032, 0.36, metal)
	for i in range(5):
		var ang: float = deg_to_rad(float(i) * 72.0)
		var leg := _box(ch, Vector3(sin(ang) * 0.14, 0.085, cos(ang) * 0.14), Vector3(0.038, 0.032, 0.28), metal)
		leg.rotation.y = ang
		_cyl(ch, Vector3(sin(ang) * 0.26, 0.032, cos(ang) * 0.26), 0.028, 0.028, 0.034, wheel_mat, Vector3(0.0, 0.0, 90.0))

	if is_gaming:
		var blk_lth := ProceduralMaterials.get_leather("cg_blk", Color(0.10, 0.105, 0.12))
		var red_lth := ProceduralMaterials.get_leather("cg_red", Color(0.74, 0.11, 0.14))

		# Bucket Seat Cushion + Side Bolsters
		_box(ch, Vector3(0.0, 0.46, 0.0), Vector3(0.46, 0.085, 0.48), blk_lth)
		_box(ch, Vector3(-0.24, 0.49, 0.02), Vector3(0.07, 0.11, 0.44), red_lth)
		_box(ch, Vector3(0.24, 0.49, 0.02), Vector3(0.07, 0.11, 0.44), red_lth)
		# Tall Racing Backrest + Side Wings + Headrest Pillow
		var back := Node3D.new()
		back.position = Vector3(0.0, 0.50, 0.21)
		back.rotation_degrees.x = 7.0
		ch.add_child(back)
		_box(back, Vector3(0.0, 0.38, 0.0), Vector3(0.44, 0.76, 0.075), blk_lth)
		_box(back, Vector3(-0.23, 0.36, -0.02), Vector3(0.08, 0.64, 0.09), red_lth)
		_box(back, Vector3(0.23, 0.36, -0.02), Vector3(0.08, 0.64, 0.09), red_lth)
		# Lumbar & Headrest cushions
		var head_c := _cap(back, Vector3(0.0, 0.66, -0.055), 0.055, 0.24, red_lth)
		head_c.rotation_degrees.z = 90.0
		var lumb_c := _cap(back, Vector3(0.0, 0.16, -0.05), 0.05, 0.30, red_lth)
		lumb_c.rotation_degrees.z = 90.0
		# Adjustable T-Armrests
		for sx in [-0.27, 0.27]:
			_box(ch, Vector3(sx, 0.56, 0.02), Vector3(0.036, 0.22, 0.045), metal)
			_box(ch, Vector3(sx, 0.675, 0.0), Vector3(0.075, 0.032, 0.26), blk_lth)
	else:
		var fab_blue := ProceduralMaterials.get_fabric("chair_office_b", Color(0.14, 0.32, 0.58))
		var plast := ProceduralMaterials.get_solid("chair_plast_blk", Color(0.13, 0.14, 0.16), 0.45)
		# Ergonomic Swivel Office Warnet Chair
		_box(ch, Vector3(0.0, 0.455, 0.0), Vector3(0.45, 0.07, 0.44), fab_blue)
		_box(ch, Vector3(0.0, 0.415, 0.0), Vector3(0.44, 0.025, 0.42), plast)
		_box(ch, Vector3(0.0, 0.58, 0.22), Vector3(0.06, 0.28, 0.03), metal)
		_box(ch, Vector3(0.0, 0.74, 0.21), Vector3(0.42, 0.36, 0.06), fab_blue)
		for sx in [-0.25, 0.25]:
			_box(ch, Vector3(sx, 0.55, 0.03), Vector3(0.03, 0.19, 0.04), plast)
			_box(ch, Vector3(sx, 0.645, 0.02), Vector3(0.055, 0.025, 0.24), plast)


func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node, pos: Vector3, rt: float, rb: float, h: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = 18
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _cap(parent: Node, pos: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

class_name PlacementController
extends Node3D

var player: CharacterBody3D
var camera: Camera3D
var interact_ray: RayCast3D

var is_placing: bool = false
var is_slot_mode: bool = false
var active_item_id: String = ""
var relocating_node: Node3D = null
var original_transform: Transform3D
var rotation_steps: int = 0
var can_place_here: bool = false
var target_pos: Vector3 = Vector3.ZERO
var hovered_station: PCStation = null
var _pickup_cooldown: float = 0.0

var ghost_root: Node3D
var ghost_model_root: Node3D
var ghost_meshes: Array[MeshInstance3D] = []
var ghost_front_arrow: Node3D
var ghost_arrow_meshes: Array[MeshInstance3D] = []
var held_box_visual: Node3D
var held_box_label: Label3D

var mat_valid: StandardMaterial3D
var mat_invalid: StandardMaterial3D


func setup(p_player: CharacterBody3D, p_camera: Camera3D, p_ray: RayCast3D) -> void:
	player = p_player
	camera = p_camera
	interact_ray = p_ray
	_build_visuals()


func _build_visuals() -> void:
	mat_valid = StandardMaterial3D.new()
	mat_valid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_valid.albedo_color = Color(0.12, 0.94, 0.42, 0.48)
	mat_valid.emission_enabled = true
	mat_valid.emission = Color(0.10, 0.85, 0.38)
	mat_valid.emission_energy_multiplier = 0.85

	mat_invalid = StandardMaterial3D.new()
	mat_invalid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_invalid.albedo_color = Color(0.96, 0.20, 0.18, 0.48)
	mat_invalid.emission_enabled = true
	mat_invalid.emission = Color(0.90, 0.14, 0.12)
	mat_invalid.emission_energy_multiplier = 0.85

	ghost_root = Node3D.new()
	ghost_root.name = "PlacementGhost"
	ghost_root.visible = false
	_ensure_ghost_in_scene(true)

	ghost_model_root = Node3D.new()
	ghost_model_root.name = "GhostModelRoot"
	ghost_root.add_child(ghost_model_root)

	# Sleek chevron direction indicator on floor (+Z = customer chair front side of desk)
	ghost_front_arrow = Node3D.new()
	ghost_front_arrow.name = "DeskFrontIndicator"
	ghost_front_arrow.position = Vector3(0.0, 0.03, 0.92)
	ghost_root.add_child(ghost_front_arrow)

	var left_wing := MeshInstance3D.new()
	var wb := BoxMesh.new()
	wb.size = Vector3(0.32, 0.03, 0.08)
	left_wing.mesh = wb
	left_wing.position = Vector3(-0.10, 0.0, 0.0)
	left_wing.rotation_degrees.y = -35.0
	left_wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost_front_arrow.add_child(left_wing)
	ghost_arrow_meshes.append(left_wing)

	var right_wing := MeshInstance3D.new()
	right_wing.mesh = wb
	right_wing.position = Vector3(0.10, 0.0, 0.0)
	right_wing.rotation_degrees.y = 35.0
	right_wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost_front_arrow.add_child(right_wing)
	ghost_arrow_meshes.append(right_wing)

	# Compact, wall-safe carried cardboard box attached to camera
	held_box_visual = Node3D.new()
	held_box_visual.position = Vector3(0.30, -0.25, -0.46)
	held_box_visual.rotation_degrees = Vector3(8.0, -22.0, 4.0)
	held_box_visual.visible = false
	camera.add_child(held_box_visual)

	var box_mi := MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.22, 0.17, 0.22)
	box_mi.mesh = cbox
	box_mi.material_override = ProceduralMaterials.get_cardboard()
	box_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	held_box_visual.add_child(box_mi)

	held_box_label = Label3D.new()
	held_box_label.font_size = 24
	held_box_label.pixel_size = 0.0014
	held_box_label.modulate = Color(1.0, 0.96, 0.72)
	held_box_label.outline_size = 6
	held_box_label.position = Vector3(0.0, 0.12, 0.0)
	held_box_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	held_box_visual.add_child(held_box_label)


func _ensure_ghost_in_scene(defer_attach: bool = false) -> void:
	if not is_instance_valid(ghost_root):
		return
	if ghost_root.get_parent() != null:
		return
	var scene_root: Node = get_tree().current_scene
	if scene_root == null:
		return
	if defer_attach:
		scene_root.call_deferred("add_child", ghost_root)
	else:
		scene_root.add_child(ghost_root)


func start_carrying_box(item_id: String) -> bool:
	if is_placing:
		EventBus.toast_requested.emit("Tangan sedang penuh! Pasang atau jatuhkan [Q] dulu.", "warning")
		return false
	var item: Dictionary = ItemCatalog.get_item(item_id)
	if item.is_empty():
		EventBus.toast_requested.emit("Item tidak dikenal di katalog: " + item_id, "error")
		return false

	_ensure_ghost_in_scene(false)
	is_placing = true
	is_slot_mode = ItemCatalog.is_slot_part(item_id)
	active_item_id = item_id
	relocating_node = null
	hovered_station = null
	can_place_here = false
	target_pos = Vector3.ZERO
	rotation_steps = 0
	_pickup_cooldown = 0.20

	held_box_visual.visible = true
	held_box_label.text = item.get("name", item_id)

	if is_slot_mode:
		ghost_root.visible = false
		_highlight_all_matching_slots(item.get("slot", ""), true)
	else:
		_configure_ghost_model(item, null)
		_update_floor_ghost()
		ghost_root.visible = true
	return true


func start_relocating(node: Node3D, item_id: String) -> bool:
	if is_placing:
		return false
	var item: Dictionary = ItemCatalog.get_item(item_id)
	if item.is_empty():
		return false

	_ensure_ghost_in_scene(false)
	is_placing = true
	is_slot_mode = false
	active_item_id = item_id
	relocating_node = node
	hovered_station = null
	can_place_here = false
	original_transform = node.global_transform
	rotation_steps = posmod(int(round(rad_to_deg(node.rotation.y) / 90.0)), 4)
	_pickup_cooldown = 0.20

	node.visible = false
	_set_node_collision_enabled(node, false)

	_configure_ghost_model(item, node)
	_update_floor_ghost()
	ghost_root.visible = true
	held_box_visual.visible = false
	return true


func _configure_ghost_model(item: Dictionary, source_node: Node3D) -> void:
	for c in ghost_model_root.get_children():
		ghost_model_root.remove_child(c)
		c.queue_free()
	ghost_meshes.clear()

	var scene_path: String = item.get("scene_path", "")
	var packed := load(scene_path) as PackedScene
	if packed != null:
		var preview_inst := packed.instantiate() as Node3D
		if preview_inst != null:
			if "is_ghost_preview" in preview_inst:
				preview_inst.is_ghost_preview = true
			if preview_inst.has_method("configure_item"):
				preview_inst.configure_item(item["id"])
			# If relocating an already assembled PCStation, copy installed parts into the hologram too!
			if source_node is PCStation and preview_inst is PCStation:
				var src_pc := source_node as PCStation
				var dst_pc := preview_inst as PCStation
				dst_pc.installed_monitor = src_pc.installed_monitor
				dst_pc.installed_cpu = src_pc.installed_cpu
				dst_pc.installed_peripherals = src_pc.installed_peripherals
				dst_pc.installed_chair = src_pc.installed_chair
			ghost_model_root.add_child(preview_inst)

			for node_m in preview_inst.find_children("*", "MeshInstance3D", true, false):
				var mi := node_m as MeshInstance3D
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ghost_meshes.append(mi)

	# Fallback box only if scene had no meshes
	if ghost_meshes.is_empty():
		var fb := MeshInstance3D.new()
		var fp: Vector2 = item.get("footprint", Vector2(1.2, 1.2))
		var box := BoxMesh.new()
		box.size = Vector3(fp.x, 1.2, fp.y)
		fb.mesh = box
		fb.position = Vector3(0.0, 0.6, 0.0)
		fb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost_model_root.add_child(fb)
		ghost_meshes.append(fb)

	ghost_front_arrow.visible = (item.get("category", "") == "desk")


func rotate_90() -> void:
	if not is_placing or is_slot_mode:
		return
	rotation_steps = (rotation_steps + 1) % 4


func _process(delta: float) -> void:
	if _pickup_cooldown > 0.0:
		_pickup_cooldown = maxf(_pickup_cooldown - delta, 0.0)

	if not is_placing:
		return

	if is_slot_mode:
		_update_slot_snap_hover()
		return

	_update_floor_ghost()


func _update_floor_ghost() -> void:
	if not is_instance_valid(ghost_root) or not ghost_root.is_inside_tree():
		return

	var aim_point: Vector3 = _compute_floor_aim_point()
	target_pos = Vector3(
		round(aim_point.x * 2.0) * 0.5,
		0.0,
		round(aim_point.z * 2.0) * 0.5
	)
	ghost_root.global_position = target_pos
	ghost_root.rotation.y = deg_to_rad(float(rotation_steps * 90))

	can_place_here = _validate_position(target_pos)
	var mat: StandardMaterial3D = mat_valid if can_place_here else mat_invalid
	for mi in ghost_meshes:
		if is_instance_valid(mi):
			mi.material_override = mat
	for ami in ghost_arrow_meshes:
		if is_instance_valid(ami):
			ami.material_override = mat


func _highlight_all_matching_slots(slot_key: String, active: bool) -> void:
	for s in GameState.stations:
		if not is_instance_valid(s):
			continue
		if not active:
			s.clear_slot_highlights()
		elif not s.is_occupied and s.get_installed_part(slot_key).is_empty():
			s.set_slot_highlight(slot_key, true, false, active_item_id)
		else:
			s.clear_slot_highlights()


func _update_slot_snap_hover() -> void:
	var new_station: PCStation = null
	if interact_ray and interact_ray.is_colliding():
		var col: Object = interact_ray.get_collider()
		if col is Node:
			var curr: Node = col as Node
			for _i in range(4):
				if curr == null:
					break
				if curr is PCStation:
					new_station = curr as PCStation
					break
				curr = curr.get_parent()

	var slot_key: String = ItemCatalog.get_item(active_item_id).get("slot", "")
	if is_instance_valid(hovered_station) and hovered_station != new_station:
		if not hovered_station.is_occupied and hovered_station.get_installed_part(slot_key).is_empty():
			hovered_station.set_slot_highlight(slot_key, true, false, active_item_id)
		else:
			hovered_station.clear_slot_highlights()

	hovered_station = new_station
	if is_instance_valid(hovered_station):
		hovered_station.set_slot_highlight(slot_key, not hovered_station.is_occupied, true, active_item_id)
		can_place_here = not hovered_station.is_occupied
	else:
		can_place_here = false


func _compute_floor_aim_point() -> Vector3:
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_transform.basis.z
	if forward.y < -0.05:
		var t: float = -origin.y / forward.y
		t = clampf(t, 1.3, 4.5)
		return origin + forward * t
	var flat_fwd := Vector3(forward.x, 0.0, forward.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()
	return Vector3(player.global_position.x, 0.0, player.global_position.z) + flat_fwd * 2.4


func _validate_position(pos: Vector3) -> bool:
	if pos.x < -5.2 or pos.x > 5.2 or pos.z < -5.1 or pos.z > 4.9:
		return false
	if pos.x < -2.0 and pos.z > 1.7:
		return false
	if pos.x < -2.1 and pos.z < -2.3:
		return false
	if absf(pos.x) < 1.35 and pos.z > 3.7:
		return false

	var item: Dictionary = ItemCatalog.get_item(active_item_id)
	var fp: Vector2 = item.get("footprint", Vector2(1.2, 1.2))
	var min_radius: float = maxf(fp.x, fp.y) * 0.55

	for s in GameState.stations:
		if not is_instance_valid(s) or s == relocating_node:
			continue
		if Vector2(s.global_position.x, s.global_position.z).distance_to(Vector2(pos.x, pos.z)) < min_radius + 0.65:
			return false

	for c in GameState.cooling_units:
		if not is_instance_valid(c) or c == relocating_node:
			continue
		if Vector2(c.global_position.x, c.global_position.z).distance_to(Vector2(pos.x, pos.z)) < min_radius + 0.35:
			return false

	return true


func confirm_placement() -> bool:
	if not is_placing or _pickup_cooldown > 0.0:
		return false

	if is_slot_mode:
		return _confirm_slot_install()

	_update_floor_ghost()
	if not can_place_here:
		EventBus.toast_requested.emit("Lokasi tidak valid! Bawa masuk ke lantai dalam ruko yang kosong (hologram hijau).", "warning")
		return false

	var yaw: float = deg_to_rad(float(rotation_steps * 90))
	if is_instance_valid(relocating_node):
		relocating_node.global_position = target_pos
		relocating_node.rotation.y = yaw
		relocating_node.visible = true
		_set_node_collision_enabled(relocating_node, true)
		EventBus.nav_grid_dirty.emit()
		EventBus.toast_requested.emit("Posisi furnitur berhasil dipindahkan!", "success")
		_finish_mode()
		return true

	var item: Dictionary = ItemCatalog.get_item(active_item_id)
	var scene_path: String = item.get("scene_path", "")
	if scene_path.is_empty():
		EventBus.toast_requested.emit("Gagal memasang item: scene_path kosong!", "error")
		return false
	var packed := load(scene_path) as PackedScene
	if packed == null:
		EventBus.toast_requested.emit("Gagal memuat scene: " + scene_path, "error")
		return false

	var inst := packed.instantiate() as Node3D
	if inst == null:
		return false

	var props_parent: Node = get_tree().current_scene.get_node_or_null("PlacedProps")
	if props_parent == null:
		props_parent = get_tree().current_scene
	if inst.has_method("configure_item"):
		inst.configure_item(active_item_id)

	inst.position = target_pos
	inst.rotation.y = yaw
	props_parent.add_child(inst)

	EventBus.nav_grid_dirty.emit()
	if item.get("category", "") == "desk":
		EventBus.toast_requested.emit("Meja terpasang! Sekarang beli & pasang Monitor, CPU, KB/Mouse, dan Kursi di atasnya.", "success")
	else:
		EventBus.toast_requested.emit("Terpasang: " + item["name"] + "!", "success")
	_finish_mode()
	return true


func _confirm_slot_install() -> bool:
	_update_slot_snap_hover()
	if not is_instance_valid(hovered_station):
		EventBus.toast_requested.emit("Arahkan kursor ke Meja Bilik PC (hologram hijau) untuk memasang part ini!", "warning")
		return false

	var res: Dictionary = hovered_station.install_part(active_item_id)
	if not res["ok"]:
		EventBus.toast_requested.emit(res["reason"], "warning")
		return false

	var item_name: String = ItemCatalog.get_item(active_item_id).get("name", "Part")
	var replaced_id: String = res["replaced"]
	if not replaced_id.is_empty():
		_drop_box_safely(replaced_id)
		var old_name: String = ItemCatalog.get_item(replaced_id).get("name", replaced_id)
		EventBus.toast_requested.emit(
			"Upgrade %s di %s! Part lama (%s) ditaruh dalam kardus di dekat kakimu." % [item_name, hovered_station.station_code, old_name],
			"success"
		)
	else:
		var ready_note: String = " — BILIK SIAP PAKAI!" if hovered_station.is_complete() else ""
		EventBus.toast_requested.emit(
			"Terpasang %s di %s%s" % [item_name, hovered_station.station_code, ready_note],
			"success"
		)

	_finish_mode()
	return true


func cancel_placement() -> void:
	if not is_placing or _pickup_cooldown > 0.0:
		return

	if is_instance_valid(relocating_node):
		relocating_node.global_transform = original_transform
		relocating_node.visible = true
		_set_node_collision_enabled(relocating_node, true)
		EventBus.toast_requested.emit("Pemindahan dibatalkan.", "info")
	else:
		_drop_box_safely(active_item_id)
		EventBus.toast_requested.emit("Kardus ditaruh kembali di lantai.", "info")

	_finish_mode()


func _find_safe_drop_position() -> Vector3:
	var base := Vector3(player.global_position.x, 0.0, player.global_position.z)
	var fwd: Vector3 = -camera.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	else:
		fwd = fwd.normalized()

	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var space_state := get_world_3d().direct_space_state
	var candidates: Array[Vector3] = [
		fwd,
		-fwd,
		right,
		-right,
	]

	for dir in candidates:
		var ray_from := base + Vector3(0.0, 0.42, 0.0)
		var ray_to := ray_from + dir * 1.15
		var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1)
		query.exclude = [player.get_rid()]
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			return _clamp_drop_inside_playable(base + dir * 0.95)
		var hit_dist: float = ray_from.distance_to(hit["position"])
		if hit_dist > 0.78:
			return _clamp_drop_inside_playable(base + dir * (hit_dist - 0.42))

	return _clamp_drop_inside_playable(base)


func _clamp_drop_inside_playable(pos: Vector3) -> Vector3:
	var p := Vector3(pos.x, 0.0, pos.z)
	if p.z < 5.75:
		p.x = clampf(p.x, -5.45, 5.45)
		p.z = clampf(p.z, -5.45, 5.55)
	else:
		p.x = clampf(p.x, -5.8, 5.8)
		p.z = clampf(p.z, 6.45, 10.6)
	return p


func _drop_box_safely(p_item_id: String) -> void:
	var box_scene := load("res://scenes/props/delivery_box.tscn") as PackedScene
	if box_scene == null:
		return
	var box_inst := box_scene.instantiate() as Node3D
	if box_inst.has_method("setup_box"):
		box_inst.setup_box(p_item_id)
	var safe_pos: Vector3 = _find_safe_drop_position()
	box_inst.position = safe_pos
	var parent_node: Node = get_tree().current_scene.get_node_or_null("PlacedProps")
	if parent_node == null:
		parent_node = get_tree().current_scene
	parent_node.add_child(box_inst)


func get_carrying_item_name() -> String:
	if not is_placing:
		return ""
	var item: Dictionary = ItemCatalog.get_item(active_item_id)
	return item.get("name", active_item_id)


func get_placement_prompt() -> String:
	if not is_placing:
		return ""
	var item: Dictionary = ItemCatalog.get_item(active_item_id)
	var label: String = item.get("name", "Barang")

	if is_slot_mode:
		if is_instance_valid(hovered_station):
			if hovered_station.is_occupied:
				return "%s sedang dipakai pelanggan! Tunggu selesai dulu | [Q] Taruh Kardus" % hovered_station.station_code
			var slot_key: String = item.get("slot", "")
			var existing: String = hovered_station.get_installed_part(slot_key)
			if existing.is_empty():
				return "[Klik Kiri / E] Pasang %s ke %s | [Q] Taruh Kardus" % [label, hovered_station.station_code]
			return "[Klik Kiri / E] Ganti %s di %s (Part lama jadi kardus) | [Q] Taruh" % [ItemCatalog.get_slot_name(slot_key), hovered_station.station_code]
		return "Membawa %s — Arahkan ke Meja Bilik PC (hologram biru/hijau) | [Q] Taruh Kardus" % label

	var status: String = "[Klik Kiri / E] Pasang" if can_place_here else "Posisi Terhalang / Bawa Masuk Ke Dalam Ruko"
	return "Memasang %s | %s | [R] Putar | [Q] Batal" % [label, status]


func _finish_mode() -> void:
	_highlight_all_matching_slots("", false)
	if is_instance_valid(hovered_station):
		hovered_station.clear_slot_highlights()
	is_placing = false
	is_slot_mode = false
	active_item_id = ""
	relocating_node = null
	hovered_station = null
	can_place_here = false
	target_pos = Vector3.ZERO
	if is_instance_valid(ghost_root):
		ghost_root.visible = false
	if is_instance_valid(held_box_visual):
		held_box_visual.visible = false


func _set_node_collision_enabled(node: Node, enabled: bool) -> void:
	for child in node.find_children("*", "CollisionShape3D", true, false):
		(child as CollisionShape3D).disabled = not enabled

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

var ghost_root: Node3D
var ghost_mesh: MeshInstance3D
var ghost_front_arrow: MeshInstance3D
var held_box_visual: MeshInstance3D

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
	mat_valid.albedo_color = Color(0.15, 0.88, 0.35, 0.45)
	mat_valid.emission_enabled = true
	mat_valid.emission = Color(0.10, 0.75, 0.30)
	mat_valid.emission_energy_multiplier = 0.6

	mat_invalid = StandardMaterial3D.new()
	mat_invalid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_invalid.albedo_color = Color(0.95, 0.20, 0.18, 0.45)
	mat_invalid.emission_enabled = true
	mat_invalid.emission = Color(0.85, 0.12, 0.12)
	mat_invalid.emission_energy_multiplier = 0.6

	ghost_root = Node3D.new()
	ghost_root.name = "PlacementGhost"
	ghost_root.visible = false
	get_tree().current_scene.call_deferred("add_child", ghost_root)

	ghost_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.2, 1.1, 1.2)
	ghost_mesh.mesh = box
	ghost_mesh.position = Vector3(0.0, 0.55, 0.0)
	ghost_root.add_child(ghost_mesh)

	ghost_front_arrow = MeshInstance3D.new()
	var arrow_box := BoxMesh.new()
	arrow_box.size = Vector3(0.45, 0.12, 0.35)
	ghost_front_arrow.mesh = arrow_box
	ghost_front_arrow.position = Vector3(0.0, 0.08, 0.85)
	ghost_root.add_child(ghost_front_arrow)

	held_box_visual = MeshInstance3D.new()
	var cbox := BoxMesh.new()
	cbox.size = Vector3(0.36, 0.28, 0.36)
	held_box_visual.mesh = cbox
	held_box_visual.material_override = ProceduralMaterials.get_cardboard()
	held_box_visual.position = Vector3(0.42, -0.34, -0.68)
	held_box_visual.rotation_degrees = Vector3(8.0, -18.0, 4.0)
	held_box_visual.visible = false
	camera.add_child(held_box_visual)


func start_carrying_box(item_id: String) -> bool:
	if is_placing:
		EventBus.toast_requested.emit("Tangan sedang penuh! Pasang atau jatuhkan [Q] dulu.", "warning")
		return false
	var item: Dictionary = ItemCatalog.get_item(item_id)
	if item.is_empty():
		return false

	is_placing = true
	is_slot_mode = ItemCatalog.is_slot_part(item_id)
	active_item_id = item_id
	relocating_node = null
	rotation_steps = 0
	held_box_visual.visible = true

	if is_slot_mode:
		ghost_root.visible = false
	else:
		_configure_ghost_size(item)
		ghost_root.visible = true
	return true


func start_relocating(node: Node3D, item_id: String) -> bool:
	if is_placing:
		return false
	var item: Dictionary = ItemCatalog.get_item(item_id)
	if item.is_empty():
		return false

	is_placing = true
	is_slot_mode = false
	active_item_id = item_id
	relocating_node = node
	original_transform = node.global_transform
	rotation_steps = int(round(rad_to_deg(node.rotation.y) / 90.0)) % 4
	node.visible = false
	_set_node_collision_enabled(node, false)

	_configure_ghost_size(item)
	ghost_root.visible = true
	held_box_visual.visible = false
	return true


func _configure_ghost_size(item: Dictionary) -> void:
	var fp: Vector2 = item.get("footprint", Vector2(1.2, 1.2))
	var height: float = 1.25 if item.get("category", "") == "desk" else 1.55
	var box := BoxMesh.new()
	box.size = Vector3(fp.x, height, fp.y)
	ghost_mesh.mesh = box
	ghost_mesh.position = Vector3(0.0, height * 0.5, 0.0)
	ghost_front_arrow.visible = (item.get("category", "") == "desk")
	ghost_front_arrow.position = Vector3(0.0, 0.08, fp.y * 0.5 + 0.2)


func rotate_90() -> void:
	if not is_placing or is_slot_mode:
		return
	rotation_steps = (rotation_steps + 1) % 4


func _process(_delta: float) -> void:
	if not is_placing:
		return

	if is_slot_mode:
		_update_slot_snap_hover()
		return

	if not is_instance_valid(ghost_root):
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
	ghost_mesh.material_override = mat
	ghost_front_arrow.material_override = mat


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

	if is_instance_valid(hovered_station) and hovered_station != new_station:
		hovered_station.clear_slot_highlights()

	hovered_station = new_station
	if is_instance_valid(hovered_station):
		var slot_key: String = ItemCatalog.get_item(active_item_id).get("slot", "")
		hovered_station.set_slot_highlight(slot_key, not hovered_station.is_occupied)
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
	var flat_fwd := Vector3(forward.x, 0.0, forward.z).normalized()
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
	if not is_placing:
		return false

	if is_slot_mode:
		return _confirm_slot_install()

	if not can_place_here:
		EventBus.toast_requested.emit("Lokasi tidak valid! Taruh di area lantai warnet yang kosong.", "warning")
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
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return false
	var inst := packed.instantiate() as Node3D
	var props_parent: Node = get_tree().current_scene.get_node_or_null("PlacedProps")
	if props_parent == null:
		props_parent = get_tree().current_scene
	if inst.has_method("configure_item"):
		inst.configure_item(active_item_id)
	props_parent.add_child(inst)
	inst.global_position = target_pos
	inst.rotation.y = yaw

	EventBus.nav_grid_dirty.emit()
	if item.get("category", "") == "desk":
		EventBus.toast_requested.emit("Meja terpasang! Sekarang beli & pasang Monitor, CPU, KB/Mouse, dan Kursi di atasnya.", "success")
	else:
		EventBus.toast_requested.emit("Terpasang: " + item["name"] + "!", "success")
	_finish_mode()
	return true


func _confirm_slot_install() -> bool:
	if not is_instance_valid(hovered_station):
		EventBus.toast_requested.emit("Arahkan kursor ke Meja Bilik PC untuk memasang part ini!", "warning")
		return false

	var res: Dictionary = hovered_station.install_part(active_item_id)
	if not res["ok"]:
		EventBus.toast_requested.emit(res["reason"], "warning")
		return false

	var item_name: String = ItemCatalog.get_item(active_item_id).get("name", "Part")
	var replaced_id: String = res["replaced"]
	if not replaced_id.is_empty():
		_drop_box_in_front(replaced_id)
		var old_name: String = ItemCatalog.get_item(replaced_id).get("name", replaced_id)
		EventBus.toast_requested.emit(
			"Upgrade %s di %s! Part lama (%s) masuk kardus di lantai." % [item_name, hovered_station.station_code, old_name],
			"success"
		)
	else:
		var ready_note: String = " — BILIK SIAP PAKAI!" if hovered_station.is_complete() else ""
		EventBus.toast_requested.emit(
			"Terpasang %s di %s%s" % [item_name, hovered_station.station_code, ready_note],
			"success"
		)

	hovered_station.clear_slot_highlights()
	_finish_mode()
	return true


func cancel_placement() -> void:
	if not is_placing:
		return

	if is_instance_valid(hovered_station):
		hovered_station.clear_slot_highlights()

	if is_instance_valid(relocating_node):
		relocating_node.global_transform = original_transform
		relocating_node.visible = true
		_set_node_collision_enabled(relocating_node, true)
		EventBus.toast_requested.emit("Pemindahan dibatalkan.", "info")
	else:
		_drop_box_in_front(active_item_id)
		EventBus.toast_requested.emit("Kardus ditaruh kembali di lantai.", "info")

	_finish_mode()


func _drop_box_in_front(p_item_id: String) -> void:
	var box_scene := load("res://scenes/props/delivery_box.tscn") as PackedScene
	if box_scene == null:
		return
	var box_inst := box_scene.instantiate() as Node3D
	var drop_fwd: Vector3 = -camera.global_transform.basis.z
	drop_fwd.y = 0.0
	if drop_fwd.length_squared() < 0.001:
		drop_fwd = Vector3.FORWARD
	drop_fwd = drop_fwd.normalized()
	var drop_pos: Vector3 = player.global_position + drop_fwd * 1.35
	drop_pos.y = 0.0
	if box_inst.has_method("setup_box"):
		box_inst.setup_box(p_item_id)
	var parent_node: Node = get_tree().current_scene.get_node_or_null("PlacedProps")
	if parent_node == null:
		parent_node = get_tree().current_scene
	parent_node.add_child(box_inst)
	box_inst.global_position = drop_pos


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
		return "Membawa %s — Arahkan ke Meja Bilik PC untuk memasang | [Q] Taruh Kardus" % label

	var status: String = "[Klik Kiri / E] Pasang" if can_place_here else "Posisi Terhalang / Di Luar Area"
	return "Memasang %s | %s | [R] Putar | [Q] Batal" % [label, status]


func _finish_mode() -> void:
	if is_instance_valid(hovered_station):
		hovered_station.clear_slot_highlights()
	is_placing = false
	is_slot_mode = false
	active_item_id = ""
	relocating_node = null
	hovered_station = null
	if is_instance_valid(ghost_root):
		ghost_root.visible = false
	if is_instance_valid(held_box_visual):
		held_box_visual.visible = false


func _set_node_collision_enabled(node: Node, enabled: bool) -> void:
	for child in node.find_children("*", "CollisionShape3D", true, false):
		(child as CollisionShape3D).disabled = not enabled

@tool
class_name CustomerNPC
extends CharacterBody3D

enum State {
	WALK_TO_COUNTER,
	WAIT_BILLING,
	WALK_TO_PC,
	PLAYING,
	LEAVE,
}

var customer_name: String = "Budi"
var archetype: String = "Bocil Warnet"
var prefer_gaming: bool = false
var trash_chance: float = 0.35
var requested_package: Dictionary = {}
var assigned_station: Node = null
var exit_pos: Vector3 = Vector3(11.0, 0.0, 10.1)
var queue_target: Vector3 = Vector3(-2.1, 0.0, 3.3)

var state: State = State.WALK_TO_COUNTER
var move_speed: float = 2.4
var path_points: PackedVector3Array = PackedVector3Array()
var path_idx: int = 0
var wait_timer: float = 55.0
var max_wait_timer: float = 55.0
var walk_anim_t: float = 0.0

var visual_root: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_arm: Node3D
var right_arm: Node3D
var info_label: Label3D

var shirt_color: Color = Color(0.2, 0.48, 0.82)
var _height_scale: float = 1.0
var _has_backpack: bool = false


func setup_profile(p_queue_pos: Vector3, p_exit_pos: Vector3) -> void:
	var prof: Dictionary = ItemCatalog.CUSTOMER_PROFILES.pick_random()
	archetype = prof["archetype"]
	var names: Array = prof["names"]
	customer_name = names.pick_random()
	prefer_gaming = randf() < float(prof["prefer_gaming_chance"])
	trash_chance = float(prof["trash_chance"])
	var colors: Array = prof["shirt_colors"]
	shirt_color = colors.pick_random()
	_height_scale = float(prof["height_scale"])
	_has_backpack = (archetype == "Anak SMA" or archetype == "Mahasiswa") and randf() < 0.7
	requested_package = ItemCatalog.BILLING_PACKAGES.pick_random()
	queue_target = p_queue_pos
	exit_pos = p_exit_pos


func _ready() -> void:
	if Engine.is_editor_hint():
		_build_collision_and_visuals()
		if is_instance_valid(info_label):
			info_label.text = "Pelanggan Warnet (Preview)"
		return
	GameState.register_active_customer(self)
	_build_collision_and_visuals()
	_navigate_to(queue_target)
	_update_label()


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	GameState.remove_waiting_customer(self)
	GameState.unregister_active_customer(self)


func is_playing() -> bool:
	return state == State.PLAYING


func assign_station(station: Node) -> void:
	assigned_station = station
	state = State.WALK_TO_PC
	_navigate_to(station.get_approach_world_pos())
	_update_label()


func finish_playing(station: Node) -> void:
	visual_root.position.y = 0.0
	left_arm.rotation_degrees.x = 0.0
	right_arm.rotation_degrees.x = 0.0
	left_leg.rotation_degrees.x = 0.0
	right_leg.rotation_degrees.x = 0.0

	var comfort: float = GameState.get_room_comfort()
	var net_bonus: float = float(ItemCatalog.get_internet_info(GameState.internet_tier)["satisfaction_bonus"])
	var delta_rating: float = 0.05 + net_bonus * 0.25
	var comment: String = "Mantap bang, lancar jaya!"

	if comfort < 35.0:
		delta_rating -= 0.14
		comment = "Panas banget bang, pasang kipas/AC dong!"
	elif comfort >= 75.0:
		delta_rating += 0.08
		comment = "Adem banget warnetnya, betah!"

	if prefer_gaming and station.spec_score >= 8:
		delta_rating += 0.12
		comment = "Gokil spek PC Gaming-nya, FPS rata kanan!"
	elif prefer_gaming and station.spec_score < 6:
		delta_rating -= 0.04
		comment = "Spek PC-nya masih agak kentang bang, tapi oke lah."

	GameState.adjust_rating(delta_rating)
	EventBus.toast_requested.emit("%s: \"%s\"" % [customer_name, comment], "info")

	state = State.LEAVE
	global_position = station.get_approach_world_pos()
	_navigate_to(exit_pos)
	_update_label()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or GameState.is_ui_open:
		return

	match state:
		State.WALK_TO_COUNTER:
			if _follow_path(delta):
				state = State.WAIT_BILLING
				_face_towards(Vector3(-3.8, 0.0, 3.3))
				GameState.add_waiting_customer(self)
				EventBus.toast_requested.emit(
					"%s datang: \"Bang, %s!\"" % [customer_name, requested_package["label"]],
					"info"
				)
				_update_label()

		State.WAIT_BILLING:
			_reset_limbs(delta)
			wait_timer -= delta
			_update_label()
			if wait_timer <= 0.0:
				GameState.remove_waiting_customer(self)
				GameState.today_customers_missed += 1
				GameState.adjust_rating(-0.12)
				EventBus.toast_requested.emit(
					"%s kabur kesal: \"Lama amat bang operatornya!\"" % customer_name,
					"warning"
				)
				state = State.LEAVE
				_navigate_to(exit_pos)
				_update_label()

		State.WALK_TO_PC:
			if not is_instance_valid(assigned_station):
				state = State.LEAVE
				_navigate_to(exit_pos)
				return
			if _follow_path(delta):
				state = State.PLAYING
				global_position = assigned_station.get_seat_world_pos()
				rotation.y = assigned_station.get_seat_forward_yaw()
				visual_root.position.y = -0.26
				left_arm.rotation_degrees.x = -56.0
				right_arm.rotation_degrees.x = -56.0
				left_leg.rotation_degrees.x = -76.0
				right_leg.rotation_degrees.x = -76.0
				_update_label()

		State.PLAYING:
			walk_anim_t += delta * 6.0
			left_arm.rotation_degrees.x = -56.0 + sin(walk_anim_t) * 4.5
			right_arm.rotation_degrees.x = -56.0 + cos(walk_anim_t * 1.3) * 4.5

		State.LEAVE:
			if _follow_path(delta):
				queue_free()


func _follow_path(delta: float) -> bool:
	if path_idx >= path_points.size():
		return true
	var target: Vector3 = path_points[path_idx]
	var to_target := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	var dist: float = to_target.length()
	if dist < 0.22:
		path_idx += 1
		return path_idx >= path_points.size()

	var dir: Vector3 = to_target / dist
	velocity = dir * move_speed
	global_position += velocity * delta
	global_position.y = 0.0
	_face_towards(target)
	_animate_walk(delta)
	return false


func _face_towards(target: Vector3) -> void:
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if flat.length_squared() > 0.001:
		var target_yaw: float = atan2(flat.x, flat.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 0.18)


func _animate_walk(delta: float) -> void:
	walk_anim_t += delta * 9.0
	var swing: float = sin(walk_anim_t) * 26.0
	left_leg.rotation_degrees.x = swing
	right_leg.rotation_degrees.x = -swing
	left_arm.rotation_degrees.x = -swing * 0.72
	right_arm.rotation_degrees.x = swing * 0.72


func _reset_limbs(delta: float) -> void:
	var k: float = clampf(delta * 8.0, 0.0, 1.0)
	left_leg.rotation_degrees.x = lerpf(left_leg.rotation_degrees.x, 0.0, k)
	right_leg.rotation_degrees.x = lerpf(right_leg.rotation_degrees.x, 0.0, k)
	left_arm.rotation_degrees.x = lerpf(left_arm.rotation_degrees.x, 0.0, k)
	right_arm.rotation_degrees.x = lerpf(right_arm.rotation_degrees.x, 0.0, k)


func _navigate_to(dest: Vector3) -> void:
	var nav: NavGridManager = get_tree().get_first_node_in_group("nav_grid") as NavGridManager
	if nav:
		path_points = nav.get_world_path(global_position, dest)
	else:
		path_points = PackedVector3Array([dest])
	path_idx = 0


func get_interact_prompt() -> String:
	if state == State.WAIT_BILLING:
		var pref: String = " [Minat Gaming]" if prefer_gaming else ""
		return "[E] Layani %s — %s%s (Atau lewat PC Operator)" % [customer_name, requested_package["label"], pref]
	return "%s (%s)" % [customer_name, archetype]


func interact(_player: Node) -> void:
	if state != State.WAIT_BILLING:
		return
	var best_station: Node = GameState.find_best_station_for(prefer_gaming)
	if best_station == null:
		EventBus.toast_requested.emit("Tidak ada bilik PC lengkap yang kosong! Rakit/tunggu selesai dulu.", "warning")
		return
	GameState.assign_customer_to_station(self, best_station)


func _update_label() -> void:
	if not is_instance_valid(info_label):
		return
	match state:
		State.WALK_TO_COUNTER:
			info_label.text = "%s (%s)" % [customer_name, archetype]
			info_label.modulate = Color(0.95, 0.95, 0.95)
		State.WAIT_BILLING:
			var pref: String = "\n(Mau PC Gaming!)" if prefer_gaming else ""
			info_label.text = "%s (%s)\n\"Bang, %s!\"%s\n[%dd]" % [
				customer_name, archetype, requested_package["label"], pref, int(ceil(wait_timer))
			]
			info_label.modulate = Color(1.0, 0.88, 0.28) if wait_timer > 15.0 else Color(1.0, 0.35, 0.25)
		State.WALK_TO_PC:
			var code: String = assigned_station.station_code if is_instance_valid(assigned_station) else "PC"
			info_label.text = "%s -> %s" % [customer_name, code]
			info_label.modulate = Color(0.45, 0.95, 0.55)
		State.PLAYING:
			info_label.text = ""
		State.LEAVE:
			info_label.text = "%s (Pulang)" % customer_name
			info_label.modulate = Color(0.75, 0.82, 0.90)


func _build_collision_and_visuals() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.68
	col.shape = cap
	col.position = Vector3(0.0, 0.84, 0.0)
	add_child(col)

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	visual_root.scale = Vector3.ONE * _height_scale
	add_child(visual_root)

	var skin_mat := ProceduralMaterials.get_solid("npc_skin", Color(0.82, 0.63, 0.48), 0.62)
	var hair_mat := ProceduralMaterials.get_solid("npc_hair", Color(0.08, 0.07, 0.07), 0.78)
	var shirt_mat := ProceduralMaterials.get_fabric("npc_shirt_" + str(shirt_color.to_html(false)), shirt_color)
	var pants_mat := ProceduralMaterials.get_fabric("npc_jeans", Color(0.16, 0.21, 0.30))
	var shoe_mat := ProceduralMaterials.get_leather("npc_shoe", Color(0.12, 0.12, 0.14))
	var sole_mat := ProceduralMaterials.get_solid("npc_sole", Color(0.92, 0.92, 0.90), 0.7)
	var eye_mat := ProceduralMaterials.get_solid("npc_eye", Color(0.05, 0.05, 0.06), 0.15)

	# Smooth sculpted torso (capsule + subtle shoulder width) & neck
	var torso := _cap(visual_root, Vector3(0.0, 1.06, 0.0), 0.17, 0.58, shirt_mat)
	torso.scale = Vector3(1.18, 1.0, 0.76)
	_cyl(visual_root, Vector3(0.0, 1.36, 0.0), 0.055, 0.062, 0.10, skin_mat)

	# Smooth Head + Sculpted Hair Cap + Eyes
	var head := _sph(visual_root, Vector3(0.0, 1.50, 0.0), 0.125, 0.27, skin_mat)
	head.scale = Vector3(0.94, 1.04, 1.0)
	var hair := _sph(visual_root, Vector3(0.0, 1.55, -0.022), 0.132, 0.23, hair_mat)
	hair.scale = Vector3(0.98, 0.92, 1.04)
	_sph(visual_root, Vector3(-0.042, 1.50, 0.112), 0.014, 0.026, eye_mat)
	_sph(visual_root, Vector3(0.042, 1.50, 0.112), 0.014, 0.026, eye_mat)

	# Optional Student Backpack on back (-Z)
	if _has_backpack:
		var bag_mat := ProceduralMaterials.get_fabric("npc_bag", Color(0.18, 0.20, 0.24))
		var bag := _cap(visual_root, Vector3(0.0, 1.08, -0.17), 0.12, 0.36, bag_mat)
		bag.scale = Vector3(1.25, 1.0, 0.65)

	# Smooth Capsule Legs + Detailed Sneakers
	left_leg = Node3D.new()
	left_leg.position = Vector3(-0.10, 0.78, 0.0)
	visual_root.add_child(left_leg)
	_cap(left_leg, Vector3(0.0, -0.34, 0.0), 0.072, 0.68, pants_mat)
	_box(left_leg, Vector3(0.0, -0.71, 0.04), Vector3(0.11, 0.08, 0.22), shoe_mat)
	_box(left_leg, Vector3(0.0, -0.755, 0.04), Vector3(0.115, 0.022, 0.23), sole_mat)

	right_leg = Node3D.new()
	right_leg.position = Vector3(0.10, 0.78, 0.0)
	visual_root.add_child(right_leg)
	_cap(right_leg, Vector3(0.0, -0.34, 0.0), 0.072, 0.68, pants_mat)
	_box(right_leg, Vector3(0.0, -0.71, 0.04), Vector3(0.11, 0.08, 0.22), shoe_mat)
	_box(right_leg, Vector3(0.0, -0.755, 0.04), Vector3(0.115, 0.022, 0.23), sole_mat)

	# Smooth Capsule Arms with short-sleeve + skin forearm/hand
	left_arm = Node3D.new()
	left_arm.position = Vector3(-0.24, 1.28, 0.0)
	visual_root.add_child(left_arm)
	_cap(left_arm, Vector3(0.0, -0.12, 0.0), 0.056, 0.26, shirt_mat)
	_cap(left_arm, Vector3(0.0, -0.33, 0.0), 0.046, 0.28, skin_mat)

	right_arm = Node3D.new()
	right_arm.position = Vector3(0.24, 1.28, 0.0)
	visual_root.add_child(right_arm)
	_cap(right_arm, Vector3(0.0, -0.12, 0.0), 0.056, 0.26, shirt_mat)
	_cap(right_arm, Vector3(0.0, -0.33, 0.0), 0.046, 0.28, skin_mat)

	info_label = Label3D.new()
	info_label.font_size = 30
	info_label.pixel_size = 0.004
	info_label.outline_size = 8
	info_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	info_label.position = Vector3(0.0, 2.02, 0.0)
	add_child(info_label)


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


func _sph(parent: Node, pos: Vector3, r: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 20
	s.rings = 12
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _cyl(parent: Node, pos: Vector3, rt: float, rb: float, h: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = 16
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

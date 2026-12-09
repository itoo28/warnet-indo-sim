@tool
class_name CustomerNPC
extends CharacterBody3D

const HumanBuilder = preload("res://scripts/systems/npc_human_builder.gd")

enum State {
	WALK_TO_COUNTER,
	WAIT_BILLING,
	WALK_TO_PC,
	PLAYING,
	LEAVE,
}

const FEMALE_NAMES: Array[String] = ["Salsa", "Nadia", "Mbak Tiara"]
const SKIN_TONES: Array[String] = ["kuning_langsat", "sawo_matang", "warm_tan", "cerah_hangat", "coklat_manis"]
const HAIR_COLORS: Array[Color] = [
	Color(0.06, 0.05, 0.045),
	Color(0.09, 0.07, 0.055),
	Color(0.14, 0.10, 0.075),
	Color(0.05, 0.045, 0.05),
]
const IRIS_COLORS: Array[Color] = [
	Color(0.18, 0.11, 0.07),
	Color(0.24, 0.14, 0.08),
	Color(0.14, 0.09, 0.06),
]
const JEANS_COLORS: Array[Color] = [
	Color(0.15, 0.21, 0.32),
	Color(0.12, 0.14, 0.18),
	Color(0.22, 0.28, 0.38),
	Color(0.26, 0.24, 0.20),
]
const SHOE_COLORS: Array[Color] = [
	Color(0.12, 0.12, 0.14),
	Color(0.18, 0.24, 0.38),
	Color(0.55, 0.16, 0.16),
	Color(0.86, 0.85, 0.82),
	Color(0.22, 0.24, 0.22),
]
const HIJAB_COLORS: Array[Color] = [
	Color(0.16, 0.18, 0.26),
	Color(0.42, 0.24, 0.26),
	Color(0.24, 0.30, 0.28),
	Color(0.68, 0.56, 0.48),
	Color(0.12, 0.12, 0.14),
]

var customer_name: String = "Budi"
var archetype: String = "Mahasiswa"
var prefer_gaming: bool = false
var trash_chance: float = 0.35
var requested_package: Dictionary = {}
var assigned_station: Node = null
var exit_pos: Vector3 = Vector3(11.0, 0.0, 10.1)
var queue_target: Vector3 = Vector3(-2.1, 0.0, 3.3)

var state: State = State.WALK_TO_COUNTER
var move_speed: float = 2.35
var path_points: PackedVector3Array = PackedVector3Array()
var path_idx: int = 0
var wait_timer: float = 55.0
var max_wait_timer: float = 55.0

var visual_root: Node3D
var skeleton: Skeleton3D
var backpack_node: Node3D
var info_label: Label3D
var _rest_positions: Array[Vector3] = []

# Appearance profile
var shirt_color: Color = Color(0.20, 0.42, 0.72)
var _height_scale: float = 1.0
var _has_backpack: bool = false
var _appearance_spec: Dictionary = {}
var _profile_initialized: bool = false

# Smooth skeletal animation state
var _anim_t: float = 0.0
var _idle_t: float = 0.0
var _blink_timer: float = 2.8
var _blink_duration: float = 0.0
var _current_pose_rot: Array[Vector3] = []
var _current_hips_offset: Vector3 = Vector3.ZERO
var _is_walking_frame: bool = false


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
	_has_backpack = (archetype == "Anak SMA" or archetype == "Mahasiswa") and randf() < 0.72
	requested_package = ItemCatalog.BILLING_PACKAGES.pick_random()
	queue_target = p_queue_pos
	exit_pos = p_exit_pos
	_appearance_spec = _generate_appearance_spec()
	_profile_initialized = true


func _generate_appearance_spec() -> Dictionary:
	var is_female: bool = customer_name in FEMALE_NAMES
	var body_build: String = "adult_male"
	var outfit: String = "tshirt_jeans"
	var hair_style: String = "comma_curtain"
	var chosen_shirt: Color = shirt_color
	var chosen_pants: Color = JEANS_COLORS.pick_random()
	var has_stubble: bool = false
	var has_glasses: bool = false
	var has_headset: bool = false

	match archetype:
		"Bocil Warnet":
			body_build = "child"
			outfit = "tshirt_shorts" if randf() < 0.65 else "tshirt_jeans"
			hair_style = "messy_crop" if randf() < 0.65 else "side_part"
			chosen_pants = Color(0.16, 0.20, 0.28) if outfit == "tshirt_shorts" else JEANS_COLORS.pick_random()
		"Anak SMA":
			body_build = "teen_female" if is_female else "teen_male"
			var wear_uniform: bool = randf() < 0.72
			if wear_uniform:
				outfit = "sma_uniform"
				chosen_shirt = Color(0.92, 0.93, 0.95) # Classic Indonesian white SMA uniform
				chosen_pants = Color(0.42, 0.45, 0.50) # Classic abu-abu SMA trousers
			else:
				outfit = "tshirt_jeans" if randf() < 0.65 else "polo_jeans"
			if is_female:
				var f_styles: Array[String] = ["hijab", "ponytail_female", "bob_female"]
				hair_style = f_styles.pick_random()
			else:
				var m_styles: Array[String] = ["side_part", "messy_crop", "comma_curtain"]
				hair_style = m_styles.pick_random()
			has_glasses = randf() < 0.24
		"Mahasiswa":
			body_build = "adult_female" if is_female else "adult_male"
			var m_outfits: Array[String] = ["hoodie_jeans", "polo_jeans", "tshirt_jeans"]
			outfit = m_outfits.pick_random()
			if is_female:
				var f_styles: Array[String] = ["hijab", "bob_female", "ponytail_female"]
				hair_style = f_styles.pick_random()
			else:
				var m_styles: Array[String] = ["comma_curtain", "side_part", "messy_crop"]
				hair_style = m_styles.pick_random()
				has_stubble = randf() < 0.35
			has_glasses = randf() < 0.30
		"Pro Gamer Lokal":
			body_build = "adult_male"
			outfit = "hoodie_jeans" if randf() < 0.68 else "tshirt_jeans"
			hair_style = "comma_curtain" if randf() < 0.55 else "messy_crop"
			chosen_pants = Color(0.11, 0.12, 0.14) if randf() < 0.6 else Color(0.16, 0.21, 0.30)
			has_headset = randf() < 0.65
			has_stubble = randf() < 0.45
			has_glasses = randf() < 0.22
		_:
			body_build = "adult_female" if is_female else "adult_male"
			outfit = "tshirt_jeans"
			hair_style = "bob_female" if is_female else "comma_curtain"

	var bag_colors: Array[Color] = [
		Color(0.14, 0.16, 0.20),
		Color(0.18, 0.25, 0.36),
		Color(0.32, 0.16, 0.16),
		Color(0.20, 0.26, 0.22),
	]

	return {
		"body_build": body_build,
		"outfit": outfit,
		"hair_style": hair_style,
		"skin_id": SKIN_TONES.pick_random(),
		"has_stubble": has_stubble,
		"shirt_color": chosen_shirt,
		"pants_color": chosen_pants,
		"hair_color": HAIR_COLORS.pick_random(),
		"hijab_color": HIJAB_COLORS.pick_random(),
		"shoe_color": SHOE_COLORS.pick_random(),
		"iris_color": IRIS_COLORS.pick_random(),
		"has_backpack": _has_backpack,
		"backpack_color": bag_colors.pick_random(),
		"has_glasses": has_glasses,
		"has_headset": has_headset,
	}


func _get_default_editor_spec() -> Dictionary:
	return {
		"body_build": "adult_male",
		"outfit": "tshirt_jeans",
		"hair_style": "comma_curtain",
		"skin_id": "warm_tan",
		"has_stubble": false,
		"shirt_color": Color(0.18, 0.40, 0.72),
		"pants_color": Color(0.15, 0.21, 0.32),
		"hair_color": Color(0.08, 0.065, 0.055),
		"hijab_color": Color(0.22, 0.20, 0.26),
		"shoe_color": Color(0.14, 0.14, 0.16),
		"iris_color": Color(0.20, 0.12, 0.07),
		"has_backpack": false,
		"backpack_color": Color(0.16, 0.18, 0.22),
		"has_glasses": false,
		"has_headset": false,
	}


func apply_custom_spec(spec: Dictionary, height_scale: float = 1.0) -> void:
	_appearance_spec = spec.duplicate()
	_height_scale = height_scale
	_profile_initialized = true
	if is_inside_tree():
		_rebuild_visuals()


func _ready() -> void:
	_init_pose_arrays()
	if not _profile_initialized:
		_appearance_spec = _get_default_editor_spec()

	if Engine.is_editor_hint():
		_build_collision_and_visuals()
		_apply_idle_pose(0.0, true)
		if is_instance_valid(info_label):
			info_label.text = "Pelanggan Warnet (Preview)"
		return

	GameState.register_active_customer(self)
	_build_collision_and_visuals()
	_apply_idle_pose(0.0, true)
	_navigate_to(queue_target)
	_update_label()


func _init_pose_arrays() -> void:
	_current_pose_rot.resize(HumanBuilder.BONE_NAMES.size())
	for i in range(_current_pose_rot.size()):
		_current_pose_rot[i] = Vector3.ZERO
	_current_hips_offset = Vector3.ZERO
	_blink_timer = randf_range(1.8, 4.5)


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
	if is_instance_valid(backpack_node):
		backpack_node.visible = true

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

	_is_walking_frame = false
	_idle_t += delta
	_update_blink(delta)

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
			_apply_idle_pose(delta, false)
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
				# Hide backpack while seated so it doesn't clip through chair backrest
				if is_instance_valid(backpack_node):
					backpack_node.visible = false
				_apply_sitting_pose(delta, true)
				_update_label()

		State.PLAYING:
			_apply_sitting_pose(delta, false)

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
	_is_walking_frame = true
	_apply_walk_pose(delta)
	return false


func _face_towards(target: Vector3) -> void:
	var flat := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
	if flat.length_squared() > 0.001:
		var target_yaw: float = atan2(flat.x, flat.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 0.18)


# ------------------------------------------------------------------------------
# LIFELIKE PROCEDURAL SKELETAL ANIMATIONS (20-BONE ANATOMICAL RIG)
# ------------------------------------------------------------------------------
func _update_blink(delta: float) -> void:
	if _blink_duration > 0.0:
		_blink_duration = maxf(_blink_duration - delta, 0.0)
	else:
		_blink_timer -= delta
		if _blink_timer <= 0.0:
			_blink_duration = 0.15
			_blink_timer = randf_range(2.6, 5.4)


func _get_blink_angle_deg() -> float:
	if _blink_duration <= 0.0:
		return 0.0
	var phase: float = 1.0 - (_blink_duration / 0.15)
	return sin(phase * PI) * 28.0


func _apply_walk_pose(delta: float, instant: bool = false) -> void:
	_anim_t += delta * 7.8
	var s: float = sin(_anim_t)
	var c: float = cos(_anim_t)
	var targets: Array[Vector3] = _make_zero_targets()

	# Natural human bipedal gait:
	# - Pelvis bounces slightly twice per stride & sways gently side-to-side
	var bob_y: float = absf(c) * 0.024 - 0.014
	var sway_x: float = s * 0.015
	var hips_off := Vector3(sway_x, bob_y, 0.0)

	targets[HumanBuilder.BoneIdx.HIPS] = Vector3(2.5, s * 5.5, -s * 2.2)
	# Counter-rotation of spine & chest keeps shoulders balanced naturally!
	targets[HumanBuilder.BoneIdx.SPINE] = Vector3(2.5, -s * 4.0, s * 1.5)
	targets[HumanBuilder.BoneIdx.CHEST] = Vector3(1.5, -s * 5.5, s * 1.2)
	targets[HumanBuilder.BoneIdx.NECK] = Vector3(-1.5, s * 2.0, 0.0)
	targets[HumanBuilder.BoneIdx.HEAD] = Vector3(-1.0, s * 2.5, 0.0)

	# Thighs swing forward (-X) and back (+X); knees bend (+X) primarily during swing phase!
	var l_thigh_x: float = -s * 26.0
	var r_thigh_x: float = s * 26.0
	var l_knee_x: float = maxf(0.0, -c) * 34.0 + maxf(0.0, s) * 14.0 + 4.0
	var r_knee_x: float = maxf(0.0, c) * 34.0 + maxf(0.0, -s) * 14.0 + 4.0

	targets[HumanBuilder.BoneIdx.THIGH_L] = Vector3(l_thigh_x, 0.0, 0.8)
	targets[HumanBuilder.BoneIdx.SHIN_L] = Vector3(l_knee_x, 0.0, 0.0)
	targets[HumanBuilder.BoneIdx.FOOT_L] = Vector3(-l_knee_x * 0.35 + c * 8.0, 0.0, 0.0)

	targets[HumanBuilder.BoneIdx.THIGH_R] = Vector3(r_thigh_x, 0.0, -0.8)
	targets[HumanBuilder.BoneIdx.SHIN_R] = Vector3(r_knee_x, 0.0, 0.0)
	targets[HumanBuilder.BoneIdx.FOOT_R] = Vector3(-r_knee_x * 0.35 - c * 8.0, 0.0, 0.0)

	# Natural opposite arm swing with relaxed shoulder angle & realistic elbow flex!
	var l_arm_x: float = s * 20.0
	var r_arm_x: float = -s * 20.0
	targets[HumanBuilder.BoneIdx.UPPER_ARM_L] = Vector3(l_arm_x, 0.0, 5.5)
	targets[HumanBuilder.BoneIdx.FOREARM_L] = Vector3(-12.0 - maxf(0.0, -s) * 18.0, 0.0, -2.0)
	targets[HumanBuilder.BoneIdx.HAND_L] = Vector3(-4.0, -6.0, 0.0)

	targets[HumanBuilder.BoneIdx.UPPER_ARM_R] = Vector3(r_arm_x, 0.0, -5.5)
	targets[HumanBuilder.BoneIdx.FOREARM_R] = Vector3(-12.0 - maxf(0.0, s) * 18.0, 0.0, 2.0)
	targets[HumanBuilder.BoneIdx.HAND_R] = Vector3(-4.0, 6.0, 0.0)

	targets[HumanBuilder.BoneIdx.EYELIDS] = Vector3(_get_blink_angle_deg(), 0.0, 0.0)
	_blend_and_apply_pose(targets, hips_off, 1.0 if instant else delta * 12.0)


func _apply_idle_pose(delta: float, instant: bool) -> void:
	var breath: float = sin(_idle_t * 2.1)
	var sway: float = sin(_idle_t * 0.75)
	var glance: float = sin(_idle_t * 0.48) * 9.0
	var targets: Array[Vector3] = _make_zero_targets()

	# Subtle natural standing posture (relaxed elbows, slight weight shift, breathing, gentle head glance)
	var hips_off := Vector3(sway * 0.008, breath * 0.003, 0.0)
	targets[HumanBuilder.BoneIdx.HIPS] = Vector3(0.0, sway * 1.5, -sway * 1.2)
	targets[HumanBuilder.BoneIdx.SPINE] = Vector3(1.0 + breath * 0.7, -sway * 1.0, sway * 0.8)
	targets[HumanBuilder.BoneIdx.CHEST] = Vector3(-0.8 - breath * 1.2, 0.0, 0.0)
	targets[HumanBuilder.BoneIdx.NECK] = Vector3(1.0, glance * 0.35, 0.0)
	targets[HumanBuilder.BoneIdx.HEAD] = Vector3(breath * 0.8, glance * 0.65, sin(_idle_t * 0.6) * 1.8)

	# Relaxed natural arms hanging slightly away from sides with soft elbow bend (NEVER stiff T/I-pose!)
	targets[HumanBuilder.BoneIdx.UPPER_ARM_L] = Vector3(2.0, 0.0, 5.5 + breath * 0.7)
	targets[HumanBuilder.BoneIdx.FOREARM_L] = Vector3(-11.0, 0.0, -3.0)
	targets[HumanBuilder.BoneIdx.HAND_L] = Vector3(-3.0, -8.0, 2.0)

	targets[HumanBuilder.BoneIdx.UPPER_ARM_R] = Vector3(2.0, 0.0, -5.5 - breath * 0.7)
	targets[HumanBuilder.BoneIdx.FOREARM_R] = Vector3(-11.0, 0.0, 3.0)
	targets[HumanBuilder.BoneIdx.HAND_R] = Vector3(-3.0, 8.0, -2.0)

	# Slight natural athletic stance in legs
	targets[HumanBuilder.BoneIdx.THIGH_L] = Vector3(-1.5, 4.0, 2.2)
	targets[HumanBuilder.BoneIdx.SHIN_L] = Vector3(3.0, 0.0, 0.0)
	targets[HumanBuilder.BoneIdx.FOOT_L] = Vector3(-1.5, 0.0, -1.8)

	targets[HumanBuilder.BoneIdx.THIGH_R] = Vector3(-1.5, -4.0, -2.2)
	targets[HumanBuilder.BoneIdx.SHIN_R] = Vector3(3.0, 0.0, 0.0)
	targets[HumanBuilder.BoneIdx.FOOT_R] = Vector3(-1.5, 0.0, 1.8)

	targets[HumanBuilder.BoneIdx.EYELIDS] = Vector3(_get_blink_angle_deg(), 0.0, 0.0)
	_blend_and_apply_pose(targets, hips_off, 1.0 if instant else delta * 7.5)


func _apply_sitting_pose(delta: float, instant: bool) -> void:
	_anim_t += delta * 5.2
	var targets: Array[Vector3] = _make_zero_targets()

	# Align hips accurately onto the PC chair seat cushion (~0.495m world Y) regardless of NPC height_scale!
	var target_world_hip_y: float = 0.552
	var local_hip_y: float = target_world_hip_y / maxf(_height_scale, 0.72)
	var rest_hip_y: float = _rest_positions[HumanBuilder.BoneIdx.HIPS].y if _rest_positions.size() > 0 else 0.905
	var hips_off := Vector3(0.0, local_hip_y - rest_hip_y, 0.045)

	var lean_sway: float = sin(_anim_t * 0.42) * 1.8
	var breath: float = sin(_anim_t * 0.55) * 0.9

	# Seated ergonomic gamer posture: slightly forward lean toward monitor, head focused on screen!
	targets[HumanBuilder.BoneIdx.HIPS] = Vector3(-2.0, 0.0, 0.0)
	targets[HumanBuilder.BoneIdx.SPINE] = Vector3(8.0 + breath * 0.5, lean_sway * 0.5, lean_sway * 0.4)
	targets[HumanBuilder.BoneIdx.CHEST] = Vector3(7.5 + breath * 0.6, lean_sway * 0.6, 0.0)
	targets[HumanBuilder.BoneIdx.NECK] = Vector3(-4.5, -lean_sway * 0.4, 0.0)
	targets[HumanBuilder.BoneIdx.HEAD] = Vector3(-7.0 + sin(_anim_t * 0.8) * 1.4, sin(_anim_t * 0.65) * 3.5, 0.0)

	# Thighs horizontal forward under desk, knees bent ~84° downward, feet resting cleanly on floor!
	targets[HumanBuilder.BoneIdx.THIGH_L] = Vector3(-83.0, 5.5, 4.0)
	targets[HumanBuilder.BoneIdx.SHIN_L] = Vector3(85.0, 0.0, -2.5)
	targets[HumanBuilder.BoneIdx.FOOT_L] = Vector3(1.0, 0.0, 0.0)

	targets[HumanBuilder.BoneIdx.THIGH_R] = Vector3(-83.0, -5.5, -4.0)
	targets[HumanBuilder.BoneIdx.SHIN_R] = Vector3(85.0, 0.0, 2.5)
	targets[HumanBuilder.BoneIdx.FOOT_R] = Vector3(1.0, 0.0, 0.0)

	# Left Arm (+X) poised directly over WASD keyboard with crisp typing/gaming motion & palm turned DOWN!
	var kb_tap: float = sin(_anim_t * 2.6) * 2.2 + cos(_anim_t * 4.1) * 1.2
	targets[HumanBuilder.BoneIdx.SHOULDER_L] = Vector3(0.0, -6.0, 0.0)
	targets[HumanBuilder.BoneIdx.UPPER_ARM_L] = Vector3(-43.0, -8.0, 6.0)
	targets[HumanBuilder.BoneIdx.FOREARM_L] = Vector3(-48.0 + kb_tap * 0.6, -10.0, 0.0)
	targets[HumanBuilder.BoneIdx.HAND_L] = Vector3(6.0 + kb_tap, -85.0, 0.0)

	# Right Arm (-X) gripping mouse with realistic horizontal flicks & clicks & palm turned DOWN!
	var mouse_flick: float = sin(_anim_t * 1.4) * 5.5 + sin(_anim_t * 3.3) * 2.0
	var mouse_click: float = maxf(0.0, sin(_anim_t * 4.8)) * 1.8
	targets[HumanBuilder.BoneIdx.SHOULDER_R] = Vector3(0.0, 5.0, 0.0)
	targets[HumanBuilder.BoneIdx.UPPER_ARM_R] = Vector3(-43.0, 4.0 + mouse_flick * 0.25, -6.0)
	targets[HumanBuilder.BoneIdx.FOREARM_R] = Vector3(-47.0, 5.0 + mouse_flick * 0.75, 0.0)
	targets[HumanBuilder.BoneIdx.HAND_R] = Vector3(5.0 + mouse_click, 85.0, 0.0)

	targets[HumanBuilder.BoneIdx.EYELIDS] = Vector3(_get_blink_angle_deg(), 0.0, 0.0)
	_blend_and_apply_pose(targets, hips_off, 1.0 if instant else delta * 9.0)


func _make_zero_targets() -> Array[Vector3]:
	var arr: Array[Vector3] = []
	arr.resize(HumanBuilder.BONE_NAMES.size())
	arr.fill(Vector3.ZERO)
	return arr


func _blend_and_apply_pose(targets_deg: Array[Vector3], hips_offset: Vector3, blend_k: float) -> void:
	if not is_instance_valid(skeleton):
		return
	var k: float = clampf(blend_k, 0.0, 1.0)
	_current_hips_offset = _current_hips_offset.lerp(hips_offset, k)

	var base_hips: Vector3 = _rest_positions[0] if _rest_positions.size() > 0 else Vector3(0.0, 0.905, 0.0)
	skeleton.set_bone_pose_position(0, base_hips + _current_hips_offset)

	var count: int = mini(_current_pose_rot.size(), targets_deg.size())
	for i in range(count):
		_current_pose_rot[i] = _current_pose_rot[i].lerp(targets_deg[i], k)
		var r: Vector3 = _current_pose_rot[i]
		var q := Quaternion.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z)))
		skeleton.set_bone_pose_rotation(i, q)


func set_preview_pose(pose_name: String, anim_phase: float = 0.0) -> void:
	_anim_t = anim_phase
	_idle_t = anim_phase
	match pose_name:
		"walk":
			if is_instance_valid(backpack_node):
				backpack_node.visible = true
			_apply_walk_pose(0.0, true)
		"sit":
			if is_instance_valid(backpack_node):
				backpack_node.visible = false
			_apply_sitting_pose(0.0, true)
		_:
			if is_instance_valid(backpack_node):
				backpack_node.visible = true
			_apply_idle_pose(0.0, true)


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
	cap.radius = 0.26
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	_rebuild_visuals()

	info_label = Label3D.new()
	info_label.font_size = 30
	info_label.pixel_size = 0.004
	info_label.outline_size = 8
	info_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	info_label.position = Vector3(0.0, 2.02 * _height_scale, 0.0)
	add_child(info_label)


func _rebuild_visuals() -> void:
	if is_instance_valid(visual_root):
		remove_child(visual_root)
		visual_root.queue_free()

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	visual_root.scale = Vector3.ONE * _height_scale
	add_child(visual_root)

	var built: Dictionary = HumanBuilder.build_character(visual_root, _appearance_spec)
	skeleton = built["skeleton"]
	_rest_positions = built["rest_positions"]
	backpack_node = built["backpack_node"]

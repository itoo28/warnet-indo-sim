@tool
class_name CoolingUnit
extends StaticBody3D

@export_enum("kipas_angin", "ac_split") var item_id: String = "kipas_angin":
	set(value):
		item_id = value
		if is_inside_tree() and Engine.is_editor_hint():
			for c in get_children():
				c.queue_free()
			_build_collision_and_visuals()

var is_ghost_preview: bool = false
var comfort_bonus: float = 18.0
var daily_power_cost: int = 8000
var visual_root: Node3D
var fan_blades: Node3D = null


func configure_item(p_item_id: String) -> void:
	item_id = p_item_id


func _ready() -> void:
	if is_ghost_preview:
		_build_visuals_only()
		return
	if Engine.is_editor_hint():
		_build_collision_and_visuals()
		return
	var item: Dictionary = ItemCatalog.get_item(item_id)
	if not item.is_empty():
		comfort_bonus = float(item["comfort_bonus"])
		daily_power_cost = int(item["daily_power_cost"])
	_build_collision_and_visuals()
	GameState.register_cooling(self)


func _exit_tree() -> void:
	if Engine.is_editor_hint() or is_ghost_preview:
		return
	GameState.unregister_cooling(self)


func _process(delta: float) -> void:
	if is_instance_valid(fan_blades):
		fan_blades.rotate_z(delta * 13.0)


func can_relocate() -> bool:
	return true


func get_interact_prompt() -> String:
	if Engine.is_editor_hint():
		return ""
	var item: Dictionary = ItemCatalog.get_item(item_id)
	return "[E] Info %s (+%d%% Nyaman)" % [item.get("name", "Pendingin"), int(comfort_bonus)]


func interact(_player: Node) -> void:
	var item: Dictionary = ItemCatalog.get_item(item_id)
	EventBus.toast_requested.emit(
		"%s aktif! Kenyamanan ruangan sekarang %d%%." % [item.get("name", "Pendingin"), int(GameState.get_room_comfort())],
		"info"
	)


func _build_collision_and_visuals() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 1.65, 0.55)
	col.shape = shape
	col.position = Vector3(0.0, 0.825, 0.0)
	add_child(col)

	_build_visuals_only()


func _build_visuals_only() -> void:
	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	if item_id == "ac_split":
		_build_standing_ac()
	else:
		_build_standing_fan()


func _build_standing_ac() -> void:
	var body_mat := ProceduralMaterials.get_solid("ac_white", Color(0.94, 0.95, 0.97), 0.22, 0.08)
	var trim_mat := ProceduralMaterials.get_brushed_metal("ac_trim", Color(0.76, 0.78, 0.82), 0.25, 0.75)
	var vent_mat := ProceduralMaterials.get_solid("ac_vent", Color(0.11, 0.13, 0.16), 0.5)
	var glass_panel := ProceduralMaterials.get_solid("ac_display", Color(0.04, 0.06, 0.09), 0.12, 0.2)
	var led_mat := ProceduralMaterials.get_solid("ac_led", Color(0.16, 0.90, 1.0), 0.2, 0.0, Color(0.16, 0.90, 1.0), 2.4)

	# Sleek modern floor-standing inverter AC cabinet
	_box(Vector3(0.0, 0.05, 0.0), Vector3(0.58, 0.10, 0.40), trim_mat)
	_box(Vector3(0.0, 0.98, 0.0), Vector3(0.54, 1.78, 0.34), body_mat)
	_box(Vector3(-0.27, 0.98, 0.0), Vector3(0.02, 1.78, 0.34), trim_mat)
	_box(Vector3(0.27, 0.98, 0.0), Vector3(0.02, 1.78, 0.34), trim_mat)

	# Upper motorized louver air outlet with horizontal slats
	_box(Vector3(0.0, 1.54, 0.165), Vector3(0.44, 0.34, 0.03), vent_mat)
	for i in range(5):
		_box(Vector3(0.0, 1.42 + float(i) * 0.06, 0.18), Vector3(0.42, 0.014, 0.025), body_mat)

	# Lower intake grille
	_box(Vector3(0.0, 0.42, 0.168), Vector3(0.44, 0.48, 0.02), ProceduralMaterials.get_pc_mesh_grille())

	# Black touch control strip + glowing 18°C digital readout
	_box(Vector3(0.0, 1.18, 0.172), Vector3(0.28, 0.14, 0.015), glass_panel)
	_box(Vector3(0.10, 1.18, 0.182), Vector3(0.025, 0.025, 0.01), led_mat)
	if not is_ghost_preview:
		var temp := Label3D.new()
		temp.double_sided = false
		temp.text = "18°C"
		temp.font_size = 28
		temp.pixel_size = 0.0022
		temp.modulate = Color(0.25, 0.95, 1.0)
		temp.position = Vector3(-0.02, 1.18, 0.185)
		visual_root.add_child(temp)


func _build_standing_fan() -> void:
	var base_mat := ProceduralMaterials.get_solid("fan_base", Color(0.16, 0.18, 0.21), 0.35, 0.2)
	var chrome := ProceduralMaterials.get_brushed_metal("fan_chrome", Color(0.84, 0.86, 0.88), 0.2, 0.88)
	var wire_mat := ProceduralMaterials.get_brushed_metal("fan_wire", Color(0.76, 0.78, 0.80), 0.3, 0.7)
	var blade_mat := ProceduralMaterials.get_solid("fan_blade", Color(0.12, 0.48, 0.82), 0.28, 0.1)

	# Round weighted pedestal base + control buttons + chrome telescopic pole
	_cyl(Vector3(0.0, 0.035, 0.0), 0.22, 0.24, 0.07, base_mat)
	_cyl(Vector3(0.0, 0.38, 0.0), 0.028, 0.032, 0.68, base_mat)
	_cyl(Vector3(0.0, 0.94, 0.0), 0.018, 0.020, 0.56, chrome)
	# Speed button panel on pole
	_box(Vector3(0.0, 0.62, 0.032), Vector3(0.07, 0.16, 0.04), base_mat)

	# Rounded rear motor casing
	var motor := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.085
	cap.height = 0.24
	motor.mesh = cap
	motor.material_override = base_mat
	motor.position = Vector3(0.0, 1.24, -0.05)
	motor.rotation_degrees.x = 90.0
	visual_root.add_child(motor)

	# Circular wire safety cage (TorusMesh front & rear rims + radial spokes!)
	for z_off in [0.04, 0.14]:
		var rim := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.23
		tor.outer_radius = 0.255
		tor.rings = 24
		tor.ring_segments = 12
		rim.mesh = tor
		rim.material_override = wire_mat
		rim.position = Vector3(0.0, 1.24, z_off)
		rim.rotation_degrees.x = 90.0
		visual_root.add_child(rim)

	# Rotating hub & 3 sculpted translucent-look blades
	fan_blades = Node3D.new()
	fan_blades.position = Vector3(0.0, 1.24, 0.09)
	visual_root.add_child(fan_blades)
	var hub := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = 0.045
	hc.bottom_radius = 0.05
	hc.height = 0.04
	hub.mesh = hc
	hub.material_override = base_mat
	hub.rotation_degrees.x = 90.0
	fan_blades.add_child(hub)

	for i in range(3):
		var blade_piv := Node3D.new()
		blade_piv.rotation_degrees.z = float(i) * 120.0
		fan_blades.add_child(blade_piv)
		var b_mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.11, 0.18, 0.012)
		b_mi.mesh = bm
		b_mi.material_override = blade_mat
		b_mi.position = Vector3(0.0, 0.12, 0.0)
		b_mi.rotation_degrees.y = 22.0
		blade_piv.add_child(b_mi)


func _box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	visual_root.add_child(mi)


func _cyl(pos: Vector3, rt: float, rb: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = 20
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	visual_root.add_child(mi)

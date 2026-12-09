@tool
class_name OpenSign
extends StaticBody3D

var board_mesh: MeshInstance3D
var label_front: Label3D
var label_back: Label3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.74, 0.40, 0.14)
	col.shape = shape
	add_child(col)

	var frame_mat := ProceduralMaterials.get_brushed_metal("sign_frame", Color(0.14, 0.16, 0.19), 0.32, 0.72)
	var cord_mat := ProceduralMaterials.get_solid("sign_cord", Color(0.20, 0.22, 0.25), 0.6)

	# Outer dark metallic frame so sign looks like a real shopfront door plaque
	_add_mesh_box(Vector3(0.0, 0.0, 0.0), Vector3(0.74, 0.40, 0.026), frame_mat)

	# Hanging cord V-shape + suction cup mounting dot at top
	var cord_l := _add_mesh_box(Vector3(-0.14, 0.28, 0.0), Vector3(0.012, 0.24, 0.012), cord_mat)
	cord_l.rotation_degrees.z = -38.0
	var cord_r := _add_mesh_box(Vector3(0.14, 0.28, 0.0), Vector3(0.012, 0.24, 0.012), cord_mat)
	cord_r.rotation_degrees.z = 38.0

	var cup := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.032
	cyl.bottom_radius = 0.032
	cyl.height = 0.024
	cup.mesh = cyl
	cup.material_override = frame_mat
	cup.position = Vector3(0.0, 0.37, 0.0)
	cup.rotation_degrees.x = 90.0
	add_child(cup)

	# Inner colored sign face (strictly larger than the text!)
	board_mesh = _add_mesh_box(Vector3(0.0, 0.0, 0.0), Vector3(0.68, 0.34, 0.034), ProceduralMaterials.get_solid("sign_init", Color(0.7, 0.15, 0.15)))

	# One-sided labels on each face (double_sided = false prevents mirror bleed-through!)
	label_front = _make_face_label(Vector3(0.0, 0.0, 0.021), 0.0)
	label_back = _make_face_label(Vector3(0.0, 0.0, -0.021), 180.0)
	add_child(label_front)
	add_child(label_back)

	if Engine.is_editor_hint():
		_on_shop_open_changed(false)
		return
	EventBus.shop_open_changed.connect(_on_shop_open_changed)
	_on_shop_open_changed(GameState.is_shop_open)


func _make_face_label(pos: Vector3, rot_y_deg: float) -> Label3D:
	var lbl := Label3D.new()
	lbl.double_sided = false
	lbl.font_size = 36
	lbl.pixel_size = 0.0022
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.05, 0.08, 0.08)
	lbl.modulate = Color(0.98, 0.99, 1.0)
	lbl.line_spacing = 4.0
	lbl.position = pos
	lbl.rotation_degrees.y = rot_y_deg
	return lbl


func _add_mesh_box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


func _on_shop_open_changed(is_open: bool) -> void:
	var txt: String = "BUKA\nSILAKAN MASUK" if is_open else "TUTUP\nTERIMA KASIH"
	var mat := ProceduralMaterials.get_solid(
		"sign_open_v2" if is_open else "sign_closed_v2",
		Color(0.08, 0.48, 0.24) if is_open else Color(0.66, 0.12, 0.12),
		0.32,
		0.05,
		Color(0.06, 0.36, 0.18) if is_open else Color(0.42, 0.06, 0.06),
		0.25
	)
	board_mesh.material_override = mat
	label_front.text = txt
	label_back.text = txt


func get_interact_prompt() -> String:
	return "[E] Tutup Warnet" if GameState.is_shop_open else "[E] Buka Warnet (Mulai Terima Pelanggan)"


func interact(_player: Node) -> void:
	GameState.set_shop_open(not GameState.is_shop_open)

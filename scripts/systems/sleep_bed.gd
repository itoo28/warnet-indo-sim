@tool
class_name SleepBed
extends StaticBody3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.18, 0.62, 2.04)
	col.shape = shape
	col.position = Vector3(0.0, 0.31, 0.0)
	add_child(col)

	var frame_mat := ProceduralMaterials.get_plywood()
	var sheet_mat := ProceduralMaterials.get_fabric("bed_sheet", Color(0.16, 0.32, 0.56))
	var pillow_mat := ProceduralMaterials.get_fabric("bed_pillow", Color(0.94, 0.94, 0.92))
	var blanket_mat := ProceduralMaterials.get_fabric("bed_blanket", Color(0.72, 0.22, 0.20))

	# Wooden bed frame + headboard + legs
	_box(Vector3(0.0, 0.18, 0.0), Vector3(1.16, 0.18, 2.02), frame_mat)
	_box(Vector3(0.0, 0.52, -0.99), Vector3(1.18, 0.72, 0.06), frame_mat)
	for lx in [-0.52, 0.52]:
		for lz in [-0.94, 0.94]:
			_box(Vector3(lx, 0.08, lz), Vector3(0.07, 0.16, 0.07), frame_mat)

	# Spring mattress + rounded pillow + classic Indonesian guling (bolster)
	_box(Vector3(0.0, 0.37, 0.02), Vector3(1.08, 0.22, 1.92), sheet_mat)

	var pillow := MeshInstance3D.new()
	var pmesh := CapsuleMesh.new()
	pmesh.radius = 0.13
	pmesh.height = 0.66
	pillow.mesh = pmesh
	pillow.material_override = pillow_mat
	pillow.position = Vector3(-0.08, 0.52, -0.68)
	pillow.rotation_degrees.z = 90.0
	pillow.scale = Vector3(0.65, 1.0, 1.25)
	add_child(pillow)

	var guling := MeshInstance3D.new()
	var gmesh := CapsuleMesh.new()
	gmesh.radius = 0.11
	gmesh.height = 0.96
	guling.mesh = gmesh
	guling.material_override = pillow_mat
	guling.position = Vector3(0.32, 0.54, 0.08)
	guling.rotation_degrees.x = 90.0
	add_child(guling)

	# Draped folded blanket
	_box(Vector3(-0.06, 0.50, 0.44), Vector3(1.10, 0.08, 0.92), blanket_mat)

	var lbl := Label3D.new()
	lbl.text = "KASUR OPERATOR\n(Istirahat & Akhiri Hari)"
	lbl.font_size = 30
	lbl.pixel_size = 0.004
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(0.92, 0.95, 1.0)
	lbl.outline_size = 8
	lbl.position = Vector3(0.0, 1.15, 0.0)
	add_child(lbl)


func get_interact_prompt() -> String:
	if Engine.is_editor_hint():
		return ""
	if TimeManager.can_sleep():
		return "[E] Tidur & Akhiri Hari ke-%d (Bayar PLN & Sewa)" % GameState.day
	return "[E] Tidur (Tutup warnet dulu atau tunggu jam 18:00)"


func interact(_player: Node) -> void:
	if not TimeManager.can_sleep():
		EventBus.toast_requested.emit("Belum bisa tidur! Tutup warnet & tunggu pelanggan pulang, atau tunggu jam 18:00.", "warning")
		return
	GameState.end_current_day()


func _box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

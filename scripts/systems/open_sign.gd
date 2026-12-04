@tool
class_name OpenSign
extends StaticBody3D

var board_mesh: MeshInstance3D
var label_front: Label3D
var label_back: Label3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.62, 0.34, 0.14)
	col.shape = shape
	add_child(col)

	board_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.58, 0.30, 0.04)
	board_mesh.mesh = box
	add_child(board_mesh)

	label_front = Label3D.new()
	label_front.font_size = 54
	label_front.pixel_size = 0.0036
	label_front.outline_size = 10
	label_front.position = Vector3(0.0, 0.0, 0.026)
	add_child(label_front)

	label_back = Label3D.new()
	label_back.font_size = 54
	label_back.pixel_size = 0.0036
	label_back.outline_size = 10
	label_back.position = Vector3(0.0, 0.0, -0.026)
	label_back.rotation_degrees.y = 180.0
	add_child(label_back)

	if Engine.is_editor_hint():
		_on_shop_open_changed(false)
		return
	EventBus.shop_open_changed.connect(_on_shop_open_changed)
	_on_shop_open_changed(GameState.is_shop_open)


func _on_shop_open_changed(is_open: bool) -> void:
	var txt: String = "BUKA\nWARNET" if is_open else "TUTUP"
	var mat := ProceduralMaterials.get_solid(
		"sign_open" if is_open else "sign_closed",
		Color(0.10, 0.62, 0.25) if is_open else Color(0.75, 0.14, 0.14),
		0.35,
		0.0,
		Color(0.12, 0.72, 0.28) if is_open else Color(0.65, 0.10, 0.10),
		0.5
	)
	board_mesh.material_override = mat
	label_front.text = txt
	label_back.text = txt


func get_interact_prompt() -> String:
	return "[E] Tutup Warnet" if GameState.is_shop_open else "[E] Buka Warnet (Mulai Terima Pelanggan)"


func interact(_player: Node) -> void:
	GameState.set_shop_open(not GameState.is_shop_open)

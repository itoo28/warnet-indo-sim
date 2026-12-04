@tool
class_name TrashItem
extends StaticBody3D

var trash_name: String = "Gelas Es Teh"


func _ready() -> void:
	var is_noodle: bool = randf() < 0.45
	trash_name = "Cup Mie Instan" if is_noodle else "Gelas Es Teh"

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.24, 0.24, 0.24)
	col.shape = shape
	col.position = Vector3(0.0, 0.10, 0.0)
	add_child(col)

	var cup := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.065 if is_noodle else 0.048
	cyl.bottom_radius = 0.045 if is_noodle else 0.035
	cyl.height = 0.14 if is_noodle else 0.16
	cup.mesh = cyl
	cup.position = Vector3(0.0, cyl.height * 0.5, 0.0)
	cup.material_override = ProceduralMaterials.get_solid(
		"trash_mie" if is_noodle else "trash_teh",
		Color(0.88, 0.18, 0.14) if is_noodle else Color(0.68, 0.42, 0.16),
		0.45
	)
	add_child(cup)

	if not is_noodle:
		var straw := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.006
		sc.bottom_radius = 0.006
		sc.height = 0.22
		straw.mesh = sc
		straw.position = Vector3(0.015, 0.12, 0.0)
		straw.rotation_degrees.z = 14.0
		straw.material_override = ProceduralMaterials.get_solid("straw_red", Color(0.95, 0.22, 0.22), 0.3)
		add_child(straw)

	if not Engine.is_editor_hint():
		GameState.register_trash(self)


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	GameState.unregister_trash(self)


func get_interact_prompt() -> String:
	return "[E] Bersihkan Sampah (" + trash_name + ")"


func interact(_player: Node) -> void:
	GameState.today_trash_cleaned += 1
	GameState.adjust_rating(0.03)
	EventBus.toast_requested.emit("Membersihkan %s (+Kenyamanan & Rating)" % trash_name, "success")
	queue_free()

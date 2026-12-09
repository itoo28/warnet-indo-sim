@tool
class_name LightSwitch
extends StaticBody3D

var indicator_mesh: MeshInstance3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.22, 0.26, 0.16)
	col.shape = shape
	add_child(col)

	var plate := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.14, 0.18, 0.04)
	plate.mesh = b
	plate.material_override = ProceduralMaterials.get_solid("switch_plate", Color(0.92, 0.92, 0.90), 0.4)
	add_child(plate)

	indicator_mesh = MeshInstance3D.new()
	var ib := BoxMesh.new()
	ib.size = Vector3(0.05, 0.08, 0.05)
	indicator_mesh.mesh = ib
	indicator_mesh.position = Vector3(0.0, 0.0, 0.02)
	add_child(indicator_mesh)

	var lbl := Label3D.new()
	lbl.double_sided = false
	lbl.text = "SAKLAR LAMPU"
	lbl.font_size = 20
	lbl.pixel_size = 0.0024
	lbl.position = Vector3(0.0, 0.14, 0.025)
	add_child(lbl)

	_update_indicator()


func get_interact_prompt() -> String:
	return "[E] Matikan Lampu Neon" if GameState.lights_on else "[E] Nyalakan Lampu Neon"


func interact(_player: Node) -> void:
	GameState.lights_on = not GameState.lights_on
	EventBus.lighting_toggled.emit(GameState.lights_on)
	_update_indicator()


func _update_indicator() -> void:
	var on: bool = true if Engine.is_editor_hint() else GameState.lights_on
	indicator_mesh.material_override = ProceduralMaterials.get_solid(
		"sw_on" if on else "sw_off",
		Color(0.2, 0.9, 0.35) if on else Color(0.45, 0.15, 0.15),
		0.3,
		0.0,
		Color(0.2, 0.9, 0.35) if on else Color.BLACK,
		1.2 if on else 0.0
	)

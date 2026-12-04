@tool
class_name DeliveryBox
extends StaticBody3D

@export var item_id: String = "monitor_lcd_19"

var label_3d: Label3D


func setup_box(p_item_id: String) -> void:
	item_id = p_item_id


func _ready() -> void:
	var is_part: bool = not Engine.is_editor_hint() and ItemCatalog.is_slot_part(item_id)
	var bsize: Vector3 = Vector3(0.54, 0.42, 0.54) if is_part else Vector3(0.72, 0.58, 0.72)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = bsize
	col.shape = shape
	col.position = Vector3(0.0, bsize.y * 0.5, 0.0)
	add_child(col)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = bsize
	mi.mesh = box
	mi.material_override = ProceduralMaterials.get_cardboard()
	mi.position = Vector3(0.0, bsize.y * 0.5, 0.0)
	add_child(mi)

	# White shipping sticker on front side of box
	var sticker := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(bsize.x * 0.52, bsize.y * 0.36, 0.008)
	sticker.mesh = sb
	sticker.material_override = ProceduralMaterials.get_solid("box_sticker", Color(0.95, 0.95, 0.93), 0.75)
	sticker.position = Vector3(0.0, bsize.y * 0.55, bsize.z * 0.5 + 0.004)
	add_child(sticker)

	var display_name: String = item_id
	var tag: String = "PART PC" if is_part else "FURNITUR"
	if not Engine.is_editor_hint():
		var item: Dictionary = ItemCatalog.get_item(item_id)
		display_name = item.get("name", item_id)
	label_3d = Label3D.new()
	label_3d.text = "[%s] TOKONET.ID\n%s" % [tag, display_name]
	label_3d.font_size = 28
	label_3d.pixel_size = 0.0036
	label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_3d.modulate = Color(0.60, 0.96, 1.0) if is_part else Color(1.0, 0.92, 0.62)
	label_3d.outline_size = 8
	label_3d.position = Vector3(0.0, bsize.y + 0.28, 0.0)
	add_child(label_3d)


func get_interact_prompt() -> String:
	var item: Dictionary = ItemCatalog.get_item(item_id)
	var verb: String = "Angkat Part (Pasang ke Meja PC)" if ItemCatalog.is_slot_part(item_id) else "Angkat & Taruh di Lantai"
	return "[E] %s: %s" % [verb, item.get("name", "Paket")]


func interact(player: Node) -> void:
	if player.placement.start_carrying_box(item_id):
		queue_free()

class_name MainWorld
extends Node3D

var delivery_box_scene: PackedScene = preload("res://scenes/props/delivery_box.tscn")


func _ready() -> void:
	EventBus.delivery_ordered.connect(_on_delivery_ordered)
	EventBus.toast_requested.emit(
		"Selamat datang di WarnetIndo! PC-01 siap pakai, dan PC-02 meja kosong siap kamu rakit per-part lewat TokoNet.id!",
		"info"
	)


func _on_delivery_ordered(item_id: String) -> void:
	var box := delivery_box_scene.instantiate() as DeliveryBox
	box.setup_box(item_id)
	box.position = _find_free_delivery_spot()
	$PlacedProps.add_child(box)


func _find_free_delivery_spot() -> Vector3:
	# Scan neatly spaced grid slots across the front porch Zona Kurir so boxes never overlap or float
	var existing_boxes: Array[Vector3] = []
	for child in $PlacedProps.get_children():
		if child is DeliveryBox:
			existing_boxes.append(child.global_position)

	for row in range(3):
		for col in range(5):
			var candidate := Vector3(1.85 + float(col) * 0.80, 0.0, 6.68 + float(row) * 0.80)
			var occupied: bool = false
			for pos in existing_boxes:
				if Vector2(pos.x, pos.z).distance_to(Vector2(candidate.x, candidate.z)) < 0.62:
					occupied = true
					break
			if not occupied:
				return candidate

	# If porch grid is full, stack cleanly on top of the first slot
	return Vector3(1.85 + randf_range(0.0, 2.4), 0.60, 6.68 + randf_range(0.0, 1.4))

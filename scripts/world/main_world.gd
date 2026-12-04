class_name MainWorld
extends Node3D

var delivery_box_scene: PackedScene = preload("res://scenes/props/delivery_box.tscn")
var _delivery_counter: int = 0


func _ready() -> void:
	EventBus.delivery_ordered.connect(_on_delivery_ordered)
	EventBus.toast_requested.emit(
		"Selamat datang di WarnetIndo! PC-01 siap pakai, dan PC-02 meja kosong siap kamu rakit per-part lewat TokoNet.id!",
		"info"
	)


func _on_delivery_ordered(item_id: String) -> void:
	var box := delivery_box_scene.instantiate() as DeliveryBox
	box.setup_box(item_id)
	$PlacedProps.add_child(box)

	# Spread up to 12 boxes cleanly inside Zona Kurir on front porch
	var col: int = _delivery_counter % 4
	@warning_ignore("integer_division")
	var row: int = (_delivery_counter / 4) % 3
	@warning_ignore("integer_division")
	var stack: int = (_delivery_counter / 12) % 2
	_delivery_counter += 1
	box.global_position = Vector3(2.15 + float(col) * 0.68, float(stack) * 0.56, 6.72 + float(row) * 0.68)

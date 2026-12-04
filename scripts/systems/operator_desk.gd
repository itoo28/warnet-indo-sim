@tool
class_name OperatorDesk
extends StaticBody3D

var visual_root: Node3D


func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.05, 1.0)
	col.shape = shape
	col.position = Vector3(0.0, 0.525, 0.0)
	add_child(col)

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	var wood := ProceduralMaterials.get_plywood()
	var dark_panel := ProceduralMaterials.get_wall_paint("op_laminate", Color(0.14, 0.28, 0.24))
	var brushed := ProceduralMaterials.get_brushed_metal("op_metal", Color(0.20, 0.22, 0.25), 0.30, 0.72)
	var chrome := ProceduralMaterials.get_brushed_metal("op_chrome", Color(0.84, 0.86, 0.89), 0.16, 0.90)
	var matte_blk := ProceduralMaterials.get_solid("op_black", Color(0.08, 0.09, 0.11), 0.38, 0.15)
	var glass := ProceduralMaterials.get_glass()

	# Laminated Cashier Counter with toe-kick & wood countertop overhang
	_box(Vector3(0.0, 0.05, 0.0), Vector3(1.88, 0.10, 0.84), matte_blk)
	_box(Vector3(0.0, 0.50, 0.0), Vector3(1.94, 0.82, 0.90), dark_panel)
	# Decorative horizontal chrome accent strips on front
	_box(Vector3(0.0, 0.68, 0.455), Vector3(1.90, 0.025, 0.015), chrome)
	_box(Vector3(0.0, 0.34, 0.455), Vector3(1.90, 0.025, 0.015), chrome)
	# Thick varnished tabletop + side privacy cheeks
	_box(Vector3(0.0, 0.94, 0.0), Vector3(2.04, 0.055, 1.00), wood)

	# Glass Loket Partition on front edge (+Z) with left/right aluminum posts & transaction gap at bottom
	_box(Vector3(-0.96, 1.32, 0.44), Vector3(0.05, 0.74, 0.05), brushed)
	_box(Vector3(0.96, 1.32, 0.44), Vector3(0.05, 0.74, 0.05), brushed)
	_box(Vector3(0.0, 1.68, 0.44), Vector3(1.96, 0.04, 0.05), brushed)
	_box(Vector3(0.0, 1.42, 0.44), Vector3(1.88, 0.50, 0.02), glass)
	_box(Vector3(-0.62, 1.08, 0.44), Vector3(0.64, 0.22, 0.02), glass)
	_box(Vector3(0.62, 1.08, 0.44), Vector3(0.64, 0.22, 0.02), glass)

	# Dual Operator Monitors angled smoothly (Billing Primary + CCTV/TokoNet Secondary)
	_build_monitor(Vector3(-0.34, 0.97, -0.10), 0.0, 0.60, 0.36, "operator")
	_build_monitor(Vector3(0.28, 0.97, -0.02), -22.0, 0.50, 0.31, "idle")

	# Operator Keyboard + Mousepad + Mouse
	_box(Vector3(-0.34, 0.978, 0.16), Vector3(0.42, 0.018, 0.14), matte_blk)
	_box(Vector3(0.02, 0.972, 0.18), Vector3(0.24, 0.006, 0.20), ProceduralMaterials.get_fabric("pad_op", Color(0.10, 0.12, 0.16)))
	_box(Vector3(0.02, 0.985, 0.17), Vector3(0.065, 0.024, 0.11), matte_blk)

	# Cash Register Drawer + Thermal Receipt Printer (Printer Struk Billing!)
	_box(Vector3(0.66, 1.03, 0.06), Vector3(0.40, 0.12, 0.36), brushed)
	_box(Vector3(0.66, 1.03, 0.245), Vector3(0.34, 0.07, 0.015), chrome)
	_box(Vector3(0.66, 1.15, 0.02), Vector3(0.16, 0.13, 0.18), matte_blk)
	# Paper receipt poking out of thermal printer
	_box(Vector3(0.66, 1.24, 0.05), Vector3(0.075, 0.06, 0.008), ProceduralMaterials.get_solid("receipt", Color(0.96, 0.96, 0.94), 0.8))

	# Small ceramic coffee mug (Kopi Hitam Operator!)
	_cyl(Vector3(-0.76, 1.015, 0.12), 0.042, 0.038, 0.10, ProceduralMaterials.get_solid("mug_w", Color(0.92, 0.92, 0.90), 0.2))
	_cyl(Vector3(-0.76, 1.06, 0.12), 0.036, 0.036, 0.01, ProceduralMaterials.get_solid("kopi", Color(0.10, 0.06, 0.04), 0.12))

	# Operator Swivel Chair tucked behind desk (-Z side)
	_build_operator_chair(Vector3(-0.22, 0.0, -0.78))

	# Crisp Signage above Loket
	var lbl := Label3D.new()
	lbl.text = "KASIR & BILLING OPERATOR\nWarnetIndo Pro"
	lbl.font_size = 32
	lbl.pixel_size = 0.004
	lbl.modulate = Color(1.0, 0.90, 0.30)
	lbl.outline_size = 8
	lbl.position = Vector3(0.0, 1.88, 0.44)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(lbl)


func _build_monitor(base_pos: Vector3, yaw_deg: float, w: float, h: float, mode: String) -> void:
	var holder := Node3D.new()
	holder.position = base_pos
	holder.rotation_degrees.y = yaw_deg
	visual_root.add_child(holder)

	var metal := ProceduralMaterials.get_brushed_metal("mon_stand", Color(0.16, 0.17, 0.19), 0.3, 0.7)
	var bezel := ProceduralMaterials.get_solid("mon_bezel", Color(0.06, 0.07, 0.08), 0.35, 0.15)
	_box_in(holder, Vector3(0.0, 0.01, 0.0), Vector3(0.24, 0.018, 0.18), metal)
	_cyl_in(holder, Vector3(0.0, 0.11, -0.04), 0.022, 0.026, 0.20, metal)
	_box_in(holder, Vector3(0.0, 0.29, 0.0), Vector3(w, h, 0.026), bezel)
	_box_in(holder, Vector3(0.0, 0.29, 0.015), Vector3(w - 0.03, h - 0.03, 0.006), ProceduralMaterials.get_screen_material(mode))


func _build_operator_chair(pos: Vector3) -> void:
	var ch := Node3D.new()
	ch.position = pos
	visual_root.add_child(ch)
	var metal := ProceduralMaterials.get_brushed_metal("ch_chrome", Color(0.75, 0.77, 0.80), 0.2, 0.85)
	var leather := ProceduralMaterials.get_leather("op_chair", Color(0.12, 0.13, 0.16))
	_cyl_in(ch, Vector3(0.0, 0.24, 0.0), 0.028, 0.032, 0.42, metal)
	for i in range(5):
		var ang: float = deg_to_rad(float(i) * 72.0)
		var leg := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.04, 0.035, 0.28)
		leg.mesh = b
		leg.material_override = metal
		leg.position = Vector3(sin(ang) * 0.14, 0.07, cos(ang) * 0.14)
		leg.rotation.y = ang
		ch.add_child(leg)
	_box_in(ch, Vector3(0.0, 0.47, 0.0), Vector3(0.48, 0.08, 0.46), leather)
	_box_in(ch, Vector3(0.0, 0.82, -0.21), Vector3(0.46, 0.64, 0.08), leather)


func get_interact_prompt() -> String:
	return "[E] Buka BillingIndo Pro & TokoNet.id (PC Operator)"


func interact(_player: Node) -> void:
	EventBus.operator_os_requested.emit(true)


func _box(pos: Vector3, size: Vector3, mat: Material) -> void:
	_box_in(visual_root, pos, size, mat)


func _box_in(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func _cyl(pos: Vector3, rt: float, rb: float, h: float, mat: Material) -> void:
	_cyl_in(visual_root, pos, rt, rb, h, mat)


func _cyl_in(parent: Node, pos: Vector3, rt: float, rb: float, h: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = 20
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

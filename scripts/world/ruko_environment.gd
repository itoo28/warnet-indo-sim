@tool
class_name RukoEnvironment
extends Node3D

@export var lighting_node_path: NodePath


func _ready() -> void:
	_build_interior()
	_build_back_room()
	_build_shopfront_and_signage()
	_build_interior_equipment_and_posters()
	_build_exterior_street()
	_build_neon_lights()


func _add_box(parent: Node, pos: Vector3, size: Vector3, mat: Material, with_collision: bool = true, node_name: String = "Box") -> Node3D:
	var root: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		body.name = node_name
		body.position = pos
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		root = body
	else:
		root = Node3D.new()
		root.name = node_name
		root.position = pos

	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	root.add_child(mesh_inst)
	parent.add_child(root)
	return root


func _add_cyl(parent: Node, pos: Vector3, r_top: float, r_bot: float, h: float, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r_top
	cyl.bottom_radius = r_bot
	cyl.height = h
	cyl.radial_segments = 20
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _build_interior() -> void:
	var floor_mat := ProceduralMaterials.get_floor_tile()
	var wall_mat := ProceduralMaterials.get_wall_paint("ruko_mint", Color(0.86, 0.90, 0.87))
	var accent_mat := ProceduralMaterials.get_wall_paint("ruko_trim", Color(0.18, 0.38, 0.31))
	var plinth_mat := ProceduralMaterials.get_brushed_metal("plinth", Color(0.28, 0.27, 0.25), 0.35, 0.15)
	var ceiling_mat := ProceduralMaterials.get_ceiling_gypsum()
	var grid_mat := ProceduralMaterials.get_brushed_metal("ceil_grid", Color(0.75, 0.76, 0.78), 0.35, 0.6)

	# Main Ruko Floor (12m x 12m, X: -6..6, Z: -6..6)
	_add_box(self, Vector3(0.0, -0.1, 0.0), Vector3(12.2, 0.2, 12.2), floor_mat, true, "RukoFloor")
	# Ceiling slab
	_add_box(self, Vector3(0.0, 3.5, 0.0), Vector3(12.4, 0.2, 12.4), ceiling_mat, true, "RukoCeiling")

	# Realistic acoustic ceiling T-bar grid beams
	for gx in [-4.0, -2.0, 0.0, 2.0, 4.0]:
		_add_box(self, Vector3(gx, 3.39, 0.0), Vector3(0.04, 0.025, 12.0), grid_mat, false, "CeilGridX")
	for gz in [-4.0, -2.0, 0.0, 2.0, 4.0]:
		_add_box(self, Vector3(0.0, 3.39, gz), Vector3(12.0, 0.025, 0.04), grid_mat, false, "CeilGridZ")

	# Left, Right, Back walls
	_add_box(self, Vector3(-6.1, 1.7, 0.0), Vector3(0.2, 3.4, 12.2), wall_mat, true, "LeftWall")
	_add_box(self, Vector3(6.1, 1.7, 0.0), Vector3(0.2, 3.4, 12.2), wall_mat, true, "RightWall")
	_add_box(self, Vector3(0.0, 1.7, -6.1), Vector3(12.4, 3.4, 0.2), wall_mat, true, "BackWall")

	# Concrete structural columns in corners (adds real architectural depth!)
	var col_mat := ProceduralMaterials.get_wall_paint("col_paint", Color(0.80, 0.84, 0.81))
	for cx in [-5.88, 5.88]:
		for cz in [-5.88, 0.0, 5.82]:
			_add_box(self, Vector3(cx, 1.7, cz), Vector3(0.26, 3.4, 0.26), col_mat, true, "StructCol")

	# Painted dado + ceramic baseboard skirting (plint lantai)
	_add_box(self, Vector3(-5.98, 0.56, 0.0), Vector3(0.03, 1.05, 11.8), accent_mat, false, "LeftDado")
	_add_box(self, Vector3(5.98, 0.56, 0.0), Vector3(0.03, 1.05, 11.8), accent_mat, false, "RightDado")
	_add_box(self, Vector3(0.0, 0.56, -5.98), Vector3(11.8, 1.05, 0.03), accent_mat, false, "BackDado")

	_add_box(self, Vector3(-5.96, 0.06, 0.0), Vector3(0.04, 0.12, 11.9), plinth_mat, false, "PlinthL")
	_add_box(self, Vector3(5.96, 0.06, 0.0), Vector3(0.04, 0.12, 11.9), plinth_mat, false, "PlinthR")
	_add_box(self, Vector3(0.0, 0.06, -5.96), Vector3(11.9, 0.12, 0.04), plinth_mat, false, "PlinthB")


func _build_back_room() -> void:
	var wall_mat := ProceduralMaterials.get_wall_paint("ruko_cream", Color(0.90, 0.88, 0.82))
	var wood_mat := ProceduralMaterials.get_plywood()
	var plinth_mat := ProceduralMaterials.get_brushed_metal("plinth", Color(0.28, 0.27, 0.25), 0.35, 0.15)

	_add_box(self, Vector3(-4.75, 1.7, -2.8), Vector3(2.5, 3.4, 0.16), wall_mat, true, "BackRoomFrontWall")
	_add_box(self, Vector3(-2.5, 1.7, -4.95), Vector3(0.16, 3.4, 2.1), wall_mat, true, "BackRoomSideWall")
	_add_box(self, Vector3(-2.5, 2.85, -3.35), Vector3(0.16, 1.1, 1.15), wall_mat, true, "BackRoomLintel")

	# Wooden doorframe jambs + header
	_add_box(self, Vector3(-2.5, 2.28, -3.35), Vector3(0.22, 0.08, 1.18), wood_mat, false, "DoorFrameTop")
	_add_box(self, Vector3(-2.5, 1.14, -2.80), Vector3(0.22, 2.28, 0.07), wood_mat, false, "DoorFrameL")
	_add_box(self, Vector3(-2.5, 1.14, -3.90), Vector3(0.22, 2.28, 0.07), wood_mat, false, "DoorFrameR")
	_add_box(self, Vector3(-4.75, 0.06, -2.70), Vector3(2.5, 0.12, 0.04), plinth_mat, false, "BackPlinth")

	var label := Label3D.new()
	label.double_sided = false
	label.text = "RUANG ISTIRAHAT\nOPERATOR"
	label.font_size = 28
	label.pixel_size = 0.0038
	label.modulate = Color(0.14, 0.26, 0.20)
	label.position = Vector3(-4.4, 2.15, -2.69)
	add_child(label)


func _build_shopfront_and_signage() -> void:
	var alum_mat := ProceduralMaterials.get_brushed_metal("alum_frame", Color(0.24, 0.26, 0.29), 0.30, 0.78)
	var steel_mat := ProceduralMaterials.get_brushed_metal("chrome", Color(0.84, 0.86, 0.89), 0.18, 0.90)
	var glass_mat := ProceduralMaterials.get_glass()
	var wall_ext := ProceduralMaterials.get_wall_paint("ext_wall", Color(0.84, 0.82, 0.76))
	var rolling_mat := ProceduralMaterials.get_brushed_metal("rolling_box", Color(0.32, 0.35, 0.38), 0.42, 0.65)
	var banner_bg := ProceduralMaterials.get_solid("banner_blue", Color(0.05, 0.16, 0.38), 0.45)
	var banner_trim := ProceduralMaterials.get_solid("banner_yellow", Color(0.95, 0.76, 0.10), 0.35, 0.15, Color(0.95, 0.74, 0.12), 0.45)

	# Shopfront lower masonry knee-wall + aluminum cap
	_add_box(self, Vector3(-3.6, 0.44, 6.0), Vector3(4.8, 0.88, 0.18), wall_ext, true, "FrontLowLeft")
	_add_box(self, Vector3(3.6, 0.44, 6.0), Vector3(4.8, 0.88, 0.18), wall_ext, true, "FrontLowRight")
	_add_box(self, Vector3(-3.6, 0.90, 6.0), Vector3(4.8, 0.05, 0.22), alum_mat, false, "SillL")
	_add_box(self, Vector3(3.6, 0.90, 6.0), Vector3(4.8, 0.05, 0.22), alum_mat, false, "SillR")

	# Segmented aluminum-framed shopfront glass panes
	_add_box(self, Vector3(-3.6, 1.92, 6.0), Vector3(4.65, 2.0, 0.05), glass_mat, true, "FrontGlassLeft")
	_add_box(self, Vector3(3.6, 1.92, 6.0), Vector3(4.65, 2.0, 0.05), glass_mat, true, "FrontGlassRight")
	for mx in [-4.5, -2.9, 2.9, 4.5]:
		_add_box(self, Vector3(mx, 1.92, 6.0), Vector3(0.07, 2.05, 0.10), alum_mat, false, "Mullion")
	_add_box(self, Vector3(-3.6, 2.52, 6.0), Vector3(4.7, 0.06, 0.10), alum_mat, false, "TransomL")
	_add_box(self, Vector3(3.6, 2.52, 6.0), Vector3(4.7, 0.06, 0.10), alum_mat, false, "TransomR")

	# Entrance doorposts & Rolling Door box housing (khas ruko Indonesia!)
	_add_box(self, Vector3(-1.25, 1.7, 6.0), Vector3(0.12, 3.4, 0.20), alum_mat, true, "DoorPostLeft")
	_add_box(self, Vector3(1.25, 1.7, 6.0), Vector3(0.12, 3.4, 0.20), alum_mat, true, "DoorPostRight")
	_add_box(self, Vector3(0.0, 3.12, 6.04), Vector3(12.2, 0.50, 0.36), rolling_mat, true, "RollingDoorHousing")

	# Detailed open glass door leaf with aluminum stiles & chrome pull handles
	var door_root := Node3D.new()
	door_root.position = Vector3(1.22, 0.0, 5.45)
	add_child(door_root)
	_add_box(door_root, Vector3(0.0, 1.32, 0.0), Vector3(0.03, 2.48, 1.02), glass_mat, false, "DoorPane")
	_add_box(door_root, Vector3(0.0, 1.32, -0.50), Vector3(0.06, 2.52, 0.06), alum_mat, false, "DoorStileA")
	_add_box(door_root, Vector3(0.0, 1.32, 0.50), Vector3(0.06, 2.52, 0.06), alum_mat, false, "DoorStileB")
	_add_box(door_root, Vector3(0.0, 2.55, 0.0), Vector3(0.06, 0.08, 1.06), alum_mat, false, "DoorRailTop")
	_add_box(door_root, Vector3(0.0, 0.12, 0.0), Vector3(0.06, 0.12, 1.06), alum_mat, false, "DoorRailBot")
	_add_cyl(door_root, Vector3(-0.07, 1.15, -0.36), 0.016, 0.016, 0.44, steel_mat)
	_add_cyl(door_root, Vector3(0.07, 1.15, -0.36), 0.016, 0.016, 0.44, steel_mat)

	# Lightbox Signage Banner ("WARNET INDO 24 JAM")
	_add_box(self, Vector3(0.0, 3.92, 6.26), Vector3(11.0, 1.28, 0.22), banner_bg, false, "WarnetBannerBox")
	_add_box(self, Vector3(0.0, 4.58, 6.30), Vector3(11.1, 0.09, 0.24), banner_trim, false, "BannerTrimTop")
	_add_box(self, Vector3(0.0, 3.26, 6.30), Vector3(11.1, 0.09, 0.24), banner_trim, false, "BannerTrimBot")

	var sign_title := Label3D.new()
	sign_title.double_sided = false
	sign_title.text = "WARNET INDO 24 JAM"
	sign_title.font_size = 92
	sign_title.outline_size = 12
	sign_title.outline_modulate = Color(0.02, 0.05, 0.14)
	sign_title.modulate = Color(1.0, 0.86, 0.18)
	sign_title.pixel_size = 0.0078
	sign_title.position = Vector3(0.0, 4.08, 6.39)
	add_child(sign_title)

	var sign_sub := Label3D.new()
	sign_sub.double_sided = false
	sign_sub.text = "HIGH SPEED FIBER  |  RTX GAMING AREA  |  PRINT & SCAN  |  FULL AC"
	sign_sub.font_size = 34
	sign_sub.modulate = Color(0.95, 0.98, 1.0)
	sign_sub.pixel_size = 0.0048
	sign_sub.position = Vector3(0.0, 3.54, 6.39)
	add_child(sign_sub)

	# Canopy awning with diagonal steel support struts
	var awning_mat := ProceduralMaterials.get_solid("awning_green", Color(0.09, 0.36, 0.25), 0.58, 0.15)
	var awning := _add_box(self, Vector3(0.0, 3.16, 7.12), Vector3(12.2, 0.09, 1.95), awning_mat, false, "FrontAwning")
	awning.rotation_degrees.x = 7.0
	for sx in [-5.2, -2.0, 2.0, 5.2]:
		var strut := _add_box(self, Vector3(sx, 2.86, 6.62), Vector3(0.06, 0.06, 1.2), alum_mat, false, "AwningStrut")
		strut.rotation_degrees.x = -24.0


func _build_interior_equipment_and_posters() -> void:
	# Authentic wall-mounted Network Switch Hub + Wi-Fi Router + Conduit Pipes!
	var box_mat := ProceduralMaterials.get_brushed_metal("pln_box", Color(0.84, 0.85, 0.82), 0.45, 0.2)
	var pipe_mat := ProceduralMaterials.get_solid("pvc_pipe", Color(0.82, 0.82, 0.80), 0.5)
	var router_mat := ProceduralMaterials.get_solid("router_blk", Color(0.10, 0.11, 0.13), 0.35, 0.2)
	var led_green := ProceduralMaterials.get_solid("led_g", Color(0.15, 0.95, 0.35), 0.2, 0.0, Color(0.15, 0.95, 0.35), 2.4)

	# PLN MCB Electric Panel on left wall near switch
	_add_box(self, Vector3(-5.92, 1.92, 4.75), Vector3(0.12, 0.42, 0.30), box_mat, false, "PLNBox")
	_add_box(self, Vector3(-5.85, 1.96, 4.75), Vector3(0.02, 0.10, 0.14), ProceduralMaterials.get_solid("pln_lcd", Color(0.55, 0.72, 0.56), 0.2, 0.0, Color(0.45, 0.68, 0.48), 0.8), false, "PLNLCD")
	_add_cyl(self, Vector3(-5.93, 2.75, 4.75), 0.022, 0.022, 1.3, pipe_mat)

	# Network Switch & Dual-Antenna Fiber Router on back wall
	_add_box(self, Vector3(-1.4, 2.35, -5.92), Vector3(0.48, 0.08, 0.22), router_mat, false, "SwitchHub")
	for i in range(6):
		_add_box(self, Vector3(-1.55 + float(i) * 0.06, 2.35, -5.80), Vector3(0.02, 0.02, 0.015), led_green, false, "PortLED")
	_add_cyl(self, Vector3(-1.58, 2.52, -5.94), 0.008, 0.010, 0.26, router_mat)
	_add_cyl(self, Vector3(-1.22, 2.52, -5.94), 0.008, 0.010, 0.26, router_mat)
	# Horizontal cable ducting along right wall for PCs
	_add_box(self, Vector3(5.95, 0.68, -0.6), Vector3(0.05, 0.08, 9.6), pipe_mat, false, "CableTrunking")

	# Framed Warnet Posters
	_add_poster(
		Vector3(1.2, 2.05, -5.94),
		Vector3(0.0, 0.0, 0.0),
		Vector2(2.2, 1.3),
		Color(0.97, 0.95, 0.87),
		"DAFTAR TARIF WARNET INDO\n-------------------------\nPC Standar : Rp 4.500 / Jam\nPC Gaming  : Rp 8.500+ / Jam\nPaket 3 Jam  (Diskon 12%)\nPaket 5 Jam  (Diskon 20%)"
	)
	_add_poster(
		Vector3(5.94, 2.05, 2.2),
		Vector3(0.0, -90.0, 0.0),
		Vector2(1.65, 1.18),
		Color(0.86, 0.16, 0.14),
		"PERATURAN WARNET!\n1. DILARANG CHEAT!\n2. JANGAN BANTING MOUSE\n3. JAGA BARANG BAWAAN\n4. BAYAR DI OPERATOR",
		Color(1.0, 1.0, 0.96)
	)
	_add_poster(
		Vector3(-5.94, 2.05, -1.45),
		Vector3(0.0, 90.0, 0.0),
		Vector2(1.55, 1.08),
		Color(0.08, 0.19, 0.42),
		"TURNAMEN MINGGUAN\nPOINT WAR & DOTA LOKAL\nDAFTAR DI MEJA OPERATOR!",
		Color(0.98, 0.88, 0.24)
	)

	# Delivery Drop Zone mat outside front porch
	var zone_mat := ProceduralMaterials.get_solid("drop_zone", Color(0.86, 0.64, 0.12), 0.72)
	_add_box(self, Vector3(3.2, 0.012, 7.35), Vector3(2.6, 0.024, 1.8), zone_mat, false, "DeliveryZoneMat")
	var zone_lbl := Label3D.new()
	zone_lbl.double_sided = false
	zone_lbl.text = "ZONA KURIR TOKONET.ID"
	zone_lbl.font_size = 30
	zone_lbl.pixel_size = 0.0042
	zone_lbl.modulate = Color(0.12, 0.10, 0.05)
	zone_lbl.position = Vector3(3.2, 0.04, 7.35)
	zone_lbl.rotation_degrees.x = -90.0
	add_child(zone_lbl)


func _add_poster(pos: Vector3, rot_deg: Vector3, size: Vector2, bg_color: Color, text: String, text_color: Color = Color(0.10, 0.12, 0.16)) -> void:
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = rot_deg
	var frame_mat := ProceduralMaterials.get_brushed_metal("poster_frame", Color(0.12, 0.13, 0.15), 0.4, 0.5)
	_add_box(holder, Vector3(0.0, 0.0, -0.005), Vector3(size.x + 0.08, size.y + 0.08, 0.03), frame_mat, false, "PosterFrame")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = bg_color
	mat.roughness = 0.55
	_add_box(holder, Vector3(0.0, 0.0, 0.008), Vector3(size.x, size.y, 0.016), mat, false, "PosterBoard")
	var lbl := Label3D.new()
	lbl.double_sided = false
	lbl.text = text
	lbl.font_size = 24
	lbl.pixel_size = 0.0032
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.width = (size.x - 0.18) / lbl.pixel_size
	lbl.modulate = text_color
	lbl.position = Vector3(0.0, 0.0, 0.022)
	holder.add_child(lbl)
	add_child(holder)


func _build_exterior_street() -> void:
	var concrete := ProceduralMaterials.get_concrete()
	var asphalt := ProceduralMaterials.get_asphalt()
	var curb_white := ProceduralMaterials.get_wall_paint("curb_w", Color(0.90, 0.90, 0.88))
	var curb_black := ProceduralMaterials.get_wall_paint("curb_b", Color(0.14, 0.14, 0.15))
	var line_yellow := ProceduralMaterials.get_solid("road_yellow", Color(0.90, 0.72, 0.14), 0.78)

	# Front Porch (Z: 6..9) + Sidewalk (Z: 9..11.2) + Asphalt Street
	_add_box(self, Vector3(0.0, -0.1, 7.5), Vector3(13.0, 0.2, 3.0), concrete, true, "FrontPorch")
	_add_box(self, Vector3(0.0, -0.14, 10.1), Vector3(44.0, 0.2, 2.2), concrete, true, "Sidewalk")
	_add_box(self, Vector3(0.0, -0.22, 15.6), Vector3(48.0, 0.2, 9.0), asphalt, true, "MainRoad")

	# Black-and-white Indonesian curb
	for i in range(-10, 11):
		var mat := curb_white if (i % 2 == 0) else curb_black
		_add_box(self, Vector3(float(i) * 1.4, -0.05, 11.15), Vector3(1.38, 0.16, 0.20), mat, true, "Curb_%d" % i)

	# Dashed road center line
	for i in range(-6, 7):
		_add_box(self, Vector3(float(i) * 3.2, -0.11, 15.6), Vector3(1.8, 0.02, 0.16), line_yellow, false, "RoadMark_%d" % i)

	# Neighboring Ruko Buildings
	var left_ruko_mat := ProceduralMaterials.get_wall_paint("neighbor_left", Color(0.86, 0.76, 0.64))
	var right_ruko_mat := ProceduralMaterials.get_wall_paint("neighbor_right", Color(0.74, 0.80, 0.86))
	_add_box(self, Vector3(-11.5, 2.6, 0.2), Vector3(10.6, 5.4, 12.2), left_ruko_mat, true, "NeighborLeft")
	_add_box(self, Vector3(11.5, 2.6, 0.2), Vector3(10.6, 5.4, 12.2), right_ruko_mat, true, "NeighborRight")

	var warkop_lbl := Label3D.new()
	warkop_lbl.double_sided = false
	warkop_lbl.text = "WARKOP & INDOMIE 24 JAM"
	warkop_lbl.font_size = 56
	warkop_lbl.pixel_size = 0.0068
	warkop_lbl.modulate = Color(0.92, 0.24, 0.15)
	warkop_lbl.position = Vector3(-11.0, 3.9, 6.38)
	add_child(warkop_lbl)

	var konter_lbl := Label3D.new()
	konter_lbl.double_sided = false
	konter_lbl.text = "KONTER PULSA & VOUCHER GAME"
	konter_lbl.font_size = 52
	konter_lbl.pixel_size = 0.0068
	konter_lbl.modulate = Color(0.08, 0.22, 0.52)
	konter_lbl.position = Vector3(11.2, 3.9, 6.38)
	add_child(konter_lbl)

	# Realistic Cylindrical Street Lamp with Lamp Head
	var pole_mat := ProceduralMaterials.get_brushed_metal("pole_metal", Color(0.26, 0.28, 0.30), 0.38, 0.78)
	_add_cyl(self, Vector3(-6.2, 0.18, 10.6), 0.14, 0.18, 0.36, concrete)
	_add_cyl(self, Vector3(-6.2, 2.55, 10.6), 0.06, 0.09, 4.5, pole_mat)
	_add_cyl(self, Vector3(-5.65, 4.72, 10.6), 0.04, 0.045, 1.25, pole_mat, Vector3(0.0, 0.0, 82.0))
	_add_box(self, Vector3(-5.05, 4.65, 10.6), Vector3(0.45, 0.10, 0.22), pole_mat, false, "LampHead")

	var lamp_light := OmniLight3D.new()
	lamp_light.position = Vector3(-5.05, 4.48, 10.6)
	lamp_light.light_color = Color(1.0, 0.84, 0.54)
	lamp_light.light_energy = 3.2
	lamp_light.omni_range = 15.0
	lamp_light.visible = false
	add_child(lamp_light)

	var lighting_node := get_node_or_null(lighting_node_path) as WorldLighting
	if lighting_node:
		lighting_node.register_street_lamp(lamp_light)

	# Outdoor Potted Plant & Porch Trash Bin for realism
	var pot_mat := ProceduralMaterials.get_wall_paint("terracotta", Color(0.62, 0.32, 0.20))
	var leaf_mat := ProceduralMaterials.get_fabric("leaves", Color(0.14, 0.42, 0.18))
	_add_cyl(self, Vector3(-4.8, 0.24, 6.75), 0.26, 0.19, 0.48, pot_mat)
	var bush := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.72
	bush.mesh = sph
	bush.material_override = leaf_mat
	bush.position = Vector3(-4.8, 0.78, 6.75)
	add_child(bush)

	# Invisible street bounds
	var inv_mat := StandardMaterial3D.new()
	inv_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inv_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_add_box(self, Vector3(-15.5, 2.0, 12.0), Vector3(0.5, 4.0, 14.0), inv_mat, true, "WestBound")
	_add_box(self, Vector3(15.5, 2.0, 12.0), Vector3(0.5, 4.0, 14.0), inv_mat, true, "EastBound")
	_add_box(self, Vector3(0.0, 2.0, 17.5), Vector3(32.0, 4.0, 0.5), inv_mat, true, "SouthBound")


func _build_neon_lights() -> void:
	var lighting_node := get_node_or_null(lighting_node_path) as WorldLighting
	var housing_mat := ProceduralMaterials.get_brushed_metal("lamp_housing", Color(0.86, 0.87, 0.88), 0.32, 0.5)
	var positions: Array[Vector3] = [
		Vector3(-2.6, 3.36, -1.0),
		Vector3(2.6, 3.36, -1.0),
		Vector3(-2.6, 3.36, 3.1),
		Vector3(2.6, 3.36, 3.1),
	]
	for i in range(positions.size()):
		var p: Vector3 = positions[i]
		# Aluminum luminaire housing
		_add_box(self, p + Vector3(0.0, 0.03, 0.0), Vector3(1.58, 0.05, 0.24), housing_mat, false, "LampHousing_%d" % i)

		# Twin cylindrical LED TL tubes inside housing
		var tube_a := _add_cyl(self, p + Vector3(0.0, -0.01, -0.05), 0.022, 0.022, 1.46, housing_mat, Vector3(0.0, 0.0, 90.0))
		var tube_b := _add_cyl(self, p + Vector3(0.0, -0.01, 0.05), 0.022, 0.022, 1.46, housing_mat, Vector3(0.0, 0.0, 90.0))

		var light := OmniLight3D.new()
		light.position = p + Vector3(0.0, -0.36, 0.0)
		light.light_color = Color(0.96, 0.98, 1.0)
		light.light_energy = 1.65
		light.omni_range = 10.5
		light.shadow_enabled = (i < 2)
		light.shadow_blur = 1.5
		add_child(light)

		if lighting_node:
			lighting_node.register_neon_light(light, tube_a)
			lighting_node.register_neon_light(light, tube_b)

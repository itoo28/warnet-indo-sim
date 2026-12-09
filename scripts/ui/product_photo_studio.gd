class_name ProductPhotoStudio
extends Node

# Captures real 3D studio product thumbnails of every catalog item from the actual in-game 3D meshes!
signal photos_ready()

var photos: Dictionary = {} # item_id -> Texture2D
var is_ready: bool = false
var _is_capturing: bool = false

var _viewport: SubViewport
var _stage_root: Node3D
var _camera: Camera3D

# Tailored studio framing [camera_pos, look_at_target] for each 3D item
const FRAMING: Dictionary = {
	"desk_bilik_kayu": [Vector3(1.55, 1.38, 1.60), Vector3(0.0, 0.62, -0.18)],
	"desk_gaming_carbon": [Vector3(1.55, 1.34, 1.60), Vector3(0.0, 0.62, -0.18)],
	"monitor_lcd_19": [Vector3(0.24, 1.08, 0.30), Vector3(-0.10, 0.97, -0.35)],
	"monitor_gaming_27": [Vector3(0.36, 1.12, 0.44), Vector3(-0.10, 0.99, -0.35)],
	"cpu_office": [Vector3(-0.02, 1.12, 0.40), Vector3(0.41, 0.97, -0.22)],
	"cpu_gaming_rgb": [Vector3(-0.12, 1.10, 0.36), Vector3(0.41, 0.98, -0.22)],
	"periph_std": [Vector3(0.20, 1.24, 0.56), Vector3(-0.04, 0.78, -0.02)],
	"periph_gaming": [Vector3(0.30, 1.32, 0.64), Vector3(-0.12, 0.86, -0.06)],
	"chair_plastik": [Vector3(0.86, 0.88, -0.24), Vector3(0.0, 0.46, 0.58)],
	"chair_gaming": [Vector3(1.06, 1.06, -0.44), Vector3(0.0, 0.60, 0.58)],
	"kipas_angin": [Vector3(0.68, 1.18, 1.62), Vector3(0.0, 0.76, 0.0)],
	"ac_split": [Vector3(0.78, 1.30, 1.92), Vector3(0.0, 0.95, 0.0)],
}


func start_capture() -> void:
	if is_ready or _is_capturing:
		return
	_is_capturing = true
	_setup_studio_viewport()
	call_deferred("_capture_all_items")


func get_photo(item_id: String) -> Texture2D:
	return photos.get(item_id, null)


func _setup_studio_viewport() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(220, 150)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_viewport.msaa_3d = Viewport.MSAA_4X
	add_child(_viewport)

	# Clean studio lighting + soft sky gradient backdrop
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.24, 0.38)
	sky_mat.sky_horizon_color = Color(0.24, 0.36, 0.50)
	sky_mat.ground_horizon_color = Color(0.22, 0.32, 0.44)
	sky_mat.ground_bottom_color = Color(0.14, 0.19, 0.26)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.91, 0.98)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.35

	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	key_light.light_color = Color(1.0, 0.97, 0.92)
	key_light.light_energy = 1.65
	_viewport.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-20.0, -140.0, 0.0)
	rim_light.light_color = Color(0.68, 0.84, 1.0)
	rim_light.light_energy = 0.75
	_viewport.add_child(rim_light)

	# Subtle studio pedestal floor disc
	var floor_mi := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 2.6
	fc.bottom_radius = 2.6
	fc.height = 0.04
	floor_mi.mesh = fc
	floor_mi.position = Vector3(0.0, -0.02, 0.0)
	floor_mi.material_override = ProceduralMaterials.get_solid("studio_pedestal", Color(0.18, 0.25, 0.34), 0.55, 0.1)
	_viewport.add_child(floor_mi)

	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.05
	_camera.far = 30.0
	_camera.current = true
	_viewport.add_child(_camera)

	_stage_root = Node3D.new()
	_viewport.add_child(_stage_root)


func _capture_all_items() -> void:
	var pc_scene := load("res://scenes/props/pc_station.tscn") as PackedScene
	var cool_scene := load("res://scenes/props/cooling_unit.tscn") as PackedScene
	var headless: bool = DisplayServer.get_name() == "headless"

	for item_id in ItemCatalog.ITEMS.keys():
		for c in _stage_root.get_children():
			_stage_root.remove_child(c)
			c.queue_free()

		var item: Dictionary = ItemCatalog.ITEMS[item_id]
		var inst: Node3D = null
		if item["category"] == "cooling":
			var cu := cool_scene.instantiate() as CoolingUnit
			cu.is_ghost_preview = true
			cu.configure_item(item_id)
			inst = cu
		else:
			var pc := pc_scene.instantiate() as PCStation
			pc.is_ghost_preview = true
			pc.studio_only_part_id = item_id
			inst = pc

		_stage_root.add_child(inst)

		var frame: Array = FRAMING.get(item_id, [Vector3(1.2, 1.1, 1.2), Vector3(0.0, 0.6, 0.0)])
		_camera.position = frame[0]
		_camera.look_at(frame[1], Vector3.UP)

		if headless:
			# In headless CI mode there is no GPU framebuffer; keep a valid crisp fallback texture
			var img := Image.create_empty(220, 150, false, Image.FORMAT_RGBA8)
			img.fill(Color(0.16, 0.26, 0.38))
			photos[item_id] = ImageTexture.create_from_image(img)
		else:
			_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var raw_img: Image = _viewport.get_texture().get_image()
			if raw_img != null and not raw_img.is_empty():
				photos[item_id] = ImageTexture.create_from_image(raw_img)

	# Clean up studio viewport after baking so GPU cost is 0%!
	for c in _stage_root.get_children():
		_stage_root.remove_child(c)
		c.queue_free()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	is_ready = true
	_is_capturing = false
	photos_ready.emit()

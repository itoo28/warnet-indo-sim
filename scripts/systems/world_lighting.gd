@tool
class_name WorldLighting
extends Node3D

var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var sky_material: ProceduralSkyMaterial
var reflection_probe: ReflectionProbe
var neon_lights: Array[OmniLight3D] = []
var neon_meshes: Array[MeshInstance3D] = []
var street_lamp_light: OmniLight3D


func _ready() -> void:
	_setup_sky_and_sun()
	if Engine.is_editor_hint():
		_update_cycle(0.28)
		return
	EventBus.time_updated.connect(_on_time_updated)
	EventBus.lighting_toggled.connect(_on_lighting_toggled)
	_update_cycle(TimeManager.get_day_progress())


func register_neon_light(light: OmniLight3D, tube_mesh: MeshInstance3D) -> void:
	neon_lights.append(light)
	neon_meshes.append(tube_mesh)
	var is_on: bool = true if Engine.is_editor_hint() else GameState.lights_on
	_apply_neon_state(is_on)


func register_street_lamp(light: OmniLight3D) -> void:
	street_lamp_light = light


func _setup_sky_and_sun() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.shadow_bias = 0.025
	sun_light.shadow_normal_bias = 1.2
	sun_light.shadow_blur = 1.4
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = 45.0
	add_child(sun_light)

	sky_material = ProceduralSkyMaterial.new()
	sky_material.sun_angle_max = 22.0
	sky_material.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_material

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.12
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.84, 0.92)
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.2

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)

	# Interior ReflectionProbe for realistic ceramic floor, glass & PC reflections
	reflection_probe = ReflectionProbe.new()
	reflection_probe.name = "InteriorReflectionProbe"
	reflection_probe.position = Vector3(0.0, 1.85, 0.0)
	reflection_probe.size = Vector3(13.2, 4.2, 13.2)
	reflection_probe.interior = true
	reflection_probe.intensity = 0.85
	reflection_probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	reflection_probe.ambient_color = Color(0.82, 0.86, 0.88)
	reflection_probe.ambient_color_energy = 0.25
	add_child(reflection_probe)


func _on_time_updated(_hour: int, _minute: int, normalized_day: float) -> void:
	_update_cycle(normalized_day)


func _on_lighting_toggled(is_on: bool) -> void:
	_apply_neon_state(is_on)


func _apply_neon_state(is_on: bool) -> void:
	for light in neon_lights:
		if is_instance_valid(light):
			light.visible = is_on
	var mat_on := ProceduralMaterials.get_solid("neon_tube_on", Color(0.96, 0.98, 1.0), 0.15, 0.0, Color(0.92, 0.97, 1.0), 2.8)
	var mat_off := ProceduralMaterials.get_solid("neon_tube_off", Color(0.74, 0.76, 0.78), 0.38)
	for mesh in neon_meshes:
		if is_instance_valid(mesh):
			mesh.material_override = mat_on if is_on else mat_off


func _update_cycle(t: float) -> void:
	if not sun_light or not sky_material:
		return
	var pitch_deg: float = lerpf(-26.0, -70.0, sin(clampf(t * 1.35, 0.0, 1.0) * PI))
	var yaw_deg: float = lerpf(-52.0, 62.0, t)
	sun_light.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)

	if t < 0.52:
		var k: float = t / 0.52
		sun_light.light_color = Color(1.0, 0.93, 0.82).lerp(Color(1.0, 0.98, 0.94), k)
		sun_light.light_energy = lerpf(1.35, 1.80, k)
		sky_material.sky_top_color = Color(0.20, 0.48, 0.86)
		sky_material.sky_horizon_color = Color(0.72, 0.85, 0.96)
		world_env.environment.ambient_light_energy = 0.52
		world_env.environment.fog_light_color = Color(0.76, 0.85, 0.93)
	elif t < 0.72:
		var k: float = (t - 0.52) / 0.20
		sun_light.light_color = Color(1.0, 0.98, 0.94).lerp(Color(1.0, 0.50, 0.24), k)
		sun_light.light_energy = lerpf(1.80, 0.50, k)
		sky_material.sky_top_color = Color(0.20, 0.48, 0.86).lerp(Color(0.16, 0.14, 0.34), k)
		sky_material.sky_horizon_color = Color(0.72, 0.85, 0.96).lerp(Color(0.94, 0.44, 0.22), k)
		world_env.environment.ambient_light_energy = lerpf(0.52, 0.28, k)
		world_env.environment.fog_light_color = Color(0.86, 0.56, 0.38)
	else:
		var k: float = clampf((t - 0.72) / 0.28, 0.0, 1.0)
		sun_light.light_color = Color(0.28, 0.38, 0.64)
		sun_light.light_energy = lerpf(0.32, 0.12, k)
		sky_material.sky_top_color = Color(0.025, 0.04, 0.10)
		sky_material.sky_horizon_color = Color(0.07, 0.10, 0.18)
		world_env.environment.ambient_light_energy = 0.18
		world_env.environment.fog_light_color = Color(0.08, 0.11, 0.18)

	if street_lamp_light:
		street_lamp_light.visible = t >= 0.62

@tool
class_name ProceduralMaterials
extends RefCounted

static var _cache: Dictionary = {}


static func _make_normal_from_heights(heights: PackedFloat32Array, w: int, h: int, strength: float = 2.0) -> ImageTexture:
	var nimg := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ym: int = (y - 1 + h) % h
		var yp: int = (y + 1) % h
		for x in range(w):
			var xm: int = (x - 1 + w) % w
			var xp: int = (x + 1) % w
			var dx: float = (heights[y * w + xp] - heights[y * w + xm]) * strength
			var dy: float = (heights[yp * w + x] - heights[ym * w + x]) * strength
			var n := Vector3(-dx, -dy, 1.0).normalized()
			nimg.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return ImageTexture.create_from_image(nimg)


static func get_floor_tile() -> StandardMaterial3D:
	if _cache.has("floor_tile"):
		return _cache["floor_tile"]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)

	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	noise.fractal_octaves = 3
	noise.seed = 404

	var tile_sz: int = 64
	for y in range(size):
		for x in range(size):
			var lx: int = x % tile_sz
			var ly: int = y % tile_sz
			var edge_dist: int = mini(mini(lx, tile_sz - 1 - lx), mini(ly, tile_sz - 1 - ly))
			var is_grout: bool = edge_dist < 1
			var is_bevel: bool = edge_dist >= 1 and edge_dist < 3

			if is_grout:
				img.set_pixel(x, y, Color(0.50, 0.49, 0.46, 1.0))
				rough_img.set_pixel(x, y, Color(0.95, 0.95, 0.95, 1.0))
				heights[y * size + x] = 0.0
			else:
				@warning_ignore("integer_division")
				var tile_id: int = (x / tile_sz) * 7 + (y / tile_sz) * 13
				var tint: float = float(tile_id % 3) * 0.012
				var n: float = noise.get_noise_2d(float(x), float(y))
				var vein: float = clampf(1.0 - absf(n) * 6.5, 0.0, 1.0) * 0.065
				var r: float = clampf(0.89 - tint - vein, 0.0, 1.0)
				var g: float = clampf(0.87 - tint - vein * 0.95, 0.0, 1.0)
				var b: float = clampf(0.82 - tint - vein * 0.85, 0.0, 1.0)
				img.set_pixel(x, y, Color(r, g, b, 1.0))
				var rough_val: float = 0.34 if is_bevel else clampf(0.18 + absf(n) * 0.08, 0.14, 0.28)
				rough_img.set_pixel(x, y, Color(rough_val, rough_val, rough_val, 1.0))
				heights[y * size + x] = 0.65 if is_bevel else 1.0 + n * 0.04

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 2.2)
	mat.normal_scale = 0.65
	mat.uv1_scale = Vector3(12.0, 12.0, 1.0)
	mat.metallic = 0.05
	mat.roughness = 1.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache["floor_tile"] = mat
	return mat


static func get_wall_paint(key: String, base_color: Color) -> StandardMaterial3D:
	var cache_key: String = "wall_" + key
	if _cache.has(cache_key):
		return _cache[cache_key]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)

	var noise := FastNoiseLite.new()
	noise.frequency = 0.14
	noise.fractal_octaves = 4
	noise.seed = key.hash()

	for y in range(size):
		for x in range(size):
			var n: float = noise.get_noise_2d(float(x), float(y))
			var col_delta: float = n * 0.032
			img.set_pixel(x, y, Color(
				clampf(base_color.r + col_delta, 0.0, 1.0),
				clampf(base_color.g + col_delta, 0.0, 1.0),
				clampf(base_color.b + col_delta, 0.0, 1.0),
				1.0
			))
			heights[y * size + x] = n * 0.5 + 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.5)
	mat.normal_scale = 0.22
	mat.uv1_scale = Vector3(5.0, 2.5, 1.0)
	mat.roughness = 0.86
	_cache[cache_key] = mat
	return mat


static func get_ceiling_gypsum() -> StandardMaterial3D:
	if _cache.has("ceiling_gypsum"):
		return _cache["ceiling_gypsum"]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.93, 0.93, 0.91)
	mat.roughness = 0.92
	mat.metallic = 0.0
	_cache["ceiling_gypsum"] = mat
	return mat


static func get_plywood() -> StandardMaterial3D:
	if _cache.has("plywood"):
		return _cache["plywood"]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)

	var noise := FastNoiseLite.new()
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	noise.seed = 77

	for y in range(size):
		for x in range(size):
			var warp: float = noise.get_noise_2d(float(x) * 0.45, float(y) * 0.12) * 6.5
			var ring: float = sin(float(y) * 0.55 + warp) * 0.5 + 0.5
			var fine: float = noise.get_noise_2d(float(x) * 1.6, float(y) * 0.25) * 0.08
			var g_val: float = ring * 0.14 + fine
			img.set_pixel(x, y, Color(
				clampf(0.56 + g_val, 0.0, 1.0),
				clampf(0.39 + g_val * 0.78, 0.0, 1.0),
				clampf(0.22 + g_val * 0.52, 0.0, 1.0),
				1.0
			))
			heights[y * size + x] = ring * 0.6 + fine

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.8)
	mat.normal_scale = 0.45
	mat.roughness = 0.44
	mat.metallic = 0.02
	_cache["plywood"] = mat
	return mat


static func get_carbon_fiber() -> StandardMaterial3D:
	if _cache.has("carbon_fiber"):
		return _cache["carbon_fiber"]

	var size: int = 64
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for y in range(size):
		for x in range(size):
			var diag: int = (x + y) % 8
			var alt: int = (x - y + 64) % 8
			var weave: float = 1.0 if (diag < 4 and alt < 4) else (0.55 if diag < 4 else 0.2)
			var c: float = 0.08 + weave * 0.08
			img.set_pixel(x, y, Color(c, c, c + 0.012, 1.0))
			heights[y * size + x] = weave

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 2.0)
	mat.normal_scale = 0.5
	mat.uv1_scale = Vector3(6.0, 6.0, 1.0)
	mat.roughness = 0.32
	mat.metallic = 0.28
	_cache["carbon_fiber"] = mat
	return mat


static func get_leather(key: String, color: Color) -> StandardMaterial3D:
	var ck: String = "leather_" + key
	if _cache.has(ck):
		return _cache[ck]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.28
	noise.seed = key.hash()
	for y in range(size):
		for x in range(size):
			var n: float = noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var shade: float = (n - 0.5) * 0.05
			img.set_pixel(x, y, Color(
				clampf(color.r + shade, 0.0, 1.0),
				clampf(color.g + shade, 0.0, 1.0),
				clampf(color.b + shade, 0.0, 1.0),
				1.0
			))
			heights[y * size + x] = n

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.6)
	mat.normal_scale = 0.35
	mat.uv1_scale = Vector3(3.0, 3.0, 1.0)
	mat.roughness = 0.45
	mat.metallic = 0.04
	_cache[ck] = mat
	return mat


static func get_fabric(key: String, color: Color) -> StandardMaterial3D:
	var ck: String = "fabric_" + key
	if _cache.has(ck):
		return _cache[ck]

	var size: int = 64
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for y in range(size):
		for x in range(size):
			var w: float = (sin(float(x) * 1.57) * cos(float(y) * 1.57)) * 0.5 + 0.5
			var d: float = (w - 0.5) * 0.05
			img.set_pixel(x, y, Color(
				clampf(color.r + d, 0.0, 1.0),
				clampf(color.g + d, 0.0, 1.0),
				clampf(color.b + d, 0.0, 1.0),
				1.0
			))
			heights[y * size + x] = w

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.2)
	mat.normal_scale = 0.3
	mat.uv1_scale = Vector3(5.0, 5.0, 1.0)
	mat.roughness = 0.88
	_cache[ck] = mat
	return mat


static func get_brushed_metal(key: String, color: Color, rough: float = 0.32, metal: float = 0.78) -> StandardMaterial3D:
	var ck: String = "metal_" + key
	if _cache.has(ck):
		return _cache[ck]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.12
	noise.seed = key.hash()
	for y in range(size):
		for x in range(size):
			var streak: float = noise.get_noise_2d(float(x) * 0.08, float(y) * 1.4) * 0.06
			img.set_pixel(x, y, Color(
				clampf(color.r + streak, 0.0, 1.0),
				clampf(color.g + streak, 0.0, 1.0),
				clampf(color.b + streak, 0.0, 1.0),
				1.0
			))
			heights[y * size + x] = streak * 4.0 + 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.4)
	mat.normal_scale = 0.25
	mat.roughness = rough
	mat.metallic = metal
	_cache[ck] = mat
	return mat


static func get_pc_mesh_grille() -> StandardMaterial3D:
	if _cache.has("pc_grille"):
		return _cache["pc_grille"]

	var size: int = 64
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for y in range(size):
		for x in range(size):
			var gx: int = x % 6
			var gy: int = y % 6
			var hole: bool = (gx >= 2 and gx <= 4 and gy >= 2 and gy <= 4)
			var v: float = 0.04 if hole else 0.14
			img.set_pixel(x, y, Color(v, v, v + 0.01, 1.0))
			heights[y * size + x] = 0.0 if hole else 1.0

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 2.2)
	mat.uv1_scale = Vector3(4.0, 8.0, 1.0)
	mat.roughness = 0.45
	mat.metallic = 0.55
	_cache["pc_grille"] = mat
	return mat


static func get_asphalt() -> StandardMaterial3D:
	if _cache.has("asphalt"):
		return _cache["asphalt"]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.42
	noise.fractal_octaves = 4
	for y in range(size):
		for x in range(size):
			var n: float = noise.get_noise_2d(float(x), float(y))
			var v: float = clampf(0.16 + n * 0.06, 0.07, 0.28)
			img.set_pixel(x, y, Color(v, v, v + 0.01, 1.0))
			heights[y * size + x] = n * 0.5 + 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 2.4)
	mat.normal_scale = 0.65
	mat.uv1_scale = Vector3(14.0, 6.0, 1.0)
	mat.roughness = 0.92
	_cache["asphalt"] = mat
	return mat


static func get_concrete() -> StandardMaterial3D:
	if _cache.has("concrete"):
		return _cache["concrete"]

	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.18
	noise.fractal_octaves = 4
	for y in range(size):
		for x in range(size):
			var n: float = noise.get_noise_2d(float(x), float(y))
			var v: float = clampf(0.60 + n * 0.06, 0.44, 0.74)
			img.set_pixel(x, y, Color(v, v - 0.01, v - 0.02, 1.0))
			heights[y * size + x] = n * 0.5 + 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.8)
	mat.normal_scale = 0.5
	mat.uv1_scale = Vector3(8.0, 4.0, 1.0)
	mat.roughness = 0.88
	_cache["concrete"] = mat
	return mat


static func get_glass() -> StandardMaterial3D:
	if _cache.has("glass"):
		return _cache["glass"]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.72, 0.88, 0.94, 0.22)
	mat.roughness = 0.06
	mat.metallic = 0.18
	_cache["glass"] = mat
	return mat


static func get_tempered_glass() -> StandardMaterial3D:
	if _cache.has("tempered_glass"):
		return _cache["tempered_glass"]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.08, 0.12, 0.16, 0.36)
	mat.roughness = 0.05
	mat.metallic = 0.25
	_cache["tempered_glass"] = mat
	return mat


static func get_cardboard() -> StandardMaterial3D:
	if _cache.has("cardboard"):
		return _cache["cardboard"]
	var size: int = 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	for y in range(size):
		for x in range(size):
			var tape: bool = abs(x - 64) < 9
			if tape:
				img.set_pixel(x, y, Color(0.84, 0.74, 0.52))
				heights[y * size + x] = 0.9
			else:
				var rib: float = sin(float(y) * 0.85) * 0.025
				img.set_pixel(x, y, Color(0.60 + rib, 0.44 + rib, 0.26 + rib))
				heights[y * size + x] = sin(float(y) * 0.85) * 0.3 + 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.normal_enabled = true
	mat.normal_texture = _make_normal_from_heights(heights, size, size, 1.5)
	mat.roughness = 0.85
	_cache["cardboard"] = mat
	return mat


static func get_screen_material(mode: String) -> StandardMaterial3D:
	var key: String = "screen_" + mode
	if _cache.has(key):
		return _cache[key]

	var mat := StandardMaterial3D.new()
	var w: int = 128
	var h: int = 72
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)

	match mode:
		"off":
			mat.albedo_color = Color(0.04, 0.05, 0.06)
			mat.roughness = 0.10
			mat.metallic = 0.12
			_cache[key] = mat
			return mat
		"idle":
			# Realistic Windows-like Warnet Billing Lockscreen / Desktop
			for y in range(h):
				for x in range(w):
					if y > h - 8:
						img.set_pixel(x, y, Color(0.09, 0.14, 0.24))
					elif x > 6 and x < 18 and y > 8 and y < 48 and (y % 12 < 8):
						img.set_pixel(x, y, Color(0.92, 0.82, 0.28))
					elif x > 38 and x < 90 and y > 20 and y < 50:
						# Center Warnet Billing login modal
						var border: bool = x == 39 or x == 89 or y == 21 or y == 49
						img.set_pixel(x, y, Color(0.20, 0.72, 0.56) if border else Color(0.09, 0.14, 0.20))
					else:
						var g: float = float(y) / float(h)
						img.set_pixel(x, y, Color(0.08 + g * 0.08, 0.24 + g * 0.18, 0.52 + g * 0.20))
		"playing":
			# Realistic FPS/MOBA gameplay screen with HUD, minimap & horizon
			for y in range(h):
				for x in range(w):
					if x > 4 and x < 24 and y > 4 and y < 22:
						# Minimap
						img.set_pixel(x, y, Color(0.14, 0.34, 0.22))
					elif y > h - 10 and x > 6 and x < 42:
						# HP bar
						img.set_pixel(x, y, Color(0.18, 0.86, 0.36))
					elif abs(x - (w >> 1)) <= 2 and abs(y - (h >> 1)) <= 2:
						# Crosshair
						img.set_pixel(x, y, Color(0.98, 0.24, 0.20))
					elif y < h * 0.45:
						# Sky & mountains
						var t: float = float(y) / (float(h) * 0.45)
						img.set_pixel(x, y, Color(0.18 + t * 0.30, 0.36 + t * 0.22, 0.65))
					else:
						# Ground & battlefield structures
						var t: float = float(y - h * 0.45) / (float(h) * 0.55)
						var building: bool = (x > 46 and x < 82 and y < h * 0.68)
						if building:
							img.set_pixel(x, y, Color(0.42, 0.36, 0.30))
						else:
							img.set_pixel(x, y, Color(0.28 - t * 0.12, 0.26 - t * 0.10, 0.22 - t * 0.08))
		"operator":
			# Realistic Billing Explorer dashboard UI on monitor
			for y in range(h):
				for x in range(w):
					if y < 10:
						img.set_pixel(x, y, Color(0.10, 0.24, 0.44))
					elif x < 84:
						# PC Grid cells
						var gx: int = x % 20
						var gy: int = (y - 12) % 18
						var gap: bool = gx < 2 or gy < 2
						img.set_pixel(x, y, Color(0.12, 0.15, 0.20) if gap else Color(0.16, 0.58, 0.42))
					else:
						img.set_pixel(x, y, Color(0.16, 0.20, 0.26))

	var tex := ImageTexture.create_from_image(img)
	mat.albedo_texture = tex
	mat.emission_enabled = true
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 1.25 if mode == "playing" else 0.95
	mat.roughness = 0.12
	mat.metallic = 0.06
	_cache[key] = mat
	return mat


static func get_solid(key: String, color: Color, roughness: float = 0.65, metallic: float = 0.0, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	_cache[key] = mat
	return mat

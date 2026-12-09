@tool
class_name NPCMaterials
extends RefCounted

# Fast, high-quality procedural PBR materials for realistic human NPCs.
# Shared grayscale micro-textures + normal maps are generated ONCE and tinted via GPU albedo_color!

static var _cache: Dictionary = {}
static var _shared_skin_normal: ImageTexture = null
static var _shared_skin_albedo: ImageTexture = null
static var _shared_hair_albedo: ImageTexture = null
static var _shared_hair_normal: ImageTexture = null
static var _shared_cotton_albedo: ImageTexture = null
static var _shared_cotton_normal: ImageTexture = null
static var _shared_denim_albedo: ImageTexture = null
static var _shared_denim_normal: ImageTexture = null

# Authentic Indonesian skin tone palettes
const SKIN_PALETTES: Dictionary = {
	"kuning_langsat": {
		"base": Color(0.84, 0.67, 0.53),
		"warm": Color(0.86, 0.57, 0.45),
		"shadow": Color(0.56, 0.39, 0.30),
		"lip": Color(0.68, 0.39, 0.36),
	},
	"sawo_matang": {
		"base": Color(0.68, 0.49, 0.36),
		"warm": Color(0.72, 0.44, 0.33),
		"shadow": Color(0.42, 0.27, 0.20),
		"lip": Color(0.56, 0.31, 0.28),
	},
	"warm_tan": {
		"base": Color(0.76, 0.57, 0.43),
		"warm": Color(0.79, 0.50, 0.38),
		"shadow": Color(0.48, 0.33, 0.25),
		"lip": Color(0.62, 0.35, 0.32),
	},
	"cerah_hangat": {
		"base": Color(0.89, 0.74, 0.62),
		"warm": Color(0.90, 0.63, 0.54),
		"shadow": Color(0.62, 0.45, 0.37),
		"lip": Color(0.74, 0.44, 0.42),
	},
	"coklat_manis": {
		"base": Color(0.58, 0.40, 0.29),
		"warm": Color(0.63, 0.37, 0.27),
		"shadow": Color(0.34, 0.21, 0.15),
		"lip": Color(0.49, 0.27, 0.25),
	},
}

# Shared coordinate conversion between Head Mesh UVs and Face Texture pixels
static func face_uv_from_theta_fy(theta: float, fy: float) -> Vector2:
	var u: float = clampf(0.5 + theta / TAU, 0.0, 1.0)
	var v: float = clampf(0.44 - fy * 4.2, 0.01, 0.99)
	return Vector2(u, v)


static func _make_normal_from_heights(heights: PackedFloat32Array, w: int, h: int, strength: float = 2.0) -> ImageTexture:
	var data := PackedByteArray()
	data.resize(w * h * 4)
	var idx: int = 0
	for y in range(h):
		var ym: int = (y - 1 + h) % h
		var yp: int = (y + 1) % h
		var row_c: int = y * w
		var row_m: int = ym * w
		var row_p: int = yp * w
		for x in range(w):
			var xm: int = (x - 1 + w) % w
			var xp: int = (x + 1) % w
			var dx: float = (heights[row_c + xp] - heights[row_c + xm]) * strength
			var dy: float = (heights[row_p + x] - heights[row_m + x]) * strength
			var inv_len: float = 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			data[idx] = int(clampf((-dx * inv_len) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			data[idx + 1] = int(clampf((-dy * inv_len) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			data[idx + 2] = int(clampf(inv_len * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			data[idx + 3] = 255
			idx += 4
	var nimg := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	nimg.generate_mipmaps()
	return ImageTexture.create_from_image(nimg)


static func _ensure_shared_skin_maps() -> void:
	if _shared_skin_normal != null:
		return
	var sz: int = 64
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var data := PackedByteArray()
	data.resize(sz * sz * 4)
	var pore_noise := FastNoiseLite.new()
	pore_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	pore_noise.frequency = 0.52
	pore_noise.seed = 901
	var fine_noise := FastNoiseLite.new()
	fine_noise.frequency = 0.20
	fine_noise.fractal_octaves = 2
	fine_noise.seed = 313
	var idx: int = 0
	for y in range(sz):
		for x in range(sz):
			var p: float = pore_noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var f: float = fine_noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			heights[y * sz + x] = p * 0.55 + f * 0.45
			var v: int = int(clampf(0.965 + (f - 0.5) * 0.07, 0.88, 1.0) * 255.0)
			data[idx] = v
			data[idx + 1] = v
			data[idx + 2] = v
			data[idx + 3] = 255
			idx += 4
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	_shared_skin_albedo = ImageTexture.create_from_image(img)
	_shared_skin_normal = _make_normal_from_heights(heights, sz, sz, 0.85)


static func _ensure_shared_hair_maps() -> void:
	if _shared_hair_normal != null:
		return
	var sz: int = 64
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var data := PackedByteArray()
	data.resize(sz * sz * 4)
	var n := FastNoiseLite.new()
	n.frequency = 0.38
	n.fractal_octaves = 2
	n.seed = 557
	var idx: int = 0
	for y in range(sz):
		for x in range(sz):
			var wave: float = sin(float(y) * 0.14 + float(x) * 0.08) * 1.8
			var strand: float = sin((float(x) + wave) * 2.1) * 0.35 + n.get_noise_2d(float(x) * 1.5, float(y) * 0.10) * 0.65
			var t: float = clampf(strand * 0.5 + 0.5, 0.0, 1.0)
			heights[y * sz + x] = t
			var lum: int = int(clampf(0.68 + t * 0.46, 0.55, 1.0) * 255.0)
			data[idx] = lum
			data[idx + 1] = lum
			data[idx + 2] = lum
			data[idx + 3] = 255
			idx += 4
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	_shared_hair_albedo = ImageTexture.create_from_image(img)
	_shared_hair_normal = _make_normal_from_heights(heights, sz, sz, 2.2)


static func _ensure_shared_cotton_maps() -> void:
	if _shared_cotton_normal != null:
		return
	var sz: int = 64
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var data := PackedByteArray()
	data.resize(sz * sz * 4)
	var n := FastNoiseLite.new()
	n.frequency = 0.14
	n.fractal_octaves = 2
	n.seed = 411
	var idx: int = 0
	for y in range(sz):
		for x in range(sz):
			var knit: float = (sin(float(x) * 2.4) * 0.5 + cos(float(y) * 2.6) * 0.5) * 0.5 + 0.5
			var f: float = n.get_noise_2d(float(x), float(y)) * 0.05
			heights[y * sz + x] = knit * 0.72 + (f * 3.5 + 0.5) * 0.28
			var lum: int = int(clampf(0.95 + (knit - 0.5) * 0.06 + f, 0.85, 1.0) * 255.0)
			data[idx] = lum
			data[idx + 1] = lum
			data[idx + 2] = lum
			data[idx + 3] = 255
			idx += 4
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	_shared_cotton_albedo = ImageTexture.create_from_image(img)
	_shared_cotton_normal = _make_normal_from_heights(heights, sz, sz, 1.0)


static func _ensure_shared_denim_maps() -> void:
	if _shared_denim_normal != null:
		return
	var sz: int = 64
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var data := PackedByteArray()
	data.resize(sz * sz * 4)
	var slub := FastNoiseLite.new()
	slub.frequency = 0.22
	slub.fractal_octaves = 2
	slub.seed = 707
	var idx: int = 0
	for y in range(sz):
		for x in range(sz):
			var twill: float = sin(float(x + y) * 1.6) * 0.5 + 0.5
			var warp: float = slub.get_noise_2d(float(x) * 0.28, float(y) * 1.4) * 0.06
			heights[y * sz + x] = twill * 0.68 + (warp * 4.5 + 0.5) * 0.32
			var lum: int = int(clampf(0.93 + (twill - 0.5) * 0.08 + warp, 0.78, 1.0) * 255.0)
			data[idx] = lum
			data[idx + 1] = lum
			data[idx + 2] = int(clampf(float(lum) * 1.02, 0.0, 255.0))
			data[idx + 3] = 255
			idx += 4
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	_shared_denim_albedo = ImageTexture.create_from_image(img)
	_shared_denim_normal = _make_normal_from_heights(heights, sz, sz, 1.5)


static func _gauss(dx: float, dy: float, sx: float, sy: float) -> float:
	var a: float = dx / sx
	var b: float = dy / sy
	return exp(-0.5 * (a * a + b * b))


static func get_face_material(skin_id: String, is_female: bool = false, has_stubble: bool = false) -> StandardMaterial3D:
	var key: String = "face_%s_%s_%s" % [skin_id, "f" if is_female else "m", "st" if has_stubble else "cl"]
	if _cache.has(key):
		return _cache[key]

	_ensure_shared_skin_maps()
	var pal: Dictionary = SKIN_PALETTES.get(skin_id, SKIN_PALETTES["warm_tan"])
	var base_c: Color = pal["base"]
	var warm_c: Color = pal["warm"]
	var shad_c: Color = pal["shadow"]
	var dark_shad: Color = shad_c.darkened(0.50)
	var lip_c: Color = pal["lip"]
	if is_female:
		lip_c = lip_c.lerp(Color(0.76, 0.34, 0.36), 0.28)
	var lip_upper_c: Color = lip_c.darkened(0.08)

	# 192x192 packed-byte generation (~35ms cold start, cached forever per skin!)
	var w: int = 192
	var h: int = 192
	var alb := PackedByteArray()
	var rgh := PackedByteArray()
	alb.resize(w * h * 4)
	rgh.resize(w * h * 4)

	var mottle := FastNoiseLite.new()
	mottle.frequency = 0.08
	mottle.fractal_octaves = 2
	mottle.seed = skin_id.hash()

	var idx: int = 0
	for py in range(h):
		var v: float = (float(py) + 0.5) / float(h)
		var fy: float = (0.44 - v) / 4.2
		var in_eye_y: bool = absf(fy - 0.002) < 0.032
		var in_brow_y: bool = absf(fy - 0.022) < 0.015
		var in_nose_y: bool = absf(fy + 0.034) < 0.018
		var in_lip_y: bool = fy < -0.044 and fy > -0.080
		var in_front_y: bool = fy > -0.105 and fy < 0.075

		for px in range(w):
			var u: float = (float(px) + 0.5) / float(w)
			var theta: float = (u - 0.5) * TAU
			var abs_th: float = absf(theta)

			var mn: float = mottle.get_noise_2d(float(px), float(py))
			var wt: float = clampf(mn * 0.14 + 0.07, 0.0, 0.22)
			var cr: float = lerpf(base_c.r, warm_c.r, wt)
			var cg: float = lerpf(base_c.g, warm_c.g, wt)
			var cb: float = lerpf(base_c.b, warm_c.b, wt)
			var rough: float = 0.55

			if abs_th < 1.25 and in_front_y:
				var fx: float = sin(theta) * 0.088
				var afx: float = absf(fx)

				# Subtle blood-flow warmth on cheeks, nose tip & chin
				var warm_f: float = _gauss(afx - 0.040, fy + 0.022, 0.022, 0.018) * (0.26 if is_female else 0.15)
				if absf(fy + 0.029) < 0.025 and afx < 0.025:
					warm_f += _gauss(fx, fy + 0.029, 0.013, 0.012) * 0.18
				if warm_f > 0.005:
					var wf: float = minf(warm_f, 0.40)
					cr = lerpf(cr, warm_c.r, wf)
					cg = lerpf(cg, warm_c.g, wf)
					cb = lerpf(cb, warm_c.b, wf)

				# Forehead T-zone & nose tip specular roughness variation
				if fy > 0.015 and afx < 0.055:
					rough -= _gauss(fx, fy - 0.040, 0.036, 0.022) * 0.10
				elif afx < 0.022 and fy > -0.038 and fy < 0.005:
					rough -= 0.12

				# Eye socket AO & eyelid crease
				if in_eye_y and afx < 0.058:
					var ao: float = _gauss(afx - 0.032, fy - 0.002, 0.017, 0.011) * 0.20
					ao += _gauss(afx - 0.017, fy - 0.002, 0.007, 0.008) * 0.22
					ao += _gauss(afx - 0.032, fy - 0.009, 0.013, 0.0030) * 0.26
					ao = minf(ao, 0.42)
					cr = lerpf(cr, shad_c.r, ao)
					cg = lerpf(cg, shad_c.g, ao)
					cb = lerpf(cb, shad_c.b, ao)

				# Soft brow under-skin tint
				if in_brow_y and afx > 0.006 and afx < 0.055:
					var brow_arch_y: float = 0.022 + 0.003 * sin(clampf((afx - 0.010) / 0.038, 0.0, 1.0) * PI)
					var bs: float = _gauss(afx - 0.030, fy - brow_arch_y, 0.019, 0.0038) * 0.24
					cr = lerpf(cr, dark_shad.r, bs)
					cg = lerpf(cg, dark_shad.g, bs)
					cb = lerpf(cb, dark_shad.b, bs)

				# Nose underside shadow & recessed nostrils (ultra-soft natural skin shading!)
				if in_nose_y and afx < 0.025:
					var nose_u: float = _gauss(fx, fy + 0.039, 0.014, 0.0042) * 0.08
					var alar: float = _gauss(afx - 0.0145, fy + 0.032, 0.0036, 0.0055) * 0.10
					var sa: float = minf(nose_u + alar, 0.16)
					cr = lerpf(cr, shad_c.r, sa)
					cg = lerpf(cg, shad_c.g, sa)
					cb = lerpf(cb, shad_c.b, sa)
					var nost: float = _gauss(afx - 0.0072, fy + 0.0372, 0.0028, 0.0018) * 0.44
					if nost > 0.02:
						cr = lerpf(cr, dark_shad.r, nost)
						cg = lerpf(cg, dark_shad.g, nost)
						cb = lerpf(cb, dark_shad.b, nost)

				# Natural Sculpted Lips (Upper Cupid's Bow + Lower Cushion + Mouth Line)
				if in_lip_y and afx < 0.035:
					var lip_xn: float = afx / 0.0255
					var taper: float = clampf(1.0 - lip_xn * lip_xn, 0.0, 1.0)
					var cupid: float = 0.0018 * exp(-pow((afx - 0.0060) / 0.0048, 2.0)) - 0.0010 * exp(-pow(afx / 0.0034, 2.0))
					var mouth_curve: float = -0.060 + 0.0018 * lip_xn * lip_xn
					var upper_top: float = mouth_curve + 0.0058 * taper + cupid
					var lower_bot: float = mouth_curve - 0.0080 * taper
					if fy <= upper_top + 0.002 and fy >= lower_bot - 0.002:
						var in_u: float = clampf((upper_top - fy) / 0.0032, 0.0, 1.0) * clampf((fy - mouth_curve + 0.0012) / 0.0025, 0.0, 1.0)
						var in_l: float = clampf((mouth_curve - fy + 0.0012) / 0.0025, 0.0, 1.0) * clampf((fy - lower_bot) / 0.0035, 0.0, 1.0)
						var lm: float = clampf((in_u + in_l) * clampf((1.05 - lip_xn) * 3.5, 0.0, 1.0), 0.0, 1.0)
						var lc: Color = lip_upper_c if fy > mouth_curve else lip_c
						cr = lerpf(cr, lc.r, lm * 0.78)
						cg = lerpf(cg, lc.g, lm * 0.78)
						cb = lerpf(cb, lc.b, lm * 0.78)
						rough = lerpf(rough, 0.36, lm)
					var line_k: float = exp(-pow((fy - mouth_curve) / 0.0013, 2.0)) * clampf(1.0 - lip_xn * 0.90, 0.0, 1.0) * 0.55
					var corner_k: float = _gauss(afx - 0.025, fy + 0.0585, 0.0038, 0.0030) * 0.25
					var mk: float = minf(line_k + corner_k, 0.62)
					if mk > 0.01:
						cr = lerpf(cr, dark_shad.r, mk)
						cg = lerpf(cg, dark_shad.g, mk)
						cb = lerpf(cb, dark_shad.b, mk)
					var under_lip: float = _gauss(fx, fy + 0.074, 0.016, 0.0045) * 0.20
					cr = lerpf(cr, shad_c.r, under_lip)
					cg = lerpf(cg, shad_c.g, under_lip)
					cb = lerpf(cb, shad_c.b, under_lip)

				# Optional light natural stubble on jaw/chin for older male archetypes
				if has_stubble and not is_female and fy < -0.052 and afx < 0.062:
					var bm: float = _gauss(fx, fy + 0.082, 0.048, 0.025) * 0.20
					cr = lerpf(cr, dark_shad.r, bm)
					cg = lerpf(cg, dark_shad.g, bm)
					cb = lerpf(cb, dark_shad.b, bm)

			# Under-chin / neck soft shadow
			if fy < -0.096:
				var nao: float = clampf((-0.096 - fy) * 20.0, 0.0, 1.0) * exp(-pow((fy + 0.118) / 0.028, 2.0)) * 0.22
				cr = lerpf(cr, shad_c.r, nao)
				cg = lerpf(cg, shad_c.g, nao)
				cb = lerpf(cb, shad_c.b, nao)

			var rb: int = int(clampf(rough, 0.28, 0.72) * 255.0)
			alb[idx] = int(clampf(cr, 0.0, 1.0) * 255.0)
			alb[idx + 1] = int(clampf(cg, 0.0, 1.0) * 255.0)
			alb[idx + 2] = int(clampf(cb, 0.0, 1.0) * 255.0)
			alb[idx + 3] = 255
			rgh[idx] = rb
			rgh[idx + 1] = rb
			rgh[idx + 2] = rb
			rgh[idx + 3] = 255
			idx += 4

	var albedo_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, alb)
	var rough_img := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, rgh)
	albedo_img.generate_mipmaps()
	rough_img.generate_mipmaps()

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(albedo_img)
	mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.normal_enabled = true
	mat.normal_texture = _shared_skin_normal
	mat.normal_scale = 0.10
	mat.rim_enabled = true
	mat.rim = 0.14
	mat.rim_tint = 0.70
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = mat
	return mat


static func get_body_skin_material(skin_id: String) -> StandardMaterial3D:
	var key: String = "body_skin_" + skin_id
	if _cache.has(key):
		return _cache[key]
	_ensure_shared_skin_maps()
	var pal: Dictionary = SKIN_PALETTES.get(skin_id, SKIN_PALETTES["warm_tan"])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = pal["base"]
	mat.albedo_texture = _shared_skin_albedo
	mat.normal_enabled = true
	mat.normal_texture = _shared_skin_normal
	mat.normal_scale = 0.14
	mat.uv1_scale = Vector3(4.0, 4.0, 1.0)
	mat.roughness = 0.54
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.18
	mat.rim_tint = 0.75
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = mat
	return mat


static func get_eye_material(iris_color: Color = Color(0.22, 0.13, 0.08)) -> StandardMaterial3D:
	var key: String = "eye_" + iris_color.to_html(false)
	if _cache.has(key):
		return _cache[key]

	var sz: int = 128
	var data := PackedByteArray()
	data.resize(sz * sz * 4)

	var sclera_white := Color(0.93, 0.91, 0.89)
	var sclera_edge := Color(0.84, 0.74, 0.72)
	var limbal_dark := iris_color.darkened(0.68)
	var iris_bright := iris_color.lightened(0.28)
	var iris_coll := iris_bright.lightened(0.18)

	var idx: int = 0
	for y in range(sz):
		var dy: float = ((float(y) + 0.5) / float(sz) - 0.5) * 2.0
		for x in range(sz):
			var dx: float = ((float(x) + 0.5) / float(sz) - 0.5) * 2.0
			var r: float = sqrt(dx * dx + dy * dy)
			var col: Color

			if r < 0.185:
				var t: float = clampf((r - 0.160) / 0.025, 0.0, 1.0)
				col = Color(0.015, 0.015, 0.02).lerp(iris_color.darkened(0.35), t)
			elif r < 0.445:
				var ang: float = atan2(dy, dx)
				var rn: float = (r - 0.185) / (0.445 - 0.185)
				var rays: float = (sin(ang * 32.0) * 0.5 + sin(ang * 19.0 + 1.1) * 0.5) * 0.5 + 0.5
				var base_i: Color = iris_color.lerp(iris_bright, rays * (1.0 - rn * 0.45))
				var coll: float = exp(-pow((rn - 0.26) / 0.14, 2.0)) * 0.22
				base_i = base_i.lerp(iris_coll, coll)
				var limb: float = smoothstep(0.76, 0.98, rn)
				col = base_i.lerp(limbal_dark, limb * 0.90)
				col = col.lerp(sclera_white.darkened(0.14), smoothstep(0.93, 1.0, rn))
			else:
				var sn: float = clampf((r - 0.445) / 0.52, 0.0, 1.0)
				col = sclera_white.lerp(sclera_edge, sn * 0.48)

			if dy < -0.02:
				col = col.darkened(clampf((-dy - 0.02) * 1.25, 0.0, 0.30))

			var gd: float = sqrt((dx - 0.115) * (dx - 0.115) + (dy + 0.115) * (dy + 0.115))
			if gd < 0.068:
				col = col.lerp(Color(1.0, 0.99, 0.97), smoothstep(0.068, 0.018, gd) * 0.80)

			data[idx] = int(clampf(col.r, 0.0, 1.0) * 255.0)
			data[idx + 1] = int(clampf(col.g, 0.0, 1.0) * 255.0)
			data[idx + 2] = int(clampf(col.b, 0.0, 1.0) * 255.0)
			data[idx + 3] = 255
			idx += 4

	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 0.04
	mat.metallic = 0.02
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.90
	mat.clearcoat_roughness = 0.04
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = mat
	return mat


static func get_hair_material(hair_color: Color) -> StandardMaterial3D:
	var key: String = "hair_" + hair_color.to_html(false)
	if _cache.has(key):
		return _cache[key]
	_ensure_shared_hair_maps()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = hair_color
	mat.albedo_texture = _shared_hair_albedo
	mat.normal_enabled = true
	mat.normal_texture = _shared_hair_normal
	mat.normal_scale = 0.38
	mat.uv1_scale = Vector3(3.0, 2.0, 1.0)
	mat.roughness = 0.58
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.14
	mat.rim_tint = 0.45
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = mat
	return mat


static func get_cotton_cloth(key_suffix: String, color: Color, roughness: float = 0.84) -> StandardMaterial3D:
	var key: String = "cotton_%s_%s" % [key_suffix, color.to_html(false)]
	if _cache.has(key):
		return _cache[key]
	_ensure_shared_cotton_maps()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _shared_cotton_albedo
	mat.normal_enabled = true
	mat.normal_texture = _shared_cotton_normal
	mat.normal_scale = 0.28
	mat.uv1_scale = Vector3(6.0, 6.0, 1.0)
	mat.roughness = roughness
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.12
	mat.rim_tint = 0.45
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = mat
	return mat


static func get_denim(key_suffix: String, color: Color) -> StandardMaterial3D:
	var key: String = "denim_%s_%s" % [key_suffix, color.to_html(false)]
	if _cache.has(key):
		return _cache[key]
	_ensure_shared_denim_maps()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _shared_denim_albedo
	mat.normal_enabled = true
	mat.normal_texture = _shared_denim_normal
	mat.normal_scale = 0.42
	mat.uv1_scale = Vector3(7.0, 9.0, 1.0)
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.rim_enabled = true
	mat.rim = 0.10
	mat.rim_tint = 0.35
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_cache[key] = mat
	return mat


static func get_sneaker_material(color: Color) -> StandardMaterial3D:
	return get_cotton_cloth("sneaker", color, 0.72)


static func get_rubber_sole(color: Color = Color(0.92, 0.91, 0.88)) -> StandardMaterial3D:
	var key: String = "sole_" + color.to_html(false)
	if _cache.has(key):
		return _cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.68
	mat.metallic = 0.02
	_cache[key] = mat
	return mat


static func get_accessory_solid(key: String, color: Color, roughness: float = 0.45, metallic: float = 0.1) -> StandardMaterial3D:
	var ck: String = "acc_%s_%s" % [key, color.to_html(false)]
	if _cache.has(ck):
		return _cache[ck]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	_cache[ck] = mat
	return mat

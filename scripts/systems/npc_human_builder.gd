@tool
class_name NPCHumanBuilder
extends RefCounted

const NPCMat = preload("res://scripts/systems/npc_materials.gd")
const ProcMat = preload("res://scripts/world/procedural_materials.gd")

# High-resolution procedural anatomical human mesh & 20-bone Skeleton3D generator.
# Builds continuous, smooth-shaded, bone-skinned human characters with sculpted faces,
# detailed eyes/eyelids/brows/ears, realistic clothing folds, articulated 5-finger hands,
# contoured legs/knees, anatomical sneakers, multi-layered hairstyles, and accessories.

enum BoneIdx {
	HIPS = 0,
	SPINE = 1,
	CHEST = 2,
	NECK = 3,
	HEAD = 4,
	SHOULDER_L = 5,
	UPPER_ARM_L = 6,
	FOREARM_L = 7,
	HAND_L = 8,
	SHOULDER_R = 9,
	UPPER_ARM_R = 10,
	FOREARM_R = 11,
	HAND_R = 12,
	THIGH_L = 13,
	SHIN_L = 14,
	FOOT_L = 15,
	THIGH_R = 16,
	SHIN_R = 17,
	FOOT_R = 18,
	EYELIDS = 19,
}

const BONE_NAMES: Array[String] = [
	"Hips", "Spine", "Chest", "Neck", "Head",
	"Shoulder_L", "UpperArm_L", "Forearm_L", "Hand_L",
	"Shoulder_R", "UpperArm_R", "Forearm_R", "Hand_R",
	"Thigh_L", "Shin_L", "Foot_L",
	"Thigh_R", "Shin_R", "Foot_R",
	"Eyelids",
]

const BONE_PARENTS: Array[int] = [
	-1, 0, 1, 2, 3,
	2, 5, 6, 7,
	2, 9, 10, 11,
	0, 13, 14,
	0, 16, 17,
	4,
]

# Surface slot indices inside the generated ArrayMesh so material swaps are O(1)
const SURF_FACE := 0
const SURF_SKIN := 1
const SURF_EYES := 2
const SURF_HAIR := 3
const SURF_SHIRT := 4
const SURF_PANTS := 5
const SURF_SHOE_UPPER := 6
const SURF_SHOE_SOLE := 7
const SURF_ACCENT := 8
const SURF_BROWS := 9

# Static geometry cache keyed by structural variant (materials applied via overrides!)
static var _mesh_cache: Dictionary = {}


# ------------------------------------------------------------------------------
# Lightweight high-speed indexed surface builder with smooth normals & tangents
# ------------------------------------------------------------------------------
class SurfaceData:
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var bones: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var seam_pairs: Array[Vector2i] = [] # Pairs of vertex indices sharing 3D position across UV seam

	func add_vert(
		p: Vector3,
		uv: Vector2,
		b0: int, w0: float,
		b1: int = 0, w1: float = 0.0,
		b2: int = 0, w2: float = 0.0,
		b3: int = 0, w3: float = 0.0
	) -> int:
		var idx: int = verts.size()
		verts.append(p)
		uvs.append(uv)
		var wsum: float = w0 + w1 + w2 + w3
		if wsum <= 0.00001:
			w0 = 1.0
			w1 = 0.0
			w2 = 0.0
			w3 = 0.0
			wsum = 1.0
		var inv: float = 1.0 / wsum
		bones.append(b0)
		bones.append(b1)
		bones.append(b2)
		bones.append(b3)
		weights.append(w0 * inv)
		weights.append(w1 * inv)
		weights.append(w2 * inv)
		weights.append(w3 * inv)
		return idx

	func add_tri(a: int, b: int, c: int) -> void:
		indices.append(a)
		indices.append(b)
		indices.append(c)

	# Outward clockwise quad for row-upward loft (r0 below r1, c0 left of c1 when facing +Z)
	func add_quad_up(i00: int, i01: int, i10: int, i11: int) -> void:
		indices.append(i00)
		indices.append(i10)
		indices.append(i11)
		indices.append(i00)
		indices.append(i11)
		indices.append(i01)

	# Outward clockwise quad for row-downward loft (r0 above r1, c0 left of c1 when facing +Z)
	func add_quad_down(i00: int, i01: int, i10: int, i11: int) -> void:
		indices.append(i00)
		indices.append(i01)
		indices.append(i11)
		indices.append(i00)
		indices.append(i11)
		indices.append(i10)

	func add_loft_rings(
		rings: Array,
		uv_rings: Array,
		bw_rings: Array,
		closed_u: bool = true,
		downward: bool = false,
		cap_start: bool = false,
		cap_end: bool = false
	) -> void:
		var nrows: int = rings.size()
		if nrows < 2:
			return
		var ncols: int = rings[0].size()
		var grid: Array = []
		grid.resize(nrows)

		for r in range(nrows):
			var row_v: PackedVector3Array = rings[r]
			var row_uv: PackedVector2Array = uv_rings[r]
			var row_bw: Array = bw_rings[r]
			var row_idx := PackedInt32Array()
			row_idx.resize(ncols)
			for c in range(ncols):
				var bw: Array = row_bw[c]
				row_idx[c] = add_vert(
					row_v[c], row_uv[c],
					bw[0], bw[1], bw[2], bw[3], bw[4], bw[5], bw[6], bw[7]
				)
			if closed_u and ncols > 2:
				seam_pairs.append(Vector2i(row_idx[0], row_idx[ncols - 1]))
			grid[r] = row_idx

		for r in range(nrows - 1):
			var r0: PackedInt32Array = grid[r]
			var r1: PackedInt32Array = grid[r + 1]
			for c in range(ncols - 1):
				if downward:
					add_quad_down(r0[c], r0[c + 1], r1[c], r1[c + 1])
				else:
					add_quad_up(r0[c], r0[c + 1], r1[c], r1[c + 1])

		if cap_start and ncols >= 3:
			var center := Vector3.ZERO
			var cnt: int = ncols - (1 if closed_u else 0)
			for c in range(cnt):
				center += rings[0][c]
			center /= float(maxi(cnt, 1))
			var bw0: Array = bw_rings[0][0]
			var ci: int = add_vert(center, Vector2(0.5, 0.5), bw0[0], bw0[1], bw0[2], bw0[3], bw0[4], bw0[5], bw0[6], bw0[7])
			var r0: PackedInt32Array = grid[0]
			for c in range(ncols - 1):
				if downward:
					add_tri(ci, r0[c + 1], r0[c])
				else:
					add_tri(ci, r0[c], r0[c + 1])

		if cap_end and ncols >= 3:
			var last_r: int = nrows - 1
			var center := Vector3.ZERO
			var cnt: int = ncols - (1 if closed_u else 0)
			for c in range(cnt):
				center += rings[last_r][c]
			center /= float(maxi(cnt, 1))
			var bwl: Array = bw_rings[last_r][0]
			var ci: int = add_vert(center, Vector2(0.5, 0.5), bwl[0], bwl[1], bwl[2], bwl[3], bwl[4], bwl[5], bwl[6], bwl[7])
			var rl: PackedInt32Array = grid[last_r]
			for c in range(ncols - 1):
				if downward:
					add_tri(ci, rl[c], rl[c + 1])
				else:
					add_tri(ci, rl[c + 1], rl[c])

	# Smooth organic curved tube along 3D spline points (for fingers, hair strands, brows, laces, straps)
	func add_curved_tube(
		pts: Array[Vector3],
		rx_arr: Array[float],
		rz_arr: Array[float],
		segs: int,
		bw_arr: Array,
		ref_up: Vector3 = Vector3(0.0, 0.0, 1.0),
		cap_start: bool = true,
		cap_end: bool = true,
		uv_scale: Vector2 = Vector2(1.0, 1.0)
	) -> void:
		var n: int = pts.size()
		if n < 2:
			return
		var rings: Array = []
		var uv_rings: Array = []
		var bw_rings: Array = []
		var prev_normal: Vector3 = Vector3.ZERO

		for i in range(n):
			var tan_v: Vector3
			if i == 0:
				tan_v = (pts[1] - pts[0]).normalized()
			elif i == n - 1:
				tan_v = (pts[n - 1] - pts[n - 2]).normalized()
			else:
				tan_v = (pts[i + 1] - pts[i - 1]).normalized()
			if tan_v.length_squared() < 0.00001:
				tan_v = Vector3.DOWN

			var side: Vector3
			if i == 0:
				side = ref_up.cross(tan_v)
				if side.length_squared() < 0.0001:
					side = Vector3.RIGHT.cross(tan_v)
				side = side.normalized()
				prev_normal = tan_v.cross(side).normalized()
			else:
				# Parallel transport frame prevents twisting along curves
				prev_normal = (prev_normal - tan_v * prev_normal.dot(tan_v))
				if prev_normal.length_squared() < 0.0001:
					prev_normal = ref_up.cross(tan_v).normalized()
				else:
					prev_normal = prev_normal.normalized()
				side = prev_normal.cross(tan_v).normalized()

			var fwd: Vector3 = prev_normal
			var rx: float = rx_arr[i]
			var rz: float = rz_arr[i]
			var row_p := PackedVector3Array()
			var row_u := PackedVector2Array()
			var row_bw: Array = []
			row_p.resize(segs + 1)
			row_u.resize(segs + 1)
			var vf: float = float(i) / float(n - 1)
			var bw_i: Array = bw_arr[i]

			for c in range(segs + 1):
				var uf: float = float(c) / float(segs)
				var ang: float = uf * TAU
				var pos: Vector3 = pts[i] + side * (sin(ang) * rx) + fwd * (cos(ang) * rz)
				row_p[c] = pos
				row_u[c] = Vector2(uf * uv_scale.x, vf * uv_scale.y)
				row_bw.append(bw_i)

			rings.append(row_p)
			uv_rings.append(row_u)
			bw_rings.append(row_bw)

		# Verify winding via first segment frame: tan_v acts as downward direction when side x fwd = +tan_v
		# Here side = prev_normal x tan_v => fwd x side = -tan_v, so sin(ang)*side + cos(ang)*fwd winds clockwise looking along -tan_v -> downward = true
		add_loft_rings(rings, uv_rings, bw_rings, true, true, cap_start, cap_end)

	# Commit surface into ArrayMesh with smooth seam-averaged normals & per-vertex UV tangents
	func commit(mesh: ArrayMesh, surf_name: String) -> void:
		if verts.is_empty() or indices.is_empty():
			# Add tiny degenerate placeholder triangle so surface indices stay stable
			add_vert(Vector3.ZERO, Vector2.ZERO, 0, 1.0)
			add_vert(Vector3(0.0001, 0.0, 0.0), Vector2.ZERO, 0, 1.0)
			add_vert(Vector3(0.0, 0.0001, 0.0), Vector2.ZERO, 0, 1.0)
			add_tri(0, 1, 2)

		var vcount: int = verts.size()
		var normals := PackedVector3Array()
		normals.resize(vcount)
		normals.fill(Vector3.ZERO)

		var tan1 := PackedVector3Array()
		var tan2 := PackedVector3Array()
		tan1.resize(vcount)
		tan2.resize(vcount)
		tan1.fill(Vector3.ZERO)
		tan2.fill(Vector3.ZERO)

		var icount: int = indices.size()
		var i: int = 0
		while i < icount:
			var ia: int = indices[i]
			var ib: int = indices[i + 1]
			var ic: int = indices[i + 2]
			i += 3

			var va: Vector3 = verts[ia]
			var vb: Vector3 = verts[ib]
			var vc: Vector3 = verts[ic]
			# Godot clockwise front face -> outward normal is (vc - va) x (vb - va)
			var e1: Vector3 = vb - va
			var e2: Vector3 = vc - va
			var fn: Vector3 = e2.cross(e1)
			normals[ia] += fn
			normals[ib] += fn
			normals[ic] += fn

			var uva: Vector2 = uvs[ia]
			var uvb: Vector2 = uvs[ib]
			var uvc: Vector2 = uvs[ic]
			var du1: float = uvb.x - uva.x
			var dv1: float = uvb.y - uva.y
			var du2: float = uvc.x - uva.x
			var dv2: float = uvc.y - uva.y
			var denom: float = du1 * dv2 - du2 * dv1
			if absf(denom) > 1e-8:
				var r: float = 1.0 / denom
				var sdir := Vector3(
					(dv2 * e1.x - dv1 * e2.x) * r,
					(dv2 * e1.y - dv1 * e2.y) * r,
					(dv2 * e1.z - dv1 * e2.z) * r
				)
				var tdir := Vector3(
					(du1 * e2.x - du2 * e1.x) * r,
					(du1 * e2.y - du2 * e1.y) * r,
					(du1 * e2.z - du2 * e1.z) * r
				)
				tan1[ia] += sdir
				tan1[ib] += sdir
				tan1[ic] += sdir
				tan2[ia] += tdir
				tan2[ib] += tdir
				tan2[ic] += tdir

		# Blend seam normals so closed UV cylinders have zero visible shading seam
		for pair in seam_pairs:
			var avg_n: Vector3 = normals[pair.x] + normals[pair.y]
			normals[pair.x] = avg_n
			normals[pair.y] = avg_n
			var avg_t1: Vector3 = tan1[pair.x] + tan1[pair.y]
			var avg_t2: Vector3 = tan2[pair.x] + tan2[pair.y]
			tan1[pair.x] = avg_t1
			tan1[pair.y] = avg_t1
			tan2[pair.x] = avg_t2
			tan2[pair.y] = avg_t2

		var tangents := PackedFloat32Array()
		tangents.resize(vcount * 4)

		for v in range(vcount):
			var n: Vector3 = normals[v]
			if n.length_squared() > 1e-10:
				n = n.normalized()
			else:
				n = Vector3.UP
			normals[v] = n

			var t: Vector3 = tan1[v]
			t = t - n * n.dot(t)
			if t.length_squared() > 1e-10:
				t = t.normalized()
			else:
				var fallback: Vector3 = Vector3.RIGHT if absf(n.y) > 0.9 else Vector3.UP
				t = fallback.cross(n).normalized()
			var w_sign: float = -1.0 if n.cross(t).dot(tan2[v]) < 0.0 else 1.0
			tangents[v * 4] = t.x
			tangents[v * 4 + 1] = t.y
			tangents[v * 4 + 2] = t.z
			tangents[v * 4 + 3] = w_sign

		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices

		var sidx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(sidx, surf_name)


# ------------------------------------------------------------------------------
# Helper: anatomical bone-weight tuple [b0, w0, b1, w1, b2, w2, b3, w3]
# ------------------------------------------------------------------------------
static func _bw(b0: int, w0: float = 1.0, b1: int = 0, w1: float = 0.0, b2: int = 0, w2: float = 0.0, b3: int = 0, w3: float = 0.0) -> Array:
	return [b0, w0, b1, w1, b2, w2, b3, w3]


static func _g2(dx: float, dy: float, sx: float, sy: float) -> float:
	var a: float = dx / sx
	var b: float = dy / sy
	return exp(-0.5 * (a * a + b * b))


# ------------------------------------------------------------------------------
# Main Public Builder Entry Point
# ------------------------------------------------------------------------------
# spec Dictionary keys:
#   "body_build": "child" | "teen_male" | "teen_female" | "adult_male" | "adult_female"
#   "outfit": "tshirt_jeans" | "tshirt_shorts" | "sma_uniform" | "hoodie_jeans" | "polo_jeans"
#   "hair_style": "messy_crop" | "side_part" | "comma_curtain" | "bob_female" | "ponytail_female" | "hijab"
#   "skin_id": "kuning_langsat" | "sawo_matang" | "warm_tan" | "cerah_hangat" | "coklat_manis"
#   "has_stubble": bool
#   "shirt_color": Color
#   "pants_color": Color
#   "hair_color": Color
#   "hijab_color": Color
#   "shoe_color": Color
#   "iris_color": Color
#   "has_backpack": bool
#   "backpack_color": Color
#   "has_glasses": bool
#   "has_headset": bool
static func build_character(parent: Node3D, spec: Dictionary) -> Dictionary:
	var body_build: String = spec.get("body_build", "adult_male")
	var outfit: String = spec.get("outfit", "tshirt_jeans")
	var hair_style: String = spec.get("hair_style", "messy_crop")
	var is_female: bool = (body_build == "teen_female" or body_build == "adult_female")
	var is_child: bool = (body_build == "child")

	var dims: Dictionary = _get_body_dims(body_build)
	var rest_pos: Array[Vector3] = _compute_bone_rest_positions(dims)

	var cache_key: String = "%s|%s|%s" % [body_build, outfit, hair_style]
	var mesh: ArrayMesh
	if _mesh_cache.has(cache_key):
		mesh = _mesh_cache[cache_key]
	else:
		mesh = _build_character_mesh(dims, rest_pos, outfit, hair_style, is_female, is_child)
		_mesh_cache[cache_key] = mesh

	# Construct Skeleton3D + Skin
	var skel := Skeleton3D.new()
	skel.name = "HumanSkeleton"
	parent.add_child(skel)

	for i in range(BONE_NAMES.size()):
		skel.add_bone(BONE_NAMES[i])
	for i in range(BONE_NAMES.size()):
		if BONE_PARENTS[i] >= 0:
			skel.set_bone_parent(i, BONE_PARENTS[i])
	for i in range(BONE_NAMES.size()):
		var p_idx: int = BONE_PARENTS[i]
		var local_p: Vector3 = rest_pos[i] if p_idx < 0 else (rest_pos[i] - rest_pos[p_idx])
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, local_p))
	skel.reset_bone_poses()

	var skin := Skin.new()
	for i in range(BONE_NAMES.size()):
		skin.add_bind(i, Transform3D(Basis.IDENTITY, -rest_pos[i]))

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "HumanMesh"
	mesh_inst.mesh = mesh
	mesh_inst.skin = skin
	mesh_inst.skeleton = NodePath("..")
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	skel.add_child(mesh_inst)

	# Assign Realistic Procedural PBR Materials per surface
	var skin_id: String = spec.get("skin_id", "warm_tan")
	var has_stubble: bool = spec.get("has_stubble", false)
	var shirt_col: Color = spec.get("shirt_color", Color(0.22, 0.45, 0.78))
	var pants_col: Color = spec.get("pants_color", Color(0.15, 0.21, 0.32))
	var hair_col: Color = spec.get("hair_color", Color(0.08, 0.065, 0.055))
	var hijab_col: Color = spec.get("hijab_color", Color(0.26, 0.22, 0.28))
	var shoe_col: Color = spec.get("shoe_color", Color(0.14, 0.14, 0.16))
	var iris_col: Color = spec.get("iris_color", Color(0.20, 0.12, 0.07))

	var face_mat := NPCMat.get_face_material(skin_id, is_female, has_stubble)
	var skin_mat := NPCMat.get_body_skin_material(skin_id)
	var eye_mat := NPCMat.get_eye_material(iris_col)
	var brows_mat := NPCMat.get_hair_material(hair_col)
	var hair_mat := NPCMat.get_cotton_cloth("hijab", hijab_col, 0.88) if hair_style == "hijab" else brows_mat
	var shirt_mat := NPCMat.get_cotton_cloth(outfit, shirt_col, 0.90 if outfit == "hoodie_jeans" else 0.82)
	var pants_mat := NPCMat.get_denim("pants", pants_col) if outfit != "sma_uniform" else NPCMat.get_cotton_cloth("sma_pants", pants_col, 0.86)
	var shoe_mat := NPCMat.get_sneaker_material(shoe_col)
	var sole_mat := NPCMat.get_rubber_sole(Color(0.93, 0.92, 0.89))
	var accent_mat := NPCMat.get_accessory_solid("belt_trim", Color(0.14, 0.11, 0.09), 0.45, 0.18)

	mesh_inst.set_surface_override_material(SURF_FACE, face_mat)
	mesh_inst.set_surface_override_material(SURF_SKIN, skin_mat)
	mesh_inst.set_surface_override_material(SURF_EYES, eye_mat)
	mesh_inst.set_surface_override_material(SURF_HAIR, hair_mat)
	mesh_inst.set_surface_override_material(SURF_SHIRT, shirt_mat)
	mesh_inst.set_surface_override_material(SURF_PANTS, pants_mat)
	mesh_inst.set_surface_override_material(SURF_SHOE_UPPER, shoe_mat)
	mesh_inst.set_surface_override_material(SURF_SHOE_SOLE, sole_mat)
	mesh_inst.set_surface_override_material(SURF_ACCENT, accent_mat)
	mesh_inst.set_surface_override_material(SURF_BROWS, brows_mat)

	# Optional Bone-Attached Accessories (Backpack on Chest, Glasses on Head, Gaming Headset around Neck)
	var backpack_node: Node3D = null
	if spec.get("has_backpack", false):
		backpack_node = _attach_backpack(skel, dims, rest_pos, spec.get("backpack_color", Color(0.17, 0.19, 0.24)))

	if spec.get("has_glasses", false):
		_attach_glasses(skel, dims, rest_pos)

	if spec.get("has_headset", false):
		_attach_neck_headset(skel, dims, rest_pos)

	return {
		"skeleton": skel,
		"mesh_instance": mesh_inst,
		"rest_positions": rest_pos,
		"dims": dims,
		"backpack_node": backpack_node,
	}


# ------------------------------------------------------------------------------
# Anatomical Body Dimension Presets (Canonical ~1.72m Adult Scale)
# ------------------------------------------------------------------------------
static func _get_body_dims(body_build: String) -> Dictionary:
	var d: Dictionary = {
		"shoulder_half_w": 0.186,
		"chest_w": 0.164,
		"chest_d": 0.112,
		"waist_w": 0.140,
		"waist_d": 0.100,
		"hip_w": 0.156,
		"hip_d": 0.112,
		"thigh_r": 0.077,
		"calf_r": 0.055,
		"arm_r": 0.047,
		"forearm_r": 0.038,
		"neck_r": 0.052,
		"head_scale": 1.03,
		"jaw_taper": 0.96,
		"brow_strength": 0.92,
		"bust_amount": 0.0,
		"hip_x": 0.092,
		"eye_y": 1.602,
		"head_z0": 0.012,
	}
	match body_build:
		"child":
			d["shoulder_half_w"] = 0.160
			d["chest_w"] = 0.138
			d["chest_d"] = 0.096
			d["waist_w"] = 0.128
			d["waist_d"] = 0.092
			d["hip_w"] = 0.138
			d["hip_d"] = 0.098
			d["thigh_r"] = 0.066
			d["calf_r"] = 0.048
			d["arm_r"] = 0.040
			d["forearm_r"] = 0.032
			d["neck_r"] = 0.046
			d["head_scale"] = 1.10
			d["jaw_taper"] = 0.90
			d["brow_strength"] = 0.42
			d["hip_x"] = 0.082
		"teen_male":
			d["shoulder_half_w"] = 0.178
			d["chest_w"] = 0.152
			d["chest_d"] = 0.104
			d["waist_w"] = 0.132
			d["waist_d"] = 0.094
			d["hip_w"] = 0.146
			d["hip_d"] = 0.104
			d["thigh_r"] = 0.071
			d["calf_r"] = 0.051
			d["arm_r"] = 0.043
			d["forearm_r"] = 0.035
			d["neck_r"] = 0.049
			d["head_scale"] = 1.03
			d["jaw_taper"] = 0.93
			d["brow_strength"] = 0.72
			d["hip_x"] = 0.087
		"teen_female":
			d["shoulder_half_w"] = 0.160
			d["chest_w"] = 0.138
			d["chest_d"] = 0.100
			d["waist_w"] = 0.118
			d["waist_d"] = 0.088
			d["hip_w"] = 0.154
			d["hip_d"] = 0.112
			d["thigh_r"] = 0.073
			d["calf_r"] = 0.049
			d["arm_r"] = 0.039
			d["forearm_r"] = 0.031
			d["neck_r"] = 0.044
			d["head_scale"] = 1.00
			d["jaw_taper"] = 0.86
			d["brow_strength"] = 0.35
			d["bust_amount"] = 0.017
			d["hip_x"] = 0.090
		"adult_female":
			d["shoulder_half_w"] = 0.166
			d["chest_w"] = 0.144
			d["chest_d"] = 0.104
			d["waist_w"] = 0.122
			d["waist_d"] = 0.090
			d["hip_w"] = 0.162
			d["hip_d"] = 0.116
			d["thigh_r"] = 0.076
			d["calf_r"] = 0.051
			d["arm_r"] = 0.041
			d["forearm_r"] = 0.032
			d["neck_r"] = 0.045
			d["head_scale"] = 1.00
			d["jaw_taper"] = 0.87
			d["brow_strength"] = 0.38
			d["bust_amount"] = 0.022
			d["hip_x"] = 0.092
	return d


static func _compute_bone_rest_positions(d: Dictionary) -> Array[Vector3]:
	var sh_x: float = d["shoulder_half_w"]
	var hx: float = d["hip_x"]
	var eye_y: float = d["eye_y"]
	var hz: float = d["head_z0"]
	var pos: Array[Vector3] = []
	pos.resize(BONE_NAMES.size())
	pos[BoneIdx.HIPS] = Vector3(0.0, 0.905, 0.0)
	pos[BoneIdx.SPINE] = Vector3(0.0, 1.045, -0.008)
	pos[BoneIdx.CHEST] = Vector3(0.0, 1.245, -0.004)
	pos[BoneIdx.NECK] = Vector3(0.0, 1.432, -0.006)
	pos[BoneIdx.HEAD] = Vector3(0.0, 1.508, 0.002)

	# Left arm (+X in NPC local space facing +Z)
	pos[BoneIdx.SHOULDER_L] = Vector3(sh_x * 0.38, 1.385, -0.008)
	pos[BoneIdx.UPPER_ARM_L] = Vector3(sh_x, 1.352, -0.010)
	pos[BoneIdx.FOREARM_L] = Vector3(sh_x + 0.012, 1.095, -0.016)
	pos[BoneIdx.HAND_L] = Vector3(sh_x + 0.008, 0.855, 0.010)

	# Right arm (-X in NPC local space facing +Z)
	pos[BoneIdx.SHOULDER_R] = Vector3(-sh_x * 0.38, 1.385, -0.008)
	pos[BoneIdx.UPPER_ARM_R] = Vector3(-sh_x, 1.352, -0.010)
	pos[BoneIdx.FOREARM_R] = Vector3(-(sh_x + 0.012), 1.095, -0.016)
	pos[BoneIdx.HAND_R] = Vector3(-(sh_x + 0.008), 0.855, 0.010)

	# Left & Right Legs
	pos[BoneIdx.THIGH_L] = Vector3(hx, 0.885, 0.002)
	pos[BoneIdx.SHIN_L] = Vector3(hx, 0.465, 0.008)
	pos[BoneIdx.FOOT_L] = Vector3(hx, 0.088, -0.010)

	pos[BoneIdx.THIGH_R] = Vector3(-hx, 0.885, 0.002)
	pos[BoneIdx.SHIN_R] = Vector3(-hx, 0.465, 0.008)
	pos[BoneIdx.FOOT_R] = Vector3(-hx, 0.088, -0.010)

	# Eyelid blink pivot aligned directly to eyeball center!
	pos[BoneIdx.EYELIDS] = Vector3(0.0, eye_y, hz + 0.068 * d["head_scale"])
	return pos


# ------------------------------------------------------------------------------
# Master Multi-Surface Skinned Mesh Construction
# ------------------------------------------------------------------------------
static func _build_character_mesh(
	d: Dictionary,
	rp: Array[Vector3],
	outfit: String,
	hair_style: String,
	is_female: bool,
	is_child: bool
) -> ArrayMesh:
	var s_face := SurfaceData.new()
	var s_skin := SurfaceData.new()
	var s_eyes := SurfaceData.new()
	var s_hair := SurfaceData.new()
	var s_shirt := SurfaceData.new()
	var s_pants := SurfaceData.new()
	var s_shoe_up := SurfaceData.new()
	var s_shoe_sole := SurfaceData.new()
	var s_accent := SurfaceData.new()
	var s_brows := SurfaceData.new()

	# 1. High-resolution sculpted Head, Face, Neck, Eyelids, Eyeballs, Brows, Lashes & Ears
	var head_info: Dictionary = _build_head_and_face(s_face, s_skin, s_eyes, s_brows, d, is_female, is_child)

	# 2. Multi-layered sculpted Hair (or authentic Indonesian Hijab)
	_build_hair_or_hijab(s_hair, d, head_info, hair_style)

	# 3. Sculpted Clothed Torso + Collar + Sleeves + Outfit details (SMA pocket/collar, Hoodie hood/pocket/strings)
	var is_long_sleeve: bool = (outfit == "hoodie_jeans" or (hair_style == "hijab"))
	_build_torso_and_sleeves(s_shirt, s_accent, d, rp, outfit, is_long_sleeve, is_female)

	# 4. Continuous Sculpted Bare Arms & Articulated 5-Finger Hands
	_build_arms_and_hands(s_skin, d, rp, is_long_sleeve)

	# 5. Continuous Sculpted Pelvis, Belt & Legs (Long Pants / Jeans or Shorts + Bare Calves)
	var is_shorts: bool = (outfit == "tshirt_shorts")
	var is_tucked: bool = (outfit == "sma_uniform")
	_build_pelvis_and_legs(s_pants, s_skin, s_accent, d, rp, is_shorts, is_tucked)

	# 6. Anatomical Sculpted Sneakers + Midsole/Outsole + Laces + Socks
	_build_sneakers_and_socks(s_shoe_up, s_shoe_sole, s_accent, d, rp)

	var mesh := ArrayMesh.new()
	s_face.commit(mesh, "Face")
	s_skin.commit(mesh, "Skin")
	s_eyes.commit(mesh, "Eyes")
	s_hair.commit(mesh, "Hair")
	s_shirt.commit(mesh, "Shirt")
	s_pants.commit(mesh, "Pants")
	s_shoe_up.commit(mesh, "ShoeUpper")
	s_shoe_sole.commit(mesh, "ShoeSole")
	s_accent.commit(mesh, "Accent")
	s_brows.commit(mesh, "Brows")
	return mesh


# ------------------------------------------------------------------------------
# 1. SCULPTED HIGH-POLY HEAD, NECK, FACE, EYEBALLS, EYELIDS, BROWS & EARS
# ------------------------------------------------------------------------------
static func _eval_head_surface_point(theta: float, fy_norm: float, d: Dictionary, is_female: bool) -> Vector3:
	# theta in [-PI, PI], theta=0 is front (+Z), +PI/2 is left (+X), -PI/2 is right (-X)
	# fy_norm in [-0.112, +0.116] is vertical offset from eye_y (unscaled canonical meters)
	var hs: float = d["head_scale"]
	var jaw_t: float = d["jaw_taper"]
	var brow_s: float = d["brow_strength"]
	var cth: float = cos(theta)
	var sth: float = sin(theta)
	var ath: float = absf(theta)

	# Smoothly map fy_norm to polar elevation angle phi in [-PI/2, +PI/2]
	var phi: float = clampf((fy_norm - 0.002) / 0.114, -1.0, 1.0) * (PI * 0.5)
	var cphi: float = cos(phi)

	# Full anatomical skull & face envelope (true vertical facial plane from forehead -> lips -> chin!)
	var rx: float = 0.080 * cphi
	var rz_front: float = 0.095 * cphi
	var rz_back: float = 0.106 * cphi

	if fy_norm > 0.002:
		var u_t: float = clampf((fy_norm - 0.002) / 0.114, 0.0, 1.0)
		var dome: float = sqrt(maxf(0.0, 1.0 - u_t * u_t))
		rx = 0.080 * dome + sin(u_t * PI) * 0.008
		rz_front = 0.094 * dome
		rz_back = 0.106 * dome + sin(u_t * PI * 0.85) * 0.010
		# Subtle anatomical temple plane
		var temple_mask: float = _g2(ath - 0.96, fy_norm - 0.032, 0.34, 0.025)
		rx -= temple_mask * 0.0055
		# Natural gentle forehead fullness
		if cth > 0.0:
			rz_front += pow(cth, 1.4) * (0.004 * sin(u_t * PI) - 0.004 * pow(u_t, 1.8))
	else:
		# Lower face & mandible: maintains FULL vertical front plane down to chin, graceful oval/V taper in width!
		var lo_t: float = clampf((0.002 - fy_norm) / 0.114, 0.0, 1.0) # 0 at eye level, 1 at chin bottom
		# Smooth human cheek & mandible curve (full mid-face, natural jaw angle, softly rounded chin!)
		var jaw_w_curve: float = pow(maxf(0.0, 1.0 - pow(lo_t, 1.85)), 0.48)
		rx = 0.079 * jaw_w_curve * lerpf(1.0, jaw_t, smoothstep(0.28, 0.88, lo_t))
		# Mandibular angle (gonion) subtle fullness under ears around fy=-0.062
		var gonion: float = _g2(ath - 1.12, fy_norm + 0.060, 0.40, 0.022) * (0.0085 if not is_female else 0.0045)
		rx += gonion
		# Front face stays upright and FULL all the way down to mouth & chin, rounding under only below fy=-0.098!
		var front_plane: float = pow(maxf(0.0, 1.0 - pow(lo_t, 3.6)), 0.36)
		rz_front = 0.094 * front_plane
		# Back of skull curves smoothly inward to nape below occiput
		var back_tuck: float = pow(maxf(0.0, 1.0 - pow(lo_t, 1.45)), 0.62)
		rz_back = 0.105 * back_tuck

	var rz: float = rz_front if cth >= 0.0 else rz_back

	var x: float = rx * sth
	var z: float = rz * cth
	# Gentle front facial plane flattening so cheeks & brow look sculpted instead of conical
	if cth > 0.0:
		var flat_zone: float = smoothstep(-0.088, -0.015, fy_norm) * smoothstep(0.082, 0.018, fy_norm)
		z *= lerpf(1.0, 0.96 + 0.04 * pow(cth, 2.0), flat_zone * 0.55)

	# --- ANATOMICAL FACIAL SCULPTING DISPLACEMENTS (front hemisphere) ---
	if ath < 1.45 and fy_norm > -0.108 and fy_norm < 0.095:
		var fx: float = x
		var afx: float = absf(fx)
		var fy: float = fy_norm
		var dz: float = 0.0
		var dx_out: float = 0.0
		var dy_shift: float = 0.0

		# 1. Subtle Supraorbital Brow Ridge & Glabella
		var brow_y: float = 0.022 + 0.003 * sin(clampf((afx - 0.008) / 0.040, 0.0, 1.0) * PI)
		dz += _g2(afx - 0.026, fy - brow_y, 0.023, 0.009) * 0.0045 * brow_s
		dz += _g2(fx, fy - 0.018, 0.014, 0.010) * 0.0028 * brow_s

		# 2. Recessed Orbital Eye Sockets (deep enough so eyeballs nestle naturally!)
		var sock: float = _g2(afx - 0.032, fy - 0.001, 0.0175, 0.0115)
		dz -= sock * 0.0125
		dz -= _g2(afx - 0.018, fy - 0.001, 0.0080, 0.0090) * 0.0045

		# 3. Zygomatic Cheekbones & Soft Fuller Cheeks (friendly healthy Indonesian face!)
		var malar: float = _g2(afx - 0.046, fy + 0.018, 0.021, 0.017)
		dz += malar * 0.0055
		dx_out += malar * 0.0040
		var cheek_pad: float = _g2(afx - 0.042, fy + 0.045, 0.020, 0.018)
		dz += cheek_pad * (0.0025 if is_female else 0.0015)

		# 4. Natural Southeast Asian / Indonesian Nose (soft rounded bridge, gentle tip, NO pointy beak!)
		dz -= _g2(fx, fy - 0.0055, 0.0090, 0.0060) * 0.0030
		if fy < 0.014 and fy > -0.046:
			var t_nose: float = clampf((0.004 - fy) / 0.034, 0.0, 1.0)
			var cut_under: float = smoothstep(-0.045, -0.028, fy)
			var cut_top: float = smoothstep(0.012, 0.001, fy)
			var bridge_w: float = lerpf(0.0076, 0.0114, t_nose)
			var ridge_prof: float = exp(-pow(fx / bridge_w, 2.0))
			var proj: float = lerpf(0.0026, 0.0128, pow(t_nose, 0.90)) * cut_under * cut_top
			dz += ridge_prof * proj

			# Soft rounded nasal tip lobule
			var tip_g: float = _g2(fx, fy + 0.0295, 0.0095, 0.0070)
			dz += tip_g * 0.0042
			dy_shift -= tip_g * 0.0014

			# Natural rounded Alar Wings (nostril sides)
			var ala_g: float = _g2(afx - 0.0135, fy + 0.033, 0.0065, 0.0060)
			dz += ala_g * 0.0075
			dx_out += ala_g * 0.0038

			# Subtle recessed nostril pockets underneath
			var nostr_g: float = _g2(afx - 0.0078, fy + 0.0375, 0.0038, 0.0026)
			dz -= nostr_g * 0.0038
			dy_shift += nostr_g * 0.0015

		# 5. Full Rounded Dental Arch (Muzzle) + Philtrum + Natural Soft Lips!
		var muzzle: float = _g2(fx, fy + 0.059, 0.036, 0.024)
		dz += muzzle * 0.0055

		dz -= _g2(fx, fy + 0.047, 0.0040, 0.0055) * 0.0018
		dz += _g2(afx - 0.0060, fy + 0.047, 0.0028, 0.0050) * 0.0010

		var lip_xn: float = afx / 0.0255
		if lip_xn < 1.35:
			var ltaper: float = clampf(1.0 - lip_xn * lip_xn, 0.0, 1.0)
			var m_y: float = -0.060 + 0.0018 * lip_xn * lip_xn
			var cupid_y: float = m_y + 0.0048 * ltaper + 0.0014 * exp(-pow((afx - 0.0060) / 0.0048, 2.0))
			var up_lip: float = exp(-pow((fy - cupid_y) / 0.0036, 2.0)) * ltaper
			dz += up_lip * 0.0048
			var lo_y: float = m_y - 0.0058 * ltaper
			var lo_lip: float = exp(-pow((fy - lo_y) / 0.0042, 2.0)) * clampf(1.0 - pow(afx / 0.023, 2.0), 0.0, 1.0)
			dz += lo_lip * 0.0054
			var slit: float = exp(-pow((fy - m_y) / 0.0016, 2.0)) * clampf(1.0 - lip_xn * 0.90, 0.0, 1.0)
			dz -= slit * 0.0034
			dz -= _g2(afx - 0.025, fy + 0.0585, 0.0044, 0.0038) * 0.0022

		# 6. Mentolabial Sulcus & Natural Balanced Chin (Mentum)
		dz -= _g2(fx, fy + 0.077, 0.018, 0.0058) * 0.0032
		var chin_w: float = 0.021 if not is_female else 0.017
		var chin_g: float = _g2(fx, fy + 0.094, chin_w, 0.012)
		dz += chin_g * (0.0065 if not is_female else 0.0048)
		dy_shift -= chin_g * 0.0016

		var front_atten: float = smoothstep(1.45, 0.85, ath)
		z += dz * front_atten
		x += signf(fx) * dx_out * front_atten
		fy_norm += dy_shift * front_atten

	return Vector3(
		x * hs,
		d["eye_y"] + fy_norm * hs,
		d["head_z0"] + z * hs
	)


static func _build_head_and_face(
	s_face: SurfaceData,
	s_skin: SurfaceData,
	s_eyes: SurfaceData,
	s_hair: SurfaceData,
	d: Dictionary,
	is_female: bool,
	is_child: bool
) -> Dictionary:
	var hs: float = d["head_scale"]
	var eye_y: float = d["eye_y"]
	var hz: float = d["head_z0"]
	var neck_r: float = d["neck_r"]

	var cols: int = 64
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []

	# Part A: Natural Short Human Neck (~7cm visible!) tucked cleanly behind the jawline & inside collar!
	var neck_ys: Array[float] = [1.382, 1.404, 1.425, 1.444, 1.460, 1.472]
	for ri in range(neck_ys.size()):
		var ny: float = neck_ys[ri]
		var nt: float = float(ri) / float(neck_ys.size() - 1)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)

		var bw_row: Array
		if nt < 0.35:
			var k: float = nt / 0.35
			bw_row = _bw(BoneIdx.CHEST, 1.0 - k, BoneIdx.NECK, k)
		elif nt < 0.80:
			var k: float = (nt - 0.35) / 0.45
			bw_row = _bw(BoneIdx.NECK, 1.0 - k * 0.45, BoneIdx.HEAD, k * 0.45)
		else:
			var k: float = (nt - 0.80) / 0.20
			bw_row = _bw(BoneIdx.NECK, lerpf(0.55, 0.25, k), BoneIdx.HEAD, lerpf(0.45, 0.75, k))

		var trap_flare: float = pow(1.0 - nt, 2.0)
		# Neck enters behind jaw center so the chin naturally overhangs the throat!
		var z_off: float = lerpf(-0.014, -0.008, nt)
		for c in range(cols + 1):
			var theta: float = (float(c) / float(cols) - 0.5) * TAU
			var sth: float = sin(theta)
			var cth: float = cos(theta)
			var rx: float = neck_r * (1.0 + trap_flare * 0.65)
			var rz: float = neck_r * (1.02 + trap_flare * 0.30)
			var scm_ang: float = lerpf(0.32, 0.85, nt)
			var scm: float = exp(-pow((absf(theta) - scm_ang) / 0.26, 2.0)) * 0.0026 * sin(nt * PI)
			var throat: float = (0.0018 if (not is_female and not is_child) else 0.0) * exp(-pow(theta / 0.30, 2.0)) * exp(-pow((nt - 0.62) / 0.22, 2.0))
			var nape_groove: float = -0.0020 * exp(-pow((PI - absf(theta)) / 0.28, 2.0)) * sin(nt * PI)
			var r_mod: float = scm + throat + nape_groove

			var p := Vector3(
				(rx + r_mod) * sth,
				ny - trap_flare * 0.012 * absf(sth),
				z_off + (rz + r_mod) * cth
			)
			row_p[c] = p
			row_u[c] = NPCMat.face_uv_from_theta_fy(theta, (ny - eye_y) / hs)
			row_bw.append(bw_row)

		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	# Part B: Ultra-Smooth Submental Under-Chin & Mandible Shelf Transition (5 monotonic rings, zero crease ridge!)
	var top_neck: PackedVector3Array = rings[rings.size() - 1]
	for ti in range(1, 6):
		var kt: float = float(ti) / 6.0
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)
		var w_head: float = lerpf(0.74, 0.98, kt)
		var bw_row: Array = _bw(BoneIdx.HEAD, w_head, BoneIdx.NECK, 1.0 - w_head)

		for c in range(cols + 1):
			var theta: float = (float(c) / float(cols) - 0.5) * TAU
			var cth: float = cos(theta)
			var target_fy: float = lerpf(-0.082, -0.106, smoothstep(-0.35, 0.65, cth))
			var p_jaw: Vector3 = _eval_head_surface_point(theta, target_fy, d, is_female)
			var p_nk: Vector3 = top_neck[c]
			# Cosine-eased XZ sweep + smooth monotonic Y rise eliminates throat-to-chin pinch line!
			var k_xz: float = pow(kt, 0.85)
			var k_y: float = smoothstep(0.0, 1.0, kt)
			var p := Vector3(
				lerpf(p_nk.x, p_jaw.x, k_xz),
				lerpf(p_nk.y, p_jaw.y, k_y),
				lerpf(p_nk.z, p_jaw.z, k_xz)
			)
			row_p[c] = p
			row_u[c] = NPCMat.face_uv_from_theta_fy(theta, (p.y - eye_y) / hs)
			row_bw.append(bw_row)

		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	# Part C: Full Sculpted Face & Skull Rings (dense across chin, lips, nose, eyes, brow & rounded cranium!)
	var fy_samples: Array[float] = [
		-0.106, -0.101, -0.095, -0.089, -0.082, -0.075,
		-0.068, -0.064, -0.060, -0.056, -0.052, -0.047,
		-0.042, -0.038, -0.035, -0.032, -0.029, -0.025,
		-0.020, -0.015, -0.010, -0.005, 0.000, 0.005,
		0.010, 0.015, 0.020, 0.025, 0.031, 0.038,
		0.046, 0.055, 0.064, 0.074, 0.084, 0.093,
		0.101, 0.107, 0.112, 0.115
	]
	var bw_head: Array = _bw(BoneIdx.HEAD, 1.0)
	for fyi in range(fy_samples.size()):
		var base_fy: float = fy_samples[fyi]
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)
		for c in range(cols + 1):
			var theta: float = (float(c) / float(cols) - 0.5) * TAU
			var cth: float = cos(theta)
			var adj_fy: float = base_fy
			if base_fy < -0.078:
				var k_lo: float = clampf((-0.078 - base_fy) / 0.028, 0.0, 1.0)
				adj_fy = lerpf(base_fy, -0.078 + 0.014 * (1.0 - k_lo), smoothstep(0.35, -0.45, cth) * k_lo * 0.72)
			var p: Vector3 = _eval_head_surface_point(theta, adj_fy, d, is_female)
			row_p[c] = p
			row_u[c] = NPCMat.face_uv_from_theta_fy(theta, (p.y - eye_y) / hs)
			row_bw.append(bw_head)
		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	s_face.add_loft_rings(rings, uv_rings, bw_rings, true, false, false, true)

	# --- DEEP-SET NATURAL EYEBALLS, FACE-MATCHED ALMOND EYELIDS, LASHES & 3D EYEBROWS ---
	var eye_x: float = 0.032 * hs
	var sock_pt: Vector3 = _eval_head_surface_point(asin(0.032 / 0.092), 0.0, d, is_female)
	var eye_r: float = 0.0116 * hs
	# Sweet-spot orbital depth: recessed naturally behind brow, showing rich iris clearly!
	var eye_z: float = sock_pt.z - eye_r * 0.36
	var eye_center_y: float = eye_y + 0.0005 * hs

	for side_sign in [-1.0, 1.0]:
		var ec := Vector3(side_sign * eye_x, eye_center_y, eye_z)
		_add_eyeball(s_eyes, ec, eye_r, side_sign)
		# Eyelids placed on s_face with neutral cheek/lid skin UV -> 100% seamless skin color match!
		_add_eyelids_and_lashes(s_face, s_hair, ec, eye_r, side_sign, is_female)
		_add_eyebrow_3d(s_hair, d, side_sign, is_female)
		_add_sculpted_ear(s_skin, d, side_sign)

	return {
		"eye_center_y": eye_center_y,
		"eye_z": eye_z,
		"head_scale": hs,
	}


static func _add_eyeball(s_eyes: SurfaceData, center: Vector3, r: float, _side_sign: float) -> void:
	var segs_u: int = 20
	var segs_v: int = 14
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []
	var bw_h: Array = _bw(BoneIdx.HEAD, 1.0)

	for iv in range(segs_v + 1):
		var phi: float = lerpf(-PI * 0.48, PI * 0.48, float(iv) / float(segs_v))
		var cp: float = cos(phi)
		var sp: float = sin(phi)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(segs_u + 1)
		row_u.resize(segs_u + 1)
		for iu in range(segs_u + 1):
			var th: float = (float(iu) / float(segs_u) - 0.5) * TAU
			var lx: float = cp * sin(th)
			var ly: float = sp
			var lz: float = cp * cos(th)
			row_p[iu] = center + Vector3(lx, ly, lz) * r
			# Front orthographic iris UV scaled so realistic dark iris fills ~52% of almond eye width!
			var u: float = clampf(0.5 + lx * 0.58, 0.02, 0.98)
			var v: float = clampf(0.5 - ly * 0.58, 0.02, 0.98)
			if lz < 0.0:
				u = 0.04
				v = 0.04
			row_u[iu] = Vector2(u, v)
			row_bw.append(bw_h)
		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	s_eyes.add_loft_rings(rings, uv_rings, bw_rings, true, false, true, true)


static func _add_eyelids_and_lashes(
	s_face_lid: SurfaceData,
	s_hair: SurfaceData,
	ec: Vector3,
	r: float,
	side_sign: float,
	is_female: bool
) -> void:
	# Calm, natural almond eyelids resting softly over top ~18% of iris, using exact face-skin UV!
	var cols: int = 16
	var lid_r: float = r * 1.12
	var bw_head: Array = _bw(BoneIdx.HEAD, 1.0)
	var lid_uv := Vector2(0.56 if side_sign > 0.0 else 0.44, 0.40) # Matches orbital socket soft skin tone!

	# Upper lid: relaxed natural almond opening gently overlapping top ~15% of dark iris!
	var up_rings: Array = []
	var up_uvs: Array = []
	var up_bws: Array = []
	var up_lat_offsets: Array[float] = [0.21, 0.40, 0.62, 0.85, 1.08]
	var up_rad_mults: Array[float] = [1.05, 1.12, 1.13, 1.05, 0.92]

	for ri in range(up_lat_offsets.size()):
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)
		var blink_w: float = clampf(1.0 - float(ri) / 3.2, 0.0, 1.0)
		var bw_r: Array = _bw(BoneIdx.EYELIDS, blink_w, BoneIdx.HEAD, 1.0 - blink_w)
		for c in range(cols + 1):
			var t: float = float(c) / float(cols)
			var t_s: float = t if side_sign > 0.0 else (1.0 - t)
			var yaw: float = lerpf(-1.05, 1.05, t)
			var arch: float = sin(t_s * PI)
			var arch_peak: float = pow(arch, 0.72) * (1.0 + 0.14 * sin((t_s - 0.2) * PI))
			var lat: float = lerpf(-0.08, up_lat_offsets[ri], lerpf(0.14, 1.0, arch_peak))
			if ri >= 3:
				lat = maxf(lat, up_lat_offsets[ri] * 0.78)
			var rr: float = lid_r * up_rad_mults[ri]
			var p := ec + Vector3(cos(lat) * sin(yaw) * rr * 1.14, sin(lat) * rr, cos(lat) * cos(yaw) * rr * 0.98)
			row_p[c] = p
			row_u[c] = lid_uv
			row_bw.append(bw_r)
		up_rings.append(row_p)
		up_uvs.append(row_u)
		up_bws.append(row_bw)

	s_face_lid.add_loft_rings(up_rings, up_uvs, up_bws, false, false, false, false)

	# Upper Eyelash Line (subtle crisp lash rim hugging upper eyelid edge)
	var lash_pts: Array[Vector3] = []
	var lash_rx: Array[float] = []
	var lash_rz: Array[float] = []
	var lash_bw: Array = []
	var lash_t: float = 0.0014 if is_female else 0.00105
	for c in range(cols + 1):
		var t: float = float(c) / float(cols)
		var arch: float = sin(t * PI)
		var base_p: Vector3 = up_rings[0][c]
		lash_pts.append(base_p + Vector3(0.0, -0.0002, 0.0009 * arch))
		var thick: float = lash_t * lerpf(0.45, 1.0, arch)
		lash_rx.append(thick)
		lash_rz.append(thick * 1.1)
		lash_bw.append(_bw(BoneIdx.EYELIDS, 1.0))
	s_hair.add_curved_tube(lash_pts, lash_rx, lash_rz, 6, lash_bw, Vector3.UP, true, true)

	# Lower Eyelid Rim (cups snugly right under lower iris rim!)
	var lo_rings: Array = []
	var lo_uvs: Array = []
	var lo_bws: Array = []
	var lo_lats: Array[float] = [-1.02, -0.76, -0.48, -0.24]
	var lo_mults: Array[float] = [0.92, 1.06, 1.11, 1.04]
	for ri in range(lo_lats.size()):
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)
		for c in range(cols + 1):
			var t: float = float(c) / float(cols)
			var yaw: float = lerpf(-1.02, 1.02, t)
			var arch: float = sin(t * PI)
			var lat: float = lerpf(-0.08, lo_lats[ri], lerpf(0.22, 1.0, arch))
			var rr: float = lid_r * lo_mults[ri]
			row_p[c] = ec + Vector3(cos(lat) * sin(yaw) * rr * 1.14, sin(lat) * rr, cos(lat) * cos(yaw) * rr * 0.98)
			row_u[c] = lid_uv
			row_bw.append(bw_head)
		lo_rings.append(row_p)
		lo_uvs.append(row_u)
		lo_bws.append(row_bw)

	s_face_lid.add_loft_rings(lo_rings, lo_uvs, lo_bws, false, false, false, false)


static func _add_eyebrow_3d(s_hair: SurfaceData, d: Dictionary, side_sign: float, is_female: bool) -> void:
	var hs: float = d["head_scale"]
	var pts: Array[Vector3] = []
	var rxs: Array[float] = []
	var rzs: Array[float] = []
	var bws: Array = []
	var bw_h: Array = _bw(BoneIdx.HEAD, 1.0)
	var segs: int = 10
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var fx_u: float = lerpf(0.011, 0.050, t) * side_sign
		var arch: float = sin(pow(t, 0.78) * PI) * (0.0046 if is_female else 0.0028)
		var fy_u: float = (0.0175 if not is_female else 0.0190) + arch - t * 0.0018
		var theta: float = asin(clampf(fx_u / 0.090, -0.95, 0.95))
		var surf_p: Vector3 = _eval_head_surface_point(theta, fy_u, d, is_female)
		var out_dir := Vector3(sin(theta), 0.04, cos(theta)).normalized()
		pts.append(surf_p + out_dir * (0.0012 * hs))
		var base_thick: float = (0.0026 if is_female else 0.0042) * hs
		var taper: float = sin(clampf(t * 0.90 + 0.10, 0.0, 1.0) * PI) * lerpf(1.05, 0.32, t)
		rxs.append(maxf(base_thick * taper, 0.0006))
		rzs.append(maxf(base_thick * 0.48 * taper, 0.0005))
		bws.append(bw_h)
	s_hair.add_curved_tube(pts, rxs, rzs, 6, bws, Vector3.UP, true, true)


static func _add_sculpted_ear(s_skin: SurfaceData, d: Dictionary, side_sign: float) -> void:
	# Anatomical sculpted pinna with outer helix, recessed concha, antihelix & earlobe!
	var hs: float = d["head_scale"]
	var eye_y: float = d["eye_y"]
	var hz: float = d["head_z0"]
	var ear_base := Vector3(side_sign * 0.074 * hs, eye_y - 0.010 * hs, hz - 0.010 * hs)
	var ear_h: float = 0.056 * hs
	var ear_w: float = 0.030 * hs
	var bw_h: Array = _bw(BoneIdx.HEAD, 1.0)

	# Build contoured oval pinna shell + thick rolled helix rim
	var u_segs: int = 16
	var v_segs: int = 8
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []

	for iv in range(v_segs + 1):
		var rv: float = float(iv) / float(v_segs) # 0 = inner attachment to skull, 1 = outer rim wrapping back
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(u_segs + 1)
		row_u.resize(u_segs + 1)

		for iu in range(u_segs + 1):
			var u: float = float(iu) / float(u_segs)
			var ang: float = u * TAU
			# Ear silhouette is wider at top (helix) and narrower/rounded at bottom (earlobe)
			var y_unit: float = sin(ang)
			var z_unit: float = -cos(ang) # +z_unit toward back of ear
			var lobe_narrow: float = lerpf(0.68, 1.08, smoothstep(-1.0, 0.65, y_unit))

			# Cross-section radial profile: 0 -> concha cup -> raised antihelix -> rolled helix -> back of ear
			var rad_scale: float
			var lateral_out: float
			if rv < 0.35:
				var k: float = rv / 0.35
				rad_scale = lerpf(0.20, 0.65, k)
				lateral_out = lerpf(-0.004, 0.0045, k) # recessed concha bowl
			elif rv < 0.72:
				var k: float = (rv - 0.35) / 0.37
				rad_scale = lerpf(0.65, 1.0, k)
				lateral_out = lerpf(0.0045, 0.0115, sin(k * PI * 0.65)) # raised helix rim!
			else:
				var k: float = (rv - 0.72) / 0.28
				rad_scale = lerpf(1.0, 0.42, k)
				lateral_out = lerpf(0.010, -0.005, k) # wraps behind ear back into skull

			var ly: float = y_unit * (ear_h * 0.5) * rad_scale
			var lz: float = (z_unit * 0.65 - 0.25) * ear_w * lobe_narrow * rad_scale
			# Natural backward tilt (12 deg) & gentle outward flare toward back of ear
			var tilted_z: float = lz - ly * 0.18
			var flare_x: float = lateral_out * hs * lerpf(0.35, 1.15, clampf((-tilted_z / ear_w) + 0.5, 0.0, 1.0))

			var p := ear_base + Vector3(side_sign * flare_x, ly, tilted_z)
			row_p[iu] = p
			row_u[iu] = Vector2(u, rv)
			row_bw.append(bw_h)
		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	s_skin.add_loft_rings(rings, uv_rings, bw_rings, true, side_sign < 0.0, true, false)


# ------------------------------------------------------------------------------
# 2. SCULPTED MULTI-LAYERED HAIRSTYLES & INDONESIAN HIJAB
# ------------------------------------------------------------------------------
static func _build_hair_or_hijab(
	s_hair: SurfaceData,
	d: Dictionary,
	_head_info: Dictionary,
	hair_style: String
) -> void:
	if hair_style == "hijab":
		_build_hijab_drape(s_hair, d)
		return

	var hs: float = d["head_scale"]
	var eye_y: float = d["eye_y"]
	var hz: float = d["head_z0"]
	var bw_h: Array = _bw(BoneIdx.HEAD, 1.0)
	var is_female: bool = (hair_style == "bob_female" or hair_style == "ponytail_female")

	# Layer A: Smoothly Rounded Cranial Hair Dome (spherical polar cap -> ZERO pointy onion peak!)
	var cols: int = 44
	var rows: int = 22
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []
	var dome_center := Vector3(0.0, eye_y + 0.012 * hs, hz - 0.006 * hs)

	for ri in range(rows):
		var rt: float = float(ri) / float(rows - 1) # 0 = hairline perimeter, 1 = rounded crown center
		# Cosine-spaced elevation ensures dense smooth rings right over the rounded crown dome!
		var crown_blend: float = sin(rt * PI * 0.5)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)

		for c in range(cols + 1):
			var u: float = float(c) / float(cols)
			var theta: float = (u - 0.5) * TAU
			var ath: float = absf(theta)
			var sth: float = sin(theta)
			var cth: float = cos(theta)

			# Anatomical hairline height around forehead, temples, sideburns & nape
			var hairline_fy: float
			if ath < 0.85:
				hairline_fy = 0.056 + 0.009 * cos(ath * 2.1)
				if hair_style == "comma_curtain" or hair_style == "messy_crop":
					hairline_fy -= 0.008 * cos(ath * 1.8)
			elif ath < 1.55:
				var st: float = (ath - 0.85) / 0.70
				hairline_fy = lerpf(0.048, -0.002, sin(st * PI * 0.5))
				if is_female:
					hairline_fy -= 0.018 * st
			else:
				var bt: float = (ath - 1.55) / (PI - 1.55)
				hairline_fy = lerpf(-0.002, -0.068, smoothstep(0.0, 0.72, bt))
				if is_female:
					hairline_fy -= 0.016

			# Spherical elevation angle from hairline up to 89.2 deg (smooth flat crown dome!)
			var start_phi: float = asin(clampf((hairline_fy - 0.012) / 0.112, -0.82, 0.75))
			var phi: float = lerpf(start_phi, PI * 0.495, rt)
			var cphi: float = cos(phi)
			var sphi: float = sin(phi)

			var edge_taper: float = smoothstep(0.0, 0.24, rt)
			var vol_top: float = 0.014 if hair_style == "ponytail_female" else 0.019
			var vol_side: float = 0.009 if hair_style == "messy_crop" else 0.013
			var vol_back: float = 0.016
			if hair_style == "side_part":
				vol_top -= 0.004 * exp(-pow((theta - 0.42) / 0.18, 2.0)) * edge_taper
			elif hair_style == "comma_curtain":
				vol_top -= 0.003 * exp(-pow(theta / 0.16, 2.0)) * edge_taper

			var wave_ridge: float = (sin(theta * 14.0 + rt * 4.0) * 0.5 + sin(theta * 23.0 - rt * 3.0) * 0.5) * 0.0014 * edge_taper * cphi
			var rx: float = (0.082 + vol_side * edge_taper + wave_ridge) * hs
			var rz: float = ((0.095 if cth >= 0.0 else 0.108) + (vol_side if cth >= 0.0 else vol_back) * edge_taper + wave_ridge) * hs
			var ry: float = (0.108 + vol_top * edge_taper) * hs

			# Smoothly blend hairline rim snugly onto the exact skull surface so there's zero floating gap!
			var dome_p := dome_center + Vector3(cphi * sth * rx, sphi * ry, cphi * cth * rz)
			if rt < 0.25:
				var skull_p: Vector3 = _eval_head_surface_point(theta, hairline_fy + rt * 0.055, d, is_female)
				var out_s: Vector3 = (skull_p - dome_center).normalized()
				dome_p = (skull_p + out_s * (0.003 * hs)).lerp(dome_p, smoothstep(0.0, 0.25, rt))

			row_p[c] = dome_p
			row_u[c] = Vector2(u * 2.5, 1.0 - crown_blend)
			row_bw.append(bw_h)

		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	s_hair.add_loft_rings(rings, uv_rings, bw_rings, true, false, false, true)

	# Layer B: Soft Sculpted 3D Hair Locks hugging the rounded skull dome (zero spiky peaks!)
	match hair_style:
		"messy_crop":
			for i in range(14):
				var frac: float = float(i) / 13.0
				var ang: float = lerpf(-0.96, 0.96, frac)
				var drop_y: float = 0.036 + 0.011 * cos(float(i) * 1.9)
				var pts: Array[Vector3] = []
				var rxs: Array[float] = []
				var rzs: Array[float] = []
				var bws: Array = []
				for s in range(6):
					var st: float = float(s) / 5.0
					var fy_s: float = lerpf(0.088, drop_y, pow(st, 0.92))
					var th_s: float = ang + sin(st * PI * 0.85) * (0.13 if i % 2 == 0 else -0.09)
					var bp: Vector3 = _eval_head_surface_point(th_s, fy_s, d, false)
					var out_d: Vector3 = (bp - dome_center).normalized()
					var lift: float = (0.010 + 0.005 * sin(st * PI) - st * 0.004) * hs
					pts.append(bp + out_d * lift)
					var w: float = lerpf(0.014, 0.0035, pow(st, 1.15)) * hs
					rxs.append(w)
					rzs.append(w * 0.42)
					bws.append(bw_h)
				s_hair.add_curved_tube(pts, rxs, rzs, 7, bws, Vector3.UP, true, true, Vector2(0.5, 1.5))

		"side_part":
			for i in range(11):
				var frac: float = float(i) / 10.0
				var start_th: float = lerpf(0.36, 0.48, frac * 0.4)
				var end_th: float = lerpf(-0.96, 0.22, frac)
				var pts: Array[Vector3] = []
				var rxs: Array[float] = []
				var rzs: Array[float] = []
				var bws: Array = []
				for s in range(6):
					var st: float = float(s) / 5.0
					var th_s: float = lerpf(start_th, end_th, st)
					var fy_s: float = lerpf(0.086 - frac * 0.010, 0.044 + frac * 0.016, st)
					var bp: Vector3 = _eval_head_surface_point(th_s, fy_s, d, false)
					var out_d: Vector3 = (bp - dome_center).normalized()
					var lift: float = (0.010 + 0.006 * sin(st * PI)) * hs
					pts.append(bp + out_d * lift)
					var w: float = lerpf(0.015, 0.004, pow(st, 1.2)) * hs
					rxs.append(w)
					rzs.append(w * 0.42)
					bws.append(bw_h)
				s_hair.add_curved_tube(pts, rxs, rzs, 7, bws, Vector3.UP, true, true, Vector2(0.5, 1.5))

		"comma_curtain":
			for side in [-1.0, 1.0]:
				for i in range(6):
					var frac: float = float(i) / 5.0
					var pts: Array[Vector3] = []
					var rxs: Array[float] = []
					var rzs: Array[float] = []
					var bws: Array = []
					for s in range(7):
						var st: float = float(s) / 6.0
						var th_s: float = side * (lerpf(0.10, 0.56 + frac * 0.55, pow(st, 0.72)) - sin(st * PI) * 0.14 * (1.0 - frac))
						var fy_s: float = lerpf(0.088, 0.024 - frac * 0.014, pow(st, 0.95))
						var bp: Vector3 = _eval_head_surface_point(th_s, fy_s, d, false)
						var out_d: Vector3 = (bp - dome_center).normalized()
						var lift: float = (0.011 + 0.005 * sin(st * PI) - st * 0.003) * hs
						pts.append(bp + out_d * lift)
						var w: float = lerpf(0.015, 0.004, pow(st, 1.1)) * hs
						rxs.append(w)
						rzs.append(w * 0.42)
						bws.append(bw_h)
					s_hair.add_curved_tube(pts, rxs, rzs, 7, bws, Vector3.UP, true, true, Vector2(0.5, 1.6))

		"bob_female":
			# Continuous salon-smooth shoulder-length bob flowing tangentially out of the rounded crown dome!
			var b_cols: int = 36
			var b_rows: int = 18
			var b_rings: Array = []
			var b_uvs: Array = []
			var b_bws: Array = []
			for ri in range(b_rows):
				var bt: float = float(ri) / float(b_rows - 1)
				var row_p := PackedVector3Array()
				var row_u := PackedVector2Array()
				var row_bw: Array = []
				row_p.resize(b_cols + 1)
				row_u.resize(b_cols + 1)
				var y_base: float = lerpf(eye_y + 0.095 * hs, eye_y - 0.135 * hs, pow(bt, 1.05))
				# Matches exact spherical dome width at top (tucked flush inside!), gently swells past ears, curves softly inward at jaw!
				var rad_w: float = (0.062 + 0.036 * sin(pow(bt, 0.72) * PI * 0.86) - 0.008 * pow(bt, 2.2)) * hs
				var rad_z: float = (0.078 + 0.038 * sin(pow(bt, 0.74) * PI * 0.85) - 0.008 * pow(bt, 2.1)) * hs
				var w_ch: float = smoothstep(0.68, 1.0, bt) * 0.32
				var bw_b: Array = _bw(BoneIdx.HEAD, 1.0 - w_ch, BoneIdx.CHEST, w_ch)
				for c in range(b_cols + 1):
					var uf: float = float(c) / float(b_cols)
					var ang: float = lerpf(0.76, TAU - 0.76, uf)
					var sth: float = sin(ang)
					var cth: float = cos(ang)
					var edge_dist: float = minf(uf, 1.0 - uf)
					var front_sweep: float = smoothstep(0.0, 0.22, edge_dist)
					var wave_hem: float = sin(ang * 9.0) * 0.006 * hs * bt
					var strand_tex: float = sin(ang * 18.0 + bt * 3.0) * 0.0016 * hs * sin(bt * PI)
					var x_s: float = sth * (rad_w + strand_tex) * lerpf(0.92, 1.0, front_sweep)
					var z_s: float = (hz - 0.006 * hs) + cth * (rad_z + strand_tex) - (1.0 - front_sweep) * 0.015 * bt * hs
					var y_s: float = y_base + wave_hem + (1.0 - front_sweep) * 0.016 * bt * hs
					row_p[c] = Vector3(x_s, y_s, z_s)
					row_u[c] = Vector2(uf * 3.2, bt * 2.4)
					row_bw.append(bw_b)
				b_rings.append(row_p)
				b_uvs.append(row_u)
				b_bws.append(row_bw)
			s_hair.add_loft_rings(b_rings, b_uvs, b_bws, false, true, false, false)

			# Soft feathery side-swept bangs blended smoothly from the crown dome across forehead
			for i in range(9):
				var frac: float = float(i) / 8.0
				var ang: float = lerpf(-0.68, 0.68, frac)
				var pts: Array[Vector3] = []
				var rxs: Array[float] = []
				var rzs: Array[float] = []
				var bws: Array = []
				for s in range(6):
					var st: float = float(s) / 5.0
					var th_s: float = ang + 0.28 * st
					var fy_s: float = lerpf(0.088, 0.036 + absf(ang) * 0.012, st)
					var bp: Vector3 = _eval_head_surface_point(th_s, fy_s, d, true)
					var out_d: Vector3 = (bp - dome_center).normalized()
					pts.append(bp + out_d * ((0.010 + 0.004 * sin(st * PI)) * hs))
					var w: float = lerpf(0.014, 0.0038, pow(st, 1.15)) * hs
					rxs.append(w)
					rzs.append(w * 0.38)
					bws.append(bw_h)
				s_hair.add_curved_tube(pts, rxs, rzs, 6, bws, Vector3.UP, true, true, Vector2(0.5, 1.5))

		"ponytail_female":
			# Face-framing side wisps + sculpted hair tie + flowing layered ponytail down upper back!
			for side in [-1.0, 1.0]:
				var wpts: Array[Vector3] = []
				var wrx: Array[float] = []
				var wrz: Array[float] = []
				var wbw: Array = []
				for s in range(6):
					var st: float = float(s) / 5.0
					var th_s: float = side * lerpf(0.32, 0.92, st)
					var fy_s: float = lerpf(0.082, -0.055, st)
					var bp: Vector3 = _eval_head_surface_point(th_s, fy_s, d, true)
					wpts.append(bp + Vector3(sin(th_s) * 0.011, 0.0, cos(th_s) * 0.010) * hs)
					var w: float = lerpf(0.011, 0.003, st) * hs
					wrx.append(w)
					wrz.append(w * 0.45)
					wbw.append(bw_h)
				s_hair.add_curved_tube(wpts, wrx, wrz, 6, wbw, Vector3.UP, true, true)

			# Main lush ponytail + 5 layered outer strands curving gracefully behind head
			var tail_root := Vector3(0.0, eye_y + 0.015 * hs, hz - 0.112 * hs)
			for strand in range(6):
				var off_ang: float = float(strand) * TAU / 6.0
				var spread: float = 0.0 if strand == 0 else 0.014 * hs
				var tpts: Array[Vector3] = []
				var trx: Array[float] = []
				var trz: Array[float] = []
				var tbw: Array = []
				for s in range(9):
					var st: float = float(s) / 8.0
					var arch_z: float = -0.055 * sin(st * PI * 0.65) - st * 0.025
					var drop_y: float = -0.275 * pow(st, 1.25)
					var sx: float = cos(off_ang) * spread * sin(st * PI * 0.85)
					var sz: float = sin(off_ang) * spread * 0.6 * sin(st * PI * 0.85)
					tpts.append(tail_root + Vector3(sx, drop_y * hs, (arch_z + sz) * hs))
					var base_w: float = (0.026 if strand == 0 else 0.014) * hs
					var prof: float = lerpf(0.55, 1.15, sin(st * PI * 0.72)) * (1.0 - pow(st, 2.2) * 0.78)
					trx.append(maxf(base_w * prof, 0.003))
					trz.append(maxf(base_w * 0.85 * prof, 0.003))
					var ch_w: float = smoothstep(0.45, 1.0, st) * 0.65
					tbw.append(_bw(BoneIdx.HEAD, 1.0 - ch_w, BoneIdx.CHEST, ch_w))
				s_hair.add_curved_tube(tpts, trx, trz, 8, tbw, Vector3.RIGHT, true, true, Vector2(0.8, 2.4))


static func _build_hijab_drape(s_hair: SurfaceData, d: Dictionary) -> void:
	# Authentic modern Indonesian Jilbab / Pashmina: complete scalp coverage (ZERO clip!) + soft chin-to-chest flowing shawl!
	var hs: float = d["head_scale"]
	var eye_y: float = d["eye_y"]
	var hz: float = d["head_z0"]
	var dome_center := Vector3(0.0, eye_y + 0.008 * hs, hz - 0.008 * hs)

	# 1. Full Head-hugging Hijab Wrap with clean oval face opening covering forehead hairline & wrapping snugly under chin!
	var cols: int = 44
	var rows: int = 20
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []

	for ri in range(rows):
		var rt: float = float(ri) / float(rows - 1)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)

		var alpha: float = lerpf(0.64, PI * 0.992, rt)
		var sal: float = sin(alpha)
		var cal: float = cos(alpha)

		for c in range(cols + 1):
			var u: float = float(c) / float(cols)
			var ang: float = u * TAU
			var sx: float = sin(ang)
			var sy: float = cos(ang)

			var rx: float = (0.092 + 0.006 * sin(rt * PI)) * hs
			# Full cranial height (0.122) on top so skull NEVER pokes through, tighter under chin!
			var ry: float = (0.123 if sy >= 0.0 else 0.118) * hs + 0.004 * sin(rt * PI) * hs
			var rz: float = (0.114 if cal >= 0.0 else 0.122) * hs

			var bun: float = 0.011 * hs * smoothstep(0.55, 0.95, rt) * exp(-pow((sy + 0.12) / 0.55, 2.0))
			var fold: float = sin(ang * 5.0 + rt * 4.0) * 0.0020 * hs * sin(rt * PI)

			var lx: float = sal * sx * (rx + fold)
			# Only shift lower chin half downward slightly so top forehead stays generously covered!
			var chin_drop: float = -0.016 * hs * maxf(0.0, -sy) * (1.0 - rt)
			var ly: float = sal * sy * (ry + fold) + chin_drop
			var lz: float = cal * (rz + bun)
			# Subtle Indonesian jilbab pet visor over forehead + snug under-chin tuck!
			if rt < 0.28 and sy > 0.15:
				lz += 0.011 * hs * (1.0 - rt / 0.28) * sy
			if sy < -0.45 and rt < 0.48:
				lz += 0.010 * hs * (-sy - 0.45) * (1.0 - rt)

			row_p[c] = dome_center + Vector3(lx, ly, lz)
			row_u[c] = Vector2(u * 2.2, rt * 2.2)
			var neck_w: float = smoothstep(0.2, 1.0, maxf(0.0, -sy)) * 0.40 * (1.0 - rt * 0.6)
			row_bw.append(_bw(BoneIdx.HEAD, 1.0 - neck_w, BoneIdx.NECK, neck_w))

		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	s_hair.add_loft_rings(rings, uv_rings, bw_rings, true, false, false, true)

	# 2. Soft Flowing Pashmina Chest & Shoulder Shawl (blends seamlessly right from jawline down over clavicles & chest!)
	var d_cols: int = 36
	var d_rows: int = 14
	var drings: Array = []
	var duvs: Array = []
	var dbws: Array = []

	for ri in range(d_rows):
		var dt: float = float(ri) / float(d_rows - 1)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(d_cols + 1)
		row_u.resize(d_cols + 1)

		var ny: float = lerpf(eye_y - 0.094 * hs, 1.210, dt)
		# Immediate soft flare from under-chin so it drapes smoothly like real cloth instead of a stiff cylinder!
		var flare: float = pow(dt, 0.72)
		var rx: float = lerpf(0.068 * hs, d["shoulder_half_w"] * 1.04, flare)
		var rz_f: float = lerpf(0.068 * hs, d["chest_d"] * 1.22, flare)
		var rz_b: float = lerpf(0.072 * hs, d["chest_d"] * 1.15, flare)
		var w_ch: float = smoothstep(0.24, 0.78, dt)
		var w_h: float = (1.0 - w_ch) * 0.55
		var w_n: float = (1.0 - w_ch) * 0.45
		var bw_r: Array = _bw(BoneIdx.CHEST, w_ch, BoneIdx.NECK, w_n, BoneIdx.HEAD, w_h)

		for c in range(d_cols + 1):
			var u: float = float(c) / float(d_cols)
			var th: float = (u - 0.5) * TAU
			var sth: float = sin(th)
			var cth: float = cos(th)
			var rz: float = rz_f if cth >= 0.0 else rz_b
			var hem_drop: float = -0.088 * pow(dt, 1.12) * pow(absf(cth), 1.35)
			var fold: float = sin(th * 6.0 + dt * 2.5) * 0.0040 * dt
			var p := Vector3(
				(rx + fold) * sth,
				ny + hem_drop,
				-0.005 + (rz + fold) * cth
			)
			row_p[c] = p
			row_u[c] = Vector2(u * 2.5, dt * 2.0)
			row_bw.append(bw_r)

		drings.append(row_p)
		duvs.append(row_u)
		dbws.append(row_bw)

	s_hair.add_loft_rings(drings, duvs, dbws, true, true, false, false)


# ------------------------------------------------------------------------------
# 3. CONTINUOUS SCULPTED TORSO SHIRT / HOODIE / UNIFORM & SLEEVES
# ------------------------------------------------------------------------------
static func _build_torso_and_sleeves(
	s_shirt: SurfaceData,
	s_accent: SurfaceData,
	d: Dictionary,
	rp: Array[Vector3],
	outfit: String,
	is_long_sleeve: bool,
	is_female: bool
) -> void:
	var cols: int = 40
	var is_hoodie: bool = (outfit == "hoodie_jeans")
	var is_sma: bool = (outfit == "sma_uniform")
	var loose: float = 1.12 if is_hoodie else (1.04 if is_female else 1.06)

	# Vertical torso slices from hem lip up through hips -> waist -> chest -> SLOPING TRAPEZIUS SHOULDERS -> collar (y=1.445)!
	var y_levels: Array[float]
	if is_sma:
		# Tucked cleanly INSIDE grey SMA trousers waistband at y=0.925..0.96!
		y_levels = [
			0.925, 0.945, 0.975, 1.015, 1.055, 1.095, 1.140, 1.185,
			1.230, 1.275, 1.315, 1.350, 1.380, 1.406, 1.428, 1.444, 1.448, 1.434
		]
	else:
		# Untucked casual tee/hoodie/polo draping smoothly OVER pants pelvis down to y=0.862 with inward thickness lip!
		y_levels = [
			0.876, 0.862, 0.870, 0.905, 0.945, 0.990, 1.035, 1.080,
			1.130, 1.180, 1.230, 1.275, 1.315, 1.350, 1.380, 1.406,
			1.428, 1.444, 1.448, 1.434
		]
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []

	for ri in range(y_levels.size()):
		var y: float = y_levels[ri]
		var is_hem_in: bool = (not is_sma and ri == 0)
		var is_collar_in: bool = (ri == y_levels.size() - 1)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)

		# Natural anatomical human S-curve of spine!
		var t_tor: float = clampf((y - 0.86) / 0.59, 0.0, 1.0)
		var z_spine_s: float = -0.011 * sin(t_tor * PI * 1.42) + 0.004 * smoothstep(0.55, 1.0, t_tor)

		var w: float
		var depth_f: float
		var depth_b: float
		if y < 1.045:
			var k: float = clampf((y - 0.862) / 0.183, 0.0, 1.0)
			if is_sma:
				# Tucked shirt tapers cleanly inside pants waistband below y=0.98
				var tuck: float = lerpf(0.90, 1.0, smoothstep(0.925, 0.985, y))
				w = lerpf(d["waist_w"] * 0.96, d["waist_w"] * 1.02, k) * tuck
				depth_f = lerpf(d["waist_d"] * 0.95, d["waist_d"] * 1.02, k) * tuck
				depth_b = lerpf(d["waist_d"] * 0.95, d["waist_d"] * 1.02, k) * tuck
			else:
				# Untucked shirt has generous clearance OUTSIDE pants pelvis so zero clipping EVER happens!
				var hem_w: float = d["hip_w"] * 1.09 * loose
				var mid_w: float = lerpf(d["waist_w"], d["chest_w"], 0.32) * loose
				w = lerpf(hem_w, mid_w, smoothstep(0.0, 1.0, k))
				depth_f = lerpf(d["hip_d"] * 1.08, d["waist_d"] * 1.06, k) * loose
				depth_b = lerpf(d["hip_d"] * 1.18, d["waist_d"] * 1.04, k) * loose
		elif y < 1.335:
			var k: float = clampf((y - 1.045) / 0.290, 0.0, 1.0)
			var low_w: float = d["waist_w"] * 1.02 if is_sma else lerpf(d["waist_w"], d["chest_w"], 0.32) * loose
			var up_w: float = d["shoulder_half_w"] * 1.01 * lerpf(1.0, loose, 0.45)
			w = lerpf(low_w, up_w, smoothstep(0.0, 0.90, k))
			depth_f = lerpf(d["waist_d"] * 1.04, d["chest_d"], smoothstep(0.0, 0.72, k)) * loose
			depth_b = lerpf(d["waist_d"] * 1.02, d["chest_d"] * 1.02, smoothstep(0.0, 0.76, k)) * loose
		else:
			# Natural organic rounded trapezius & acromion shoulder curve (ZERO boxy sharp corner!)
			var k: float = clampf((y - 1.335) / 0.113, 0.0, 1.0)
			var neck_col_r: float = d["neck_r"] * (1.20 if is_hoodie else 1.08)
			var up_w: float = d["shoulder_half_w"] * 1.01 * lerpf(1.0, loose, 0.45)
			# Rounded cosine dome curve into sloping trapezius!
			var dome_t: float = 1.0 - sqrt(maxf(0.0, 1.0 - pow(k, 1.45)))
			w = lerpf(up_w, neck_col_r, dome_t)
			depth_f = lerpf(d["chest_d"] * 0.96 * loose, neck_col_r * 1.04, pow(k, 0.85))
			depth_b = lerpf(d["chest_d"] * 0.98 * loose, neck_col_r * 1.04, pow(k, 0.85))
			z_spine_s = lerpf(z_spine_s, -0.011, smoothstep(0.12, 0.92, k))

		if is_hem_in:
			w *= 0.92
			depth_f *= 0.91
			depth_b *= 0.91
		elif is_collar_in:
			w *= 0.78
			depth_f *= 0.78
			depth_b *= 0.78

		var bw_row: Array
		if y < 0.99:
			var k: float = clampf((y - 0.86) / 0.13, 0.0, 1.0)
			bw_row = _bw(BoneIdx.HIPS, 1.0 - k * 0.55, BoneIdx.SPINE, k * 0.55)
		elif y < 1.18:
			var k: float = clampf((y - 0.99) / 0.19, 0.0, 1.0)
			bw_row = _bw(BoneIdx.HIPS, (1.0 - k) * 0.45, BoneIdx.SPINE, lerpf(0.55, 0.40, k), BoneIdx.CHEST, k * 0.60)
		elif y < 1.40:
			var k: float = clampf((y - 1.18) / 0.22, 0.0, 1.0)
			bw_row = _bw(BoneIdx.SPINE, (1.0 - k) * 0.40, BoneIdx.CHEST, lerpf(0.60, 1.0, k))
		else:
			var k: float = clampf((y - 1.40) / 0.05, 0.0, 1.0)
			bw_row = _bw(BoneIdx.CHEST, 1.0 - k * 0.35, BoneIdx.NECK, k * 0.35)

		for c in range(cols + 1):
			var u: float = float(c) / float(cols)
			var th: float = (u - 0.5) * TAU
			var sth: float = sin(th)
			var cth: float = cos(th)
			var ath: float = absf(th)
			var depth: float = depth_f if cth >= 0.0 else depth_b

			var sx: float = signf(sth) * pow(absf(sth), 0.86)
			var sz: float = signf(cth) * pow(absf(cth), 0.88)
			var x: float = w * sx
			var z: float = z_spine_s + depth * sz

			# Anatomical Chest / Pectorals / Modest Female Bust Contour
			if cth > 0.1 and y > 1.13 and y < 1.36:
				var pec_v: float = exp(-pow((y - 1.255) / 0.068, 2.0))
				var pec_lobe: float = exp(-pow((ath - 0.44) / 0.38, 2.0))
				var bust: float = d["bust_amount"]
				if bust > 0.001:
					var bv: float = exp(-pow((y - 1.235) / 0.056, 2.0))
					z += (0.007 * pec_v + bust * bv * (0.45 + 0.55 * pec_lobe)) * cth
				else:
					var stern_dip: float = -0.0032 * exp(-pow(ath / 0.16, 2.0)) * pec_v
					z += (0.009 * pec_lobe * pec_v + stern_dip) * cth

			# Anatomical Back: Spine furrow + Scapulae fullness + Lower-Back Lumbar curve!
			if cth < -0.1:
				var spine_furrow: float = -0.0048 * exp(-pow((PI - ath) / 0.18, 2.0)) * sin(t_tor * PI)
				var scapula: float = 0.0058 * exp(-pow((PI - ath - 0.46) / 0.30, 2.0)) * exp(-pow((y - 1.28) / 0.065, 2.0))
				var lumbar_dip: float = -0.0075 * exp(-pow((y - 1.04) / 0.075, 2.0)) * (-cth)
				z += (spine_furrow - scapula - lumbar_dip)

			# Subtle natural cloth drape & waist folds
			var fold_amp: float = 0.0035 * (1.25 if is_hoodie else 1.0) * smoothstep(0.85, 0.15, t_tor)
			var cloth_fold: float = (sin(th * 5.0 + y * 14.0) * 0.55 + cos(th * 7.0 - y * 11.0) * 0.45) * fold_amp
			x += sth * cloth_fold
			z += cth * cloth_fold

			# Crew-neck front scoop + natural shoulder slope drop on outer sides!
			var y_final: float = y
			if y > 1.385 and cth > 0.0:
				var scoop_k: float = clampf((y - 1.385) / 0.063, 0.0, 1.0)
				y_final -= (0.026 if not is_hoodie else 0.012) * pow(cth, 1.6) * scoop_k

			if is_hoodie and y < 0.925:
				var rib_k: float = clampf((0.925 - y) / 0.063, 0.0, 1.0)
				x *= lerpf(1.0, 0.95, rib_k)
				z = z_spine_s + (z - z_spine_s) * lerpf(1.0, 0.95, rib_k)

			row_p[c] = Vector3(x, y_final, z)
			row_u[c] = Vector2(u * 2.0, t_tor * 2.2)
			row_bw.append(bw_row)

		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	s_shirt.add_loft_rings(rings, uv_rings, bw_rings, true, false, false, false)

	# --- SLEEVES (Rounded Hemispherical Deltoid Shoulder Cap -> Natural Arm Taper -> Cuff!) ---
	for side_i in range(2):
		var sgn: float = 1.0 if side_i == 0 else -1.0
		var b_sh: int = BoneIdx.SHOULDER_L if side_i == 0 else BoneIdx.SHOULDER_R
		var b_up: int = BoneIdx.UPPER_ARM_L if side_i == 0 else BoneIdx.UPPER_ARM_R
		var b_fa: int = BoneIdx.FOREARM_L if side_i == 0 else BoneIdx.FOREARM_R
		var b_ha: int = BoneIdx.HAND_L if side_i == 0 else BoneIdx.HAND_R
		var p_sh: Vector3 = rp[b_up]
		var p_el: Vector3 = rp[b_fa]
		var p_wr: Vector3 = rp[b_ha]

		var s_cols: int = 22
		var s_rings: Array = []
		var s_uvs: Array = []
		var s_bws: Array = []
		var sleeve_r_mult: float = 1.30 if is_hoodie else 1.22
		var full_top_r: float = d["arm_r"] * 1.14 * sleeve_r_mult

		# Part 1: 7 Tangent-Continuous Circular Deltoid Shoulder Dome Rings (center stays at shoulder joint -> ZERO square shoulder corner!)
		for di in range(7):
			var dt: float = float(di) / 7.0
			var a_dome: float = lerpf(0.08, PI * 0.50, dt)
			var dome_sin: float = sin(a_dome)
			var dome_cos: float = cos(a_dome)
			# True circular deltoid dome centered directly at the shoulder joint (shifts inward only 1.6cm at apex!)
			var center := Vector3(
				p_sh.x - sgn * (0.016 * (1.0 - dt)),
				p_sh.y + full_top_r * 0.94 * dome_cos - 0.006,
				p_sh.z
			)
			var cur_r: float = full_top_r * dome_sin
			var w_u: float = smoothstep(0.0, 1.0, dt) * 0.75
			var bw_d: Array = _bw(BoneIdx.CHEST, (1.0 - w_u) * 0.70, b_sh, (1.0 - w_u) * 0.30, b_up, w_u)

			var row_p := PackedVector3Array()
			var row_u := PackedVector2Array()
			var row_bw: Array = []
			row_p.resize(s_cols + 1)
			row_u.resize(s_cols + 1)
			for c in range(s_cols + 1):
				var uf: float = float(c) / float(s_cols)
				var ang: float = (uf - 0.5) * TAU
				row_p[c] = center + Vector3(sin(ang) * cur_r * 0.92, 0.0, cos(ang) * cur_r * 1.06)
				row_u[c] = Vector2(uf * 1.5, dt * 0.25)
				row_bw.append(bw_d)
			s_rings.append(row_p)
			s_uvs.append(row_u)
			s_bws.append(row_bw)

		# Part 2: Main Sleeve Shaft down upper arm (short sleeve) or full arm (long sleeve/hoodie) + Folded Cuff Lip!
		var seg_count: int = 18 if is_long_sleeve else 9
		for si in range(seg_count + 2):
			var is_cuff_in: bool = (si == seg_count + 1)
			var t: float = float(mini(si, seg_count)) / float(seg_count)
			var arm_t: float = t if is_long_sleeve else (t * 0.44)

			var center: Vector3
			var base_r: float
			var bw_s: Array
			if arm_t < 0.50:
				var k: float = arm_t / 0.50
				center = p_sh.lerp(p_el, k)
				base_r = lerpf(full_top_r, d["arm_r"] * 0.96 * sleeve_r_mult, k)
				if k < 0.18:
					var w_u: float = lerpf(0.65, 1.0, k / 0.18)
					bw_s = _bw(BoneIdx.CHEST, (1.0 - w_u) * 0.65, b_sh, (1.0 - w_u) * 0.35, b_up, w_u)
				elif k < 0.80:
					bw_s = _bw(b_up, 1.0)
				else:
					var w_f: float = (k - 0.80) / 0.20 * 0.5
					bw_s = _bw(b_up, 1.0 - w_f, b_fa, w_f)
			else:
				var k: float = (arm_t - 0.50) / 0.50
				center = p_el.lerp(p_wr, k)
				base_r = lerpf(d["arm_r"] * 0.96, d["forearm_r"] * (0.98 if is_hoodie else 1.04), k) * sleeve_r_mult
				if is_hoodie and k > 0.82:
					base_r *= lerpf(1.0, 0.80, (k - 0.82) / 0.18)
				if k < 0.20:
					var w_f: float = 0.5 + (k / 0.20) * 0.5
					bw_s = _bw(b_up, 1.0 - w_f, b_fa, w_f)
				else:
					bw_s = _bw(b_fa, 1.0)

			if is_cuff_in:
				base_r *= 0.82
				center.y += 0.012

			var row_p := PackedVector3Array()
			var row_u := PackedVector2Array()
			var row_bw: Array = []
			row_p.resize(s_cols + 1)
			row_u.resize(s_cols + 1)
			for c in range(s_cols + 1):
				var uf: float = float(c) / float(s_cols)
				var ang: float = (uf - 0.5) * TAU
				var crease: float = sin(ang * 4.0 + arm_t * 16.0) * 0.0022 * sin(arm_t * PI)
				var rx: float = base_r * 0.94 + crease
				var rz: float = base_r * 1.04 + crease
				row_p[c] = center + Vector3(sin(ang) * rx, 0.0, cos(ang) * rz)
				row_u[c] = Vector2(uf * 1.5, 0.25 + arm_t * 2.0)
				row_bw.append(bw_s)
			s_rings.append(row_p)
			s_uvs.append(row_u)
			s_bws.append(row_bw)

		s_shirt.add_loft_rings(s_rings, s_uvs, s_bws, true, true, true, false)

	# --- OUTFIT SPECIFIC 3D DETAILS ---
	if is_sma or outfit == "polo_jeans":
		_add_folded_shirt_collar(s_shirt, s_accent, d, is_sma)
	elif is_hoodie:
		_add_hoodie_details(s_shirt, s_accent, d)
	else:
		_add_crew_collar_band(s_shirt, d)


static func _add_crew_collar_band(s_shirt: SurfaceData, d: Dictionary) -> void:
	var pts: Array[Vector3] = []
	var rxs: Array[float] = []
	var rzs: Array[float] = []
	var bws: Array = []
	var bw_cn: Array = _bw(BoneIdx.CHEST, 0.65, BoneIdx.NECK, 0.35)
	var nr: float = d["neck_r"] * 1.08
	for i in range(25):
		var th: float = (float(i) / 24.0 - 0.5) * TAU
		var cth: float = cos(th)
		var y: float = 1.445 - 0.026 * pow(maxf(0.0, cth), 1.6)
		pts.append(Vector3(sin(th) * nr, y, -0.011 + cth * nr * 1.03))
		rxs.append(0.0085)
		rzs.append(0.0072)
		bws.append(bw_cn)
	s_shirt.add_curved_tube(pts, rxs, rzs, 8, bws, Vector3.UP, false, false)


static func _add_folded_shirt_collar(s_shirt: SurfaceData, s_accent: SurfaceData, d: Dictionary, is_sma: bool) -> void:
	var nr: float = d["neck_r"] * 1.18
	var bw_cn: Array = _bw(BoneIdx.CHEST, 0.70, BoneIdx.NECK, 0.30)
	var cols: int = 24
	var c_rings: Array = []
	var c_uvs: Array = []
	var c_bws: Array = []
	for ri in range(3):
		var rt: float = float(ri) / 2.0
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)
		for c in range(cols + 1):
			var uf: float = float(c) / float(cols)
			var th: float = lerpf(0.24, TAU - 0.24, uf)
			var cth: float = cos(th)
			var sth: float = sin(th)
			var tip_boost: float = pow(maxf(0.0, cth), 1.4) * 0.026 * rt
			var r_cur: float = nr + 0.024 * rt + tip_boost * 0.45
			var y_cur: float = 1.460 - 0.036 * rt - 0.024 * maxf(0.0, cth) - tip_boost
			row_p[c] = Vector3(sth * r_cur, y_cur, -0.004 + cth * r_cur * 1.02)
			row_u[c] = Vector2(uf * 2.0, rt)
			row_bw.append(bw_cn)
		c_rings.append(row_p)
		c_uvs.append(row_u)
		c_bws.append(row_bw)
	s_shirt.add_loft_rings(c_rings, c_uvs, c_bws, false, true, false, false)

	var cz: float = d["chest_d"] * 1.07
	var pl_pts: Array[Vector3] = [
		Vector3(0.0, 1.405, cz * 0.88),
		Vector3(0.0, 1.260, cz * 1.01),
		Vector3(0.0, 1.110, cz * 0.95),
		Vector3(0.0, 0.965, cz * 0.93),
	]
	s_shirt.add_curved_tube(
		pl_pts,
		[0.011, 0.012, 0.012, 0.011],
		[0.004, 0.004, 0.004, 0.004],
		6,
		[_bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.SPINE, 0.7, BoneIdx.CHEST, 0.3), _bw(BoneIdx.SPINE, 0.6, BoneIdx.HIPS, 0.4)],
		Vector3.RIGHT, true, true
	)
	if is_sma:
		var px: float = d["chest_w"] * 0.44
		var pz: float = cz * 0.94
		var pk_pts: Array[Vector3] = [
			Vector3(px, 1.275, pz),
			Vector3(px, 1.235, pz + 0.004),
			Vector3(px, 1.195, pz - 0.002),
		]
		s_shirt.add_curved_tube(pk_pts, [0.036, 0.036, 0.034], [0.005, 0.005, 0.004], 6, [_bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.CHEST, 1.0)], Vector3.FORWARD, true, true)
		var bg_pts: Array[Vector3] = [Vector3(px, 1.258, pz + 0.006), Vector3(px, 1.232, pz + 0.008)]
		s_accent.add_curved_tube(bg_pts, [0.013, 0.013], [0.003, 0.003], 6, [_bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.CHEST, 1.0)], Vector3.FORWARD, true, true)


static func _add_hoodie_details(s_shirt: SurfaceData, s_accent: SurfaceData, d: Dictionary) -> void:
	var bw_cn: Array = _bw(BoneIdx.CHEST, 0.80, BoneIdx.NECK, 0.20)
	var nr: float = d["neck_r"] * 1.40
	var h_pts: Array[Vector3] = []
	var h_rx: Array[float] = []
	var h_rz: Array[float] = []
	var h_bw: Array = []
	for i in range(15):
		var t: float = float(i) / 14.0
		var th: float = lerpf(-0.45, -(TAU - 0.45), t)
		var back_k: float = smoothstep(-0.2, -1.0, cos(th))
		var r_cur: float = nr + 0.048 * back_k
		var y_cur: float = 1.438 - 0.048 * back_k
		h_pts.append(Vector3(sin(th) * r_cur, y_cur, -0.012 + cos(th) * r_cur * 1.05))
		h_rx.append(lerpf(0.016, 0.042, back_k))
		h_rz.append(lerpf(0.014, 0.032, back_k))
		h_bw.append(bw_cn)
	s_shirt.add_curved_tube(h_pts, h_rx, h_rz, 10, h_bw, Vector3.UP, true, true)

	for side in [-1.0, 1.0]:
		var sx: float = side * 0.032
		var cz: float = d["chest_d"] * 1.14
		var ds_pts: Array[Vector3] = [
			Vector3(sx, 1.415, cz * 0.72),
			Vector3(sx * 1.08, 1.325, cz * 0.99),
			Vector3(sx * 1.12, 1.235, cz * 1.03),
			Vector3(sx * 1.05, 1.160, cz * 0.99),
		]
		s_accent.add_curved_tube(
			ds_pts,
			[0.0036, 0.0034, 0.0034, 0.0040],
			[0.0036, 0.0034, 0.0034, 0.0040],
			6,
			[_bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.CHEST, 1.0), _bw(BoneIdx.CHEST, 0.8, BoneIdx.SPINE, 0.2), _bw(BoneIdx.CHEST, 0.5, BoneIdx.SPINE, 0.5)],
			Vector3.RIGHT, true, true
		)

	# Subtle flush contoured kangaroo pocket panel hugging the lower front hoodie!
	var kz: float = d["waist_d"] * 1.13
	var pk_rings: Array = []
	var pk_uvs: Array = []
	var pk_bws: Array = []
	var bw_kp: Array = _bw(BoneIdx.SPINE, 0.68, BoneIdx.HIPS, 0.32)
	var pk_ys: Array[float] = [0.945, 0.995, 1.045, 1.090]
	var pk_ws: Array[float] = [0.118, 0.112, 0.095, 0.072]
	for ri in range(pk_ys.size()):
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(9)
		row_u.resize(9)
		var pw: float = pk_ws[ri]
		var z_pro: float = 0.011 if (ri == 1 or ri == 2) else 0.002
		for c in range(9):
			var u: float = float(c) / 8.0
			var x_n: float = (u - 0.5) * 2.0
			var edge_t: float = 1.0 - x_n * x_n
			var th_p: float = x_n * 0.62
			var lx: float = sin(th_p) * pw * 1.65
			var lz: float = cos(th_p) * kz + z_pro * edge_t
			row_p[c] = Vector3(lx, pk_ys[ri], lz)
			row_u[c] = Vector2(u, float(ri) / 3.0)
			row_bw.append(bw_kp)
		pk_rings.append(row_p)
		pk_uvs.append(row_u)
		pk_bws.append(row_bw)
	s_shirt.add_loft_rings(pk_rings, pk_uvs, pk_bws, false, false, false, false)


# ------------------------------------------------------------------------------
# 4. CONTINUOUS SCULPTED ARMS & ARTICULATED 5-FINGER HANDS
# ------------------------------------------------------------------------------
static func _build_arms_and_hands(
	s_skin: SurfaceData,
	d: Dictionary,
	rp: Array[Vector3],
	is_long_sleeve: bool
) -> void:
	for side_i in range(2):
		var sgn: float = 1.0 if side_i == 0 else -1.0 # +1 = Left, -1 = Right
		var b_up: int = BoneIdx.UPPER_ARM_L if side_i == 0 else BoneIdx.UPPER_ARM_R
		var b_fa: int = BoneIdx.FOREARM_L if side_i == 0 else BoneIdx.FOREARM_R
		var b_ha: int = BoneIdx.HAND_L if side_i == 0 else BoneIdx.HAND_R
		var p_sh: Vector3 = rp[b_up]
		var p_el: Vector3 = rp[b_fa]
		var p_wr: Vector3 = rp[b_ha]

		# Part A: Sculpted Bare Skin Arm (starts tucked inside sleeve down to wrist!)
		var start_t: float = 0.88 if is_long_sleeve else 0.30
		var segs: int = 4 if is_long_sleeve else 18
		var a_cols: int = 18
		var a_rings: Array = []
		var a_uvs: Array = []
		var a_bws: Array = []

		for si in range(segs + 1):
			var arm_t: float = lerpf(start_t, 1.0, float(si) / float(segs))
			var center: Vector3
			var rx: float
			var rz: float
			var bw_a: Array

			if arm_t < 0.50:
				var k: float = arm_t / 0.50
				center = p_sh.lerp(p_el, k)
				# Bicep & tricep fullness tapering to elbow
				var bicep_bulge: float = sin(k * PI) * 0.0055
				rx = d["arm_r"] * lerpf(1.02, 0.86, k)
				rz = d["arm_r"] * lerpf(1.06, 0.90, k) + bicep_bulge
				if k < 0.78:
					bw_a = _bw(b_up, 1.0)
				else:
					var wf: float = (k - 0.78) / 0.22 * 0.50
					bw_a = _bw(b_up, 1.0 - wf, b_fa, wf)
			else:
				var k: float = (arm_t - 0.50) / 0.50
				center = p_el.lerp(p_wr, k)
				# Upper forearm (brachioradialis muscle fullness!), tapering cleanly to elliptical wrist!
				var br_bulge: float = exp(-pow((k - 0.24) / 0.24, 2.0)) * 0.0072
				rx = lerpf(d["arm_r"] * 0.84, 0.021, k) + br_bulge * 0.65
				rz = lerpf(d["arm_r"] * 0.88, 0.030, k) + br_bulge
				if k < 0.22:
					var wf: float = 0.50 + (k / 0.22) * 0.50
					bw_a = _bw(b_up, 1.0 - wf, b_fa, wf)
				elif k < 0.88:
					bw_a = _bw(b_fa, 1.0)
				else:
					var wh: float = (k - 0.88) / 0.12 * 0.55
					bw_a = _bw(b_fa, 1.0 - wh, b_ha, wh)

			var row_p := PackedVector3Array()
			var row_u := PackedVector2Array()
			var row_bw: Array = []
			row_p.resize(a_cols + 1)
			row_u.resize(a_cols + 1)
			for c in range(a_cols + 1):
				var uf: float = float(c) / float(a_cols)
				var ang: float = (uf - 0.5) * TAU
				row_p[c] = center + Vector3(sin(ang) * rx, 0.0, cos(ang) * rz)
				row_u[c] = Vector2(uf, arm_t * 2.0)
				row_bw.append(bw_a)
			a_rings.append(row_p)
			a_uvs.append(row_u)
			a_bws.append(row_bw)

		s_skin.add_loft_rings(a_rings, a_uvs, a_bws, true, true, true, false)

		# Part B: Sculpted Anatomical Palm (palms naturally face inward toward thighs, thumb forward!)
		var palm_rings: Array = []
		var palm_uvs: Array = []
		var palm_bws: Array = []
		var p_cols: int = 16
		var palm_len: float = 0.082
		# Subtle natural hand scale relative to body
		var h_sc: float = clampf(d["arm_r"] / 0.048, 0.82, 1.06)
		var bw_hand: Array = _bw(b_ha, 1.0)

		for pi in range(7):
			var pt: float = float(pi) / 6.0 # 0 = wrist, 1 = knuckle MCP line
			var cy: float = p_wr.y - pt * palm_len * h_sc
			# Slight natural inward cup of relaxed palm
			var cx: float = p_wr.x - sgn * (0.005 * sin(pt * PI)) * h_sc
			var cz: float = p_wr.z + 0.004 * pt * h_sc
			# Palm is wide in Z (thumb-to-pinky ~8.4cm) and flat in X (palm-to-back ~2.8cm)!
			var rx_p: float = lerpf(0.020, 0.0155, pt) * h_sc
			var rz_p: float = lerpf(0.029, 0.043, pow(pt, 0.65)) * h_sc
			var bw_p: Array = _bw(b_fa, 0.35, b_ha, 0.65) if pi == 0 else bw_hand

			var row_p := PackedVector3Array()
			var row_u := PackedVector2Array()
			var row_bw: Array = []
			row_p.resize(p_cols + 1)
			row_u.resize(p_cols + 1)
			for c in range(p_cols + 1):
				var uf: float = float(c) / float(p_cols)
				var ang: float = (uf - 0.5) * TAU
				var sth: float = sin(ang)
				var cth: float = cos(ang)
				# Superellipse flattened palm + subtle thenar thumb muscle pad on forward-inner side!
				var lx: float = signf(sth) * pow(absf(sth), 0.78) * rx_p
				var lz: float = signf(cth) * pow(absf(cth), 0.72) * rz_p
				# Thenar muscle pad on inner palm side (-sgn in X) near thumb (+Z)
				if sth * (-sgn) > 0.0 and cth > 0.0:
					lx += (-sgn) * 0.0065 * h_sc * sin(pt * PI) * (sth * (-sgn)) * cth
				row_p[c] = Vector3(cx + lx, cy, cz + lz)
				row_u[c] = Vector2(uf, pt)
				row_bw.append(bw_p)
			palm_rings.append(row_p)
			palm_uvs.append(row_u)
			palm_bws.append(row_bw)

		s_skin.add_loft_rings(palm_rings, palm_uvs, palm_bws, true, true, false, true)

		# Part C: 4 Articulated Sculpted Fingers (Index, Middle, Ring, Pinky) with relaxed natural curl!
		var finger_specs: Array = [
			{"z_off": 0.029, "len": 0.074, "r": 0.0086, "curl": 0.014}, # Index
			{"z_off": 0.010, "len": 0.082, "r": 0.0088, "curl": 0.017}, # Middle
			{"z_off": -0.010, "len": 0.075, "r": 0.0082, "curl": 0.020}, # Ring
			{"z_off": -0.029, "len": 0.059, "r": 0.0070, "curl": 0.023}, # Pinky
		]
		var mcp_y: float = p_wr.y - (palm_len - 0.006) * h_sc
		for f in finger_specs:
			var fpts: Array[Vector3] = []
			var frx: Array[float] = []
			var frz: Array[float] = []
			var fbw: Array = []
			var flen: float = float(f["len"]) * h_sc
			var fr: float = float(f["r"]) * h_sc
			var fz0: float = p_wr.z + 0.004 * h_sc + float(f["z_off"]) * h_sc
			var fcurl: float = float(f["curl"]) * h_sc
			for s in range(6):
				var st: float = float(s) / 5.0
				# Gentle anatomical finger curl inward toward palm (-sgn in X)
				var fx: float = p_wr.x - sgn * (fcurl * pow(st, 1.65))
				var fy: float = mcp_y - flen * (st - 0.10 * pow(st, 2.2))
				var fz: float = fz0 + 0.003 * st * h_sc
				# Subtle phalange knuckle contours at joints (st=0.35, 0.70)
				var knuck: float = 1.0 + 0.07 * exp(-pow((st - 0.36) / 0.08, 2.0)) + 0.05 * exp(-pow((st - 0.70) / 0.08, 2.0))
				var r_cur: float = fr * lerpf(1.06, 0.64, pow(st, 0.9)) * knuck
				fpts.append(Vector3(fx, fy, fz))
				frx.append(r_cur * 0.92)
				frz.append(r_cur * 1.02)
				fbw.append(bw_hand)
			s_skin.add_curved_tube(fpts, frx, frz, 8, fbw, Vector3.FORWARD, true, true)

		# Part D: Opposable Sculpted Thumb angled forward & slightly inward from thenar pad!
		var tpts: Array[Vector3] = []
		var trx: Array[float] = []
		var trz: Array[float] = []
		var tbw: Array = []
		var thumb_base := Vector3(p_wr.x - sgn * 0.010 * h_sc, p_wr.y - 0.024 * h_sc, p_wr.z + 0.024 * h_sc)
		for s in range(6):
			var st: float = float(s) / 5.0
			var tx: float = thumb_base.x - sgn * (0.012 * st + 0.008 * pow(st, 1.8)) * h_sc
			var ty: float = thumb_base.y - 0.054 * st * h_sc
			var tz: float = thumb_base.z + (0.036 * sin(st * PI * 0.62) + 0.010 * st) * h_sc
			var tr: float = 0.0108 * h_sc * lerpf(1.18, 0.72, st)
			tpts.append(Vector3(tx, ty, tz))
			trx.append(tr)
			trz.append(tr * 0.94)
			tbw.append(bw_hand)
		s_skin.add_curved_tube(tpts, trx, trz, 8, tbw, Vector3.UP, true, true)


# ------------------------------------------------------------------------------
# 5. CONTINUOUS SCULPTED PELVIS, BELT & LEGS (PANTS/JEANS OR SHORTS + CALVES)
# ------------------------------------------------------------------------------
static func _build_pelvis_and_legs(
	s_pants: SurfaceData,
	s_skin: SurfaceData,
	s_accent: SurfaceData,
	d: Dictionary,
	rp: Array[Vector3],
	is_shorts: bool,
	is_tucked: bool
) -> void:
	# Part A: Sculpted Pelvis & Waistband (ZERO clipping under untucked shirts; crisp high waistband + belt for tucked SMA uniform!)
	var p_cols: int = 36
	var p_ys: Array[float]
	if is_tucked:
		p_ys = [0.818, 0.838, 0.862, 0.892, 0.926, 0.955, 0.972]
	else:
		p_ys = [0.818, 0.838, 0.862, 0.888, 0.922]
	var p_rings: Array = []
	var p_uvs: Array = []
	var p_bws: Array = []

	for ri in range(p_ys.size()):
		var y: float = p_ys[ri]
		var kt: float = float(ri) / float(p_ys.size() - 1)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(p_cols + 1)
		row_u.resize(p_cols + 1)

		var shrink_top: float = 1.0 if is_tucked else lerpf(1.0, 0.84, smoothstep(0.855, 0.922, y))
		# Taper lower crotch saddle smoothly into the upper thighs (eliminates flat horizontal bar!)
		var saddle_taper: float = smoothstep(0.812, 0.865, y)
		var w: float = lerpf(d["hip_w"] * 0.94, d["waist_w"] * 1.03, pow(kt, 1.30)) * shrink_top * lerpf(0.86, 1.04, saddle_taper)
		var df: float = lerpf(d["hip_d"] * 0.88, d["waist_d"] * 1.02, kt) * shrink_top * lerpf(0.76, 1.02, saddle_taper)
		var db: float = lerpf(d["hip_d"] * 1.04, d["waist_d"] * 1.00, pow(kt, 1.25)) * shrink_top * lerpf(0.80, 1.06, saddle_taper)

		for c in range(p_cols + 1):
			var u: float = float(c) / float(p_cols)
			var th: float = (u - 0.5) * TAU
			var sth: float = sin(th)
			var cth: float = cos(th)
			var ath: float = absf(th)
			var dep: float = df if cth >= 0.0 else db

			var sx: float = signf(sth) * pow(absf(sth), 0.86)
			var sz: float = signf(cth) * pow(absf(cth), 0.88)
			var x: float = w * sx
			var z: float = dep * sz

			# Natural crotch midline indent below y=0.87 so pants split cleanly into left & right legs!
			var midline_k: float = exp(-pow(sth / 0.28, 2.0)) * (1.0 - saddle_taper)
			z *= (1.0 - midline_k * 0.34)
			var y_adj: float = y + midline_k * 0.016

			if cth < -0.1:
				var glute_v: float = exp(-pow((y - 0.868) / 0.048, 2.0)) * shrink_top
				var glute_lobe: float = exp(-pow((PI - ath - 0.48) / 0.36, 2.0))
				var cleft: float = -0.006 * exp(-pow((PI - ath) / 0.16, 2.0))
				z -= (0.011 * glute_lobe + cleft) * glute_v

			var bw_p: Array
			if y < 0.895:
				var th_w: float = clampf((0.895 - y) / 0.075, 0.0, 1.0) * smoothstep(0.01, 0.055, absf(x)) * 0.58
				var side_b: int = BoneIdx.THIGH_L if x >= 0.0 else BoneIdx.THIGH_R
				bw_p = _bw(BoneIdx.HIPS, 1.0 - th_w, side_b, th_w)
			else:
				var sp_w: float = clampf((y - 0.925) / 0.048, 0.0, 1.0) * 0.30
				bw_p = _bw(BoneIdx.HIPS, 1.0 - sp_w, BoneIdx.SPINE, sp_w)

			row_p[c] = Vector3(x, y_adj, z)
			row_u[c] = Vector2(u * 2.0, kt * 0.6)
			row_bw.append(bw_p)

		p_rings.append(row_p)
		p_uvs.append(row_u)
		p_bws.append(row_bw)

	s_pants.add_loft_rings(p_rings, p_uvs, p_bws, true, false, true, true)

	# Crisp Black School Belt + Buckle ONLY on tucked-in outfits (Anak SMA uniform!)
	if is_tucked:
		var belt_pts: Array[Vector3] = []
		var brx: Array[float] = []
		var brz: Array[float] = []
		var bbw: Array = []
		var bw_hips: Array = _bw(BoneIdx.HIPS, 0.82, BoneIdx.SPINE, 0.18)
		for i in range(29):
			var th: float = (float(i) / 28.0 - 0.5) * TAU
			var bw_w: float = d["waist_w"] * 1.055
			var bw_d: float = d["waist_d"] * 1.055
			belt_pts.append(Vector3(sin(th) * bw_w, 0.958, cos(th) * bw_d))
			brx.append(0.012)
			brz.append(0.0055)
			bbw.append(bw_hips)
		s_accent.add_curved_tube(belt_pts, brx, brz, 6, bbw, Vector3.UP, false, false)

	# Part B: Continuous Anatomically Contoured Left & Right Legs!
	# Top ring starts smoothly inside hip saddle (y=0.865) so legs NEVER poke through untucked shirt hems!
	var leg_ys: Array[float] = [
		0.868, 0.838, 0.800, 0.750, 0.690, 0.630, 0.575, 0.525,
		0.495, 0.475, 0.455, 0.435, 0.405,
		0.360, 0.310, 0.265, 0.220, 0.175, 0.135, 0.112
	]

	for side_i in range(2):
		var sgn: float = 1.0 if side_i == 0 else -1.0 # +1 = Left, -1 = Right
		var b_th: int = BoneIdx.THIGH_L if side_i == 0 else BoneIdx.THIGH_R
		var b_sh: int = BoneIdx.SHIN_L if side_i == 0 else BoneIdx.SHIN_R
		var b_ft: int = BoneIdx.FOOT_L if side_i == 0 else BoneIdx.FOOT_R
		var p_hip: Vector3 = rp[b_th]
		var p_kn: Vector3 = rp[b_sh]
		var p_an: Vector3 = rp[b_ft]
		var l_cols: int = 24

		if not is_shorts:
			# Full tailored trousers / jeans from hip top (y=0.915) down to folded ankle cuff (y=0.112)
			var l_rings: Array = []
			var l_uvs: Array = []
			var l_bws: Array = []
			for ri in range(leg_ys.size() + 1):
				var is_cuff_in: bool = (ri == leg_ys.size())
				var y: float = leg_ys[mini(ri, leg_ys.size() - 1)]
				if is_cuff_in:
					y += 0.015
				var row_data: Dictionary = _eval_leg_ring(y, sgn, d, p_hip, p_kn, p_an, b_th, b_sh, b_ft, l_cols, true, is_cuff_in)
				l_rings.append(row_data["pos"])
				l_uvs.append(row_data["uv"])
				l_bws.append(row_data["bw"])
			s_pants.add_loft_rings(l_rings, l_uvs, l_bws, true, true, true, false)
		else:
			# Shorts (y = 0.915 down to above-knee y = 0.515 with cuff lip) + Sculpted Bare Skin Knees & Calves!
			var sh_rings: Array = []
			var sh_uvs: Array = []
			var sh_bws: Array = []
			for ri in range(9):
				var is_cuff_in: bool = (ri == 8)
				var y: float = leg_ys[mini(ri, 7)]
				if is_cuff_in:
					y += 0.016
				var row_data: Dictionary = _eval_leg_ring(y, sgn, d, p_hip, p_kn, p_an, b_th, b_sh, b_ft, l_cols, true, is_cuff_in, 1.07)
				sh_rings.append(row_data["pos"])
				sh_uvs.append(row_data["uv"])
				sh_bws.append(row_data["bw"])
			s_pants.add_loft_rings(sh_rings, sh_uvs, sh_bws, true, true, true, false)

			# Bare skin lower thigh -> sculpted knee (patella!) -> gastrocnemius calf -> ankle
			var sk_rings: Array = []
			var sk_uvs: Array = []
			var sk_bws: Array = []
			for ri in range(6, leg_ys.size()):
				var y: float = leg_ys[ri]
				var row_data: Dictionary = _eval_leg_ring(y, sgn, d, p_hip, p_kn, p_an, b_th, b_sh, b_ft, l_cols, false, false)
				sk_rings.append(row_data["pos"])
				sk_uvs.append(row_data["uv"])
				sk_bws.append(row_data["bw"])
			# Extend bare ankle cleanly inside sock
			var an_data: Dictionary = _eval_leg_ring(0.088, sgn, d, p_hip, p_kn, p_an, b_th, b_sh, b_ft, l_cols, false, false)
			sk_rings.append(an_data["pos"])
			sk_uvs.append(an_data["uv"])
			sk_bws.append(an_data["bw"])
			s_skin.add_loft_rings(sk_rings, sk_uvs, sk_bws, true, true, true, true)


static func _eval_leg_ring(
	y: float,
	sgn: float,
	d: Dictionary,
	p_hip: Vector3,
	p_kn: Vector3,
	p_an: Vector3,
	b_th: int,
	b_sh: int,
	b_ft: int,
	cols: int,
	clothed: bool,
	is_cuff_in: bool,
	extra_looseness: float = 1.0
) -> Dictionary:
	var row_p := PackedVector3Array()
	var row_u := PackedVector2Array()
	var row_bw: Array = []
	row_p.resize(cols + 1)
	row_u.resize(cols + 1)

	# Centerline slightly arcs through anatomical hip -> knee -> ankle
	var cx: float
	var cz: float
	var rx: float
	var rz: float
	if y >= p_kn.y:
		var k: float = clampf((p_hip.y - y) / (p_hip.y - p_kn.y), 0.0, 1.0)
		cx = lerpf(p_hip.x * 0.92, p_kn.x, k)
		cz = lerpf(p_hip.z, p_kn.z, k)
		rx = lerpf(d["thigh_r"] * 1.08, d["calf_r"] * 1.04, pow(k, 0.85))
		rz = lerpf(d["thigh_r"] * 1.12, d["calf_r"] * 1.08, pow(k, 0.85))
	else:
		var k: float = clampf((p_kn.y - y) / (p_kn.y - p_an.y), 0.0, 1.0)
		cx = lerpf(p_kn.x, p_an.x, k)
		cz = lerpf(p_kn.z, p_an.z, k)
		# Gastrocnemius calf fullness around k = 0.35, tapering smoothly to slender ankle!
		var calf_bulge: float = exp(-pow((k - 0.34) / 0.24, 2.0)) * (0.011 if not clothed else 0.007)
		rx = lerpf(d["calf_r"] * 1.02, 0.036, pow(k, 0.95)) + calf_bulge * 0.72
		rz = lerpf(d["calf_r"] * 1.06, 0.042, pow(k, 0.95)) + calf_bulge

	if clothed:
		var cloth_mult: float = 1.13 * extra_looseness
		# Jeans/trousers drape straighter over lower calf & ankle than bare skin
		if y < 0.32:
			var ak: float = clampf((0.32 - y) / 0.21, 0.0, 1.0)
			rx = maxf(rx * cloth_mult, lerpf(0.062, 0.056, ak))
			rz = maxf(rz * cloth_mult, lerpf(0.068, 0.062, ak))
		else:
			rx *= cloth_mult
			rz *= cloth_mult
		# Taper upper leg smoothly inside pelvis saddle so hip/shirt hem NEVER clips!
		if y > 0.815:
			var tk: float = smoothstep(0.815, 0.868, y)
			rx *= lerpf(1.0, 0.82, tk)
			rz *= lerpf(1.0, 0.82, tk)
	if is_cuff_in:
		rx *= 0.80
		rz *= 0.80

	# Smooth skinning weights across Hips -> Thigh -> Knee(Shin) -> Ankle(Foot)
	var bw_l: Array
	if y > 0.84:
		var k: float = clampf((y - 0.84) / 0.075, 0.0, 1.0)
		bw_l = _bw(b_th, 1.0 - k * 0.65, BoneIdx.HIPS, k * 0.65)
	elif y > 0.52:
		bw_l = _bw(b_th, 1.0)
	elif y > 0.41:
		# Smooth knee bend zone! (0.52 -> 0.41 spans 11cm across patella!)
		var k: float = smoothstep(0.52, 0.41, y)
		bw_l = _bw(b_th, 1.0 - k, b_sh, k)
	elif y > 0.13:
		bw_l = _bw(b_sh, 1.0)
	else:
		var k: float = clampf((0.13 - y) / 0.05, 0.0, 1.0) * 0.55
		bw_l = _bw(b_sh, 1.0 - k, b_ft, k)

	var v_uv: float = (0.92 - y) * 2.2
	for c in range(cols + 1):
		var uf: float = float(c) / float(cols)
		var ang: float = (uf - 0.5) * TAU
		var sth: float = sin(ang)
		var cth: float = cos(ang)

		var lx: float = sth * rx
		var lz: float = cth * rz

		# Prevent inner thighs from intersecting at midline (x = 0)!
		var inner_dir: float = -sgn
		if sth * inner_dir > 0.0 and y > 0.72:
			var max_in: float = absf(cx) - 0.004
			if absf(lx) > max_in:
				lx = inner_dir * lerpf(absf(lx), max_in, smoothstep(0.72, 0.86, y))

		# Anatomical patella (kneecap) contour in front & calf muscle fullness in back!
		if cth > 0.2:
			var patella: float = exp(-pow((y - 0.468) / 0.028, 2.0)) * (0.006 if not clothed else 0.003) * cth
			lz += patella
		elif cth < -0.2:
			var gastro: float = exp(-pow((y - 0.320) / 0.075, 2.0)) * (0.011 if not clothed else 0.005) * (-cth)
			lz -= gastro

		# Subtle realistic pant folds around knee & ankle cuff
		if clothed and not is_cuff_in:
			var knee_fold: float = exp(-pow((y - 0.46) / 0.055, 2.0)) * sin(y * 75.0 + ang * 2.0) * 0.0028
			var cuff_fold: float = exp(-pow((y - 0.15) / 0.045, 2.0)) * sin(ang * 5.0 + y * 30.0) * 0.0025
			lx += sth * (knee_fold + cuff_fold)
			lz += cth * (knee_fold + cuff_fold)

		row_p[c] = Vector3(cx + lx, y, cz + lz)
		row_u[c] = Vector2(uf * 1.6, v_uv)
		row_bw.append(bw_l)

	return {"pos": row_p, "uv": row_u, "bw": row_bw}


# ------------------------------------------------------------------------------
# 6. SCULPTED ANATOMICAL SNEAKERS (UPPER, SOLE, TOE CAP, TONGUE, LACES & SOCKS)
# ------------------------------------------------------------------------------
static func _build_sneakers_and_socks(
	s_upper: SurfaceData,
	s_sole: SurfaceData,
	s_accent: SurfaceData,
	d: Dictionary,
	rp: Array[Vector3]
) -> void:
	var f_sc: float = clampf(d["thigh_r"] / 0.078, 0.84, 1.04)

	for side_i in range(2):
		var sgn: float = 1.0 if side_i == 0 else -1.0 # +1 = Left, -1 = Right
		var b_sh: int = BoneIdx.SHIN_L if side_i == 0 else BoneIdx.SHIN_R
		var b_ft: int = BoneIdx.FOOT_L if side_i == 0 else BoneIdx.FOOT_R
		var p_an: Vector3 = rp[b_ft]
		var cx: float = p_an.x
		var bw_ft: Array = _bw(b_ft, 1.0)

		# 1. Ribbed Ankle Sock tucked inside shoe collar (uses white/light sole material for clean sneaker sock look!)
		var sock_rings: Array = []
		var sock_uvs: Array = []
		var sock_bws: Array = []
		var scols: int = 16
		var sys: Array[float] = [0.068, 0.095, 0.125, 0.145]
		for ri in range(sys.size()):
			var y: float = sys[ri]
			var row_p := PackedVector3Array()
			var row_u := PackedVector2Array()
			var row_bw: Array = []
			row_p.resize(scols + 1)
			row_u.resize(scols + 1)
			var sr: float = lerpf(0.041, 0.044, float(ri) / 3.0) * f_sc
			var bw_sk: Array = _bw(b_ft, 1.0 - float(ri) * 0.22, b_sh, float(ri) * 0.22)
			for c in range(scols + 1):
				var uf: float = float(c) / float(scols)
				var ang: float = (uf - 0.5) * TAU
				row_p[c] = Vector3(cx + sin(ang) * sr * 0.92, y, p_an.z + cos(ang) * sr * 1.06)
				row_u[c] = Vector2(uf, float(ri) / 3.0)
				row_bw.append(bw_sk)
			sock_rings.append(row_p)
			sock_uvs.append(row_u)
			sock_bws.append(row_bw)
		s_sole.add_loft_rings(sock_rings, sock_uvs, sock_bws, true, false, false, true)

		# 2. Contoured Rubber Midsole + Outsole (y = 0.000 .. 0.030, anatomical foot silhouette!)
		_add_shoe_loft(s_sole, cx, p_an.z, sgn, f_sc, bw_ft, true)

		# 3. Sculpted Sneaker Upper Body (y = 0.025 .. 0.092, contoured vamp, toe box, padded heel counter & ankle collar!)
		_add_shoe_loft(s_upper, cx, p_an.z, sgn, f_sc, bw_ft, false)

		# 4. Sculpted Sneaker Tongue & 4 Crisscross Shoelaces on Vamp!
		var t_pts: Array[Vector3] = [
			Vector3(cx, 0.056 * f_sc, p_an.z + 0.115 * f_sc),
			Vector3(cx, 0.080 * f_sc, p_an.z + 0.072 * f_sc),
			Vector3(cx, 0.104 * f_sc, p_an.z + 0.040 * f_sc),
		]
		s_upper.add_curved_tube(t_pts, [0.026 * f_sc, 0.028 * f_sc, 0.025 * f_sc], [0.008 * f_sc, 0.008 * f_sc, 0.006 * f_sc], 8, [bw_ft, bw_ft, bw_ft], Vector3.UP, true, true)

		for li in range(4):
			var lt: float = float(li) / 3.0
			var lz: float = p_an.z + lerpf(0.118, 0.056, lt) * f_sc
			var ly: float = lerpf(0.058, 0.092, lt) * f_sc
			var lw: float = lerpf(0.026, 0.031, lt) * f_sc
			var lpts: Array[Vector3] = [
				Vector3(cx - lw, ly - 0.005 * f_sc, lz),
				Vector3(cx, ly + 0.004 * f_sc, lz + 0.004 * f_sc),
				Vector3(cx + lw, ly - 0.005 * f_sc, lz),
			]
			s_sole.add_curved_tube(lpts, [0.0032 * f_sc, 0.0034 * f_sc, 0.0032 * f_sc], [0.0022 * f_sc, 0.0024 * f_sc, 0.0022 * f_sc], 6, [bw_ft, bw_ft, bw_ft], Vector3.FORWARD, true, true)

		# 5. Subtle Contrast Side Sneaker Trim Stripe (both outer & inner sides)
		for side_out in [-1.0, 1.0]:
			var sx: float = cx + side_out * 0.046 * f_sc
			var sp_pts: Array[Vector3] = [
				Vector3(sx, 0.042 * f_sc, p_an.z + 0.092 * f_sc),
				Vector3(sx * 0.0 + cx + side_out * 0.044 * f_sc, 0.048 * f_sc, p_an.z + 0.040 * f_sc),
				Vector3(cx + side_out * 0.040 * f_sc, 0.062 * f_sc, p_an.z - 0.012 * f_sc),
			]
			s_accent.add_curved_tube(sp_pts, [0.003 * f_sc, 0.0035 * f_sc, 0.003 * f_sc], [0.006 * f_sc, 0.007 * f_sc, 0.005 * f_sc], 6, [bw_ft, bw_ft, bw_ft], Vector3.UP, true, true)


static func _add_shoe_loft(
	surf: SurfaceData,
	cx: float,
	cz_ankle: float,
	sgn: float,
	f_sc: float,
	bw_ft: Array,
	is_sole: bool
) -> void:
	# Longitudinal shoe-last profile (14 stations from back heel -> midfoot arch -> ball -> rounded toe tip!)
	# Built as closed vertical cross-section rings swept from bottom to top
	var cols: int = 24
	var levels: int = 5 if is_sole else 8
	var rings: Array = []
	var uv_rings: Array = []
	var bw_rings: Array = []

	var shoe_len_back: float = 0.056 * f_sc
	var shoe_len_front: float = 0.205 * f_sc
	var shoe_half_w: float = 0.049 * f_sc

	for ri in range(levels):
		var rt: float = float(ri) / float(levels - 1) # 0 = bottom, 1 = top
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)

		for c in range(cols + 1):
			var uf: float = float(c) / float(cols)
			var ang: float = (uf - 0.5) * TAU
			var sth: float = sin(ang)
			var cth: float = cos(ang)

			# Foot outline in XZ: wider at forefoot ball, narrower at heel & medial arch, rounded toe!
			var z_rel: float = cth * shoe_len_front if cth >= 0.0 else cth * shoe_len_back
			var fwd_norm: float = clampf((z_rel + shoe_len_back) / (shoe_len_back + shoe_len_front), 0.0, 1.0) # 0=heel, 1=toe
			var width_prof: float = lerpf(0.76, 1.06, sin(pow(fwd_norm, 0.72) * PI * 0.86))
			# Subtle medial arch curve (slight left/right foot asymmetry!)
			var arch_indent: float = -0.005 * f_sc * exp(-pow((fwd_norm - 0.42) / 0.16, 2.0)) * maxf(0.0, -sgn * sth)
			var x_rel: float = sth * shoe_half_w * width_prof + (-sgn) * arch_indent
			# Slight natural big-toe offset inward toward midline
			if fwd_norm > 0.70:
				x_rel += (-sgn) * 0.0045 * f_sc * ((fwd_norm - 0.70) / 0.30)

			var y_pos: float
			var inset: float = 1.0
			if is_sole:
				var sole_h: float = lerpf(0.030, 0.020, pow(fwd_norm, 1.4)) * f_sc
				# Subtle upward toe rocker spring at very tip of sneaker sole!
				var rocker: float = 0.008 * f_sc * pow(maxf(0.0, (fwd_norm - 0.75) / 0.25), 2.0)
				y_pos = lerpf(rocker, sole_h + rocker * 0.4, rt)
				# Slight bevel on bottom edge & midsole flare
				inset = lerpf(0.95, 1.02, sin(rt * PI * 0.75))
			else:
				var sole_top: float = lerpf(0.027, 0.018, pow(fwd_norm, 1.4)) * f_sc
				# Sculpted upper height profile: tall heel collar (~9.2cm), dip under ankle bone, vamp rise, sleek low toe box (~4.8cm)!
				var upper_top: float
				if fwd_norm < 0.22:
					upper_top = 0.094 * f_sc
				elif fwd_norm < 0.48:
					var k: float = (fwd_norm - 0.22) / 0.26
					upper_top = lerpf(0.094, 0.088, k) * f_sc - 0.012 * f_sc * sin(k * PI) * absf(sth)
				else:
					var k: float = (fwd_norm - 0.48) / 0.52
					upper_top = lerpf(0.088, 0.044, smoothstep(0.0, 0.85, k)) * f_sc
				y_pos = lerpf(sole_top, upper_top, rt)
				# Smoothly dome/taper inward across toe box & collar top!
				inset = lerpf(0.96, 0.78, pow(rt, 1.45))
				if fwd_norm > 0.60:
					inset *= lerpf(1.0, 0.62, pow(rt, 1.8) * ((fwd_norm - 0.60) / 0.40))

			row_p[c] = Vector3(cx + x_rel * inset, y_pos, cz_ankle + z_rel * inset)
			row_u[c] = Vector2(uf * 2.0, rt)
			row_bw.append(bw_ft)

		rings.append(row_p)
		uv_rings.append(row_u)
		bw_rings.append(row_bw)

	surf.add_loft_rings(rings, uv_rings, bw_rings, true, false, true, true)


# ------------------------------------------------------------------------------
# OPTIONAL BONE-ATTACHED REALISTIC ACCESSORIES (Backpack, Glasses, Headset)
# ------------------------------------------------------------------------------
static func _attach_backpack(skel: Skeleton3D, d: Dictionary, rp: Array[Vector3], color: Color) -> Node3D:
	var att := BoneAttachment3D.new()
	att.name = "BackpackAttachment"
	att.bone_name = "Chest"
	skel.add_child(att)

	var bag_root := Node3D.new()
	bag_root.name = "Backpack"
	att.add_child(bag_root)

	var s_bag := SurfaceData.new()
	var s_zip := SurfaceData.new()
	var chest_y: float = rp[BoneIdx.CHEST].y
	var back_z: float = -(d["chest_d"] * 1.12)

	# Contoured main ergonomic backpack compartment (rounded silhouette, wider at base, curved against back!)
	var cols: int = 24
	var rows: int = 10
	var b_rings: Array = []
	var b_uvs: Array = []
	var b_bws: Array = []
	var bw0: Array = _bw(0, 1.0)
	for ri in range(rows):
		var rt: float = float(ri) / float(rows - 1) # 0 = bottom, 1 = top
		var ly: float = lerpf(-0.24, 0.14, rt)
		var dome: float = sin(clampf(rt * 0.92 + 0.04, 0.02, 0.98) * PI)
		var w: float = lerpf(0.155, 0.125, rt) * pow(dome, 0.35)
		var dep: float = lerpf(0.085, 0.055, rt) * pow(dome, 0.40)
		var row_p := PackedVector3Array()
		var row_u := PackedVector2Array()
		var row_bw: Array = []
		row_p.resize(cols + 1)
		row_u.resize(cols + 1)
		for c in range(cols + 1):
			var uf: float = float(c) / float(cols)
			var ang: float = (uf - 0.5) * TAU
			var sx: float = signf(sin(ang)) * pow(absf(sin(ang)), 0.72)
			var sz: float = signf(cos(ang)) * pow(absf(cos(ang)), 0.75)
			row_p[c] = Vector3(sx * w, ly, back_z - dep + sz * dep)
			row_u[c] = Vector2(uf * 2.0, rt * 2.0)
			row_bw.append(bw0)
		b_rings.append(row_p)
		b_uvs.append(row_u)
		b_bws.append(row_bw)
	s_bag.add_loft_rings(b_rings, b_uvs, b_bws, true, false, true, true)

	# Front zippered outer pocket on backpack
	var pk_pts: Array[Vector3] = [
		Vector3(-0.088, -0.15, back_z - 0.155),
		Vector3(0.0, -0.15, back_z - 0.175),
		Vector3(0.088, -0.15, back_z - 0.155),
	]
	s_bag.add_curved_tube(pk_pts, [0.052, 0.068, 0.052], [0.024, 0.032, 0.024], 10, [bw0, bw0, bw0], Vector3.UP, true, true)

	# Top grab handle + 2 curved Padded Shoulder Straps wrapping over shoulders & under arms!
	var hdl: Array[Vector3] = [
		Vector3(-0.040, 0.125, back_z - 0.055),
		Vector3(0.0, 0.172, back_z - 0.055),
		Vector3(0.040, 0.125, back_z - 0.055),
	]
	s_zip.add_curved_tube(hdl, [0.008, 0.008, 0.008], [0.005, 0.005, 0.005], 6, [bw0, bw0, bw0], Vector3.FORWARD, true, true)

	# Smooth 9-point hugging ergonomic backpack straps conforming closely over shoulders & ribcage!
	var sw: float = d["shoulder_half_w"] * 0.68
	var front_z: float = d["chest_d"] * 1.08
	var side_x: float = d["chest_w"] * 1.03
	for side in [-1.0, 1.0]:
		var st_pts: Array[Vector3] = [
			Vector3(side * 0.082, 0.110, back_z - 0.015),
			Vector3(side * sw * 0.86, 1.402 - chest_y, -0.045),
			Vector3(side * sw * 0.94, 1.404 - chest_y, 0.020),
			Vector3(side * sw * 0.98, 0.115, front_z * 0.82),
			Vector3(side * sw * 1.00, 0.045, front_z * 1.02),
			Vector3(side * side_x * 0.96, -0.045, front_z * 0.85),
			Vector3(side * side_x * 1.01, -0.125, front_z * 0.25),
			Vector3(side * side_x * 0.94, -0.175, -d["chest_d"] * 0.55),
			Vector3(side * 0.125, -0.200, back_z - 0.015),
		]
		var s_rx: Array[float] = [0.016, 0.018, 0.019, 0.019, 0.018, 0.016, 0.014, 0.013, 0.013]
		var s_rz: Array[float] = [0.005, 0.005, 0.005, 0.005, 0.005, 0.0045, 0.0045, 0.0045, 0.0045]
		var s_bw: Array = [bw0, bw0, bw0, bw0, bw0, bw0, bw0, bw0, bw0]
		s_zip.add_curved_tube(st_pts, s_rx, s_rz, 6, s_bw, Vector3.RIGHT, true, true)

	var bmesh := ArrayMesh.new()
	s_bag.commit(bmesh, "BagBody")
	s_zip.commit(bmesh, "BagStraps")

	var mi := MeshInstance3D.new()
	mi.mesh = bmesh
	mi.set_surface_override_material(0, NPCMat.get_cotton_cloth("bag", color, 0.80))
	mi.set_surface_override_material(1, NPCMat.get_accessory_solid("bag_strap", color.darkened(0.42), 0.72, 0.05))
	bag_root.add_child(mi)
	return bag_root


static func _attach_glasses(skel: Skeleton3D, d: Dictionary, rp: Array[Vector3]) -> void:
	var att := BoneAttachment3D.new()
	att.name = "GlassesAttachment"
	att.bone_name = "Head"
	skel.add_child(att)

	var hs: float = d["head_scale"]
	var head_y: float = rp[BoneIdx.HEAD].y
	var eye_ly: float = d["eye_y"] - head_y
	var gz: float = 0.095 * hs
	var s_frame := SurfaceData.new()
	var bw0: Array = _bw(0, 1.0)

	# Sleek modern thin-rim eyeglasses: two rounded-rectangular frames + nose bridge + side temples!
	for side in [-1.0, 1.0]:
		var cx: float = side * 0.0315 * hs
		var rpts: Array[Vector3] = []
		var rx: Array[float] = []
		var rz: Array[float] = []
		var bws: Array = []
		for i in range(17):
			var a: float = float(i) / 16.0 * TAU
			var lx: float = signf(cos(a)) * pow(absf(cos(a)), 0.72) * 0.021 * hs
			var ly: float = signf(sin(a)) * pow(absf(sin(a)), 0.72) * 0.014 * hs
			rpts.append(Vector3(cx + lx, eye_ly + ly, gz))
			rx.append(0.0018 * hs)
			rz.append(0.0018 * hs)
			bws.append(bw0)
		s_frame.add_curved_tube(rpts, rx, rz, 6, bws, Vector3.FORWARD, false, false)

		# Side temple arm extending back to rest over ear!
		var tpts: Array[Vector3] = [
			Vector3(side * 0.052 * hs, eye_ly + 0.004 * hs, gz),
			Vector3(side * 0.075 * hs, eye_ly + 0.005 * hs, 0.040 * hs),
			Vector3(side * 0.077 * hs, eye_ly + 0.004 * hs, -0.012 * hs),
			Vector3(side * 0.073 * hs, eye_ly - 0.014 * hs, -0.026 * hs),
		]
		s_frame.add_curved_tube(tpts, [0.0018 * hs, 0.0018 * hs, 0.0018 * hs, 0.0016 * hs], [0.0022 * hs, 0.0022 * hs, 0.0022 * hs, 0.0018 * hs], 6, [bw0, bw0, bw0, bw0], Vector3.UP, true, true)

	# Nose bridge
	s_frame.add_curved_tube(
		[Vector3(-0.010 * hs, eye_ly + 0.004 * hs, gz), Vector3(0.0, eye_ly + 0.006 * hs, gz + 0.002 * hs), Vector3(0.010 * hs, eye_ly + 0.004 * hs, gz)],
		[0.0016 * hs, 0.0016 * hs, 0.0016 * hs],
		[0.0016 * hs, 0.0016 * hs, 0.0016 * hs],
		6, [bw0, bw0, bw0], Vector3.UP, true, true
	)

	var gmesh := ArrayMesh.new()
	s_frame.commit(gmesh, "GlassesFrame")
	var mi := MeshInstance3D.new()
	mi.mesh = gmesh
	mi.set_surface_override_material(0, NPCMat.get_accessory_solid("glasses", Color(0.08, 0.08, 0.10), 0.22, 0.65))
	att.add_child(mi)


static func _attach_neck_headset(skel: Skeleton3D, d: Dictionary, rp: Array[Vector3]) -> void:
	# Pro Gamer Lokal signature: sleek gaming headset resting around the neck!
	var att := BoneAttachment3D.new()
	att.name = "NeckHeadsetAttachment"
	att.bone_name = "Chest"
	skel.add_child(att)

	var chest_y: float = rp[BoneIdx.CHEST].y
	var base_y: float = 1.425 - chest_y
	var nr: float = d["neck_r"] * 1.42
	var s_hs := SurfaceData.new()
	var s_led := SurfaceData.new()
	var bw0: Array = _bw(0, 1.0)

	# Headband arch curving around back of neck
	var band: Array[Vector3] = []
	var brx: Array[float] = []
	var brz: Array[float] = []
	var bbw: Array = []
	for i in range(15):
		var a: float = lerpf(-0.92, -(TAU - 0.92), float(i) / 14.0)
		band.append(Vector3(sin(a) * nr, base_y + 0.010 * (1.0 - maxf(0.0, cos(a))), cos(a) * nr * 1.05))
		brx.append(0.010)
		brz.append(0.006)
		bbw.append(bw0)
	s_hs.add_curved_tube(band, brx, brz, 8, bbw, Vector3.UP, true, true)

	# Dual cushioned earcups resting on clavicles in front
	for side in [-1.0, 1.0]:
		var ex: float = side * nr * 0.85
		var ez: float = nr * 0.72
		var epts: Array[Vector3] = [
			Vector3(ex - side * 0.018, base_y - 0.015, ez),
			Vector3(ex + side * 0.022, base_y - 0.015, ez),
		]
		s_hs.add_curved_tube(epts, [0.036, 0.034], [0.042, 0.038], 12, [bw0, bw0], Vector3.UP, true, true)
		var lpts: Array[Vector3] = [
			Vector3(ex + side * 0.022, base_y - 0.015, ez),
			Vector3(ex + side * 0.026, base_y - 0.015, ez),
		]
		s_led.add_curved_tube(lpts, [0.018, 0.016], [0.020, 0.018], 10, [bw0, bw0], Vector3.UP, true, true)

	var hmesh := ArrayMesh.new()
	s_hs.commit(hmesh, "HeadsetBody")
	s_led.commit(hmesh, "HeadsetAccent")
	var mi := MeshInstance3D.new()
	mi.mesh = hmesh
	mi.set_surface_override_material(0, NPCMat.get_accessory_solid("hs_matte", Color(0.08, 0.09, 0.11), 0.35, 0.25))
	mi.set_surface_override_material(1, ProcMat.get_solid("npc_hs_rgb", Color(0.14, 0.82, 1.0), 0.2, 0.0, Color(0.14, 0.82, 1.0), 1.6))
	att.add_child(mi)

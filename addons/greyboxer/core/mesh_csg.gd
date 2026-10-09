@tool
class_name GreyboxCSG
extends RefCounted

## 3D BSP boolean engine and architectural wall-chain builder operating directly
## on GreyboxMeshData (preserving quads/n-gons, materials, colors, UVs, and smooth flags).

const EPSILON: float = 0.0005
const WELD_EPSILON: float = 0.0005
const MIN_AREA: float = 1e-6


class CSGPoly extends RefCounted:
	var verts: PackedVector3Array
	var normal: Vector3
	var plane_d: float
	var material_id: int
	var color: Color
	var uv_offset: Vector2
	var uv_scale: Vector2
	var smooth: bool

	func _init(
		p_verts: PackedVector3Array = PackedVector3Array(),
		p_normal: Vector3 = Vector3.UP,
		p_plane_d: float = 0.0,
		p_material_id: int = 0,
		p_color: Color = Color.WHITE,
		p_uv_offset: Vector2 = Vector2.ZERO,
		p_uv_scale: Vector2 = Vector2.ONE,
		p_smooth: bool = false
	) -> void:
		verts = p_verts
		normal = p_normal
		plane_d = p_plane_d
		material_id = p_material_id
		color = p_color
		uv_offset = p_uv_offset
		uv_scale = p_uv_scale
		smooth = p_smooth

	func clone_with_verts(new_verts: PackedVector3Array) -> CSGPoly:
		return CSGPoly.new(
			new_verts,
			normal,
			plane_d,
			material_id,
			color,
			uv_offset,
			uv_scale,
			smooth
		)

	func flip() -> void:
		verts.reverse()
		normal = -normal
		plane_d = -plane_d


class BSPNode extends RefCounted:
	const _COPLANAR: int = 0
	const _FRONT: int = 1
	const _BACK: int = 2
	const _SPANNING: int = 3
	const _EPS: float = 0.0005
	const _MIN_AREA: float = 1e-6

	var has_plane: bool = false
	var plane_normal: Vector3 = Vector3.UP
	var plane_d: float = 0.0
	var polygons: Array[CSGPoly] = []
	var front: BSPNode = null
	var back: BSPNode = null

	func build(polys: Array[CSGPoly]) -> void:
		if polys.is_empty():
			return

		if not has_plane:
			var splitter: CSGPoly = _pick_splitter(polys)
			plane_normal = splitter.normal
			plane_d = splitter.plane_d
			has_plane = true

		var front_list: Array[CSGPoly] = []
		var back_list: Array[CSGPoly] = []

		for p in polys:
			_split_polygon(
				plane_normal,
				plane_d,
				p,
				polygons,
				polygons,
				front_list,
				back_list
			)

		if not front_list.is_empty():
			if front == null:
				front = BSPNode.new()
			front.build(front_list)

		if not back_list.is_empty():
			if back == null:
				back = BSPNode.new()
			back.build(back_list)

	func _pick_splitter(polys: Array[CSGPoly]) -> CSGPoly:
		var count: int = polys.size()
		if count <= 4:
			return polys[0]

		var cand_step: int = maxi(1, count / 6)
		var test_step: int = maxi(1, count / 24)
		var best_poly: CSGPoly = polys[0]
		var best_score: int = 2147483647

		var c_idx: int = 0
		while c_idx < count:
			var cand: CSGPoly = polys[c_idx]
			var f_cnt: int = 0
			var b_cnt: int = 0
			var s_cnt: int = 0
			var t_idx: int = 0
			while t_idx < count:
				var p: CSGPoly = polys[t_idx]
				var p_type: int = _classify_polygon(cand.normal, cand.plane_d, p.verts)
				if p_type == _FRONT:
					f_cnt += 1
				elif p_type == _BACK:
					b_cnt += 1
				elif p_type == _SPANNING:
					s_cnt += 1
				t_idx += test_step
			var score: int = s_cnt * 3 + absi(f_cnt - b_cnt)
			if score < best_score:
				best_score = score
				best_poly = cand
				if score == 0:
					break
			c_idx += cand_step

		return best_poly

	func invert() -> void:
		for p in polygons:
			p.flip()
		plane_normal = -plane_normal
		plane_d = -plane_d
		if front != null:
			front.invert()
		if back != null:
			back.invert()
		var tmp: BSPNode = front
		front = back
		back = tmp

	func clip_polygons(polys: Array[CSGPoly]) -> Array[CSGPoly]:
		if not has_plane:
			return polys.duplicate()

		var front_list: Array[CSGPoly] = []
		var back_list: Array[CSGPoly] = []

		for p in polys:
			_split_polygon(
				plane_normal,
				plane_d,
				p,
				front_list,
				back_list,
				front_list,
				back_list
			)

		if front != null:
			front_list = front.clip_polygons(front_list)
		if back != null:
			back_list = back.clip_polygons(back_list)
		else:
			back_list.clear()

		front_list.append_array(back_list)
		return front_list

	func clip_to(other: BSPNode) -> void:
		polygons = other.clip_polygons(polygons)
		if front != null:
			front.clip_to(other)
		if back != null:
			back.clip_to(other)

	func all_polygons() -> Array[CSGPoly]:
		var result: Array[CSGPoly] = []
		_collect_polygons(result)
		return result

	func _collect_polygons(out: Array[CSGPoly]) -> void:
		out.append_array(polygons)
		if front != null:
			front._collect_polygons(out)
		if back != null:
			back._collect_polygons(out)

	static func _classify_polygon(p_normal: Vector3, p_d: float, verts: PackedVector3Array) -> int:
		var poly_type: int = _COPLANAR
		for v in verts:
			var t: float = p_normal.dot(v) - p_d
			if t < -_EPS:
				poly_type |= _BACK
			elif t > _EPS:
				poly_type |= _FRONT
			if poly_type == _SPANNING:
				return _SPANNING
		return poly_type

	static func _split_polygon(
		p_normal: Vector3,
		p_d: float,
		poly: CSGPoly,
		coplanar_front: Array[CSGPoly],
		coplanar_back: Array[CSGPoly],
		out_front: Array[CSGPoly],
		out_back: Array[CSGPoly]
	) -> void:
		var verts: PackedVector3Array = poly.verts
		var n: int = verts.size()
		if n < 3:
			return

		var types: PackedInt32Array = PackedInt32Array()
		types.resize(n)
		var poly_type: int = _COPLANAR

		for i in range(n):
			var t: float = p_normal.dot(verts[i]) - p_d
			var v_type: int = _COPLANAR
			if t < -_EPS:
				v_type = _BACK
			elif t > _EPS:
				v_type = _FRONT
			types[i] = v_type
			poly_type |= v_type

		match poly_type:
			_COPLANAR:
				if p_normal.dot(poly.normal) > 0.0:
					coplanar_front.append(poly)
				else:
					coplanar_back.append(poly)
			_FRONT:
				out_front.append(poly)
			_BACK:
				out_back.append(poly)
			_SPANNING:
				var f_verts: PackedVector3Array = PackedVector3Array()
				var b_verts: PackedVector3Array = PackedVector3Array()
				for i in range(n):
					var j: int = (i + 1) % n
					var ti: int = types[i]
					var tj: int = types[j]
					var vi: Vector3 = verts[i]
					var vj: Vector3 = verts[j]

					if ti != _BACK:
						_append_pt(f_verts, vi)
					if ti != _FRONT:
						_append_pt(b_verts, vi)
					if (ti | tj) == _SPANNING:
						var denom: float = p_normal.dot(vj - vi)
						if absf(denom) > 1e-8:
							var alpha: float = clampf((p_d - p_normal.dot(vi)) / denom, 0.0, 1.0)
							var mid: Vector3 = vi.lerp(vj, alpha)
							_append_pt(f_verts, mid)
							_append_pt(b_verts, mid)

				_close_ring(f_verts)
				_close_ring(b_verts)

				if _valid_verts(f_verts):
					out_front.append(poly.clone_with_verts(f_verts))
				if _valid_verts(b_verts):
					out_back.append(poly.clone_with_verts(b_verts))

	static func _append_pt(arr: PackedVector3Array, pt: Vector3) -> void:
		if arr.is_empty() or arr[arr.size() - 1].distance_squared_to(pt) > 1e-10:
			arr.append(pt)

	static func _close_ring(arr: PackedVector3Array) -> void:
		while arr.size() > 1 and arr[0].distance_squared_to(arr[arr.size() - 1]) <= 1e-10:
			arr.remove_at(arr.size() - 1)

	static func _valid_verts(verts: PackedVector3Array) -> bool:
		var n: int = verts.size()
		if n < 3:
			return false
		var area_vec: Vector3 = Vector3.ZERO
		var origin: Vector3 = verts[0]
		for i in range(1, n - 1):
			area_vec += (verts[i] - origin).cross(verts[i + 1] - origin)
		return area_vec.length() * 0.5 >= _MIN_AREA


## Subtracts cutter (transformed by cutter_xform) from target using 3D BSP clipping.
## Preserves target exterior faces and flips cutter interior faces into the cut cavity.
## If cut_material_id >= 0, assigns it to interior cut faces; otherwise keeps cutter's materials.
static func subtract(
	target: GreyboxMeshData,
	cutter: GreyboxMeshData,
	cutter_xform: Transform3D = Transform3D.IDENTITY,
	cut_material_id: int = -1
) -> GreyboxMeshData:
	if target == null or target.get_face_count() == 0:
		return GreyboxMeshData.new()
	if cutter == null or cutter.get_face_count() == 0:
		return target.clone()

	var target_polys: Array[CSGPoly] = _mesh_data_to_polys(target, Transform3D.IDENTITY, false)
	if target_polys.is_empty():
		return GreyboxMeshData.new()

	var flip_cutter: bool = cutter_xform.basis.determinant() < 0.0
	var cutter_polys: Array[CSGPoly] = _mesh_data_to_polys(cutter, cutter_xform, flip_cutter)
	if cutter_polys.is_empty():
		return target.clone()

	var target_aabb: AABB = _polys_aabb(target_polys).grow(EPSILON * 2.0)
	var cutter_aabb: AABB = _polys_aabb(cutter_polys).grow(EPSILON * 2.0)
	if not target_aabb.intersects(cutter_aabb):
		return target.clone()

	var a: BSPNode = BSPNode.new()
	a.build(target_polys)
	var b: BSPNode = BSPNode.new()
	b.build(cutter_polys)

	a.invert()
	a.clip_to(b)
	b.clip_to(a)
	b.invert()
	b.clip_to(a)
	b.invert()

	var result_polys: Array[CSGPoly] = []
	for p in a.all_polygons():
		p.flip()
		result_polys.append(p)

	for p in b.all_polygons():
		p.flip()
		if cut_material_id >= 0:
			p.material_id = cut_material_id
		result_polys.append(p)

	return _polys_to_mesh_data(result_polys)


## Computes the boolean union of mesh_a and mesh_b (transformed by b_xform).
static func union(
	mesh_a: GreyboxMeshData,
	mesh_b: GreyboxMeshData,
	b_xform: Transform3D = Transform3D.IDENTITY
) -> GreyboxMeshData:
	var has_a: bool = mesh_a != null and mesh_a.get_face_count() > 0
	var has_b: bool = mesh_b != null and mesh_b.get_face_count() > 0
	if not has_a and not has_b:
		return GreyboxMeshData.new()
	if not has_a:
		var flip_b_only: bool = b_xform.basis.determinant() < 0.0
		return _polys_to_mesh_data(_mesh_data_to_polys(mesh_b, b_xform, flip_b_only))
	if not has_b:
		return mesh_a.clone()

	var a_polys: Array[CSGPoly] = _mesh_data_to_polys(mesh_a, Transform3D.IDENTITY, false)
	var flip_b: bool = b_xform.basis.determinant() < 0.0
	var b_polys: Array[CSGPoly] = _mesh_data_to_polys(mesh_b, b_xform, flip_b)

	if a_polys.is_empty():
		return _polys_to_mesh_data(b_polys)
	if b_polys.is_empty():
		return mesh_a.clone()

	var aabb_a: AABB = _polys_aabb(a_polys).grow(EPSILON * 2.0)
	var aabb_b: AABB = _polys_aabb(b_polys).grow(EPSILON * 2.0)
	if not aabb_a.intersects(aabb_b):
		var combined: Array[CSGPoly] = []
		combined.append_array(a_polys)
		combined.append_array(b_polys)
		return _polys_to_mesh_data(combined)

	var a: BSPNode = BSPNode.new()
	a.build(a_polys)
	var b: BSPNode = BSPNode.new()
	b.build(b_polys)

	a.clip_to(b)
	b.clip_to(a)
	b.invert()
	b.clip_to(a)
	b.invert()

	var result_polys: Array[CSGPoly] = a.all_polygons()
	result_polys.append_array(b.all_polygons())
	return _polys_to_mesh_data(result_polys)


## Builds an axis-aligned box GreyboxMeshData between min_pt and max_pt with CCW outward winding.
static func create_box_at(min_pt: Vector3, max_pt: Vector3, material_id: int = 0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	var lo: Vector3 = min_pt.min(max_pt)
	var hi: Vector3 = min_pt.max(max_pt)

	if (hi.x - lo.x) < 1e-6 or (hi.y - lo.y) < 1e-6 or (hi.z - lo.z) < 1e-6:
		return md

	var v0: int = md.add_vertex(Vector3(lo.x, lo.y, hi.z))
	var v1: int = md.add_vertex(Vector3(hi.x, lo.y, hi.z))
	var v2: int = md.add_vertex(Vector3(hi.x, lo.y, lo.z))
	var v3: int = md.add_vertex(Vector3(lo.x, lo.y, lo.z))

	var v4: int = md.add_vertex(Vector3(lo.x, hi.y, hi.z))
	var v5: int = md.add_vertex(Vector3(hi.x, hi.y, hi.z))
	var v6: int = md.add_vertex(Vector3(hi.x, hi.y, lo.z))
	var v7: int = md.add_vertex(Vector3(lo.x, hi.y, lo.z))

	md.add_face(PackedInt32Array([v0, v1, v5, v4]), material_id) # +Z Front
	md.add_face(PackedInt32Array([v2, v3, v7, v6]), material_id) # -Z Back
	md.add_face(PackedInt32Array([v0, v4, v7, v3]), material_id) # -X Left
	md.add_face(PackedInt32Array([v1, v2, v6, v5]), material_id) # +X Right
	md.add_face(PackedInt32Array([v4, v5, v6, v7]), material_id) # +Y Top
	md.add_face(PackedInt32Array([v0, v3, v2, v1]), material_id) # -Y Bottom

	return md


## Builds a closed 3D prism from a 2D footprint in (X, Z) extruded along Y from 0 to depth.
## Supports clockwise or counter-clockwise input, positive or negative depth, and both convex and concave polygons.
static func create_polygon_prism(points_2d: PackedVector2Array, depth: float, material_id: int = 0) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	if points_2d.size() < 3 or absf(depth) <= 1e-5:
		return md

	var pts: PackedVector2Array = PackedVector2Array()
	for p in points_2d:
		if pts.is_empty() or pts[pts.size() - 1].distance_squared_to(p) > 1e-10:
			pts.append(p)
	while pts.size() > 1 and pts[0].distance_squared_to(pts[pts.size() - 1]) <= 1e-10:
		pts.remove_at(pts.size() - 1)

	var n: int = pts.size()
	if n < 3:
		return md

	# Compute 2D shoelace signed area. In (X, Z) -> (x, y, z), negative 2D area produces +Y CCW outward winding.
	var signed_area: float = 0.0
	for i in range(n):
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % n]
		signed_area += p0.x * p1.y - p1.x * p0.y
	signed_area *= 0.5
	if absf(signed_area) < 1e-6:
		return md

	if signed_area > 0.0:
		pts.reverse()

	var is_convex: bool = true
	for i in range(n):
		var e1: Vector2 = pts[(i + 1) % n] - pts[i]
		var e2: Vector2 = pts[(i + 2) % n] - pts[(i + 1) % n]
		if e1.x * e2.y - e1.y * e2.x > 1e-5:
			is_convex = false
			break

	var y_lo: float = minf(0.0, depth)
	var y_hi: float = maxf(0.0, depth)
	var bot: PackedInt32Array = PackedInt32Array()
	var top: PackedInt32Array = PackedInt32Array()
	bot.resize(n)
	top.resize(n)
	for i in range(n):
		bot[i] = md.add_vertex(Vector3(pts[i].x, y_lo, pts[i].y))
		top[i] = md.add_vertex(Vector3(pts[i].x, y_hi, pts[i].y))

	if is_convex:
		md.add_face(top, material_id)
		var bot_rev: PackedInt32Array = top.duplicate()
		for i in range(n):
			bot_rev[i] = bot[n - 1 - i]
		md.add_face(bot_rev, material_id)
	else:
		var tris: PackedInt32Array = Geometry2D.triangulate_polygon(pts)
		if tris.is_empty():
			return GreyboxMeshData.new()
		var tri_count: int = tris.size() / 3
		for t in range(tri_count):
			var i0: int = tris[t * 3]
			var i1: int = tris[t * 3 + 1]
			var i2: int = tris[t * 3 + 2]
			var v0: Vector3 = md.vertices[top[i0]]
			var v1: Vector3 = md.vertices[top[i1]]
			var v2: Vector3 = md.vertices[top[i2]]
			if (v1 - v0).cross(v2 - v0).y < 0.0:
				var tmp: int = i1
				i1 = i2
				i2 = tmp
			md.add_face(PackedInt32Array([top[i0], top[i1], top[i2]]), material_id)
			md.add_face(PackedInt32Array([bot[i0], bot[i2], bot[i1]]), material_id)

	for i in range(n):
		var nxt: int = (i + 1) % n
		md.add_face(PackedInt32Array([bot[i], bot[nxt], top[nxt], top[i]]), material_id)

	return md


## Builds a solid arch-profile prism in (X, Z) extruded along Y = [0, depth_height].
## Footprint spans X in [-width/2, +width/2] and Z in [-length_z/2, +length_z/2] with semicircular crown at -Z.
static func create_arch_prism(
	width: float,
	depth_height: float,
	length_z: float,
	segments: int = 12,
	material_id: int = 0
) -> GreyboxMeshData:
	if width <= 1e-5 or length_z <= 1e-5 or absf(depth_height) <= 1e-5:
		return GreyboxMeshData.new()

	var segs: int = maxi(3, segments)
	var half_w: float = width * 0.5
	var half_l: float = length_z * 0.5
	var arch_r: float = minf(half_w, length_z)
	var z_bot: float = half_l
	var z_top: float = -half_l
	var z_spring: float = z_top + arch_r

	var pts_2d: PackedVector2Array = PackedVector2Array()
	pts_2d.append(Vector2(-half_w, z_bot))
	pts_2d.append(Vector2(half_w, z_bot))
	if z_bot - z_spring > 1e-4:
		pts_2d.append(Vector2(half_w, z_spring))

	for i in range(segs + 1):
		if i == 0 and z_bot - z_spring > 1e-4:
			continue
		if i == segs and z_bot - z_spring > 1e-4:
			continue
		var theta: float = PI * float(i) / float(segs)
		var px: float = cos(theta) * half_w
		var pz: float = z_spring - sin(theta) * arch_r
		pts_2d.append(Vector2(px, pz))

	if z_bot - z_spring > 1e-4:
		pts_2d.append(Vector2(-half_w, z_spring))

	return create_polygon_prism(pts_2d, depth_height, material_id)


## Generates clean mitered wall geometry along a 3D polyline with optional per-point heights.
## Produces side walls, sloped/flat top cap, bottom cap, and end caps when open.
static func create_wall_chain(
	points: PackedVector3Array,
	height: float = 3.0,
	thickness: float = 0.25,
	closed: bool = false,
	material_id: int = 1,
	point_heights: PackedFloat32Array = PackedFloat32Array()
) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	if points.size() < 2 or thickness <= 1e-5:
		return md

	var pts: Array[Vector3] = []
	var heights: Array[float] = []
	var use_per_point_h: bool = point_heights.size() == points.size()

	for i in range(points.size()):
		var p: Vector3 = points[i]
		var h: float = point_heights[i] if use_per_point_h else height
		if h <= 1e-5:
			h = maxf(0.01, height)
		if pts.is_empty():
			pts.append(p)
			heights.append(h)
		else:
			var prev_xz: Vector2 = Vector2(pts[-1].x, pts[-1].z)
			var cur_xz: Vector2 = Vector2(p.x, p.z)
			if prev_xz.distance_to(cur_xz) > 1e-4:
				pts.append(p)
				heights.append(h)

	if closed and pts.size() >= 3:
		var first_xz: Vector2 = Vector2(pts[0].x, pts[0].z)
		var last_xz: Vector2 = Vector2(pts[-1].x, pts[-1].z)
		if first_xz.distance_to(last_xz) <= 1e-4:
			pts.pop_back()
			heights.pop_back()

	var n: int = pts.size()
	if n < 2:
		return md
	var is_closed: bool = closed and n >= 3
	var half_t: float = thickness * 0.5

	# Compute XZ unit direction and right-hand normal for each segment
	var seg_count: int = n if is_closed else n - 1
	var seg_dirs: Array[Vector3] = []
	var seg_rights: Array[Vector3] = []
	seg_dirs.resize(seg_count)
	seg_rights.resize(seg_count)

	for s in range(seg_count):
		var p0: Vector3 = pts[s]
		var p1: Vector3 = pts[(s + 1) % n]
		var d: Vector3 = Vector3(p1.x - p0.x, 0.0, p1.z - p0.z).normalized()
		seg_dirs[s] = d
		seg_rights[s] = d.cross(Vector3.UP).normalized()

	# Compute mitered left/right bottom & top vertices per polyline point
	var l_bot: PackedInt32Array = PackedInt32Array()
	var r_bot: PackedInt32Array = PackedInt32Array()
	var l_top: PackedInt32Array = PackedInt32Array()
	var r_top: PackedInt32Array = PackedInt32Array()
	l_bot.resize(n)
	r_bot.resize(n)
	l_top.resize(n)
	r_top.resize(n)

	for i in range(n):
		var offset_right: Vector3
		if not is_closed and i == 0:
			offset_right = seg_rights[0] * half_t
		elif not is_closed and i == n - 1:
			offset_right = seg_rights[seg_count - 1] * half_t
		else:
			var prev_s: int = (i - 1 + seg_count) % seg_count
			var next_s: int = i % seg_count
			var r_in: Vector3 = seg_rights[prev_s]
			var r_out: Vector3 = seg_rights[next_s]
			var bisector: Vector3 = r_in + r_out
			if bisector.length_squared() < 1e-6:
				offset_right = r_out * half_t
			else:
				var miter_dir: Vector3 = bisector.normalized()
				var denom: float = miter_dir.dot(r_out)
				# Clamp sharp miter corners so spikes never exceed 3x half-thickness
				var clamped_denom: float = maxf(denom, 1.0 / 3.0)
				offset_right = miter_dir * (half_t / clamped_denom)

		var base_p: Vector3 = pts[i]
		var top_p: Vector3 = base_p + Vector3.UP * heights[i]
		l_bot[i] = md.add_vertex(base_p - offset_right)
		r_bot[i] = md.add_vertex(base_p + offset_right)
		l_top[i] = md.add_vertex(top_p - offset_right)
		r_top[i] = md.add_vertex(top_p + offset_right)

	# Emit segment side walls, top cap, and bottom cap
	for s in range(seg_count):
		var i0: int = s
		var i1: int = (s + 1) % n

		# Right wall (+right outward) and Left wall (-right outward)
		md.add_face(PackedInt32Array([r_bot[i0], r_bot[i1], r_top[i1], r_top[i0]]), material_id)
		md.add_face(PackedInt32Array([l_bot[i1], l_bot[i0], l_top[i0], l_top[i1]]), material_id)

		# Top cap (+Y outward) - split into triangles only if non-planar (e.g. sloped mitered roof)
		_add_quad_or_split(md, r_top[i0], r_top[i1], l_top[i1], l_top[i0], material_id)
		# Bottom cap (-Y outward)
		_add_quad_or_split(md, l_bot[i0], l_bot[i1], r_bot[i1], r_bot[i0], material_id)

	# Start and end caps for open chains
	if not is_closed:
		md.add_face(PackedInt32Array([l_bot[0], r_bot[0], r_top[0], l_top[0]]), material_id)
		var last: int = n - 1
		md.add_face(PackedInt32Array([r_bot[last], l_bot[last], l_top[last], r_top[last]]), material_id)

	return md


static func _add_quad_or_split(
	md: GreyboxMeshData,
	i0: int,
	i1: int,
	i2: int,
	i3: int,
	material_id: int
) -> void:
	var p0: Vector3 = md.vertices[i0]
	var p1: Vector3 = md.vertices[i1]
	var p2: Vector3 = md.vertices[i2]
	var p3: Vector3 = md.vertices[i3]
	var cross: Vector3 = (p1 - p0).cross(p2 - p0)
	if cross.length_squared() > 1e-8:
		var n: Vector3 = cross.normalized()
		if absf(n.dot(p3 - p0)) > 1e-4:
			md.add_face(PackedInt32Array([i0, i1, i2]), material_id)
			md.add_face(PackedInt32Array([i0, i2, i3]), material_id)
			return
	md.add_face(PackedInt32Array([i0, i1, i2, i3]), material_id)


# ----------------- Internal BSP Helpers -----------------


static func _append_unique_pt(arr: PackedVector3Array, pt: Vector3) -> void:
	if arr.is_empty() or arr[arr.size() - 1].distance_squared_to(pt) > 1e-10:
		arr.append(pt)


static func _finalize_ring(arr: PackedVector3Array) -> void:
	while arr.size() > 1 and arr[0].distance_squared_to(arr[arr.size() - 1]) <= 1e-10:
		arr.remove_at(arr.size() - 1)


static func _compute_newell_normal(verts: PackedVector3Array) -> Vector3:
	var n: int = verts.size()
	if n < 3:
		return Vector3.ZERO
	var normal: Vector3 = Vector3.ZERO
	for i in range(n):
		var v0: Vector3 = verts[i]
		var v1: Vector3 = verts[(i + 1) % n]
		normal.x += (v0.y - v1.y) * (v0.z + v1.z)
		normal.y += (v0.z - v1.z) * (v0.x + v1.x)
		normal.z += (v0.x - v1.x) * (v0.y + v1.y)
	var len_sq: float = normal.length_squared()
	if len_sq > 1e-12:
		return normal / sqrt(len_sq)
	var cross: Vector3 = (verts[1] - verts[0]).cross(verts[2] - verts[0])
	if cross.length_squared() > 1e-12:
		return cross.normalized()
	return Vector3.ZERO


static func _compute_polygon_area(verts: PackedVector3Array) -> float:
	var n: int = verts.size()
	if n < 3:
		return 0.0
	var area_vec: Vector3 = Vector3.ZERO
	var origin: Vector3 = verts[0]
	for i in range(1, n - 1):
		area_vec += (verts[i] - origin).cross(verts[i + 1] - origin)
	return area_vec.length() * 0.5


static func _is_valid_poly(verts: PackedVector3Array) -> bool:
	return verts.size() >= 3 and _compute_polygon_area(verts) >= MIN_AREA


static func _is_planar_and_convex(verts: PackedVector3Array, normal: Vector3, plane_d: float) -> bool:
	var n: int = verts.size()
	if n == 3:
		return true
	for i in range(n):
		if absf(normal.dot(verts[i]) - plane_d) > EPSILON:
			return false
		var e1: Vector3 = verts[(i + 1) % n] - verts[i]
		var e2: Vector3 = verts[(i + 2) % n] - verts[(i + 1) % n]
		if e1.cross(e2).dot(normal) < -1e-5:
			return false
	return true


static func _mesh_data_to_polys(
	md: GreyboxMeshData,
	xform: Transform3D,
	flip_winding: bool
) -> Array[CSGPoly]:
	var polys: Array[CSGPoly] = []
	var face_count: int = md.get_face_count()
	for f_idx in range(face_count):
		var indices: PackedInt32Array = md.get_face_indices(f_idx)
		if indices.size() < 3:
			continue

		var f_dict: Dictionary = md.faces[f_idx]
		var mat_id: int = f_dict.get("material_id", 0)
		var col: Color = f_dict.get("color", Color.WHITE)
		var uv_off: Vector2 = f_dict.get("uv_offset", Vector2.ZERO)
		var uv_scl: Vector2 = f_dict.get("uv_scale", Vector2.ONE)
		var smooth: bool = f_dict.get("smooth", false)

		var pts: PackedVector3Array = PackedVector3Array()
		for idx in indices:
			if idx >= 0 and idx < md.vertices.size():
				_append_unique_pt(pts, xform * md.vertices[idx])
		_finalize_ring(pts)

		if flip_winding:
			pts.reverse()

		if not _is_valid_poly(pts):
			continue

		var normal: Vector3 = _compute_newell_normal(pts)
		if normal.is_zero_approx():
			continue
		var plane_d: float = normal.dot(pts[0])

		if _is_planar_and_convex(pts, normal, plane_d):
			polys.append(CSGPoly.new(pts, normal, plane_d, mat_id, col, uv_off, uv_scl, smooth))
		else:
			# Triangulate non-convex or non-planar n-gons so BSP plane splitting stays exact
			var tris: PackedInt32Array = md.get_face_triangles(f_idx)
			var tri_count: int = tris.size() / 3
			for t in range(tri_count):
				var i0: int = tris[t * 3]
				var i1: int = tris[t * 3 + 2] if flip_winding else tris[t * 3 + 1]
				var i2: int = tris[t * 3 + 1] if flip_winding else tris[t * 3 + 2]
				var tri_pts: PackedVector3Array = PackedVector3Array([
					xform * md.vertices[i0],
					xform * md.vertices[i1],
					xform * md.vertices[i2]
				])
				if not _is_valid_poly(tri_pts):
					continue
				var tri_n: Vector3 = _compute_newell_normal(tri_pts)
				if tri_n.is_zero_approx():
					continue
				polys.append(CSGPoly.new(tri_pts, tri_n, tri_n.dot(tri_pts[0]), mat_id, col, uv_off, uv_scl, smooth))

	return polys


static func _polys_aabb(polys: Array[CSGPoly]) -> AABB:
	var initialized: bool = false
	var aabb: AABB = AABB()
	for p in polys:
		for v in p.verts:
			if not initialized:
				aabb = AABB(v, Vector3.ZERO)
				initialized = true
			else:
				aabb = aabb.expand(v)
	return aabb


static func _polys_to_mesh_data(polys: Array[CSGPoly]) -> GreyboxMeshData:
	var md: GreyboxMeshData = GreyboxMeshData.new()
	if polys.is_empty():
		return md

	var cell_size: float = WELD_EPSILON * 4.0
	var weld_sq: float = WELD_EPSILON * WELD_EPSILON
	var spatial_hash: Dictionary = {}

	for p in polys:
		if not _is_valid_poly(p.verts):
			continue

		var raw_indices: PackedInt32Array = PackedInt32Array()
		for v in p.verts:
			var v_idx: int = _get_or_add_welded_vertex(md, v, cell_size, weld_sq, spatial_hash)
			if raw_indices.is_empty() or raw_indices[raw_indices.size() - 1] != v_idx:
				raw_indices.append(v_idx)

		while raw_indices.size() > 1 and raw_indices[0] == raw_indices[raw_indices.size() - 1]:
			raw_indices.remove_at(raw_indices.size() - 1)

		if raw_indices.size() < 3:
			continue

		var welded_pts: PackedVector3Array = PackedVector3Array()
		welded_pts.resize(raw_indices.size())
		for i in range(raw_indices.size()):
			welded_pts[i] = md.vertices[raw_indices[i]]

		if _compute_polygon_area(welded_pts) < MIN_AREA:
			continue

		var f_idx: int = md.add_face(raw_indices, p.material_id, p.color, p.smooth)
		md.faces[f_idx]["uv_offset"] = p.uv_offset
		md.faces[f_idx]["uv_scale"] = p.uv_scale

	md.clean_orphaned_vertices()
	return md


static func _get_or_add_welded_vertex(
	md: GreyboxMeshData,
	v: Vector3,
	cell_size: float,
	weld_sq: float,
	spatial_hash: Dictionary
) -> int:
	var cx: int = floori(v.x / cell_size)
	var cy: int = floori(v.y / cell_size)
	var cz: int = floori(v.z / cell_size)

	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				var key: Vector3i = Vector3i(cx + dx, cy + dy, cz + dz)
				if spatial_hash.has(key):
					var bucket: Array = spatial_hash[key]
					for existing_idx in bucket:
						if md.vertices[existing_idx].distance_squared_to(v) <= weld_sq:
							return existing_idx

	var new_idx: int = md.add_vertex(v)
	var home_key: Vector3i = Vector3i(cx, cy, cz)
	if not spatial_hash.has(home_key):
		spatial_hash[home_key] = []
	spatial_hash[home_key].append(new_idx)
	return new_idx

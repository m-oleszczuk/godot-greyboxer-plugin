@tool
class_name GreyboxMeshOperations
extends RefCounted

## Mesh modeling operations: Extrude, Inset, Bevel, Subdivide, Flip, Delete, Weld.
## Designed for instant responsive greyboxing workflows.

## Extrudes a single face along its normal (or custom direction) by distance.
## Returns the new cap face index.
static func extrude_face(mesh_data: GreyboxMeshData, face_idx: int, distance: float, direction: Vector3 = Vector3.ZERO) -> int:
	if face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return -1
	
	var orig_indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	var n_verts: int = orig_indices.size()
	if n_verts < 3:
		return -1
	
	var normal: Vector3 = mesh_data.get_face_normal(face_idx)
	var dir: Vector3 = normal if direction.is_zero_approx() else direction.normalized()
	var offset: Vector3 = dir * distance
	
	var mat_id: int = mesh_data.get_face_material(face_idx)
	var col: Color = mesh_data.get_face_color(face_idx)
	var smooth: bool = mesh_data.faces[face_idx].get("smooth", false)
	
	# Create new cap vertices
	var new_cap_indices: PackedInt32Array = PackedInt32Array()
	for i in range(n_verts):
		var old_pos: Vector3 = mesh_data.vertices[orig_indices[i]]
		var new_pos: Vector3 = old_pos + offset
		var new_v_idx: int = mesh_data.add_vertex(new_pos)
		new_cap_indices.append(new_v_idx)
	
	# Create side quad faces
	for i in range(n_verts):
		var a: int = orig_indices[i]
		var b: int = orig_indices[(i + 1) % n_verts]
		var new_a: int = new_cap_indices[i]
		var new_b: int = new_cap_indices[(i + 1) % n_verts]
		
		# Quad connecting [a, b, new_b, new_a]
		mesh_data.add_face(PackedInt32Array([a, b, new_b, new_a]), mat_id, col, smooth)
	
	# Update the original face to become the extruded cap face
	mesh_data.set_face_indices(face_idx, new_cap_indices)
	return face_idx

## Extrudes multiple faces as a unified region along per-vertex averaged normals.
## Boundary edges (belonging to a single selected face) get side quads; shared internal edges do not.
## Returns the extruded cap face indices.
static func extrude_faces(mesh_data: GreyboxMeshData, face_indices: Array[int], distance: float) -> Array[int]:
	if mesh_data == null or face_indices.is_empty():
		return []
	
	var valid_faces: Array[int] = []
	var selected_set: Dictionary = {}
	var face_count: int = mesh_data.get_face_count()
	for f_idx in face_indices:
		if f_idx >= 0 and f_idx < face_count and not selected_set.has(f_idx):
			if mesh_data.get_face_indices(f_idx).size() >= 3:
				selected_set[f_idx] = true
				valid_faces.append(f_idx)
	
	if valid_faces.is_empty():
		return []
	if valid_faces.size() == 1:
		var cap: int = extrude_face(mesh_data, valid_faces[0], distance)
		return [cap] if cap >= 0 else []
	
	# Accumulate normals per vertex across selected faces and count edge occurrences
	var vert_normal_sum: Dictionary = {}
	var vert_fallback_norm: Dictionary = {}
	var edge_counts: Dictionary = {}
	var edge_data: Dictionary = {}
	
	for f_idx in valid_faces:
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var f_norm: Vector3 = mesh_data.get_face_normal(f_idx)
		var mat_id: int = mesh_data.get_face_material(f_idx)
		var col: Color = mesh_data.get_face_color(f_idx)
		var smooth: bool = mesh_data.faces[f_idx].get("smooth", false)
		var n: int = indices.size()
		
		for i in range(n):
			var a: int = indices[i]
			var b: int = indices[(i + 1) % n]
			
			vert_normal_sum[a] = vert_normal_sum.get(a, Vector3.ZERO) + f_norm
			if not vert_fallback_norm.has(a):
				vert_fallback_norm[a] = f_norm
			
			var e_key: Vector2i = Vector2i(mini(a, b), maxi(a, b))
			edge_counts[e_key] = edge_counts.get(e_key, 0) + 1
			if not edge_data.has(e_key):
				edge_data[e_key] = {
					"a": a,
					"b": b,
					"mat_id": mat_id,
					"col": col,
					"smooth": smooth
				}
	
	# Create shared cap vertices for all vertices in the selected faces
	var new_vert_map: Dictionary = {}
	for old_v in vert_normal_sum.keys():
		var avg_norm: Vector3 = vert_normal_sum[old_v]
		if avg_norm.length_squared() > 0.000001:
			avg_norm = avg_norm.normalized()
		else:
			avg_norm = vert_fallback_norm.get(old_v, Vector3.UP)
		var new_pos: Vector3 = mesh_data.vertices[old_v] + avg_norm * distance
		new_vert_map[old_v] = mesh_data.add_vertex(new_pos)
	
	# Add side quads only on boundary edges (edges belonging to 1 selected face)
	for e_key in edge_counts.keys():
		if edge_counts[e_key] == 1:
			var info: Dictionary = edge_data[e_key]
			var a: int = info["a"]
			var b: int = info["b"]
			var new_a: int = new_vert_map[a]
			var new_b: int = new_vert_map[b]
			mesh_data.add_face(PackedInt32Array([a, b, new_b, new_a]), info["mat_id"], info["col"], info["smooth"])
	
	# Update selected faces in-place to use the new cap vertices
	for f_idx in valid_faces:
		var old_indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var cap_indices: PackedInt32Array = PackedInt32Array()
		cap_indices.resize(old_indices.size())
		for i in range(old_indices.size()):
			cap_indices[i] = new_vert_map[old_indices[i]]
		mesh_data.set_face_indices(f_idx, cap_indices)
	
	mesh_data.clean_orphaned_vertices()
	return valid_faces

## Insets a face inward by a uniform 2D mitered thickness, creating an outer border and inner face.
## Preserves material_id, color, smooth, uv_offset, and uv_scale. Returns the inner face index.
static func inset_face(mesh_data: GreyboxMeshData, face_idx: int, inset_amount: float) -> int:
	if mesh_data == null or face_idx < 0 or face_idx >= mesh_data.get_face_count() or inset_amount <= 1e-5:
		return -1

	var orig_indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	var n_verts: int = orig_indices.size()
	if n_verts < 3:
		return -1

	var normal: Vector3 = mesh_data.get_face_normal(face_idx)
	var center: Vector3 = mesh_data.get_face_center(face_idx)
	var tangent: Vector3 = Vector3.UP.cross(normal)
	if tangent.length_squared() < 0.001:
		tangent = Vector3.RIGHT.cross(normal)
	tangent = tangent.normalized()
	var bitangent: Vector3 = normal.cross(tangent).normalized()

	var pts_2d: PackedVector2Array = PackedVector2Array()
	pts_2d.resize(n_verts)
	var min_u: float = INF
	var max_u: float = -INF
	var min_v: float = INF
	var max_v: float = -INF

	for i in range(n_verts):
		var diff: Vector3 = mesh_data.vertices[orig_indices[i]] - center
		var p2: Vector2 = Vector2(diff.dot(tangent), diff.dot(bitangent))
		pts_2d[i] = p2
		min_u = minf(min_u, p2.x)
		max_u = maxf(max_u, p2.x)
		min_v = minf(min_v, p2.y)
		max_v = maxf(max_v, p2.y)

	# Compute inward unit perpendicular in the face plane for each edge (normal.cross(edge_dir))
	var edge_normals_2d: PackedVector2Array = PackedVector2Array()
	edge_normals_2d.resize(n_verts)
	for i in range(n_verts):
		var p0: Vector3 = mesh_data.vertices[orig_indices[i]]
		var p1: Vector3 = mesh_data.vertices[orig_indices[(i + 1) % n_verts]]
		var edge_vec: Vector3 = p1 - p0
		if edge_vec.length_squared() > 1e-10:
			var inward_3d: Vector3 = normal.cross(edge_vec.normalized())
			var n2: Vector2 = Vector2(inward_3d.dot(tangent), inward_3d.dot(bitangent))
			edge_normals_2d[i] = n2.normalized() if n2.length_squared() > 1e-10 else Vector2.ZERO
		else:
			edge_normals_2d[i] = Vector2.ZERO

	# Compute miter vectors at each vertex
	var miters_2d: PackedVector2Array = PackedVector2Array()
	miters_2d.resize(n_verts)
	for i in range(n_verts):
		var n_prev: Vector2 = edge_normals_2d[(i - 1 + n_verts) % n_verts]
		var n_next: Vector2 = edge_normals_2d[i]
		if n_prev.is_zero_approx():
			n_prev = n_next
		if n_next.is_zero_approx():
			n_next = n_prev
		if n_prev.is_zero_approx():
			miters_2d[i] = Vector2.ZERO
		else:
			var avg_n: Vector2 = 0.5 * (n_prev + n_next)
			var miter_scale: float = maxf(0.25, 0.5 * (1.0 + n_prev.dot(n_next)))
			miters_2d[i] = (avg_n / miter_scale) if avg_n.length_squared() > 1e-8 else n_next

	# Clamp effective_inset safely so the polygon doesn't invert past its bounding half-extent or collapse edges
	var min_half_extent: float = minf((max_u - min_u) * 0.5, (max_v - min_v) * 0.5)
	var max_safe_inset: float = min_half_extent * 0.95
	for i in range(n_verts):
		var j: int = (i + 1) % n_verts
		var edge_2d: Vector2 = pts_2d[j] - pts_2d[i]
		var edge_len: float = edge_2d.length()
		if edge_len > 1e-6:
			var edge_dir_2d: Vector2 = edge_2d / edge_len
			var shrink_rate: float = -(miters_2d[j] - miters_2d[i]).dot(edge_dir_2d)
			if shrink_rate > 1e-6:
				max_safe_inset = minf(max_safe_inset, (edge_len * 0.95) / shrink_rate)

	var effective_inset: float = clampf(inset_amount, 0.0, maxf(0.0, max_safe_inset))
	if effective_inset <= 1e-5:
		return -1

	var f_dict: Dictionary = mesh_data.faces[face_idx]
	var mat_id: int = f_dict.get("material_id", 0)
	var col: Color = f_dict.get("color", Color.WHITE)
	var smooth: bool = f_dict.get("smooth", false)
	var uv_offset: Vector2 = f_dict.get("uv_offset", Vector2.ZERO)
	var uv_scale: Vector2 = f_dict.get("uv_scale", Vector2.ONE)

	# Create new inner vertices
	var inner_indices: PackedInt32Array = PackedInt32Array()
	inner_indices.resize(n_verts)
	for i in range(n_verts):
		var p: Vector3 = mesh_data.vertices[orig_indices[i]]
		var m2: Vector2 = miters_2d[i]
		var offset_3d: Vector3 = (tangent * m2.x + bitangent * m2.y) * effective_inset
		inner_indices[i] = mesh_data.add_vertex(p + offset_3d)

	# Create border quad faces
	for i in range(n_verts):
		var a: int = orig_indices[i]
		var b: int = orig_indices[(i + 1) % n_verts]
		var in_a: int = inner_indices[i]
		var in_b: int = inner_indices[(i + 1) % n_verts]

		var border_f: int = mesh_data.add_face(PackedInt32Array([a, b, in_b, in_a]), mat_id, col, smooth)
		mesh_data.faces[border_f]["uv_offset"] = uv_offset
		mesh_data.faces[border_f]["uv_scale"] = uv_scale

	# Update the original face to be the inner face
	mesh_data.set_face_indices(face_idx, inner_indices)
	return face_idx

## Bevels / chamfers a single face's perimeter cleanly inward (with optional multi-segment rounding).
## Returns the resulting beveled cap face index, or -1 if invalid.
static func bevel_face(mesh_data: GreyboxMeshData, face_idx: int, bevel_amount: float, segments: int = 1) -> int:
	var res: Array[int] = bevel_faces(mesh_data, [face_idx], bevel_amount, segments)
	return res[0] if not res.is_empty() else -1

## Bevels the perimeter of a selected face region cleanly inward without bulging past the mesh's bounds.
## Supports segments 1..6 (flat chamfer for 1, smooth quadratic Bezier arc strips for >1).
## Falls back to recessed inset chamfer when selected faces have no side neighbors.
## Returns the resulting beveled cap face indices.
static func bevel_faces(mesh_data: GreyboxMeshData, face_indices: Array[int], bevel_amount: float = 0.1, segments: int = 1) -> Array[int]:
	if mesh_data == null or face_indices.is_empty() or bevel_amount <= 1e-5:
		return []

	var segs: int = clampi(segments, 1, 6)
	var face_count: int = mesh_data.get_face_count()
	var valid_faces: Array[int] = []
	var selected_set: Dictionary = {}
	for f_idx in face_indices:
		if f_idx >= 0 and f_idx < face_count and not selected_set.has(f_idx):
			if mesh_data.get_face_indices(f_idx).size() >= 3:
				selected_set[f_idx] = true
				valid_faces.append(f_idx)

	if valid_faces.is_empty():
		return []

	# Map directed half-edges (Vector2i(u, v) -> Array[face_idx])
	var half_edge_faces: Dictionary = {}
	for f_idx in range(face_count):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var n: int = indices.size()
		if n < 3:
			continue
		for i in range(n):
			var u: int = indices[i]
			var v: int = indices[(i + 1) % n]
			var he_key: Vector2i = Vector2i(u, v)
			if not half_edge_faces.has(he_key):
				half_edge_faces[he_key] = []
			half_edge_faces[he_key].append(f_idx)

	# Collect boundary edges of the selected region
	var manifold_edges: Array[Dictionary] = []
	var has_open_boundary: bool = false
	for f_sel in valid_faces:
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_sel)
		var n: int = indices.size()
		for i in range(n):
			var a: int = indices[i]
			var b: int = indices[(i + 1) % n]
			var opp_list: Array = half_edge_faces.get(Vector2i(b, a), [])
			var opp_selected: bool = false
			var f_other: int = -1
			for cand_f in opp_list:
				if selected_set.has(cand_f):
					opp_selected = true
					break
				elif f_other < 0:
					f_other = cand_f
			if opp_selected:
				continue
			if f_other >= 0:
				manifold_edges.append({
					"a": a,
					"b": b,
					"f_sel": f_sel,
					"f_other": f_other
				})
			else:
				has_open_boundary = true

	# Fallback (b): open boundaries without side neighbors -> inset + recessed chamfer
	if manifold_edges.is_empty():
		if not has_open_boundary:
			return []
		var fallback_res: Array[int] = []
		for f_idx in valid_faces:
			var orig_norm: Vector3 = mesh_data.get_face_normal(f_idx)
			var inner_f: int = inset_face(mesh_data, f_idx, bevel_amount)
			if inner_f >= 0:
				var inner_indices: PackedInt32Array = mesh_data.get_face_indices(inner_f)
				for idx in inner_indices:
					mesh_data.vertices[idx] -= orig_norm * bevel_amount
				fallback_res.append(inner_f)
		return fallback_res

	# Cache face normals and gather per-boundary-vertex incoming/outgoing boundary edges
	var face_normals: Dictionary = {}
	for e in manifold_edges:
		var fs: int = e["f_sel"]
		var fo: int = e["f_other"]
		if not face_normals.has(fs):
			face_normals[fs] = mesh_data.get_face_normal(fs)
		if not face_normals.has(fo):
			face_normals[fo] = mesh_data.get_face_normal(fo)

	var vert_in_edges: Dictionary = {}
	var vert_out_edges: Dictionary = {}
	var boundary_verts: Dictionary = {}
	for e in manifold_edges:
		var a: int = e["a"]
		var b: int = e["b"]
		boundary_verts[a] = true
		boundary_verts[b] = true
		if not vert_out_edges.has(a):
			vert_out_edges[a] = []
		vert_out_edges[a].append(e)
		if not vert_in_edges.has(b):
			vert_in_edges[b] = []
		vert_in_edges[b].append(e)

	# Compute inward offset directions (miter_in) for selected side and (miter_out) for non-selected side
	var miter_in_map: Dictionary = {}
	var miter_out_map: Dictionary = {}
	for v in boundary_verts.keys():
		var in_list: Array = vert_in_edges.get(v, [])
		var out_list: Array = vert_out_edges.get(v, [])
		var p_v: Vector3 = mesh_data.vertices[v]

		var sel_dirs: Array[Vector3] = []
		var side_dirs: Array[Vector3] = []
		var side_norms: Array[Vector3] = []

		for e in in_list:
			var p_u: Vector3 = mesh_data.vertices[e["a"]]
			var ev: Vector3 = p_v - p_u
			if ev.length_squared() > 1e-10:
				var e_dir: Vector3 = ev.normalized()
				var fn_sel: Vector3 = face_normals[e["f_sel"]]
				var fn_oth: Vector3 = face_normals[e["f_other"]]
				sel_dirs.append(fn_sel.cross(e_dir).normalized())
				side_dirs.append(fn_oth.cross(-e_dir).normalized())
				side_norms.append(fn_oth)

		for e in out_list:
			var p_w: Vector3 = mesh_data.vertices[e["b"]]
			var ev: Vector3 = p_w - p_v
			if ev.length_squared() > 1e-10:
				var e_dir: Vector3 = ev.normalized()
				var fn_sel: Vector3 = face_normals[e["f_sel"]]
				var fn_oth: Vector3 = face_normals[e["f_other"]]
				sel_dirs.append(fn_sel.cross(e_dir).normalized())
				side_dirs.append(fn_oth.cross(-e_dir).normalized())
				side_norms.append(fn_oth)

		miter_in_map[v] = _compute_3d_miter_vector(sel_dirs)
		miter_out_map[v] = _compute_side_miter_vector(side_dirs, side_norms)

	# Clamp effective bevel amount safely so neither selected faces nor side walls invert
	var max_safe: float = INF
	for f_sel in valid_faces:
		var dims: Vector2 = get_face_dimensions(mesh_data, f_sel)
		if dims.x > 1e-5 and dims.y > 1e-5:
			max_safe = minf(max_safe, minf(dims.x, dims.y) * 0.475)

	for e in manifold_edges:
		var a: int = e["a"]
		var b: int = e["b"]
		var edge_vec: Vector3 = mesh_data.vertices[b] - mesh_data.vertices[a]
		var edge_len: float = edge_vec.length()
		if edge_len > 1e-6:
			var edge_dir: Vector3 = edge_vec / edge_len
			var shrink_in: float = -(miter_in_map[b] - miter_in_map[a]).dot(edge_dir)
			if shrink_in > 1e-6:
				max_safe = minf(max_safe, (edge_len * 0.95) / shrink_in)
			var shrink_out: float = -(miter_out_map[b] - miter_out_map[a]).dot(edge_dir)
			if shrink_out > 1e-6:
				max_safe = minf(max_safe, (edge_len * 0.95) / shrink_out)

	for f_idx in range(face_count):
		if selected_set.has(f_idx):
			continue
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var n: int = indices.size()
		for i in range(n):
			var a: int = indices[i]
			var b: int = indices[(i + 1) % n]
			var a_bd: bool = boundary_verts.has(a)
			var b_bd: bool = boundary_verts.has(b)
			if not a_bd and not b_bd:
				continue
			var edge_vec: Vector3 = mesh_data.vertices[b] - mesh_data.vertices[a]
			var edge_len: float = edge_vec.length()
			if edge_len <= 1e-6:
				continue
			var edge_dir: Vector3 = edge_vec / edge_len
			var ma: Vector3 = miter_out_map.get(a, Vector3.ZERO)
			var mb: Vector3 = miter_out_map.get(b, Vector3.ZERO)
			var shrink: float = -(mb - ma).dot(edge_dir)
			if shrink > 1e-6:
				max_safe = minf(max_safe, (edge_len * 0.95) / shrink)

	var eff_amount: float = clampf(bevel_amount, 0.0, maxf(0.0, max_safe))
	if eff_amount <= 1e-5:
		return []

	# Create vertex chains (0 = v_out on non-selected faces, segs = v_in on selected faces)
	var v_in_map: Dictionary = {}
	var v_out_map: Dictionary = {}
	var chains: Dictionary = {}
	for v in boundary_verts.keys():
		var p_orig: Vector3 = mesh_data.vertices[v]
		var p_in: Vector3 = p_orig + miter_in_map[v] * eff_amount
		var p_out: Vector3 = p_orig + miter_out_map[v] * eff_amount

		var chain: PackedInt32Array = PackedInt32Array()
		chain.resize(segs + 1)
		var out_idx: int = mesh_data.add_vertex(p_out)
		var in_idx: int = mesh_data.add_vertex(p_in)
		chain[0] = out_idx
		chain[segs] = in_idx
		for k in range(1, segs):
			var t: float = float(k) / float(segs)
			var omt: float = 1.0 - t
			var p_k: Vector3 = (omt * omt) * p_out + (2.0 * omt * t) * p_orig + (t * t) * p_in
			chain[k] = mesh_data.add_vertex(p_k)

		v_out_map[v] = out_idx
		v_in_map[v] = in_idx
		chains[v] = chain

	# Update selected faces to use v_in and non-selected faces to use v_out
	for f_idx in range(face_count):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var modified: bool = false
		var target_map: Dictionary = v_in_map if selected_set.has(f_idx) else v_out_map
		for i in range(indices.size()):
			var v: int = indices[i]
			if target_map.has(v):
				indices[i] = target_map[v]
				modified = true
		if modified:
			mesh_data.set_face_indices(f_idx, indices)

	# Bridge the perimeter with `segs` quad strips along the boundary edges
	for e in manifold_edges:
		var a: int = e["a"]
		var b: int = e["b"]
		var chain_a: PackedInt32Array = chains[a]
		var chain_b: PackedInt32Array = chains[b]
		var f_dict: Dictionary = mesh_data.faces[e["f_sel"]]
		var mat_id: int = f_dict.get("material_id", 0)
		var col: Color = f_dict.get("color", Color.WHITE)
		var smooth: bool = f_dict.get("smooth", false)
		var uv_offset: Vector2 = f_dict.get("uv_offset", Vector2.ZERO)
		var uv_scale: Vector2 = f_dict.get("uv_scale", Vector2.ONE)

		for s in range(segs):
			var quad_f: int = mesh_data.add_face(
				PackedInt32Array([chain_a[s], chain_b[s], chain_b[s + 1], chain_a[s + 1]]),
				mat_id,
				col,
				smooth
			)
			mesh_data.faces[quad_f]["uv_offset"] = uv_offset
			mesh_data.faces[quad_f]["uv_scale"] = uv_scale

	mesh_data.clean_orphaned_vertices()
	return valid_faces


static func _compute_3d_miter_vector(dirs: Array[Vector3]) -> Vector3:
	if dirs.is_empty():
		return Vector3.ZERO
	if dirs.size() == 1:
		return dirs[0]
	var d0: Vector3 = dirs[0]
	var d1: Vector3 = dirs[1]
	if dirs.size() > 2:
		var sum_d: Vector3 = Vector3.ZERO
		for d in dirs:
			sum_d += d
		return sum_d.normalized() if sum_d.length_squared() > 1e-8 else d0
	var avg: Vector3 = 0.5 * (d0 + d1)
	if avg.length_squared() < 1e-8:
		return d0
	var denom: float = maxf(0.25, 0.5 * (1.0 + d0.dot(d1)))
	return avg / denom


static func _compute_side_miter_vector(dirs: Array[Vector3], norms: Array[Vector3]) -> Vector3:
	if dirs.is_empty():
		return Vector3.ZERO
	if dirs.size() == 1 or norms.size() < 2:
		return dirs[0]
	if dirs.size() == 2:
		var n0: Vector3 = norms[0]
		var n1: Vector3 = norms[1]
		var ridge: Vector3 = n0.cross(n1)
		if ridge.length_squared() > 1e-6:
			ridge = ridge.normalized()
			var avg_dir: Vector3 = dirs[0] + dirs[1]
			if ridge.dot(avg_dir) < 0.0:
				ridge = -ridge
			var proj: float = ridge.dot(dirs[0])
			if proj > 0.25:
				return ridge / proj
	return _compute_3d_miter_vector(dirs)

## Subdivides a face (quad -> 4 quads, triangle -> 4 triangles)
## Returns array of new face indices.
static func subdivide_face(mesh_data: GreyboxMeshData, face_idx: int) -> Array[int]:
	if face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return []
	
	var indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	var n_verts: int = indices.size()
	var mat_id: int = mesh_data.get_face_material(face_idx)
	var col: Color = mesh_data.get_face_color(face_idx)
	var smooth: bool = mesh_data.faces[face_idx].get("smooth", false)
	
	if n_verts == 4:
		# Quad subdivision into 4 quads
		var v0: Vector3 = mesh_data.vertices[indices[0]]
		var v1: Vector3 = mesh_data.vertices[indices[1]]
		var v2: Vector3 = mesh_data.vertices[indices[2]]
		var v3: Vector3 = mesh_data.vertices[indices[3]]
		
		var m01_idx: int = mesh_data.add_vertex((v0 + v1) * 0.5)
		var m12_idx: int = mesh_data.add_vertex((v1 + v2) * 0.5)
		var m23_idx: int = mesh_data.add_vertex((v2 + v3) * 0.5)
		var m30_idx: int = mesh_data.add_vertex((v3 + v0) * 0.5)
		var mc_idx: int = mesh_data.add_vertex((v0 + v1 + v2 + v3) * 0.25)
		
		# Replace original face with Q0
		mesh_data.set_face_indices(face_idx, PackedInt32Array([indices[0], m01_idx, mc_idx, m30_idx]))
		# Add remaining 3 quads
		var f1: int = mesh_data.add_face(PackedInt32Array([m01_idx, indices[1], m12_idx, mc_idx]), mat_id, col, smooth)
		var f2: int = mesh_data.add_face(PackedInt32Array([mc_idx, m12_idx, indices[2], m23_idx]), mat_id, col, smooth)
		var f3: int = mesh_data.add_face(PackedInt32Array([m30_idx, mc_idx, m23_idx, indices[3]]), mat_id, col, smooth)
		return [face_idx, f1, f2, f3]
		
	elif n_verts == 3:
		# Triangle subdivision into 4 triangles
		var v0: Vector3 = mesh_data.vertices[indices[0]]
		var v1: Vector3 = mesh_data.vertices[indices[1]]
		var v2: Vector3 = mesh_data.vertices[indices[2]]
		
		var m01_idx: int = mesh_data.add_vertex((v0 + v1) * 0.5)
		var m12_idx: int = mesh_data.add_vertex((v1 + v2) * 0.5)
		var m20_idx: int = mesh_data.add_vertex((v2 + v0) * 0.5)
		
		mesh_data.set_face_indices(face_idx, PackedInt32Array([indices[0], m01_idx, m20_idx]))
		var f1: int = mesh_data.add_face(PackedInt32Array([m01_idx, indices[1], m12_idx]), mat_id, col, smooth)
		var f2: int = mesh_data.add_face(PackedInt32Array([m20_idx, m12_idx, indices[2]]), mat_id, col, smooth)
		var f3: int = mesh_data.add_face(PackedInt32Array([m01_idx, m12_idx, m20_idx]), mat_id, col, smooth)
		return [face_idx, f1, f2, f3]
	
	return [face_idx]

## Inverts the winding order of a face to flip its normal
static func flip_face_normal(mesh_data: GreyboxMeshData, face_idx: int) -> void:
	if face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return
	var indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	indices.reverse()
	mesh_data.set_face_indices(face_idx, indices)

## Inverts normals across the entire mesh (converts solid exterior into interior room)
static func flip_all_normals(mesh_data: GreyboxMeshData) -> void:
	for i in range(mesh_data.get_face_count()):
		flip_face_normal(mesh_data, i)

## Deletes a single face and cleans up orphan vertices
static func delete_face(mesh_data: GreyboxMeshData, face_idx: int, clean_orphans: bool = true) -> void:
	mesh_data.remove_face(face_idx)
	if clean_orphans:
		mesh_data.clean_orphaned_vertices()

## Deletes multiple faces by index
static func delete_faces(mesh_data: GreyboxMeshData, face_indices: Array[int], clean_orphans: bool = true) -> void:
	var sorted_indices: Array[int] = face_indices.duplicate()
	sorted_indices.sort()
	sorted_indices.reverse() # Remove from back to front
	for idx in sorted_indices:
		if idx >= 0 and idx < mesh_data.get_face_count():
			mesh_data.remove_face(idx)
	if clean_orphans:
		mesh_data.clean_orphaned_vertices()

## Welds vertices that are closer than a threshold distance
static func weld_vertices(mesh_data: GreyboxMeshData, threshold: float = 0.001) -> int:
	var v_count: int = mesh_data.get_vertex_count()
	if v_count == 0:
		return 0
	
	var remap: Dictionary = {}
	var new_verts: PackedVector3Array = PackedVector3Array()
	var merged_count: int = 0
	
	for i in range(v_count):
		var v: Vector3 = mesh_data.vertices[i]
		var found_match: int = -1
		
		for j in range(new_verts.size()):
			if v.distance_squared_to(new_verts[j]) <= threshold * threshold:
				found_match = j
				break
		
		if found_match >= 0:
			remap[i] = found_match
			merged_count += 1
		else:
			var new_idx: int = new_verts.size()
			new_verts.append(v)
			remap[i] = new_idx
	
	mesh_data.vertices = new_verts
	for f in mesh_data.faces:
		var indices: PackedInt32Array = f.get("indices", PackedInt32Array())
		var remapped: PackedInt32Array = PackedInt32Array()
		for old_i in indices:
			var mapped: int = remap.get(old_i, 0)
			if remapped.is_empty() or remapped[remapped.size() - 1] != mapped:
				remapped.append(mapped)
		# Ensure first != last
		if remapped.size() > 1 and remapped[0] == remapped[remapped.size() - 1]:
			remapped.remove_at(remapped.size() - 1)
		f["indices"] = remapped
	
	return merged_count

## Rotates all vertices in the mesh around an axis by angle_degrees.
static func rotate_mesh(mesh_data: GreyboxMeshData, axis: Vector3, angle_degrees: float, center: Vector3 = Vector3.ZERO) -> void:
	if mesh_data == null or mesh_data.vertices.is_empty():
		return
	var angle_rad: float = deg_to_rad(angle_degrees)
	var basis: Basis = Basis(axis.normalized(), angle_rad)
	for i in range(mesh_data.vertices.size()):
		var v: Vector3 = mesh_data.vertices[i]
		mesh_data.vertices[i] = center + basis * (v - center)

## Translates all vertices belonging to a single face by an offset vector.
## Stretches adjoining faces without creating unnecessary polygons.
static func translate_face(mesh_data: GreyboxMeshData, face_idx: int, offset: Vector3) -> void:
	if mesh_data == null or face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return
	var indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	for idx in indices:
		if idx >= 0 and idx < mesh_data.vertices.size():
			mesh_data.vertices[idx] += offset

## Translates unique vertices belonging to multiple faces by an offset vector.
static func translate_faces(mesh_data: GreyboxMeshData, face_indices: Array[int], offset: Vector3) -> void:
	if mesh_data == null or face_indices.is_empty():
		return
	var visited_verts: Dictionary = {}
	for f_idx in face_indices:
		if f_idx >= 0 and f_idx < mesh_data.get_face_count():
			var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
			for v_idx in indices:
				visited_verts[v_idx] = true
	for v_idx in visited_verts.keys():
		if v_idx >= 0 and v_idx < mesh_data.vertices.size():
			mesh_data.vertices[v_idx] += offset

## Moves a face along its normal by distance (Push / Pull).
static func push_pull_face(mesh_data: GreyboxMeshData, face_idx: int, distance: float) -> void:
	if mesh_data == null or face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return
	var norm: Vector3 = mesh_data.get_face_normal(face_idx)
	translate_face(mesh_data, face_idx, norm * distance)

## Moves multiple faces along their average or respective normals.
static func push_pull_faces(mesh_data: GreyboxMeshData, face_indices: Array[int], distance: float) -> void:
	if mesh_data == null or face_indices.is_empty():
		return
	if face_indices.size() == 1:
		push_pull_face(mesh_data, face_indices[0], distance)
		return
	# Compute average normal
	var avg_norm: Vector3 = Vector3.ZERO
	for f_idx in face_indices:
		if f_idx >= 0 and f_idx < mesh_data.get_face_count():
			avg_norm += mesh_data.get_face_normal(f_idx)
	if avg_norm.length_squared() > 0.0001:
		avg_norm = avg_norm.normalized()
	else:
		avg_norm = Vector3.UP
	translate_faces(mesh_data, face_indices, avg_norm * distance)

## Snaps all vertices to the specified grid increment (e.g. 0.25m, 0.5m, 1.0m)
static func snap_to_grid(mesh_data: GreyboxMeshData, grid_size: float = 0.5) -> int:
	if mesh_data == null or mesh_data.vertices.is_empty():
		return 0
	var snapped_count: int = 0
	var step: float = maxf(0.01, grid_size)
	for i in range(mesh_data.vertices.size()):
		var old_v: Vector3 = mesh_data.vertices[i]
		var new_v: Vector3 = Vector3(
			snappedf(old_v.x, step),
			snappedf(old_v.y, step),
			snappedf(old_v.z, step)
		)
		if not new_v.is_equal_approx(old_v):
			mesh_data.vertices[i] = new_v
			snapped_count += 1
	return snapped_count

## Calculates 3D surface area of a face in square meters
static func get_face_area(mesh_data: GreyboxMeshData, face_idx: int) -> float:
	if mesh_data == null or face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return 0.0
	var tris: PackedInt32Array = mesh_data.get_face_triangles(face_idx)
	var total_area: float = 0.0
	var num_tris: int = tris.size() / 3
	for t in range(num_tris):
		var v0: Vector3 = mesh_data.vertices[tris[t * 3]]
		var v1: Vector3 = mesh_data.vertices[tris[t * 3 + 1]]
		var v2: Vector3 = mesh_data.vertices[tris[t * 3 + 2]]
		var cross: Vector3 = (v1 - v0).cross(v2 - v0)
		total_area += cross.length() * 0.5
	return total_area

## Computes 2D bounding width and height of a face projected onto its local plane
static func get_face_dimensions(mesh_data: GreyboxMeshData, face_idx: int) -> Vector2:
	if mesh_data == null or face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return Vector2.ZERO
	var indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	if indices.size() < 3:
		return Vector2.ZERO
	var normal: Vector3 = mesh_data.get_face_normal(face_idx)
	var tangent: Vector3 = Vector3.UP.cross(normal)
	if tangent.length_squared() < 0.001:
		tangent = Vector3.RIGHT.cross(normal)
	tangent = tangent.normalized()
	var bitangent: Vector3 = normal.cross(tangent).normalized()
	
	var min_u: float = INF
	var max_u: float = -INF
	var min_v: float = INF
	var max_v: float = -INF
	for idx in indices:
		var p: Vector3 = mesh_data.vertices[idx]
		var u: float = p.dot(tangent)
		var v: float = p.dot(bitangent)
		min_u = minf(min_u, u)
		max_u = maxf(max_u, u)
		min_v = minf(min_v, v)
		max_v = maxf(max_v, v)
	
	return Vector2(maxf(0.0, max_u - min_u), maxf(0.0, max_v - min_v))

## Splits an edge by inserting a midpoint vertex and updating attached faces
static func split_edge(mesh_data: GreyboxMeshData, edge: Vector2i) -> int:
	if mesh_data == null or edge.x < 0 or edge.y < 0:
		return -1
	if edge.x >= mesh_data.vertices.size() or edge.y >= mesh_data.vertices.size():
		return -1
	
	var mid_pos: Vector3 = (mesh_data.vertices[edge.x] + mesh_data.vertices[edge.y]) * 0.5
	var mid_idx: int = mesh_data.add_vertex(mid_pos)
	
	var a: int = edge.x
	var b: int = edge.y
	for f_idx in range(mesh_data.get_face_count()):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var n: int = indices.size()
		var new_indices: PackedInt32Array = PackedInt32Array()
		var modified: bool = false
		for i in range(n):
			var cur: int = indices[i]
			var next_v: int = indices[(i + 1) % n]
			new_indices.append(cur)
			if (cur == a and next_v == b) or (cur == b and next_v == a):
				new_indices.append(mid_idx)
				modified = true
		if modified:
			mesh_data.set_face_indices(f_idx, new_indices)
	
	return mid_idx

## Merges another GreyboxMeshData into target, with optional source transform.
static func merge_mesh_data(target: GreyboxMeshData, source: GreyboxMeshData, source_transform: Transform3D = Transform3D.IDENTITY) -> void:
	if target == null or source == null or source.vertices.is_empty():
		return
	var v_offset: int = target.get_vertex_count()
	for v in source.vertices:
		target.add_vertex(source_transform * v)
	for f in source.faces:
		var old_indices: PackedInt32Array = f.get("indices", PackedInt32Array())
		var remapped_indices: PackedInt32Array = PackedInt32Array()
		for idx in old_indices:
			remapped_indices.append(idx + v_offset)
		var mat_id: int = f.get("material_id", 0)
		var col: Color = f.get("color", Color.WHITE)
		var smooth: bool = f.get("smooth", false)
		var new_f_idx: int = target.add_face(remapped_indices, mat_id, col, smooth)
		target.faces[new_f_idx]["uv_offset"] = f.get("uv_offset", Vector2.ZERO)
		target.faces[new_f_idx]["uv_scale"] = f.get("uv_scale", Vector2.ONE)


## Connects two faces (with matching or differing vertex counts) by removing them and stitching bridge walls.
## Minimizes twist across vertex loops and preserves outward / interior-tunnel winding.
## Returns the newly created bridge face indices.
static func bridge_faces(mesh_data: GreyboxMeshData, face_a: int, face_b: int) -> Array[int]:
	var created_faces: Array[int] = []
	if mesh_data == null or face_a == face_b:
		return created_faces
	var face_count: int = mesh_data.get_face_count()
	if face_a < 0 or face_a >= face_count or face_b < 0 or face_b >= face_count:
		return created_faces

	var idx_a: PackedInt32Array = mesh_data.get_face_indices(face_a)
	var idx_b: PackedInt32Array = mesh_data.get_face_indices(face_b)
	var n_a: int = idx_a.size()
	var n_b: int = idx_b.size()
	if n_a < 3 or n_b < 3:
		return created_faces

	var f_dict_a: Dictionary = mesh_data.faces[face_a]
	var mat_id: int = f_dict_a.get("material_id", 0)
	var col: Color = f_dict_a.get("color", Color.WHITE)
	var smooth: bool = f_dict_a.get("smooth", false)
	var uv_offset: Vector2 = f_dict_a.get("uv_offset", Vector2.ZERO)
	var uv_scale: Vector2 = f_dict_a.get("uv_scale", Vector2.ONE)

	# Reversing face_b keeps an orientable manifold when bridging opposite-facing or bent loops;
	# also evaluate forward loop for same-facing disconnected caps. Prefer reversed on ties.
	var b_rev: PackedInt32Array = idx_b.duplicate()
	b_rev.reverse()

	var best_b: PackedInt32Array = PackedInt32Array()
	var best_score: float = INF
	var sample_steps: int = n_a if n_a == n_b else mini(n_a * n_b, maxi(n_a, n_b) * 8)

	for pass_idx in range(2):
		var cand: PackedInt32Array = b_rev if pass_idx == 0 else idx_b
		var bias: float = 0.0 if pass_idx == 0 else 1e-4
		for shift in range(n_b):
			var dist_sq_sum: float = bias
			if n_a == n_b:
				for i in range(n_a):
					var pa: Vector3 = mesh_data.vertices[idx_a[i]]
					var pb: Vector3 = mesh_data.vertices[cand[(i + shift) % n_b]]
					dist_sq_sum += pa.distance_squared_to(pb)
			else:
				for k in range(sample_steps):
					var ia: int = (k * n_a) / sample_steps
					var ib: int = (shift + (k * n_b) / sample_steps) % n_b
					var pa: Vector3 = mesh_data.vertices[idx_a[ia]]
					var pb: Vector3 = mesh_data.vertices[cand[ib]]
					dist_sq_sum += pa.distance_squared_to(pb)
			if dist_sq_sum < best_score:
				best_score = dist_sq_sum
				best_b = PackedInt32Array()
				best_b.resize(n_b)
				for i in range(n_b):
					best_b[i] = cand[(i + shift) % n_b]

	# Remove original cap/portal faces (highest index first)
	if face_a > face_b:
		mesh_data.remove_face(face_a)
		mesh_data.remove_face(face_b)
	else:
		mesh_data.remove_face(face_b)
		mesh_data.remove_face(face_a)

	if n_a == n_b:
		for i in range(n_a):
			var next_i: int = (i + 1) % n_a
			var a0: int = idx_a[i]
			var a1: int = idx_a[next_i]
			var b0: int = best_b[i]
			var b1: int = best_b[next_i]
			_append_bridge_quad_or_tri(mesh_data, created_faces, a0, a1, b1, b0, mat_id, col, smooth, uv_offset, uv_scale)
	else:
		# Proportional two-pointer walk around both loops
		var step_a: int = 0
		var step_b: int = 0
		while step_a < n_a or step_b < n_b:
			var a0: int = idx_a[step_a % n_a]
			var b0: int = best_b[step_b % n_b]
			var prog_a: float = float(step_a + 1) / float(n_a) if step_a < n_a else INF
			var prog_b: float = float(step_b + 1) / float(n_b) if step_b < n_b else INF

			if step_a < n_a and step_b < n_b and absf(prog_a - prog_b) <= 1e-5:
				var a1: int = idx_a[(step_a + 1) % n_a]
				var b1: int = best_b[(step_b + 1) % n_b]
				_append_bridge_quad_or_tri(mesh_data, created_faces, a0, a1, b1, b0, mat_id, col, smooth, uv_offset, uv_scale)
				step_a += 1
				step_b += 1
			elif prog_a < prog_b:
				var a1: int = idx_a[(step_a + 1) % n_a]
				if a0 != a1 and a0 != b0 and a1 != b0:
					var f_tri: int = mesh_data.add_face(PackedInt32Array([a0, a1, b0]), mat_id, col, smooth)
					mesh_data.faces[f_tri]["uv_offset"] = uv_offset
					mesh_data.faces[f_tri]["uv_scale"] = uv_scale
					created_faces.append(f_tri)
				step_a += 1
			else:
				var b1: int = best_b[(step_b + 1) % n_b]
				if b0 != b1 and a0 != b0 and a0 != b1:
					var f_tri: int = mesh_data.add_face(PackedInt32Array([a0, b1, b0]), mat_id, col, smooth)
					mesh_data.faces[f_tri]["uv_offset"] = uv_offset
					mesh_data.faces[f_tri]["uv_scale"] = uv_scale
					created_faces.append(f_tri)
				step_b += 1

	return created_faces


static func _append_bridge_quad_or_tri(
	mesh_data: GreyboxMeshData,
	created_faces: Array[int],
	a0: int,
	a1: int,
	b1: int,
	b0: int,
	mat_id: int,
	col: Color,
	smooth: bool,
	uv_offset: Vector2,
	uv_scale: Vector2
) -> void:
	if a0 == a1 or b0 == b1 or (a0 == b0 and a1 == b1):
		return
	var poly_indices: PackedInt32Array
	if a0 == b0:
		poly_indices = PackedInt32Array([a0, a1, b1])
	elif a1 == b1:
		poly_indices = PackedInt32Array([a0, a1, b0])
	else:
		poly_indices = PackedInt32Array([a0, a1, b1, b0])
	var new_f: int = mesh_data.add_face(poly_indices, mat_id, col, smooth)
	mesh_data.faces[new_f]["uv_offset"] = uv_offset
	mesh_data.faces[new_f]["uv_scale"] = uv_scale
	created_faces.append(new_f)


## Extracts selected faces into a new GreyboxMeshData (remapping vertices and preserving attributes)
## and removes them from mesh_data, cleaning orphaned vertices on both.
static func detach_faces(mesh_data: GreyboxMeshData, face_indices: Array[int]) -> GreyboxMeshData:
	var detached: GreyboxMeshData = GreyboxMeshData.new()
	if mesh_data == null or face_indices.is_empty():
		return detached

	var face_count: int = mesh_data.get_face_count()
	var valid_faces: Array[int] = []
	var seen: Dictionary = {}
	for f_idx in face_indices:
		if f_idx >= 0 and f_idx < face_count and not seen.has(f_idx):
			seen[f_idx] = true
			valid_faces.append(f_idx)

	if valid_faces.is_empty():
		return detached

	var vert_remap: Dictionary = {}
	for f_idx in valid_faces:
		var old_indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var new_indices: PackedInt32Array = PackedInt32Array()
		new_indices.resize(old_indices.size())
		for i in range(old_indices.size()):
			var old_v: int = old_indices[i]
			if not vert_remap.has(old_v):
				vert_remap[old_v] = detached.add_vertex(mesh_data.vertices[old_v])
			new_indices[i] = vert_remap[old_v]

		var f_dict: Dictionary = mesh_data.faces[f_idx]
		var mat_id: int = f_dict.get("material_id", 0)
		var col: Color = f_dict.get("color", Color.WHITE)
		var smooth: bool = f_dict.get("smooth", false)
		var new_f: int = detached.add_face(new_indices, mat_id, col, smooth)
		detached.faces[new_f]["uv_offset"] = f_dict.get("uv_offset", Vector2.ZERO)
		detached.faces[new_f]["uv_scale"] = f_dict.get("uv_scale", Vector2.ONE)

	delete_faces(mesh_data, valid_faces, true)
	detached.clean_orphaned_vertices()
	return detached


## Chamfers or multi-segment bevels an edge shared by 1 or 2 faces.
## When segments > 1 (clamped 1..6) on a 2-face manifold edge, emits smooth quadratic Bezier arc strips
## between the two offset rails using the original edge as control points.
## Returns the first new bevel face index, or -1 if invalid.
static func bevel_edge(mesh_data: GreyboxMeshData, edge: Vector2i, amount: float = 0.15, segments: int = 1) -> int:
	var created: Array[int] = _bevel_edge_internal(mesh_data, edge, amount, segments, true)
	return created[0] if not created.is_empty() else -1


## Bevels multiple edges in sequence without invalidating vertex indices mid-loop.
## Returns all newly created bevel face indices.
static func bevel_edges(mesh_data: GreyboxMeshData, edges: Array[Vector2i], amount: float = 0.15, segments: int = 1) -> Array[int]:
	var all_created: Array[int] = []
	if mesh_data == null or edges.is_empty() or amount <= 0.0001:
		return all_created

	# Record original endpoint positions so edges sharing a vertex can still be resolved after earlier splits
	var edge_targets: Array[Dictionary] = []
	var v_count: int = mesh_data.vertices.size()
	for e in edges:
		if e.x >= 0 and e.y >= 0 and e.x != e.y and e.x < v_count and e.y < v_count:
			edge_targets.append({
				"edge": e,
				"pa": mesh_data.vertices[e.x],
				"pb": mesh_data.vertices[e.y]
			})

	for item in edge_targets:
		var e: Vector2i = item["edge"]
		var resolved: Vector2i = _resolve_edge_for_bevel(mesh_data, e, item["pa"], item["pb"])
		if resolved.x >= 0:
			var created: Array[int] = _bevel_edge_internal(mesh_data, resolved, amount, segments, false)
			all_created.append_array(created)

	mesh_data.clean_orphaned_vertices()
	return all_created


static func _resolve_edge_for_bevel(mesh_data: GreyboxMeshData, edge: Vector2i, pa: Vector3, pb: Vector3) -> Vector2i:
	if _edge_has_adjacent_faces(mesh_data, edge):
		return edge
	var best_edge: Vector2i = Vector2i(-1, -1)
	var best_score: float = INF
	for f_idx in range(mesh_data.get_face_count()):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var n: int = indices.size()
		for i in range(n):
			var u: int = indices[i]
			var v: int = indices[(i + 1) % n]
			var pu: Vector3 = mesh_data.vertices[u]
			var pv: Vector3 = mesh_data.vertices[v]
			var d1: float = pu.distance_squared_to(pa) + pv.distance_squared_to(pb)
			var d2: float = pu.distance_squared_to(pb) + pv.distance_squared_to(pa)
			var score: float = minf(d1, d2)
			if score < best_score:
				best_score = score
				best_edge = Vector2i(u, v)
	return best_edge if best_score < INF else Vector2i(-1, -1)


static func _edge_has_adjacent_faces(mesh_data: GreyboxMeshData, edge: Vector2i) -> bool:
	var a: int = edge.x
	var b: int = edge.y
	for f_idx in range(mesh_data.get_face_count()):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var n: int = indices.size()
		for i in range(n):
			var cur: int = indices[i]
			var nxt: int = indices[(i + 1) % n]
			if (cur == a and nxt == b) or (cur == b and nxt == a):
				return true
	return false


static func _bevel_edge_internal(
	mesh_data: GreyboxMeshData,
	edge: Vector2i,
	amount: float,
	segments: int,
	clean_orphans: bool
) -> Array[int]:
	var created_faces: Array[int] = []
	if mesh_data == null or amount <= 0.0001:
		return created_faces
	var v_count: int = mesh_data.vertices.size()
	if edge.x < 0 or edge.y < 0 or edge.x == edge.y or edge.x >= v_count or edge.y >= v_count:
		return created_faces

	var segs: int = clampi(segments, 1, 6)
	var a: int = edge.x
	var b: int = edge.y
	var adj: Array[Dictionary] = []

	for f_idx in range(mesh_data.get_face_count()):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var n: int = indices.size()
		if n < 3:
			continue
		for i in range(n):
			var cur: int = indices[i]
			var nxt: int = indices[(i + 1) % n]
			if cur == a and nxt == b:
				adj.append({ "face_idx": f_idx, "dir_ab": true, "u": a, "v": b })
				break
			elif cur == b and nxt == a:
				adj.append({ "face_idx": f_idx, "dir_ab": false, "u": b, "v": a })
				break

	if adj.is_empty() or adj.size() > 2:
		return created_faces

	if adj.size() == 1:
		var info: Dictionary = adj[0]
		var f_idx: int = info["face_idx"]
		var u: int = info["u"]
		var v: int = info["v"]
		var off: Dictionary = _compute_bevel_edge_offsets(mesh_data, f_idx, u, v, amount)
		if off.is_empty():
			return created_faces

		var u1: int = mesh_data.add_vertex(off["p_u"])
		var v1: int = mesh_data.add_vertex(off["p_v"])
		_replace_vertex_pair_in_face(mesh_data, f_idx, u, u1, v, v1)

		var f_dict: Dictionary = mesh_data.faces[f_idx]
		var chamfer_idx: int = mesh_data.add_face(
			PackedInt32Array([u, v, v1, u1]),
			f_dict.get("material_id", 0),
			f_dict.get("color", Color.WHITE),
			f_dict.get("smooth", false)
		)
		mesh_data.faces[chamfer_idx]["uv_offset"] = f_dict.get("uv_offset", Vector2.ZERO)
		mesh_data.faces[chamfer_idx]["uv_scale"] = f_dict.get("uv_scale", Vector2.ONE)
		created_faces.append(chamfer_idx)
		return created_faces

	# Two-face manifold edge
	var info1: Dictionary = adj[0]
	var info2: Dictionary = adj[1]
	if not info1["dir_ab"] and info2["dir_ab"]:
		var tmp: Dictionary = info1
		info1 = info2
		info2 = tmp

	var f1_idx: int = info1["face_idx"]
	var f2_idx: int = info2["face_idx"]
	var off1: Dictionary = _compute_bevel_edge_offsets(mesh_data, f1_idx, info1["u"], info1["v"], amount)
	var off2: Dictionary = _compute_bevel_edge_offsets(mesh_data, f2_idx, info2["u"], info2["v"], amount)
	if off1.is_empty() or off2.is_empty():
		return created_faces

	var orig_a: Vector3 = mesh_data.vertices[a]
	var orig_b: Vector3 = mesh_data.vertices[b]
	var p_a1: Vector3 = off1["p_u"] if info1["u"] == a else off1["p_v"]
	var p_b1: Vector3 = off1["p_v"] if info1["u"] == a else off1["p_u"]
	var p_a2: Vector3 = off2["p_v"] if info2["u"] == b else off2["p_u"]
	var p_b2: Vector3 = off2["p_u"] if info2["u"] == b else off2["p_v"]

	var f1_vert_set: Dictionary = _face_vertex_set(mesh_data, f1_idx)
	var f2_vert_set: Dictionary = _face_vertex_set(mesh_data, f2_idx)

	var a_chain: PackedInt32Array = PackedInt32Array()
	var b_chain: PackedInt32Array = PackedInt32Array()
	a_chain.resize(segs + 1)
	b_chain.resize(segs + 1)

	var a1: int = mesh_data.add_vertex(p_a1)
	var b1: int = mesh_data.add_vertex(p_b1)
	var a2: int = mesh_data.add_vertex(p_a2)
	var b2: int = mesh_data.add_vertex(p_b2)
	a_chain[0] = a1
	a_chain[segs] = a2
	b_chain[0] = b1
	b_chain[segs] = b2

	for k in range(1, segs):
		var t: float = float(k) / float(segs)
		var omt: float = 1.0 - t
		var p_ak: Vector3 = (omt * omt) * p_a1 + (2.0 * omt * t) * orig_a + (t * t) * p_a2
		var p_bk: Vector3 = (omt * omt) * p_b1 + (2.0 * omt * t) * orig_b + (t * t) * p_b2
		a_chain[k] = mesh_data.add_vertex(p_ak)
		b_chain[k] = mesh_data.add_vertex(p_bk)

	_replace_vertex_pair_in_face(mesh_data, f1_idx, a, a1, b, b1)
	_replace_vertex_pair_in_face(mesh_data, f2_idx, a, a2, b, b2)

	# Update side faces touching endpoints a or b so the mesh stays watertight
	for f_idx in range(mesh_data.get_face_count()):
		if f_idx == f1_idx or f_idx == f2_idx:
			continue
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		if not indices.has(a) and not indices.has(b):
			continue
		var n: int = indices.size()
		var new_indices: PackedInt32Array = PackedInt32Array()
		for i in range(n):
			var cur: int = indices[i]
			if cur == a:
				var prev_v: int = indices[(i - 1 + n) % n]
				var next_v: int = indices[(i + 1) % n]
				if _should_insert_second_first(mesh_data, a, prev_v, next_v, f1_vert_set, f2_vert_set, p_a1, p_a2):
					for k in range(segs, -1, -1):
						new_indices.append(a_chain[k])
				else:
					for k in range(segs + 1):
						new_indices.append(a_chain[k])
			elif cur == b:
				var prev_v: int = indices[(i - 1 + n) % n]
				var next_v: int = indices[(i + 1) % n]
				if _should_insert_second_first(mesh_data, b, prev_v, next_v, f2_vert_set, f1_vert_set, p_b2, p_b1):
					for k in range(segs + 1):
						new_indices.append(b_chain[k])
				else:
					for k in range(segs, -1, -1):
						new_indices.append(b_chain[k])
			else:
				new_indices.append(cur)
		mesh_data.set_face_indices(f_idx, new_indices)

	var f1_dict: Dictionary = mesh_data.faces[f1_idx]
	var mat_id: int = f1_dict.get("material_id", 0)
	var col: Color = f1_dict.get("color", Color.WHITE)
	var smooth: bool = f1_dict.get("smooth", false)
	var uv_offset: Vector2 = f1_dict.get("uv_offset", Vector2.ZERO)
	var uv_scale: Vector2 = f1_dict.get("uv_scale", Vector2.ONE)

	for s in range(segs):
		var strip_f: int = mesh_data.add_face(
			PackedInt32Array([b_chain[s], a_chain[s], a_chain[s + 1], b_chain[s + 1]]),
			mat_id,
			col,
			smooth
		)
		mesh_data.faces[strip_f]["uv_offset"] = uv_offset
		mesh_data.faces[strip_f]["uv_scale"] = uv_scale
		created_faces.append(strip_f)

	if clean_orphans:
		mesh_data.clean_orphaned_vertices()
	return created_faces


static func _compute_bevel_edge_offsets(
	mesh_data: GreyboxMeshData,
	face_idx: int,
	u: int,
	v: int,
	amount: float
) -> Dictionary:
	var indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	var n: int = indices.size()
	if n < 3:
		return {}

	var iu: int = -1
	var iv: int = -1
	for i in range(n):
		if indices[i] == u and indices[(i + 1) % n] == v:
			iu = i
			iv = (i + 1) % n
			break
	if iu < 0:
		return {}

	var prev_u: int = indices[(iu - 1 + n) % n]
	var next_v: int = indices[(iv + 1) % n]
	var p_u: Vector3 = mesh_data.vertices[u]
	var p_v: Vector3 = mesh_data.vertices[v]
	var edge_vec: Vector3 = p_v - p_u
	if edge_vec.length_squared() < 1e-10:
		return {}

	var edge_dir: Vector3 = edge_vec.normalized()
	var normal: Vector3 = mesh_data.get_face_normal(face_idx)
	var inward: Vector3 = normal.cross(edge_dir)
	if inward.length_squared() < 1e-10:
		return {}
	inward = inward.normalized()

	var e_u: Vector3 = mesh_data.vertices[prev_u] - p_u
	var proj_u: float = e_u.dot(inward)
	var new_p_u: Vector3 = p_u + e_u * minf(amount / proj_u, 0.45) if proj_u > 1e-4 else p_u + inward * amount

	var e_v: Vector3 = mesh_data.vertices[next_v] - p_v
	var proj_v: float = e_v.dot(inward)
	var new_p_v: Vector3 = p_v + e_v * minf(amount / proj_v, 0.45) if proj_v > 1e-4 else p_v + inward * amount

	return { "p_u": new_p_u, "p_v": new_p_v }


static func _face_vertex_set(mesh_data: GreyboxMeshData, face_idx: int) -> Dictionary:
	var s: Dictionary = {}
	for v_idx in mesh_data.get_face_indices(face_idx):
		s[v_idx] = true
	return s


static func _replace_vertex_pair_in_face(
	mesh_data: GreyboxMeshData,
	face_idx: int,
	old_u: int,
	new_u: int,
	old_v: int,
	new_v: int
) -> void:
	var indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	for i in range(indices.size()):
		if indices[i] == old_u:
			indices[i] = new_u
		elif indices[i] == old_v:
			indices[i] = new_v
	mesh_data.set_face_indices(face_idx, indices)


static func _should_insert_second_first(
	mesh_data: GreyboxMeshData,
	corner_v: int,
	prev_v: int,
	next_v: int,
	first_set: Dictionary,
	second_set: Dictionary,
	p_first: Vector3,
	p_second: Vector3
) -> bool:
	if second_set.has(prev_v) or first_set.has(next_v):
		return true
	if first_set.has(prev_v) or second_set.has(next_v):
		return false
	var p_corner: Vector3 = mesh_data.vertices[corner_v]
	var prev_dir: Vector3 = (p_corner - mesh_data.vertices[prev_v]).normalized()
	var align_second: float = (p_second - mesh_data.vertices[prev_v]).normalized().dot(prev_dir)
	var align_first: float = (p_first - mesh_data.vertices[prev_v]).normalized().dot(prev_dir)
	return align_second >= align_first



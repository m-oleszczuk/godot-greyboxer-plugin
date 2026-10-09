@tool
class_name GreyboxMeshData
extends RefCounted

## Core data structure for polygonal greybox meshes in Godot.
## Represents vertices and n-gon/quad/triangle faces with topological query helpers.

var vertices: PackedVector3Array = PackedVector3Array()
var faces: Array[Dictionary] = []

func _init() -> void:
	clear()

func clear() -> void:
	vertices.clear()
	faces.clear()

func add_vertex(pos: Vector3) -> int:
	vertices.append(pos)
	return vertices.size() - 1

func add_face(indices: PackedInt32Array, material_id: int = 0, color: Color = Color.WHITE, smooth: bool = false) -> int:
	var face: Dictionary = {
		"indices": indices,
		"material_id": material_id,
		"color": color,
		"uv_offset": Vector2.ZERO,
		"uv_scale": Vector2.ONE,
		"smooth": smooth
	}
	faces.append(face)
	return faces.size() - 1

func remove_face(face_idx: int) -> void:
	if face_idx >= 0 and face_idx < faces.size():
		faces.remove_at(face_idx)

func get_face_count() -> int:
	return faces.size()

func get_vertex_count() -> int:
	return vertices.size()

func get_face_indices(face_idx: int) -> PackedInt32Array:
	if face_idx >= 0 and face_idx < faces.size():
		return faces[face_idx].get("indices", PackedInt32Array())
	return PackedInt32Array()

func set_face_indices(face_idx: int, indices: PackedInt32Array) -> void:
	if face_idx >= 0 and face_idx < faces.size():
		faces[face_idx]["indices"] = indices

func get_face_material(face_idx: int) -> int:
	if face_idx >= 0 and face_idx < faces.size():
		return faces[face_idx].get("material_id", 0)
	return 0

func set_face_material(face_idx: int, mat_id: int) -> void:
	if face_idx >= 0 and face_idx < faces.size():
		faces[face_idx]["material_id"] = mat_id

func get_face_color(face_idx: int) -> Color:
	if face_idx >= 0 and face_idx < faces.size():
		return faces[face_idx].get("color", Color.WHITE)
	return Color.WHITE

func set_face_color(face_idx: int, color: Color) -> void:
	if face_idx >= 0 and face_idx < faces.size():
		faces[face_idx]["color"] = color

## Computes the face normal using Newell's Method (robust for arbitrary 3D n-gons)
func get_face_normal(face_idx: int) -> Vector3:
	var indices: PackedInt32Array = get_face_indices(face_idx)
	var n_verts: int = indices.size()
	if n_verts < 3:
		return Vector3.UP
	
	var normal: Vector3 = Vector3.ZERO
	for i in range(n_verts):
		var v0: Vector3 = vertices[indices[i]]
		var v1: Vector3 = vertices[indices[(i + 1) % n_verts]]
		normal.x += (v0.y - v1.y) * (v0.z + v1.z)
		normal.y += (v0.z - v1.z) * (v0.x + v1.x)
		normal.z += (v0.x - v1.x) * (v0.y + v1.y)
	
	if normal.length_squared() < 0.000001:
		# Fallback to cross product of first 3 vertices
		var a: Vector3 = vertices[indices[0]]
		var b: Vector3 = vertices[indices[1]]
		var c: Vector3 = vertices[indices[2]]
		var cross: Vector3 = (b - a).cross(c - a)
		if cross.length_squared() > 0.000001:
			return cross.normalized()
		return Vector3.UP
	
	return normal.normalized()

## Returns the arithmetic center (centroid) of the face
func get_face_center(face_idx: int) -> Vector3:
	var indices: PackedInt32Array = get_face_indices(face_idx)
	if indices.is_empty():
		return Vector3.ZERO
	var center: Vector3 = Vector3.ZERO
	for idx in indices:
		center += vertices[idx]
	return center / float(indices.size())

## Returns the 3D positions of the vertices in this face
func get_face_vertices(face_idx: int) -> PackedVector3Array:
	var indices: PackedInt32Array = get_face_indices(face_idx)
	var result: PackedVector3Array = PackedVector3Array()
	result.resize(indices.size())
	for i in range(indices.size()):
		result[i] = vertices[indices[i]]
	return result

## Returns array of edges (pairs of vertex indices as Vector2i) for this face
func get_face_edges(face_idx: int) -> Array[Vector2i]:
	var indices: PackedInt32Array = get_face_indices(face_idx)
	var edges: Array[Vector2i] = []
	var n: int = indices.size()
	for i in range(n):
		var a: int = indices[i]
		var b: int = indices[(i + 1) % n]
		edges.append(Vector2i(mini(a, b), maxi(a, b)))
	return edges

## Returns all unique edges across the entire mesh
func get_all_edges() -> Array[Vector2i]:
	var edge_set: Dictionary = {}
	for f_idx in range(faces.size()):
		var f_edges: Array[Vector2i] = get_face_edges(f_idx)
		for e in f_edges:
			edge_set[e] = true
	var result: Array[Vector2i] = []
	for e in edge_set.keys():
		result.append(e)
	return result

## Triangulates a face and returns an array of vertex indices (multiples of 3)
func get_face_triangles(face_idx: int) -> PackedInt32Array:
	var indices: PackedInt32Array = get_face_indices(face_idx)
	var n_verts: int = indices.size()
	if n_verts < 3:
		return PackedInt32Array()
	
	# For triangles: trivial
	if n_verts == 3:
		return indices
	
	# For quads: split into 2 triangles (0, 1, 2) and (0, 2, 3)
	if n_verts == 4:
		var tris: PackedInt32Array = PackedInt32Array()
		tris.append(indices[0])
		tris.append(indices[1])
		tris.append(indices[2])
		tris.append(indices[0])
		tris.append(indices[2])
		tris.append(indices[3])
		return tris
	
	# For general n-gons: project to 2D plane and triangulate
	var normal: Vector3 = get_face_normal(face_idx)
	var center: Vector3 = get_face_center(face_idx)
	
	var tangent: Vector3 = Vector3.UP.cross(normal)
	if tangent.length_squared() < 0.001:
		tangent = Vector3.RIGHT.cross(normal)
	tangent = tangent.normalized()
	var bitangent: Vector3 = normal.cross(tangent).normalized()
	
	var pts_2d: PackedVector2Array = PackedVector2Array()
	for idx in indices:
		var diff: Vector3 = vertices[idx] - center
		pts_2d.append(Vector2(diff.dot(tangent), diff.dot(bitangent)))
	
	var tri_indices: PackedInt32Array = Geometry2D.triangulate_polygon(pts_2d)
	if tri_indices.is_empty():
		# Fallback fan triangulation if ear clipping fails
		var fallback: PackedInt32Array = PackedInt32Array()
		for i in range(1, n_verts - 1):
			fallback.append(indices[0])
			fallback.append(indices[i])
			fallback.append(indices[i + 1])
		return fallback
	
	var final_tris: PackedInt32Array = PackedInt32Array()
	for t_idx in tri_indices:
		final_tris.append(indices[t_idx])
	return final_tris

## Raycasts against all faces in this mesh data.
## Returns Dictionary with { "hit": bool, "face_idx": int, "point": Vector3, "distance": float, "normal": Vector3 }
func raycast(ray_origin: Vector3, ray_dir: Vector3) -> Dictionary:
	var best_hit: Dictionary = {
		"hit": false,
		"face_idx": -1,
		"point": Vector3.ZERO,
		"distance": INF,
		"normal": Vector3.ZERO
	}
	
	var ray_dir_norm: Vector3 = ray_dir.normalized()
	
	for f_idx in range(faces.size()):
		var tris: PackedInt32Array = get_face_triangles(f_idx)
		var num_tris: int = tris.size() / 3
		for t in range(num_tris):
			var v0: Vector3 = vertices[tris[t * 3]]
			var v1: Vector3 = vertices[tris[t * 3 + 1]]
			var v2: Vector3 = vertices[tris[t * 3 + 2]]
			
			var hit_pt: Variant = Geometry3D.ray_intersects_triangle(ray_origin, ray_dir_norm, v0, v1, v2)
			if hit_pt != null:
				var hit_vec: Vector3 = hit_pt
				var dist: float = ray_origin.distance_to(hit_vec)
				if dist < best_hit["distance"]:
					best_hit["hit"] = true
					best_hit["face_idx"] = f_idx
					best_hit["point"] = hit_vec
					best_hit["distance"] = dist
					best_hit["normal"] = get_face_normal(f_idx)
	
	return best_hit

## Raycasts against vertices in this mesh to find the closest vertex near the ray.
## Returns vertex index, or -1 if none within max_dist.
func pick_vertex(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 0.35) -> int:
	var best_idx: int = -1
	var best_ray_dist: float = INF
	var dir_norm: Vector3 = ray_dir.normalized()
	
	for i in range(vertices.size()):
		var v: Vector3 = vertices[i]
		var to_v: Vector3 = v - ray_origin
		var proj_t: float = to_v.dot(dir_norm)
		if proj_t < 0.0:
			continue
		var closest_pt: Vector3 = ray_origin + dir_norm * proj_t
		var perp_dist: float = v.distance_to(closest_pt)
		if perp_dist <= max_dist and proj_t < best_ray_dist:
			best_ray_dist = proj_t
			best_idx = i
	
	return best_idx

## Raycasts against all edges in this mesh to find the closest edge near the ray.
## Returns Vector2i(v0, v1) edge pair, or Vector2i(-1, -1) if none within max_dist.
func pick_edge(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 0.3) -> Vector2i:
	var edges: Array[Vector2i] = get_all_edges()
	var best_edge: Vector2i = Vector2i(-1, -1)
	var best_dist: float = INF
	var dir_norm: Vector3 = ray_dir.normalized()
	var ray_end: Vector3 = ray_origin + dir_norm * 1000.0
	
	for e in edges:
		if e.x < vertices.size() and e.y < vertices.size():
			var v0: Vector3 = vertices[e.x]
			var v1: Vector3 = vertices[e.y]
			var pts: PackedVector3Array = Geometry3D.get_closest_points_between_segments(ray_origin, ray_end, v0, v1)
			if pts.size() >= 2:
				var gap: float = pts[0].distance_to(pts[1])
				var ray_t: float = ray_origin.distance_to(pts[0])
				if gap <= max_dist and ray_t < best_dist:
					best_dist = ray_t
					best_edge = e
	
	return best_edge

## Returns 3D midpoint of an edge
func get_edge_midpoint(edge: Vector2i) -> Vector3:
	if edge.x >= 0 and edge.y >= 0 and edge.x < vertices.size() and edge.y < vertices.size():
		return (vertices[edge.x] + vertices[edge.y]) * 0.5
	return Vector3.ZERO

## Returns length of an edge in meters
func get_edge_length(edge: Vector2i) -> float:
	if edge.x >= 0 and edge.y >= 0 and edge.x < vertices.size() and edge.y < vertices.size():
		return vertices[edge.x].distance_to(vertices[edge.y])
	return 0.0

## Computes metric UV coordinate for a vertex on a face
func compute_face_uv(vertex: Vector3, normal: Vector3, uv_scale: Vector2, uv_offset: Vector2) -> Vector2:
	var abs_norm: Vector3 = normal.abs()
	var raw_uv: Vector2 = Vector2.ZERO
	
	if abs_norm.y >= abs_norm.x and abs_norm.y >= abs_norm.z:
		# Top / Bottom
		raw_uv = Vector2(vertex.x, vertex.z)
		if normal.y < 0:
			raw_uv.x = -raw_uv.x
	elif abs_norm.x >= abs_norm.y and abs_norm.x >= abs_norm.z:
		# Left / Right
		raw_uv = Vector2(vertex.z, vertex.y)
		if normal.x < 0:
			raw_uv.x = -raw_uv.x
	else:
		# Front / Back
		raw_uv = Vector2(vertex.x, vertex.y)
		if normal.z < 0:
			raw_uv.x = -raw_uv.x
	
	return raw_uv * uv_scale + uv_offset

## Converts GreyboxMeshData into a Godot ArrayMesh with surfaces grouped by material
func to_array_mesh(materials: Array = []) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	if vertices.is_empty() or faces.is_empty():
		return mesh
	
	# Group faces by material_id
	var mat_faces: Dictionary = {}
	for f_idx in range(faces.size()):
		var m_id: int = faces[f_idx].get("material_id", 0)
		if not mat_faces.has(m_id):
			mat_faces[m_id] = []
		mat_faces[m_id].append(f_idx)
	
	for m_id in mat_faces.keys():
		var face_list: Array = mat_faces[m_id]
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		
		for f_idx in face_list:
			var normal: Vector3 = get_face_normal(f_idx)
			var f_color: Color = faces[f_idx].get("color", Color.WHITE)
			var uv_offset: Vector2 = faces[f_idx].get("uv_offset", Vector2.ZERO)
			var uv_scale: Vector2 = faces[f_idx].get("uv_scale", Vector2.ONE)
			var tris: PackedInt32Array = get_face_triangles(f_idx)
			
			var tri_count: int = tris.size() / 3
			# Godot SurfaceTool expects CW front-facing triangles; GreyboxMeshData stores CCW outward faces.
			for t in range(tri_count):
				for corner in [tris[t * 3], tris[t * 3 + 2], tris[t * 3 + 1]]:
					var v: Vector3 = vertices[corner]
					var uv: Vector2 = compute_face_uv(v, normal, uv_scale, uv_offset)
					
					st.set_normal(normal)
					st.set_color(f_color)
					st.set_uv(uv)
					st.add_vertex(v)
		
		st.generate_tangents()
		st.commit(mesh)
		
		var surface_idx: int = mesh.get_surface_count() - 1
		if m_id >= 0 and m_id < materials.size() and materials[m_id] != null:
			mesh.surface_set_material(surface_idx, materials[m_id])
	
	return mesh

## Cleans up any vertices that are not referenced by any face
func clean_orphaned_vertices() -> void:
	var used_indices: Dictionary = {}
	for f in faces:
		var indices: PackedInt32Array = f.get("indices", PackedInt32Array())
		for idx in indices:
			used_indices[idx] = true
	
	var old_to_new: Dictionary = {}
	var new_verts: PackedVector3Array = PackedVector3Array()
	
	for i in range(vertices.size()):
		if used_indices.has(i):
			old_to_new[i] = new_verts.size()
			new_verts.append(vertices[i])
	
	vertices = new_verts
	for f in faces:
		var indices: PackedInt32Array = f.get("indices", PackedInt32Array())
		var remapped: PackedInt32Array = PackedInt32Array()
		for old_idx in indices:
			remapped.append(old_to_new.get(old_idx, 0))
		f["indices"] = remapped

## Returns AABB bounding box for the mesh
func get_bounds() -> AABB:
	if vertices.is_empty():
		return AABB()
	var aabb: AABB = AABB(vertices[0], Vector3.ZERO)
	for i in range(1, vertices.size()):
		aabb = aabb.expand(vertices[i])
	return aabb

## Serialization to Dictionary
func to_dict() -> Dictionary:
	var verts_arr: Array = []
	for v in vertices:
		verts_arr.append([v.x, v.y, v.z])
	
	var faces_arr: Array = []
	for f in faces:
		var idx_arr: Array = []
		for idx in f.get("indices", PackedInt32Array()):
			idx_arr.append(idx)
		
		var col: Color = f.get("color", Color.WHITE)
		var uvo: Vector2 = f.get("uv_offset", Vector2.ZERO)
		var uvs: Vector2 = f.get("uv_scale", Vector2.ONE)
		
		faces_arr.append({
			"indices": idx_arr,
			"material_id": f.get("material_id", 0),
			"color": [col.r, col.g, col.b, col.a],
			"uv_offset": [uvo.x, uvo.y],
			"uv_scale": [uvs.x, uvs.y],
			"smooth": f.get("smooth", false)
		})
	
	return {
		"vertices": verts_arr,
		"faces": faces_arr
	}

## Deserialization from Dictionary
func from_dict(d: Dictionary) -> void:
	clear()
	var verts_arr: Array = d.get("vertices", [])
	for v_item in verts_arr:
		if v_item is Array and v_item.size() >= 3:
			vertices.append(Vector3(v_item[0], v_item[1], v_item[2]))
	
	var faces_arr: Array = d.get("faces", [])
	for f_item in faces_arr:
		if f_item is Dictionary:
			var idx_arr: Array = f_item.get("indices", [])
			var packed_idx: PackedInt32Array = PackedInt32Array()
			for idx in idx_arr:
				packed_idx.append(int(idx))
			
			var col_arr: Array = f_item.get("color", [1, 1, 1, 1])
			var col: Color = Color(col_arr[0], col_arr[1], col_arr[2], col_arr[3]) if col_arr.size() >= 4 else Color.WHITE
			
			var uvo_arr: Array = f_item.get("uv_offset", [0, 0])
			var uvo: Vector2 = Vector2(uvo_arr[0], uvo_arr[1]) if uvo_arr.size() >= 2 else Vector2.ZERO
			
			var uvs_arr: Array = f_item.get("uv_scale", [1, 1])
			var uvs: Vector2 = Vector2(uvs_arr[0], uvs_arr[1]) if uvs_arr.size() >= 2 else Vector2.ONE
			
			faces.append({
				"indices": packed_idx,
				"material_id": f_item.get("material_id", 0),
				"color": col,
				"uv_offset": uvo,
				"uv_scale": uvs,
				"smooth": f_item.get("smooth", false)
			})

## Deep copy
func clone() -> GreyboxMeshData:
	var copy: GreyboxMeshData = GreyboxMeshData.new()
	copy.vertices = vertices.duplicate()
	for f in faces:
		var f_copy: Dictionary = f.duplicate()
		f_copy["indices"] = f.get("indices", PackedInt32Array()).duplicate()
		copy.faces.append(f_copy)
	return copy

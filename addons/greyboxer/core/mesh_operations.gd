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

## Insets a face inward by a specified thickness, creating an outer border and inner face.
## Returns the new inner face index.
static func inset_face(mesh_data: GreyboxMeshData, face_idx: int, inset_amount: float) -> int:
	if face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return -1
	
	var orig_indices: PackedInt32Array = mesh_data.get_face_indices(face_idx)
	var n_verts: int = orig_indices.size()
	if n_verts < 3:
		return -1
	
	var center: Vector3 = mesh_data.get_face_center(face_idx)
	var mat_id: int = mesh_data.get_face_material(face_idx)
	var col: Color = mesh_data.get_face_color(face_idx)
	var smooth: bool = mesh_data.faces[face_idx].get("smooth", false)
	
	# Create new inner vertices
	var inner_indices: PackedInt32Array = PackedInt32Array()
	for i in range(n_verts):
		var p: Vector3 = mesh_data.vertices[orig_indices[i]]
		var to_center: Vector3 = center - p
		var dist_to_c: float = to_center.length()
		
		var effective_inset: float = minf(inset_amount, dist_to_c * 0.9)
		var new_pos: Vector3 = p + to_center.normalized() * effective_inset if dist_to_c > 0.0001 else p
		var new_v_idx: int = mesh_data.add_vertex(new_pos)
		inner_indices.append(new_v_idx)
	
	# Create border quad faces
	for i in range(n_verts):
		var a: int = orig_indices[i]
		var b: int = orig_indices[(i + 1) % n_verts]
		var in_a: int = inner_indices[i]
		var in_b: int = inner_indices[(i + 1) % n_verts]
		
		# Quad connecting [a, b, in_b, in_a]
		mesh_data.add_face(PackedInt32Array([a, b, in_b, in_a]), mat_id, col, smooth)
	
	# Update the original face to be the inner face
	mesh_data.set_face_indices(face_idx, inner_indices)
	return face_idx

## Bevels / chamfers a face by creating an inset and offsetting along normal
static func bevel_face(mesh_data: GreyboxMeshData, face_idx: int, bevel_amount: float) -> int:
	if face_idx < 0 or face_idx >= mesh_data.get_face_count():
		return -1
	
	var inner_face: int = inset_face(mesh_data, face_idx, bevel_amount)
	if inner_face >= 0:
		var normal: Vector3 = mesh_data.get_face_normal(inner_face)
		var inner_indices: PackedInt32Array = mesh_data.get_face_indices(inner_face)
		for idx in inner_indices:
			mesh_data.vertices[idx] += normal * bevel_amount
	return inner_face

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

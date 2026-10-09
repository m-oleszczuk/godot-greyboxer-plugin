@tool
class_name GreyboxOBJExporter
extends RefCounted

## Exports GreyboxMeshData to standard Wavefront .OBJ and .MTL files.
## Compatible with Blender, Maya, 3ds Max, Unreal Engine, and Godot.

static func export_mesh_data(mesh_data: GreyboxMeshData, file_path: String, object_name: String = "GreyboxObject") -> bool:
	if mesh_data == null or mesh_data.get_vertex_count() == 0:
		push_error("GreyboxOBJExporter: Cannot export empty mesh data.")
		return false
	
	var obj_file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if obj_file == null:
		push_error("GreyboxOBJExporter: Failed to open file for writing: " + file_path)
		return false
	
	var mtl_path: String = file_path.get_basename() + ".mtl"
	var mtl_filename: String = mtl_path.get_file()
	
	obj_file.store_line("# Wavefront OBJ exported by Greyboxer for Godot 4")
	obj_file.store_line("# Date: " + Time.get_datetime_string_from_system())
	obj_file.store_line("mtllib " + mtl_filename)
	obj_file.store_line("o " + object_name)
	obj_file.store_line("")
	
	# Vertices (v x y z)
	for v in mesh_data.vertices:
		obj_file.store_line("v %.6f %.6f %.6f" % [v.x, v.y, v.z])
	obj_file.store_line("")
	
	# Compute and export normals per face
	var face_count: int = mesh_data.get_face_count()
	for f_idx in range(face_count):
		var norm: Vector3 = mesh_data.get_face_normal(f_idx)
		obj_file.store_line("vn %.6f %.6f %.6f" % [norm.x, norm.y, norm.z])
	obj_file.store_line("")
	
	# Generate UVs (vt u v)
	var vt_index_map: Dictionary = {} # (f_idx, vert_idx) -> 1-based vt index
	var current_vt_idx: int = 1
	for f_idx in range(face_count):
		var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
		var norm: Vector3 = mesh_data.get_face_normal(f_idx)
		var uvs: Vector2 = mesh_data.faces[f_idx].get("uv_scale", Vector2.ONE)
		var uvo: Vector2 = mesh_data.faces[f_idx].get("uv_offset", Vector2.ZERO)
		
		for vert_idx in indices:
			var v_pos: Vector3 = mesh_data.vertices[vert_idx]
			var uv: Vector2 = mesh_data.compute_face_uv(v_pos, norm, uvs, uvo)
			obj_file.store_line("vt %.6f %.6f" % [uv.x, uv.y])
			vt_index_map[Vector2i(f_idx, vert_idx)] = current_vt_idx
			current_vt_idx += 1
	obj_file.store_line("")
	
	# Group faces by material
	var mat_faces: Dictionary = {}
	for f_idx in range(face_count):
		var m_id: int = mesh_data.get_face_material(f_idx)
		if not mat_faces.has(m_id):
			mat_faces[m_id] = []
		mat_faces[m_id].append(f_idx)
	
	for m_id in mat_faces.keys():
		var mat_name: String = "Material_%d" % m_id
		obj_file.store_line("usemtl " + mat_name)
		
		var last_smooth: int = -1
		for f_idx in mat_faces[m_id]:
			var is_smooth: bool = mesh_data.faces[f_idx].get("smooth", false)
			var smooth_state: int = 1 if is_smooth else 0
			if smooth_state != last_smooth:
				obj_file.store_line("s 1" if is_smooth else "s off")
				last_smooth = smooth_state
			
			var indices: PackedInt32Array = mesh_data.get_face_indices(f_idx)
			var vn_idx: int = f_idx + 1 # 1-based face normal index
			
			var face_str: String = "f"
			for vert_idx in indices:
				var v_idx: int = vert_idx + 1 # 1-based vertex index
				var vt_idx: int = vt_index_map.get(Vector2i(f_idx, vert_idx), 1)
				face_str += " %d/%d/%d" % [v_idx, vt_idx, vn_idx]
			obj_file.store_line(face_str)
		obj_file.store_line("")
	
	obj_file.close()
	
	# Write MTL file
	_export_mtl(mtl_path, mat_faces.keys())
	return true

static func _export_mtl(mtl_path: String, mat_ids: Array) -> void:
	var mtl_file: FileAccess = FileAccess.open(mtl_path, FileAccess.WRITE)
	if mtl_file == null:
		return
	
	mtl_file.store_line("# MTL file exported by Greyboxer")
	for m_id in mat_ids:
		var mat_name: String = "Material_%d" % m_id
		var diffuse: Color = Color(0.8, 0.8, 0.8)
		if m_id >= 0 and m_id < GreyboxMaterials.PRESET_COLORS.size():
			diffuse = GreyboxMaterials.PRESET_COLORS[m_id].get("color", diffuse)
		mtl_file.store_line("newmtl " + mat_name)
		mtl_file.store_line("Ka 0.200000 0.200000 0.200000")
		mtl_file.store_line("Kd %.6f %.6f %.6f" % [diffuse.r, diffuse.g, diffuse.b])
		mtl_file.store_line("Ks 0.000000 0.000000 0.000000")
		mtl_file.store_line("d 1.0")
		mtl_file.store_line("illum 2")
		mtl_file.store_line("")
	mtl_file.close()

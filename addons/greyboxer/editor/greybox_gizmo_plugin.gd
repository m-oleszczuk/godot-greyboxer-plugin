@tool
class_name GreyboxGizmoPlugin
extends EditorNode3DGizmoPlugin

## Viewport 3D Gizmo for visualizing wireframes, hover preselection, multi-selection highlights,
## and interactive real-time handles for Face Push/Pull, Extrude, Edge move, and Vertex manipulation.

var _drag_states: Dictionary = {}

func _init() -> void:
	create_material("wireframe", Color(1.0, 1.0, 1.0, 0.25))
	create_material("selected_edge", Color(1.0, 0.65, 0.15, 1.0))
	create_material("secondary_face", Color(0.25, 0.95, 0.45, 1.0))
	create_material("bridge_guide", Color(0.4, 0.95, 0.65, 0.75))
	create_material("hover_edge", Color(0.2, 0.8, 1.0, 0.9))
	create_material("hover_vertex", Color(0.2, 0.9, 1.0, 1.0))
	create_material("selected_vertex", Color(1.0, 0.8, 0.1, 1.0))
	create_material("push_shaft", Color(0.15, 0.85, 0.9, 1.0))
	create_material("extrude_shaft", Color(1.0, 0.55, 0.15, 1.0))
	create_handle_material("handles")
	create_handle_material("extrude_handles")
	create_handle_material("vertex_handles")

func _has_gizmo(for_node_3d: Node3D) -> bool:
	return for_node_3d is GreyboxMesh3D

func _get_gizmo_name() -> String:
	return "GreyboxMesh3D"

func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node == null or node.mesh_data == null:
		return
	
	var md: GreyboxMeshData = node.mesh_data
	if md.get_vertex_count() == 0:
		return
	
	# Draw wireframe edges
	var edges: Array[Vector2i] = md.get_all_edges()
	var wire_lines: PackedVector3Array = PackedVector3Array()
	for e in edges:
		if e.x < md.vertices.size() and e.y < md.vertices.size():
			wire_lines.append(md.vertices[e.x])
			wire_lines.append(md.vertices[e.y])
	
	if not wire_lines.is_empty():
		gizmo.add_lines(wire_lines, get_material("wireframe", gizmo))
	
	# ----------------- FACE MODE -----------------
	if node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
		# Hover Preselection highlight
		if node.hovered_face_index >= 0 and node.hovered_face_index < md.get_face_count():
			if node.hovered_face_index != node.selected_face_index and not node.selected_face_indices.has(node.hovered_face_index):
				var h_edges: Array[Vector2i] = md.get_face_edges(node.hovered_face_index)
				var hover_lines: PackedVector3Array = PackedVector3Array()
				for he in h_edges:
					if he.x < md.vertices.size() and he.y < md.vertices.size():
						hover_lines.append(md.vertices[he.x])
						hover_lines.append(md.vertices[he.y])
				if not hover_lines.is_empty():
					gizmo.add_lines(hover_lines, get_material("hover_edge", gizmo))
		
		# Selected faces visualization
		var active_faces: Array[int] = []
		for f_i in node.selected_face_indices:
			if f_i >= 0 and f_i < md.get_face_count() and not active_faces.has(f_i):
				active_faces.append(f_i)
		if node.selected_face_index >= 0 and node.selected_face_index < md.get_face_count() and not active_faces.has(node.selected_face_index):
			active_faces.append(node.selected_face_index)
		
		for f_idx in active_faces:
			var face_outline: PackedVector3Array = PackedVector3Array()
			var f_edges: Array[Vector2i] = md.get_face_edges(f_idx)
			for fe in f_edges:
				if fe.x < md.vertices.size() and fe.y < md.vertices.size():
					face_outline.append(md.vertices[fe.x])
					face_outline.append(md.vertices[fe.y])
			
			var f_indices: PackedInt32Array = md.get_face_indices(f_idx)
			if f_indices.size() >= 4:
				face_outline.append(md.vertices[f_indices[0]])
				face_outline.append(md.vertices[f_indices[2]])
			
			var mat_key: String = "selected_edge" if (f_idx == node.selected_face_index or active_faces.size() == 1) else "secondary_face"
			if not face_outline.is_empty():
				gizmo.add_lines(face_outline, get_material(mat_key, gizmo))
			
			if active_faces.size() == 2:
				_add_crosshair(gizmo, md.get_face_center(f_idx), 0.1, mat_key)
		
		if active_faces.size() == 2:
			var c_a: Vector3 = md.get_face_center(active_faces[0])
			var c_b: Vector3 = md.get_face_center(active_faces[1])
			gizmo.add_lines(PackedVector3Array([c_a, c_b]), get_material("bridge_guide", gizmo))
		
		# Primary selected face handles: Handle 0 = Push/Pull, Handle 1 = Extrude
		if node.selected_face_index >= 0 and node.selected_face_index < md.get_face_count():
			var center: Vector3 = md.get_face_center(node.selected_face_index)
			var normal: Vector3 = md.get_face_normal(node.selected_face_index)
			
			var h_push_pos: Vector3 = center + normal * 0.75
			var h_ext_pos: Vector3 = center + normal * 1.4
			
			# Cyan line for Push/Pull shaft
			gizmo.add_lines(PackedVector3Array([center, h_push_pos]), get_material("push_shaft", gizmo))
			# Orange line for Extrude shaft
			gizmo.add_lines(PackedVector3Array([h_push_pos, h_ext_pos]), get_material("extrude_shaft", gizmo))
			
			# Add both interactive handles
			var handle_pts: PackedVector3Array = PackedVector3Array([h_push_pos, h_ext_pos])
			var handle_ids: PackedInt32Array = PackedInt32Array([0, 1])
			gizmo.add_handles(handle_pts, get_material("handles", gizmo), handle_ids)
	
	# ----------------- VERTEX MODE -----------------
	elif node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
		var handle_ids: PackedInt32Array = PackedInt32Array()
		for i in range(md.vertices.size()):
			handle_ids.append(i)
		gizmo.add_handles(md.vertices, get_material("vertex_handles", gizmo), handle_ids)
		
		# Hovered vertex highlight
		if node.hovered_vertex_index >= 0 and node.hovered_vertex_index < md.vertices.size():
			var hv: Vector3 = md.vertices[node.hovered_vertex_index]
			_add_crosshair(gizmo, hv, 0.12, "hover_vertex")
		
		# Selected vertex highlight
		if node.selected_vertex_index >= 0 and node.selected_vertex_index < md.vertices.size():
			var sv: Vector3 = md.vertices[node.selected_vertex_index]
			_add_crosshair(gizmo, sv, 0.15, "selected_vertex")
		for sv_idx in node.selected_vertex_indices:
			if sv_idx >= 0 and sv_idx < md.vertices.size() and sv_idx != node.selected_vertex_index:
				_add_crosshair(gizmo, md.vertices[sv_idx], 0.12, "selected_vertex")
	
	# ----------------- EDGE MODE -----------------
	elif node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
		# Hovered edge
		if node.hovered_edge.x >= 0 and node.hovered_edge.y >= 0:
			if node.hovered_edge.x < md.vertices.size() and node.hovered_edge.y < md.vertices.size():
				var h_pts: PackedVector3Array = PackedVector3Array([
					md.vertices[node.hovered_edge.x],
					md.vertices[node.hovered_edge.y]
				])
				gizmo.add_lines(h_pts, get_material("hover_edge", gizmo))
		
		# Selected edge
		if node.selected_edge.x >= 0 and node.selected_edge.y >= 0:
			if node.selected_edge.x < md.vertices.size() and node.selected_edge.y < md.vertices.size():
				var v_a: Vector3 = md.vertices[node.selected_edge.x]
				var v_b: Vector3 = md.vertices[node.selected_edge.y]
				var s_pts: PackedVector3Array = PackedVector3Array([v_a, v_b])
				gizmo.add_lines(s_pts, get_material("selected_edge", gizmo))
				
				# Endpoint markers and clear midpoint handle indicator
				_add_crosshair(gizmo, v_a, 0.08, "selected_edge")
				_add_crosshair(gizmo, v_b, 0.08, "selected_edge")
				var mid: Vector3 = (v_a + v_b) * 0.5
				_add_crosshair(gizmo, mid, 0.14, "push_shaft")
				gizmo.add_handles(PackedVector3Array([mid]), get_material("handles", gizmo), PackedInt32Array([0]))

func _add_crosshair(gizmo: EditorNode3DGizmo, pos: Vector3, sz: float, mat_name: String) -> void:
	var lines: PackedVector3Array = PackedVector3Array([
		pos + Vector3(-sz, 0, 0), pos + Vector3(sz, 0, 0),
		pos + Vector3(0, -sz, 0), pos + Vector3(0, sz, 0),
		pos + Vector3(0, 0, -sz), pos + Vector3(0, 0, sz)
	])
	gizmo.add_lines(lines, get_material(mat_name, gizmo))

func _get_handle_name(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool) -> String:
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node == null:
		return "Handle"
	if node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
		if handle_id == 0:
			return "Push / Pull Face (Shift+Drag to Extrude)"
		elif handle_id == 1:
			return "Extrude Face"
	elif node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
		return "Move Vertex %d" % handle_id
	elif node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
		return "Move Edge"
	return "Handle"

func _get_handle_value(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool) -> Variant:
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node == null or node.mesh_data == null:
		return null
	
	var extrude_mode: bool = (handle_id == 1) or (
		node.current_mode == GreyboxMesh3D.SelectionMode.FACE
		and handle_id == 0
		and Input.is_key_pressed(KEY_SHIFT)
	)
	var state: Dictionary = {
		"mesh_data": node.mesh_data.clone(),
		"initial_vertices": node.mesh_data.vertices.duplicate(),
		"face_idx": node.selected_face_index,
		"face_indices": node.selected_face_indices.duplicate(),
		"edge": node.selected_edge,
		"handle_id": handle_id,
		"mode": node.current_mode,
		"extrude_mode": extrude_mode
	}
	_drag_states[node.get_instance_id()] = state
	return state

func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool, camera: Camera3D, screen_pos: Vector2) -> void:
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node == null or node.mesh_data == null:
		return
	
	var inst_id: int = node.get_instance_id()
	if not _drag_states.has(inst_id):
		_get_handle_value(gizmo, handle_id, secondary)
	
	var state: Dictionary = _drag_states.get(inst_id, {})
	var base_data: GreyboxMeshData = state.get("mesh_data", null)
	if base_data == null:
		return
	
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = camera.project_ray_normal(screen_pos)
	var step_size: float = maxf(0.05, node.grid_scale if node.use_world_grid else 0.5)
	
	# ----------------- FACE DRAG -----------------
	if node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
		var f_idx: int = state.get("face_idx", -1)
		if f_idx < 0 or f_idx >= base_data.get_face_count():
			return
		
		var center_local: Vector3 = base_data.get_face_center(f_idx)
		var norm_local: Vector3 = base_data.get_face_normal(f_idx)
		var center_world: Vector3 = node.global_transform * center_local
		var norm_world: Vector3 = (node.global_transform.basis * norm_local).normalized()
		
		# Distance along normal line
		var dist_s: float = _project_ray_to_line(ray_origin, ray_dir, center_world, norm_world, camera)
		var h_rest: float = 0.75 if handle_id == 0 else 1.4
		var raw_delta: float = dist_s - h_rest
		var snapped_delta: float = snappedf(raw_delta, step_size)
		
		var new_data: GreyboxMeshData = base_data.clone()
		var targets: Array[int] = state.get("face_indices", [])
		if targets.is_empty():
			targets = [f_idx]
		
		if state.get("extrude_mode", handle_id == 1):
			# Extrude (Handle 1 or Shift+Drag on Handle 0)
			if abs(snapped_delta) >= step_size * 0.5:
				GreyboxMeshOperations.extrude_faces(new_data, targets, snapped_delta)
		else:
			# Push / Pull
			GreyboxMeshOperations.translate_faces(new_data, targets, norm_local * snapped_delta)
		
		node.mesh_data = new_data
		node.rebuild_mesh(false)
		gizmo.get_plugin()._redraw(gizmo)
	
	# ----------------- VERTEX DRAG -----------------
	elif node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
		var v_idx: int = handle_id
		var init_verts: PackedVector3Array = state.get("initial_vertices", PackedVector3Array())
		if v_idx < 0 or v_idx >= init_verts.size():
			return
		
		var v_init_world: Vector3 = node.global_transform * init_verts[v_idx]
		var cam_plane_n: Vector3 = -camera.global_transform.basis.z
		var denom: float = ray_dir.dot(cam_plane_n)
		if abs(denom) > 0.0001:
			var t: float = (v_init_world - ray_origin).dot(cam_plane_n) / denom
			var p_world: Vector3 = ray_origin + ray_dir * t
			var p_local: Vector3 = node.global_transform.affine_inverse() * p_world
			p_local = Vector3(
				snappedf(p_local.x, step_size),
				snappedf(p_local.y, step_size),
				snappedf(p_local.z, step_size)
			)
			
			var new_data: GreyboxMeshData = base_data.clone()
			new_data.vertices[v_idx] = p_local
			node.mesh_data = new_data
			node.rebuild_mesh(false)
			gizmo.get_plugin()._redraw(gizmo)
	
	# ----------------- EDGE DRAG -----------------
	elif node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
		var edge: Vector2i = state.get("edge", Vector2i(-1, -1))
		var init_verts: PackedVector3Array = state.get("initial_vertices", PackedVector3Array())
		if edge.x >= 0 and edge.y >= 0 and edge.x < init_verts.size() and edge.y < init_verts.size():
			var mid_local: Vector3 = (init_verts[edge.x] + init_verts[edge.y]) * 0.5
			var mid_world: Vector3 = node.global_transform * mid_local
			var cam_plane_n: Vector3 = -camera.global_transform.basis.z
			var denom: float = ray_dir.dot(cam_plane_n)
			if abs(denom) > 0.0001:
				var t: float = (mid_world - ray_origin).dot(cam_plane_n) / denom
				var p_world: Vector3 = ray_origin + ray_dir * t
				var p_local: Vector3 = node.global_transform.affine_inverse() * p_world
				var delta: Vector3 = p_local - mid_local
				delta = Vector3(
					snappedf(delta.x, step_size),
					snappedf(delta.y, step_size),
					snappedf(delta.z, step_size)
				)
				
				var new_data: GreyboxMeshData = base_data.clone()
				new_data.vertices[edge.x] = init_verts[edge.x] + delta
				new_data.vertices[edge.y] = init_verts[edge.y] + delta
				node.mesh_data = new_data
				node.rebuild_mesh(false)
				gizmo.get_plugin()._redraw(gizmo)

func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool, restore: Variant, cancel: bool = false) -> void:
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node == null:
		return
	
	var inst_id: int = node.get_instance_id()
	_drag_states.erase(inst_id)
	
	if cancel:
		if restore is Dictionary and restore.has("mesh_data"):
			node.set_mesh_data(restore["mesh_data"])
		else:
			node.update_collision()
		node.update_gizmos()
		return
	
	if restore is Dictionary and restore.has("mesh_data"):
		var old_data: GreyboxMeshData = restore["mesh_data"]
		var new_data: GreyboxMeshData = node.mesh_data.clone()
		var ur: EditorUndoRedoManager = EditorInterface.get_editor_undo_redo()
		if ur != null:
			var act_label: String = _get_handle_name(gizmo, handle_id, secondary)
			if node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
				act_label = "Extrude Face" if restore.get("extrude_mode", false) else "Push / Pull Face"
			var act_name: String = "Greybox: " + act_label
			ur.create_action(act_name)
			ur.add_do_method(node, "set_mesh_data", new_data)
			ur.add_undo_method(node, "set_mesh_data", old_data)
			ur.commit_action()
		else:
			node.sync_mesh_data_dict()
			node.rebuild_mesh()
	else:
		node.update_collision()
	
	node.update_gizmos()

## Closest point on line L(s) = L0 + s * DL to ray (R0, DR)
func _project_ray_to_line(ray_origin: Vector3, ray_dir: Vector3, line_origin: Vector3, line_dir: Vector3, camera: Camera3D) -> float:
	var w0: Vector3 = line_origin - ray_origin
	var a: float = line_dir.dot(line_dir)
	var b: float = line_dir.dot(ray_dir)
	var c: float = ray_dir.dot(ray_dir)
	var d: float = line_dir.dot(w0)
	var e: float = ray_dir.dot(w0)
	var denom: float = a * c - b * b
	
	if denom > 0.001:
		return (b * e - c * d) / denom
	
	# Fallback camera plane projection
	var cam_plane_n: Vector3 = -camera.global_transform.basis.z
	var ray_denom: float = ray_dir.dot(cam_plane_n)
	if abs(ray_denom) > 0.0001:
		var t: float = (line_origin - ray_origin).dot(cam_plane_n) / ray_denom
		var hit_pt: Vector3 = ray_origin + ray_dir * t
		return (hit_pt - line_origin).dot(line_dir)
	
	return 0.0

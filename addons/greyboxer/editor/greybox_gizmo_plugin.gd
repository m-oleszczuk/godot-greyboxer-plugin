@tool
class_name GreyboxGizmoPlugin
extends EditorNode3DGizmoPlugin

## Viewport 3D Gizmo for visualizing wireframes, face selection highlights, and extrude handles.

func _init() -> void:
	create_material("wireframe", Color(1.0, 1.0, 1.0, 0.35))
	create_material("selected_edge", Color(1.0, 0.75, 0.2, 0.95))
	create_material("selected_face", Color(1.0, 0.55, 0.1, 0.4))
	create_handle_material("handles")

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
	
	# Face Mode visualization
	if node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
		if node.selected_face_index >= 0 and node.selected_face_index < md.get_face_count():
			var f_idx: int = node.selected_face_index
			var tris: PackedInt32Array = md.get_face_triangles(f_idx)
			
			# Selected face perimeter and triangulated edges
			var face_outline: PackedVector3Array = PackedVector3Array()
			var f_edges: Array[Vector2i] = md.get_face_edges(f_idx)
			for fe in f_edges:
				if fe.x < md.vertices.size() and fe.y < md.vertices.size():
					face_outline.append(md.vertices[fe.x])
					face_outline.append(md.vertices[fe.y])
			
			if not face_outline.is_empty():
				gizmo.add_lines(face_outline, get_material("selected_edge", gizmo))
			
			# Normal handle arrow from face center
			var center: Vector3 = md.get_face_center(f_idx)
			var normal: Vector3 = md.get_face_normal(f_idx)
			var handle_pos: Vector3 = center + normal * 0.8
			
			var arrow: PackedVector3Array = PackedVector3Array([center, handle_pos])
			gizmo.add_lines(arrow, get_material("selected_edge", gizmo))
			
			# Interactive handle at the tip of the normal
			gizmo.add_handles(PackedVector3Array([handle_pos]), get_material("handles", gizmo), PackedInt32Array([0]))
	
	# Vertex Mode visualization
	elif node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
		var handle_ids: PackedInt32Array = PackedInt32Array()
		for i in range(md.vertices.size()):
			handle_ids.append(i)
		gizmo.add_handles(md.vertices, get_material("handles", gizmo), handle_ids)

func _get_handle_name(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool) -> String:
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node == null:
		return "Handle"
	if node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
		return "Extrude Face"
	elif node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
		return "Vertex %d" % handle_id
	return "Handle"

func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool, camera: Camera3D, point: Vector2) -> void:
	# Handled dynamically or via toolbar operations
	pass

func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool, restore: Variant, cancel: bool = false) -> void:
	var node: GreyboxMesh3D = gizmo.get_node_3d() as GreyboxMesh3D
	if node != null:
		node.sync_mesh_data_dict()
		node.rebuild_mesh()

@tool
class_name GreyboxerPlugin
extends EditorPlugin

## Main EditorPlugin entry point for Greyboxer.
## Integrates 3D viewport picking, spatial toolbar, right dock, undo/redo, and gizmos.

var gizmo_plugin: GreyboxGizmoPlugin
var dock: GreyboxDock
var viewport_toolbar: GreyboxViewportOverlay
var _current_node: GreyboxMesh3D = null

func _enter_tree() -> void:
	# Register custom node type
	var script: Script = load("res://addons/greyboxer/core/greybox_mesh_3d.gd")
	var icon: Texture2D = load("res://addons/greyboxer/icons/icon.svg") if ResourceLoader.exists("res://addons/greyboxer/icons/icon.svg") else null
	add_custom_type("GreyboxMesh3D", "MeshInstance3D", script, icon)
	
	# Register Gizmo Plugin
	gizmo_plugin = GreyboxGizmoPlugin.new()
	add_node_3d_gizmo_plugin(gizmo_plugin)
	
	# Register Viewport Toolbar
	viewport_toolbar = GreyboxViewportOverlay.new()
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, viewport_toolbar)
	viewport_toolbar.hide()
	
	viewport_toolbar.mode_changed.connect(_on_mode_changed)
	viewport_toolbar.tool_triggered.connect(_on_viewport_tool_triggered)
	
	# Register Dock Panel
	dock = GreyboxDock.new()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	
	dock.shape_created.connect(_on_dock_shape_created)
	dock.operation_requested.connect(_on_dock_operation_requested)
	dock.material_applied.connect(_on_dock_material_applied)
	dock.bake_requested.connect(_on_dock_bake_requested)
	dock.export_requested.connect(_on_dock_export_requested)

func _exit_tree() -> void:
	remove_custom_type("GreyboxMesh3D")
	
	if gizmo_plugin != null:
		remove_node_3d_gizmo_plugin(gizmo_plugin)
		gizmo_plugin = null
	
	if viewport_toolbar != null:
		remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, viewport_toolbar)
		viewport_toolbar.queue_free()
		viewport_toolbar = null
	
	if dock != null:
		remove_control_from_docks(dock)
		dock.queue_free()
		dock = null

func _handles(object: Object) -> bool:
	return object is GreyboxMesh3D

func _edit(object: Object) -> void:
	_current_node = object as GreyboxMesh3D
	if dock != null:
		dock.set_target_node(_current_node)
	if viewport_toolbar != null:
		viewport_toolbar.set_target_node(_current_node)

func _make_visible(visible: bool) -> void:
	if viewport_toolbar != null:
		viewport_toolbar.visible = visible
	if not visible:
		_current_node = null

func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if _current_node == null or not is_instance_valid(_current_node):
		return AFTER_GUI_INPUT_PASS
	
	# Face selection via mouse click in 3D viewport
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
				var ray_origin: Vector3 = viewport_camera.project_ray_origin(mb.position)
				var ray_dir: Vector3 = viewport_camera.project_ray_normal(mb.position)
				
				# Transform ray to local coordinates of current node
				var xform_inv: Transform3D = _current_node.global_transform.affine_inverse()
				var local_origin: Vector3 = xform_inv * ray_origin
				var local_dir: Vector3 = xform_inv.basis * ray_dir
				
				var hit: Dictionary = _current_node.mesh_data.raycast(local_origin, local_dir)
				if hit.get("hit", false):
					_current_node.selected_face_index = hit.get("face_idx", -1)
					_current_node.update_gizmos()
					if viewport_toolbar != null:
						viewport_toolbar.update_status()
					return AFTER_GUI_INPUT_STOP
	
	# Modeling shortcuts
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
			match k.keycode:
				KEY_E:
					_execute_operation("extrude", { "distance": 1.0 })
					return AFTER_GUI_INPUT_STOP
				KEY_I:
					_execute_operation("inset", { "amount": 0.2 })
					return AFTER_GUI_INPUT_STOP
				KEY_B:
					_execute_operation("bevel", { "amount": 0.1 })
					return AFTER_GUI_INPUT_STOP
				KEY_DELETE, KEY_BACKSPACE:
					_execute_operation("delete_face", {})
					return AFTER_GUI_INPUT_STOP
				KEY_F:
					_execute_operation("flip_normal", {})
					return AFTER_GUI_INPUT_STOP
	
	return AFTER_GUI_INPUT_PASS

# ----------------- Signal Handlers & Undo/Redo -----------------

func _on_mode_changed(mode_id: int) -> void:
	if _current_node != null:
		_current_node.current_mode = mode_id as GreyboxMesh3D.SelectionMode
		_current_node.update_gizmos()

func _on_viewport_tool_triggered(tool_name: String) -> void:
	match tool_name:
		"extrude":
			_execute_operation("extrude", { "distance": 1.0 })
		"inset":
			_execute_operation("inset", { "amount": 0.2 })
		"bevel":
			_execute_operation("bevel", { "amount": 0.1 })
		"subdivide":
			_execute_operation("subdivide", {})
		"flip":
			_execute_operation("flip_normal", {})
		"delete":
			_execute_operation("delete_face", {})

func _on_dock_shape_created(shape_data: GreyboxMeshData, shape_name: String) -> void:
	var edited_scene_root: Node = get_tree().edited_scene_root
	if edited_scene_root == null:
		push_warning("Greyboxer: Open or create a 3D scene first to place shapes.")
		return
	
	var new_node: GreyboxMesh3D = GreyboxMesh3D.new()
	new_node.name = shape_name
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Create " + shape_name)
	ur.add_do_method(edited_scene_root, "add_child", new_node)
	ur.add_do_property(new_node, "owner", edited_scene_root)
	ur.add_do_method(new_node, "set_mesh_data", shape_data)
	ur.add_undo_method(edited_scene_root, "remove_child", new_node)
	ur.commit_action()
	
	# Select new node in editor
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(new_node)

func _on_dock_operation_requested(op_name: String, params: Dictionary) -> void:
	_execute_operation(op_name, params)

func _execute_operation(op_name: String, params: Dictionary) -> void:
	if _current_node == null or _current_node.mesh_data == null:
		return
	
	var old_data: GreyboxMeshData = _current_node.mesh_data.clone()
	var new_data: GreyboxMeshData = _current_node.mesh_data.clone()
	var action_name: String = "Greybox: " + op_name.capitalize()
	
	match op_name:
		"extrude":
			var dist: float = params.get("distance", 1.0)
			if _current_node.selected_face_index >= 0:
				GreyboxMeshOperations.extrude_face(new_data, _current_node.selected_face_index, dist)
		"inset":
			var amt: float = params.get("amount", 0.2)
			if _current_node.selected_face_index >= 0:
				GreyboxMeshOperations.inset_face(new_data, _current_node.selected_face_index, amt)
		"bevel":
			var b_amt: float = params.get("amount", 0.1)
			if _current_node.selected_face_index >= 0:
				GreyboxMeshOperations.bevel_face(new_data, _current_node.selected_face_index, b_amt)
		"subdivide":
			if _current_node.selected_face_index >= 0:
				GreyboxMeshOperations.subdivide_face(new_data, _current_node.selected_face_index)
		"flip_normal":
			if _current_node.selected_face_index >= 0:
				GreyboxMeshOperations.flip_face_normal(new_data, _current_node.selected_face_index)
		"flip_all":
			GreyboxMeshOperations.flip_all_normals(new_data)
		"delete_face":
			if _current_node.selected_face_index >= 0:
				GreyboxMeshOperations.delete_face(new_data, _current_node.selected_face_index)
				_current_node.selected_face_index = -1
		"weld":
			GreyboxMeshOperations.weld_vertices(new_data, 0.001)
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action(action_name)
	ur.add_do_method(_current_node, "set_mesh_data", new_data)
	ur.add_undo_method(_current_node, "set_mesh_data", old_data)
	ur.commit_action()
	
	_current_node.update_gizmos()
	if viewport_toolbar != null:
		viewport_toolbar.update_status()

func _on_dock_material_applied(mat_id: int, to_selection_only: bool) -> void:
	if _current_node == null or _current_node.mesh_data == null:
		return
	
	var old_data: GreyboxMeshData = _current_node.mesh_data.clone()
	var new_data: GreyboxMeshData = _current_node.mesh_data.clone()
	
	if to_selection_only:
		if _current_node.selected_face_index >= 0 and _current_node.selected_face_index < new_data.get_face_count():
			new_data.set_face_material(_current_node.selected_face_index, mat_id)
	else:
		for i in range(new_data.get_face_count()):
			new_data.set_face_material(i, mat_id)
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Apply Material")
	ur.add_do_method(_current_node, "set_mesh_data", new_data)
	ur.add_undo_method(_current_node, "set_mesh_data", old_data)
	ur.commit_action()

func _on_dock_bake_requested() -> void:
	if _current_node == null:
		return
	var baked: MeshInstance3D = _current_node.bake_to_static_mesh()
	if baked != null:
		push_warning("Greyboxer: Baked static mesh '%s' created successfully." % baked.name)

func _on_dock_export_requested(path: String) -> void:
	if _current_node == null:
		return
	var success: bool = _current_node.export_to_obj(ProjectSettings.globalize_path(path))
	if success:
		push_warning("Greyboxer: Successfully exported mesh to: " + path)

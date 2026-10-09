@tool
class_name GreyboxerPlugin
extends EditorPlugin

## Main EditorPlugin entry point for Greyboxer.
## Integrates 3D viewport picking, spatial toolbar, right dock, undo/redo, gizmos,
## interactive Draw Box / Carve Cut / Draw Walls tools, booleans, Alt+Click eyedropper,
## Alt+X quick action menu, smart spawning, and multi-mesh merging.

var gizmo_plugin: GreyboxGizmoPlugin
const CSGHelper: GDScript = preload("res://addons/greyboxer/core/mesh_csg.gd")
var dock: GreyboxDock
var viewport_toolbar: GreyboxViewportOverlay
var _current_node: GreyboxMesh3D = null
var _last_viewport_camera: Camera3D = null
var _eyedropper_active: bool = false
var _face_click_captured: bool = false
var _alt_click_pressed_pos: Vector2 = Vector2(-1, -1)

# Interactive Viewport Tool State ("select", "draw_box", "carve_box", "draw_walls")
var _active_tool: String = "select"
var _draw_shape: String = "box" # "box", "cylinder", "arch", "polygon"
var _draw_stage: int = 0 # 0 = idle/hover, 1 = footprint/polygon points, 2 = height/depth drag
var _draw_anchor: Vector3 = Vector3.ZERO
var _draw_corner: Vector3 = Vector3.ZERO
var _draw_normal: Vector3 = Vector3.UP
var _draw_u_axis: Vector3 = Vector3.RIGHT
var _draw_v_axis: Vector3 = Vector3.BACK
var _draw_depth: float = 0.0
var _stage2_start_mouse_y: float = 0.0
var _draw_hover_pt: Vector3 = Vector3.ZERO
var _draw_has_hover: bool = false
var _wall_points: PackedVector3Array = PackedVector3Array()
var _poly_points: PackedVector3Array = PackedVector3Array()

# Ephemeral 3D preview node (never assigned an owner, never saved to .tscn)
var _preview_mesh_instance: MeshInstance3D = null
var _preview_material: StandardMaterial3D = null

func _enter_tree() -> void:
	var script: Script = load("res://addons/greyboxer/core/greybox_mesh_3d.gd")
	var icon: Texture2D = load("res://addons/greyboxer/icons/icon.svg") if ResourceLoader.exists("res://addons/greyboxer/icons/icon.svg") else null
	add_custom_type("GreyboxMesh3D", "MeshInstance3D", script, icon)
	
	gizmo_plugin = GreyboxGizmoPlugin.new()
	add_node_3d_gizmo_plugin(gizmo_plugin)
	
	viewport_toolbar = GreyboxViewportOverlay.new()
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, viewport_toolbar)
	viewport_toolbar.hide()
	if viewport_toolbar.bottom_bar != null:
		add_control_to_container(CONTAINER_SPATIAL_EDITOR_BOTTOM, viewport_toolbar.bottom_bar)
		viewport_toolbar.bottom_bar.hide()
	
	viewport_toolbar.mode_changed.connect(_on_mode_changed)
	viewport_toolbar.tool_triggered.connect(_on_viewport_tool_triggered)
	viewport_toolbar.material_selected.connect(_on_viewport_material_selected)
	viewport_toolbar.material_applied_requested.connect(_on_viewport_material_applied_requested)
	viewport_toolbar.eyedropper_toggled.connect(_on_eyedropper_toggled)
	viewport_toolbar.active_tool_changed.connect(_on_active_tool_changed)
	viewport_toolbar.draw_shape_changed.connect(_on_draw_shape_changed)
	viewport_toolbar.quick_action_requested.connect(_on_quick_action_requested)
	viewport_toolbar.wall_action_requested.connect(_on_wall_action_requested)
	
	dock = GreyboxDock.new()
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)
	
	dock.shape_created.connect(_on_dock_shape_created)
	dock.operation_requested.connect(_on_dock_operation_requested)
	dock.rotate_requested.connect(_on_dock_rotate_requested)
	dock.material_applied.connect(_on_dock_material_applied)
	dock.select_by_material_requested.connect(_on_dock_select_by_material_requested)
	dock.pivot_requested.connect(_on_dock_pivot_requested)
	dock.merge_meshes_requested.connect(_on_dock_merge_meshes_requested)
	dock.bake_requested.connect(_on_dock_bake_requested)
	dock.export_requested.connect(_on_dock_export_requested)
	dock.boolean_requested.connect(_on_dock_boolean_requested)
	dock.draw_tool_requested.connect(_on_dock_draw_tool_requested)
	dock.draw_shape_changed.connect(_on_draw_shape_changed)
	dock.duplicate_array_requested.connect(_on_dock_duplicate_array_requested)

func _exit_tree() -> void:
	_clear_draw_preview()
	remove_custom_type("GreyboxMesh3D")
	
	if gizmo_plugin != null:
		remove_node_3d_gizmo_plugin(gizmo_plugin)
		gizmo_plugin = null
	
	if viewport_toolbar != null:
		if viewport_toolbar.bottom_bar != null:
			remove_control_from_container(CONTAINER_SPATIAL_EDITOR_BOTTOM, viewport_toolbar.bottom_bar)
			viewport_toolbar.bottom_bar.queue_free()
		remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, viewport_toolbar)
		viewport_toolbar.queue_free()
		viewport_toolbar = null
	
	if dock != null:
		remove_control_from_docks(dock)
		dock.queue_free()
		dock = null

func _handles(object: Object) -> bool:
	if _active_tool != "select":
		return object is Node3D
	return object is GreyboxMesh3D

func _edit(object: Object) -> void:
	_current_node = object as GreyboxMesh3D
	if dock != null:
		dock.set_target_node(_current_node)
	if viewport_toolbar != null:
		viewport_toolbar.set_target_node(_current_node)

func _make_visible(visible: bool) -> void:
	var show_ui: bool = visible or (_active_tool != "select")
	if viewport_toolbar != null:
		viewport_toolbar.visible = show_ui
		if viewport_toolbar.bottom_bar != null:
			viewport_toolbar.bottom_bar.visible = show_ui
	if not visible:
		if _active_tool == "select":
			_current_node = null

func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	_last_viewport_camera = viewport_camera
	
	# Global Greyboxer Hotkeys (work whenever plugin handles current 3D node)
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo:
			# Alt+X: Quick Action Menu (tsitski/ProBuilder style)
			if k.alt_pressed and not k.ctrl_pressed and not k.meta_pressed and k.keycode == KEY_X:
				if viewport_toolbar != null:
					viewport_toolbar.show_quick_menu(Vector2(DisplayServer.mouse_get_position()))
					return AFTER_GUI_INPUT_STOP
			
			# Shift+B / Shift+C / Shift+W: Interactive Viewport Creation/Carving Tools
			if k.shift_pressed and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
				match k.keycode:
					KEY_B:
						_set_active_tool("select" if _active_tool == "draw_box" else "draw_box")
						return AFTER_GUI_INPUT_STOP
					KEY_C:
						_set_active_tool("select" if _active_tool == "carve_box" else "carve_box")
						return AFTER_GUI_INPUT_STOP
					KEY_W:
						_set_active_tool("select" if _active_tool == "draw_walls" else "draw_walls")
						return AFTER_GUI_INPUT_STOP
	
	# Route to Interactive Draw / Carve / Walls Tool when active
	if _active_tool != "select":
		return _handle_draw_tool_input(viewport_camera, event)
	
	# Working Alt+Left-Click Eyedropper (click samples material; drag passes through to orbit)
	if event is InputEventMouseButton:
		var mb_alt: InputEventMouseButton = event as InputEventMouseButton
		if mb_alt.button_index == MOUSE_BUTTON_LEFT and mb_alt.alt_pressed:
			if mb_alt.pressed:
				_alt_click_pressed_pos = mb_alt.position
			elif _alt_click_pressed_pos.x >= 0.0:
				var dist: float = mb_alt.position.distance_to(_alt_click_pressed_pos)
				_alt_click_pressed_pos = Vector2(-1, -1)
				if dist < 4.0 and _sample_material_under_cursor(viewport_camera, mb_alt.position):
					return AFTER_GUI_INPUT_STOP
	
	if _current_node == null or not is_instance_valid(_current_node):
		return AFTER_GUI_INPUT_PASS
	
	var xform_inv: Transform3D = _current_node.global_transform.affine_inverse()
	
	# Hover preselection via mouse motion
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var ray_origin: Vector3 = viewport_camera.project_ray_origin(mm.position)
		var ray_dir: Vector3 = viewport_camera.project_ray_normal(mm.position)
		var local_origin: Vector3 = xform_inv * ray_origin
		var local_dir: Vector3 = (xform_inv.basis * ray_dir).normalized()
		
		if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
			var hit: Dictionary = _current_node.mesh_data.raycast(local_origin, local_dir)
			var new_hover: int = hit.get("face_idx", -1) if hit.get("hit", false) else -1
			if new_hover != _current_node.hovered_face_index:
				_current_node.hovered_face_index = new_hover
				_current_node.update_gizmos()
		
		elif _current_node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
			var new_v_hover: int = _current_node.mesh_data.pick_vertex(local_origin, local_dir, 0.3)
			if new_v_hover != _current_node.hovered_vertex_index:
				_current_node.hovered_vertex_index = new_v_hover
				_current_node.update_gizmos()
		
		elif _current_node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
			var new_e_hover: Vector2i = _current_node.mesh_data.pick_edge(local_origin, local_dir, 0.25)
			if new_e_hover != _current_node.hovered_edge:
				_current_node.hovered_edge = new_e_hover
				_current_node.update_gizmos()
	
	# Mouse picking (Face, Vertex, Edge, Eyedropper)
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.alt_pressed:
			if _eyedropper_active:
				if mb.pressed:
					if _sample_material_under_cursor(viewport_camera, mb.position):
						_eyedropper_active = false
						if viewport_toolbar != null:
							viewport_toolbar.set_eyedropper_active(false)
						_face_click_captured = true
						return AFTER_GUI_INPUT_STOP
				else:
					if _face_click_captured:
						_face_click_captured = false
						return AFTER_GUI_INPUT_STOP
			else:
				if mb.pressed:
					var ray_origin: Vector3 = viewport_camera.project_ray_origin(mb.position)
					var ray_dir: Vector3 = viewport_camera.project_ray_normal(mb.position)
					var local_origin: Vector3 = xform_inv * ray_origin
					var local_dir: Vector3 = (xform_inv.basis * ray_dir).normalized()
					
					if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
						var hit: Dictionary = _current_node.mesh_data.raycast(local_origin, local_dir)
						if hit.get("hit", false):
							var hit_idx: int = hit.get("face_idx", -1)
							if mb.shift_pressed:
								if _current_node.selected_face_indices.has(hit_idx):
									_current_node.selected_face_indices.erase(hit_idx)
								else:
									_current_node.selected_face_indices.append(hit_idx)
								if not _current_node.selected_face_indices.is_empty():
									_current_node.selected_face_index = _current_node.selected_face_indices[-1]
								else:
									_current_node.selected_face_index = -1
							else:
								_current_node.selected_face_index = hit_idx
								_current_node.selected_face_indices = [hit_idx]
							
							_current_node.update_gizmos()
							if viewport_toolbar != null:
								viewport_toolbar.update_status()
							_face_click_captured = true
							return AFTER_GUI_INPUT_STOP
						else:
							if not mb.shift_pressed:
								_current_node.selected_face_index = -1
								_current_node.selected_face_indices.clear()
								_current_node.update_gizmos()
								if viewport_toolbar != null:
									viewport_toolbar.update_status()
					
					elif _current_node.current_mode == GreyboxMesh3D.SelectionMode.VERTEX:
						var v_hit: int = _current_node.mesh_data.pick_vertex(local_origin, local_dir, 0.3)
						if v_hit >= 0:
							if mb.shift_pressed:
								if _current_node.selected_vertex_indices.has(v_hit):
									_current_node.selected_vertex_indices.erase(v_hit)
								else:
									_current_node.selected_vertex_indices.append(v_hit)
								_current_node.selected_vertex_index = _current_node.selected_vertex_indices[-1] if not _current_node.selected_vertex_indices.is_empty() else -1
							else:
								_current_node.selected_vertex_index = v_hit
								_current_node.selected_vertex_indices = [v_hit]
							
							_current_node.update_gizmos()
							if viewport_toolbar != null:
								viewport_toolbar.update_status()
							_face_click_captured = true
							return AFTER_GUI_INPUT_STOP
						else:
							if not mb.shift_pressed:
								_current_node.selected_vertex_index = -1
								_current_node.selected_vertex_indices.clear()
								_current_node.update_gizmos()
								if viewport_toolbar != null:
									viewport_toolbar.update_status()
					
					elif _current_node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
						var e_hit: Vector2i = _current_node.mesh_data.pick_edge(local_origin, local_dir, 0.25)
						if e_hit.x >= 0 and e_hit.y >= 0:
							_current_node.selected_edge = e_hit
							_current_node.update_gizmos()
							if viewport_toolbar != null:
								viewport_toolbar.update_status()
							_face_click_captured = true
							return AFTER_GUI_INPUT_STOP
						else:
							if not mb.shift_pressed:
								_current_node.selected_edge = Vector2i(-1, -1)
								_current_node.update_gizmos()
								if viewport_toolbar != null:
									viewport_toolbar.update_status()
				else:
					if _face_click_captured:
						_face_click_captured = false
						return AFTER_GUI_INPUT_STOP
	
	# Modeling Hotkeys
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo:
			if (k.ctrl_pressed or k.meta_pressed) and k.keycode == KEY_A:
				if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
					_current_node.select_all_faces()
					_current_node.update_gizmos()
					if viewport_toolbar != null:
						viewport_toolbar.update_status()
					return AFTER_GUI_INPUT_STOP
			
			if k.shift_pressed and k.keycode == KEY_F:
				_execute_operation("flip_normal", {})
				return AFTER_GUI_INPUT_STOP
			
			if k.keycode == KEY_ESCAPE:
				_current_node.clear_selection()
				_current_node.update_gizmos()
				if viewport_toolbar != null:
					viewport_toolbar.update_status()
				return AFTER_GUI_INPUT_STOP
			
			if not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed and not k.shift_pressed:
				var step: float = _get_active_step()
				match k.keycode:
					KEY_1:
						_set_selection_mode(GreyboxMesh3D.SelectionMode.OBJECT)
						return AFTER_GUI_INPUT_STOP
					KEY_2:
						_set_selection_mode(GreyboxMesh3D.SelectionMode.FACE)
						return AFTER_GUI_INPUT_STOP
					KEY_3:
						_set_selection_mode(GreyboxMesh3D.SelectionMode.EDGE)
						return AFTER_GUI_INPUT_STOP
					KEY_4:
						_set_selection_mode(GreyboxMesh3D.SelectionMode.VERTEX)
						return AFTER_GUI_INPUT_STOP
					KEY_P, KEY_G:
						if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
							_execute_operation("push_pull", { "distance": step })
							return AFTER_GUI_INPUT_STOP
					KEY_X:
						if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE:
							_execute_operation("extrude", { "distance": step })
							return AFTER_GUI_INPUT_STOP
					KEY_E:
						if _current_node.current_mode == GreyboxMesh3D.SelectionMode.FACE and _current_node.selected_face_index >= 0:
							_execute_operation("extrude", { "distance": step })
							return AFTER_GUI_INPUT_STOP
						return AFTER_GUI_INPUT_PASS
					KEY_I:
						_execute_operation("inset", { "amount": 0.2 })
						return AFTER_GUI_INPUT_STOP
					KEY_B:
						var segs: int = int(dock.spin_bevel_segments.value) if (dock != null and dock.spin_bevel_segments != null) else 1
						if _current_node.current_mode == GreyboxMesh3D.SelectionMode.EDGE:
							_execute_operation("bevel_edge", { "amount": 0.15, "segments": segs })
						else:
							_execute_operation("bevel", { "amount": 0.1, "segments": segs })
						return AFTER_GUI_INPUT_STOP
					KEY_M:
						var active_mat: int = _get_active_material_id()
						_on_dock_material_applied(active_mat, true)
						return AFTER_GUI_INPUT_STOP
					KEY_DELETE, KEY_BACKSPACE:
						_execute_operation("delete_face", {})
						return AFTER_GUI_INPUT_STOP
					KEY_BRACKETLEFT:
						_rotate_selected_object(Vector3.UP, -90.0, false)
						return AFTER_GUI_INPUT_STOP
					KEY_BRACKETRIGHT:
						_rotate_selected_object(Vector3.UP, 90.0, false)
						return AFTER_GUI_INPUT_STOP
	
	return AFTER_GUI_INPUT_PASS

# ----------------- Interactive Viewport Draw / Carve / Walls -----------------

func _set_active_tool(tool_mode: String) -> void:
	_active_tool = tool_mode
	_reset_draw_state()
	if viewport_toolbar != null:
		viewport_toolbar.set_active_tool_ui(tool_mode)
		var show_ui: bool = (_current_node != null) or (_active_tool != "select")
		viewport_toolbar.visible = show_ui
		if viewport_toolbar.bottom_bar != null:
			viewport_toolbar.bottom_bar.visible = show_ui
	
	# Ensure a Node3D is selected so Godot routes 3D viewport GUI events to _forward_3d_gui_input
	if _active_tool != "select":
		var sel: EditorSelection = EditorInterface.get_selection()
		var selected: Array[Node] = sel.get_selected_nodes()
		var has_node3d: bool = false
		for n in selected:
			if n is Node3D:
				has_node3d = true
				break
		if not has_node3d:
			var root: Node = get_tree().edited_scene_root
			if root is Node3D:
				sel.clear()
				sel.add_node(root)

func _reset_draw_state() -> void:
	_draw_stage = 0
	_draw_depth = 0.0
	_draw_has_hover = false
	_wall_points.clear()
	_poly_points.clear()
	_clear_draw_preview()
	_sync_draw_status_ui()

func _handle_draw_tool_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if event is InputEventKey:
		var k: InputEventKey = event as InputEventKey
		if k.pressed and not k.echo:
			if k.keycode == KEY_ESCAPE:
				if _draw_stage > 0 or not _wall_points.is_empty() or not _poly_points.is_empty():
					_reset_draw_state()
				else:
					_set_active_tool("select")
				return AFTER_GUI_INPUT_STOP
			if _active_tool == "draw_walls":
				if k.keycode == KEY_BACKSPACE and not _wall_points.is_empty():
					_wall_points.remove_at(_wall_points.size() - 1)
					_update_draw_preview()
					return AFTER_GUI_INPUT_STOP
				if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE) and _wall_points.size() >= 2:
					_commit_wall_chain(false)
					return AFTER_GUI_INPUT_STOP
			elif _draw_shape == "polygon":
				if k.keycode == KEY_BACKSPACE and _draw_stage == 1:
					if not _poly_points.is_empty():
						_poly_points.remove_at(_poly_points.size() - 1)
					if _poly_points.is_empty():
						_reset_draw_state()
					else:
						_update_draw_preview()
					return AFTER_GUI_INPUT_STOP
				if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE) and _draw_stage == 1 and _poly_points.size() >= 3:
					_enter_polygon_depth_stage(get_viewport().get_mouse_position().y if get_viewport() != null else 0.0)
					return AFTER_GUI_INPUT_STOP
	
	if _active_tool == "draw_walls":
		return _handle_draw_walls_input(viewport_camera, event)
	if _draw_shape == "polygon":
		return _handle_polygon_draw_or_carve_input(viewport_camera, event)
	
	return _handle_draw_or_carve_box_input(viewport_camera, event)

func _enter_polygon_depth_stage(mouse_y: float) -> void:
	var snap: float = _get_draw_snap()
	var fallback_depth: float = snap if snap > 0.0 else 0.5
	_draw_depth = -maxf(0.25, fallback_depth) if _active_tool == "carve_box" else fallback_depth
	_stage2_start_mouse_y = mouse_y
	_draw_stage = 2
	_update_draw_preview()

func _handle_polygon_draw_or_carve_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	var snap: float = _get_draw_snap()
	var fallback_depth: float = snap if snap > 0.0 else 0.5
	
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _draw_stage == 0:
			var pick: Dictionary = _pick_surface_or_ground(viewport_camera, mm.position, snap)
			_draw_has_hover = pick.get("hit", false)
			if _draw_has_hover:
				_draw_hover_pt = pick["point"]
				_draw_normal = pick["normal"]
				_draw_u_axis = pick["u_axis"]
				_draw_v_axis = pick["v_axis"]
				_update_draw_preview()
		elif _draw_stage == 1:
			var plane := Plane(_draw_normal, _draw_anchor)
			var pt: Variant = plane.intersects_ray(viewport_camera.project_ray_origin(mm.position), viewport_camera.project_ray_normal(mm.position))
			if pt is Vector3:
				_draw_has_hover = true
				_draw_hover_pt = _snap_point_on_frame(pt as Vector3, _draw_anchor, _draw_u_axis, _draw_v_axis, snap)
				_update_draw_preview()
		elif _draw_stage == 2:
			_update_stage2_depth_from_mouse(viewport_camera, mm.position, snap, fallback_depth)
			_update_draw_preview()
		return AFTER_GUI_INPUT_PASS
	
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.alt_pressed:
			if _draw_stage == 0:
				var pick: Dictionary = _pick_surface_or_ground(viewport_camera, mb.position, snap)
				if pick.get("hit", false):
					_draw_anchor = pick["point"]
					_draw_normal = pick["normal"]
					_draw_u_axis = pick["u_axis"]
					_draw_v_axis = pick["v_axis"]
					_poly_points = PackedVector3Array([_draw_anchor])
					_draw_has_hover = true
					_draw_hover_pt = _draw_anchor
					_draw_stage = 1
					_update_draw_preview()
					return AFTER_GUI_INPUT_STOP
			elif _draw_stage == 1:
				if mb.double_click and _poly_points.size() >= 3:
					_enter_polygon_depth_stage(mb.position.y)
					return AFTER_GUI_INPUT_STOP
				var plane := Plane(_draw_normal, _draw_anchor)
				var pt: Variant = plane.intersects_ray(viewport_camera.project_ray_origin(mb.position), viewport_camera.project_ray_normal(mb.position))
				if pt is Vector3:
					var p: Vector3 = _snap_point_on_frame(pt as Vector3, _draw_anchor, _draw_u_axis, _draw_v_axis, snap)
					var close_thresh: float = maxf(0.2, snap * 0.6) if snap > 0.0 else 0.2
					if _poly_points.size() >= 3 and (p.distance_to(_poly_points[0]) < close_thresh or p.distance_to(_poly_points[_poly_points.size() - 1]) < close_thresh):
						_enter_polygon_depth_stage(mb.position.y)
						return AFTER_GUI_INPUT_STOP
					if _poly_points.is_empty() or _poly_points[_poly_points.size() - 1].distance_to(p) > 0.05:
						_poly_points.append(p)
						_update_draw_preview()
					return AFTER_GUI_INPUT_STOP
			elif _draw_stage == 2:
				if _active_tool == "draw_box":
					_commit_drawn_box()
				else:
					_commit_carved_box()
				_reset_draw_state()
				return AFTER_GUI_INPUT_STOP
	
	return AFTER_GUI_INPUT_PASS

func _update_stage2_depth_from_mouse(viewport_camera: Camera3D, mouse_pos: Vector2, snap: float, fallback_depth: float) -> void:
	var center_base: Vector3 = (_draw_anchor + _draw_corner) * 0.5
	if _draw_shape == "polygon" and not _poly_points.is_empty():
		var sum_p := Vector3.ZERO
		for p in _poly_points:
			sum_p += p
		center_base = sum_p / float(_poly_points.size())
	elif _draw_shape == "cylinder":
		center_base = _draw_anchor
	var ray_o: Vector3 = viewport_camera.project_ray_origin(mouse_pos)
	var ray_d: Vector3 = viewport_camera.project_ray_normal(mouse_pos)
	var raw_d: float
	if absf(ray_d.dot(_draw_normal)) > 0.85:
		var base_d: float = -fallback_depth if _active_tool == "carve_box" else fallback_depth
		raw_d = base_d + (_stage2_start_mouse_y - mouse_pos.y) * (-0.02 if _active_tool == "carve_box" else 0.02)
	else:
		raw_d = _project_ray_to_axis(ray_o, ray_d, center_base, _draw_normal, viewport_camera)
	_draw_depth = snappedf(raw_d, snap) if snap > 0.0 else raw_d
	if _active_tool == "carve_box":
		if _draw_depth > -0.1:
			_draw_depth = -maxf(0.25, fallback_depth)
	elif absf(_draw_depth) < 0.05:
		_draw_depth = fallback_depth

func _handle_draw_or_carve_box_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	var snap: float = _get_draw_snap()
	var fallback_depth: float = snap if snap > 0.0 else 0.5
	
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _draw_stage == 0:
			var pick: Dictionary = _pick_surface_or_ground(viewport_camera, mm.position, snap)
			_draw_has_hover = pick.get("hit", false)
			if _draw_has_hover:
				_draw_hover_pt = pick["point"]
				_draw_normal = pick["normal"]
				_draw_u_axis = pick["u_axis"]
				_draw_v_axis = pick["v_axis"]
				_update_draw_preview()
		elif _draw_stage == 1:
			var plane := Plane(_draw_normal, _draw_anchor)
			var ray_o: Vector3 = viewport_camera.project_ray_origin(mm.position)
			var ray_d: Vector3 = viewport_camera.project_ray_normal(mm.position)
			var pt: Variant = plane.intersects_ray(ray_o, ray_d)
			if pt is Vector3:
				_draw_corner = _snap_point_on_frame(pt as Vector3, _draw_anchor, _draw_u_axis, _draw_v_axis, snap)
				_update_draw_preview()
		elif _draw_stage == 2:
			_update_stage2_depth_from_mouse(viewport_camera, mm.position, snap, fallback_depth)
			_update_draw_preview()
		return AFTER_GUI_INPUT_PASS
	
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and not mb.alt_pressed:
			if _draw_stage > 0:
				_reset_draw_state()
				return AFTER_GUI_INPUT_STOP
		
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.alt_pressed:
			if mb.pressed:
				if _draw_stage == 0:
					var pick: Dictionary = _pick_surface_or_ground(viewport_camera, mb.position, snap)
					if pick.get("hit", false):
						_draw_anchor = pick["point"]
						_draw_corner = _draw_anchor
						_draw_normal = pick["normal"]
						_draw_u_axis = pick["u_axis"]
						_draw_v_axis = pick["v_axis"]
						_draw_depth = -maxf(0.25, fallback_depth) if _active_tool == "carve_box" else fallback_depth
						_draw_stage = 1
						_update_draw_preview()
						return AFTER_GUI_INPUT_STOP
				elif _draw_stage == 1:
					var plane := Plane(_draw_normal, _draw_anchor)
					var pt: Variant = plane.intersects_ray(viewport_camera.project_ray_origin(mb.position), viewport_camera.project_ray_normal(mb.position))
					if pt is Vector3:
						_draw_corner = _snap_point_on_frame(pt as Vector3, _draw_anchor, _draw_u_axis, _draw_v_axis, snap)
					if _has_valid_footprint():
						_stage2_start_mouse_y = mb.position.y
						_draw_stage = 2
						_update_draw_preview()
					return AFTER_GUI_INPUT_STOP
				elif _draw_stage == 2:
					if _active_tool == "draw_box":
						_commit_drawn_box()
					else:
						_commit_carved_box()
					_reset_draw_state()
					return AFTER_GUI_INPUT_STOP
			else:
				if _draw_stage == 1 and _has_valid_footprint():
					_stage2_start_mouse_y = mb.position.y
					_draw_stage = 2
					_update_draw_preview()
					return AFTER_GUI_INPUT_STOP
	
	return AFTER_GUI_INPUT_PASS

func _handle_draw_walls_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	var snap: float = _get_draw_snap()
	var base_y: float = _wall_points[0].y if not _wall_points.is_empty() else 0.0
	
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var pt: Variant = _pick_ground_or_plane(viewport_camera, mm.position, base_y, snap, _wall_points.is_empty())
		if pt is Vector3:
			_draw_has_hover = true
			_draw_hover_pt = pt as Vector3
			_update_draw_preview()
		return AFTER_GUI_INPUT_PASS
	
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		# Do not hijack MOUSE_BUTTON_RIGHT so Godot's RMB freelook camera works normally
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and not mb.alt_pressed:
			if mb.double_click and _wall_points.size() >= 2:
				_commit_wall_chain(false)
				return AFTER_GUI_INPUT_STOP
			
			var pt: Variant = _pick_ground_or_plane(viewport_camera, mb.position, base_y, snap, _wall_points.is_empty())
			if pt is Vector3:
				var p: Vector3 = pt as Vector3
				var close_thresh: float = maxf(0.25, snap * 0.6) if snap > 0.0 else 0.25
				# Clicking back on start point closes room loop
				if _wall_points.size() >= 3 and p.distance_to(_wall_points[0]) < close_thresh:
					_commit_wall_chain(true)
					return AFTER_GUI_INPUT_STOP
				# Clicking the last placed point again completes an open wall chain without closing!
				if _wall_points.size() >= 2 and p.distance_to(_wall_points[_wall_points.size() - 1]) < close_thresh:
					_commit_wall_chain(false)
					return AFTER_GUI_INPUT_STOP
				if _wall_points.is_empty() or _wall_points[_wall_points.size() - 1].distance_to(p) > 0.05:
					_wall_points.append(p)
					_update_draw_preview()
				return AFTER_GUI_INPUT_STOP
	
	return AFTER_GUI_INPUT_PASS

func _has_valid_footprint() -> bool:
	if _draw_shape == "polygon":
		return _poly_points.size() >= 3
	if _draw_shape == "cylinder":
		return _draw_corner.distance_to(_draw_anchor) >= 0.05
	var d: Vector3 = _draw_corner - _draw_anchor
	return absf(d.dot(_draw_u_axis)) >= 0.05 and absf(d.dot(_draw_v_axis)) >= 0.05

func _build_active_box_transform_and_data() -> Dictionary:
	var h: float = absf(_draw_depth)
	if h < 0.05:
		return {}
	
	# Orthonormal right-handed basis (X=u, Y=normal, Z=u x normal)
	var x_axis: Vector3 = _draw_u_axis.normalized()
	var y_axis: Vector3 = _draw_normal.normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	x_axis = y_axis.cross(z_axis).normalized()
	var mat_id: int = _get_active_material_id()
	
	if _draw_shape == "polygon":
		if _poly_points.size() < 3:
			return {}
		var pts_2d := PackedVector2Array()
		for p in _poly_points:
			var rel: Vector3 = p - _draw_anchor
			pts_2d.append(Vector2(rel.dot(x_axis), rel.dot(z_axis)))
		var base_origin: Vector3 = _draw_anchor if _draw_depth >= 0.0 else (_draw_anchor + _draw_normal * _draw_depth)
		var poly_md: GreyboxMeshData = CSGHelper.create_polygon_prism(pts_2d, h, mat_id)
		if poly_md.get_face_count() == 0:
			return {}
		var p_xform := Transform3D(Basis(x_axis, y_axis, z_axis), base_origin)
		var b: AABB = poly_md.get_bounds()
		return { "transform": p_xform, "mesh_data": poly_md, "size": Vector3(b.size.x, h, b.size.z) }
	
	if _draw_shape == "cylinder":
		var radius: float = _draw_corner.distance_to(_draw_anchor)
		if radius < 0.05:
			return {}
		var base_origin: Vector3 = _draw_anchor if _draw_depth >= 0.0 else (_draw_anchor + _draw_normal * _draw_depth)
		var cyl_md: GreyboxMeshData = GreyboxShapeGenerator.create_cylinder(radius, h, 16, true)
		for i in range(cyl_md.get_face_count()):
			cyl_md.set_face_material(i, mat_id)
		var c_xform := Transform3D(Basis(x_axis, y_axis, z_axis), base_origin)
		return { "transform": c_xform, "mesh_data": cyl_md, "size": Vector3(radius * 2.0, h, radius * 2.0) }
	
	var d: Vector3 = _draw_corner - _draw_anchor
	var du: float = d.dot(_draw_u_axis)
	var dv: float = d.dot(_draw_v_axis)
	var w: float = absf(du)
	var l: float = absf(dv)
	if w < 0.05 or l < 0.05:
		return {}
	
	var center_base: Vector3 = (_draw_anchor + _draw_corner) * 0.5
	var base_origin: Vector3 = center_base if _draw_depth >= 0.0 else (center_base + _draw_normal * _draw_depth)
	var xform := Transform3D(Basis(x_axis, y_axis, z_axis), base_origin)
	
	var md: GreyboxMeshData
	if _draw_shape == "arch":
		md = CSGHelper.create_arch_prism(w, h, l, 12, mat_id)
	else:
		md = GreyboxShapeGenerator.create_box(Vector3(w, h, l), true)
		for i in range(md.get_face_count()):
			md.set_face_material(i, mat_id)
	
	return { "transform": xform, "mesh_data": md, "size": Vector3(w, h, l) }

func _commit_drawn_box() -> void:
	var edited_scene_root: Node = get_tree().edited_scene_root
	if edited_scene_root == null:
		return
	var box_info: Dictionary = _build_active_box_transform_and_data()
	if box_info.is_empty():
		return
	
	var new_node := GreyboxMesh3D.new()
	new_node.name = "GreyboxBox"
	new_node.global_transform = box_info["transform"]
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Greybox: Draw Box")
	ur.add_do_method(edited_scene_root, "add_child", new_node)
	ur.add_do_property(new_node, "owner", edited_scene_root)
	ur.add_do_property(new_node, "global_transform", box_info["transform"])
	ur.add_do_method(new_node, "set_mesh_data", box_info["mesh_data"])
	ur.add_undo_method(edited_scene_root, "remove_child", new_node)
	ur.commit_action()
	
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(new_node)

func _commit_carved_box() -> void:
	var edited_scene_root: Node = get_tree().edited_scene_root
	if edited_scene_root == null:
		return
	var box_info: Dictionary = _build_active_box_transform_and_data()
	if box_info.is_empty():
		return
	
	var cutter_xform: Transform3D = box_info["transform"]
	var cutter_md: GreyboxMeshData = box_info["mesh_data"]
	var cutter_world_aabb: AABB = _transform_aabb(cutter_md.get_bounds(), cutter_xform).grow(0.05)
	var cut_mat_id: int = _get_active_material_id()
	
	var candidates: Array[GreyboxMesh3D] = []
	_collect_greybox_nodes(edited_scene_root, candidates)
	
	var modified: Array[Dictionary] = []
	for target in candidates:
		if target.mesh_data == null or target.mesh_data.get_face_count() == 0:
			continue
		var target_world_aabb: AABB = _transform_aabb(target.mesh_data.get_bounds(), target.global_transform)
		if not target_world_aabb.intersects(cutter_world_aabb):
			continue
		var rel_xform: Transform3D = target.global_transform.affine_inverse() * cutter_xform
		var old_data: GreyboxMeshData = target.mesh_data.clone()
		var carved: GreyboxMeshData = CSGHelper.subtract(old_data, cutter_md, rel_xform, cut_mat_id)
		if carved != null:
			modified.append({ "node": target, "old": old_data, "new": carved })
	
	if modified.is_empty():
		return
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Greybox: Carve Cutout")
	for entry in modified:
		var node: GreyboxMesh3D = entry["node"]
		ur.add_do_method(node, "set_mesh_data", entry["new"])
		ur.add_undo_method(node, "set_mesh_data", entry["old"])
	ur.commit_action()

func _commit_wall_chain(force_closed: bool) -> void:
	var edited_scene_root: Node = get_tree().edited_scene_root
	if edited_scene_root == null or _wall_points.size() < 2:
		_reset_draw_state()
		return
	
	var wall_params: Dictionary = dock.get_wall_params() if dock != null else { "height": 3.0, "thickness": 0.25, "closed": false }
	var closed: bool = force_closed or bool(wall_params.get("closed", false))
	var wall_h: float = float(wall_params.get("height", 3.0))
	var wall_t: float = float(wall_params.get("thickness", 0.25))
	var mat_id: int = _get_active_material_id()
	
	var origin: Vector3 = _wall_points[0]
	var local_pts: PackedVector3Array = PackedVector3Array()
	for p in _wall_points:
		local_pts.append(p - origin)
	
	var md: GreyboxMeshData = CSGHelper.create_wall_chain(local_pts, wall_h, wall_t, closed, mat_id)
	if md.get_face_count() == 0:
		_reset_draw_state()
		return
	
	var new_node := GreyboxMesh3D.new()
	new_node.name = "GreyboxRoom" if closed else "GreyboxWalls"
	new_node.position = origin
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Greybox: Draw Walls")
	ur.add_do_method(edited_scene_root, "add_child", new_node)
	ur.add_do_property(new_node, "owner", edited_scene_root)
	ur.add_do_property(new_node, "position", origin)
	ur.add_do_method(new_node, "set_mesh_data", md)
	ur.add_undo_method(edited_scene_root, "remove_child", new_node)
	ur.commit_action()
	
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(new_node)
	_reset_draw_state()

# ----------------- Raycast & Preview Helpers -----------------

func _pick_surface_or_ground(camera: Camera3D, screen_pos: Vector2, step: float) -> Dictionary:
	var ray_o: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_d: Vector3 = camera.project_ray_normal(screen_pos)
	
	var edited_scene_root: Node = get_tree().edited_scene_root
	var best_dist: float = INF
	var best_hit: Dictionary = { "hit": false }
	
	if edited_scene_root != null:
		var nodes: Array[GreyboxMesh3D] = []
		_collect_greybox_nodes(edited_scene_root, nodes)
		for g in nodes:
			var inv: Transform3D = g.global_transform.affine_inverse()
			var hit: Dictionary = g.mesh_data.raycast(inv * ray_o, (inv.basis * ray_d).normalized())
			if hit.get("hit", false):
				var world_pt: Vector3 = g.global_transform * (hit["point"] as Vector3)
				var d: float = ray_o.distance_to(world_pt)
				if d < best_dist:
					best_dist = d
					var world_n: Vector3 = (g.global_transform.basis * (hit["normal"] as Vector3)).normalized()
					var frame: Array[Vector3] = _basis_for_normal(world_n)
					var snapped_pt: Vector3 = _snap_point_on_frame(world_pt, Vector3.ZERO, frame[0], frame[1], step)
					# Keep exact surface plane height along normal
					snapped_pt += world_n * (world_pt - snapped_pt).dot(world_n)
					best_hit = {
						"hit": true,
						"point": snapped_pt,
						"normal": world_n,
						"u_axis": frame[0],
						"v_axis": frame[1]
					}
	
	if best_hit.get("hit", false):
		return best_hit
	
	# Fallback to Y = 0 ground plane
	var plane_hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(ray_o, ray_d)
	if plane_hit is Vector3:
		var p: Vector3 = plane_hit as Vector3
		var sp := Vector3(snappedf(p.x, step), 0.0, snappedf(p.z, step)) if step > 0.0 else Vector3(p.x, 0.0, p.z)
		return {
			"hit": true,
			"point": sp,
			"normal": Vector3.UP,
			"u_axis": Vector3.RIGHT,
			"v_axis": Vector3.BACK
		}
	return { "hit": false }

func _pick_ground_or_plane(camera: Camera3D, screen_pos: Vector2, plane_y: float, step: float, allow_surface_y: bool) -> Variant:
	var ray_o: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_d: Vector3 = camera.project_ray_normal(screen_pos)
	if allow_surface_y:
		var surf: Dictionary = _pick_surface_or_ground(camera, screen_pos, step)
		if surf.get("hit", false):
			var sp: Vector3 = surf["point"]
			if step > 0.0:
				return Vector3(snappedf(sp.x, step), snappedf(sp.y, 0.05), snappedf(sp.z, step))
			return Vector3(sp.x, snappedf(sp.y, 0.05), sp.z)
	var pt: Variant = Plane(Vector3.UP, plane_y).intersects_ray(ray_o, ray_d)
	if pt is Vector3:
		var p: Vector3 = pt as Vector3
		if step > 0.0:
			return Vector3(snappedf(p.x, step), plane_y, snappedf(p.z, step))
		return Vector3(p.x, plane_y, p.z)
	return null

func _basis_for_normal(n: Vector3) -> Array[Vector3]:
	var nn: Vector3 = n.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(nn.dot(Vector3.UP)) > 0.9 else Vector3.UP
	var u: Vector3 = ref.cross(nn).normalized()
	var v: Vector3 = nn.cross(u).normalized()
	return [u, v]

func _snap_point_on_frame(pt: Vector3, origin: Vector3, u_axis: Vector3, v_axis: Vector3, step: float) -> Vector3:
	var rel: Vector3 = pt - origin
	var raw_u: float = rel.dot(u_axis)
	var raw_v: float = rel.dot(v_axis)
	var su: float = snappedf(raw_u, step) if step > 0.0 else raw_u
	var sv: float = snappedf(raw_v, step) if step > 0.0 else raw_v
	var sn: float = rel.dot(_draw_normal) if _draw_stage > 0 else 0.0
	return origin + u_axis * su + v_axis * sv + (_draw_normal * sn if _draw_stage > 0 else Vector3.ZERO)

func _project_ray_to_axis(ray_origin: Vector3, ray_dir: Vector3, line_origin: Vector3, line_dir: Vector3, camera: Camera3D) -> float:
	var w0: Vector3 = line_origin - ray_origin
	var a: float = line_dir.dot(line_dir)
	var b: float = line_dir.dot(ray_dir)
	var c: float = ray_dir.dot(ray_dir)
	var d: float = line_dir.dot(w0)
	var e: float = ray_dir.dot(w0)
	var denom: float = a * c - b * b
	if absf(denom) > 0.001:
		return (b * e - c * d) / denom
	var cam_n: Vector3 = -camera.global_transform.basis.z
	var rd: float = ray_dir.dot(cam_n)
	if absf(rd) > 0.001:
		var t: float = w0.dot(cam_n) / rd
		return ((ray_origin + ray_dir * t) - line_origin).dot(line_dir)
	return 0.0

func _ensure_preview_node() -> MeshInstance3D:
	var root: Node = get_tree().edited_scene_root
	if root == null:
		return null
	if _preview_mesh_instance == null or not is_instance_valid(_preview_mesh_instance) or _preview_mesh_instance.get_parent() != root:
		_clear_draw_preview()
		_preview_mesh_instance = MeshInstance3D.new()
		_preview_mesh_instance.name = "__GreyboxerPreview"
		_preview_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _preview_material == null:
			_preview_material = StandardMaterial3D.new()
			_preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_preview_material.vertex_color_use_as_albedo = true
			_preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_preview_material.cull_mode = BaseMaterial3D.CULL_DISABLED
			_preview_material.no_depth_test = true
		_preview_mesh_instance.material_override = _preview_material
		root.add_child(_preview_mesh_instance)
	return _preview_mesh_instance

func _clear_draw_preview() -> void:
	if _preview_mesh_instance != null and is_instance_valid(_preview_mesh_instance):
		if _preview_mesh_instance.get_parent() != null:
			_preview_mesh_instance.get_parent().remove_child(_preview_mesh_instance)
		_preview_mesh_instance.queue_free()
	_preview_mesh_instance = null

func _update_draw_preview() -> void:
	_sync_draw_status_ui()
	var pnode: MeshInstance3D = _ensure_preview_node()
	if pnode == null:
		return
	var im := ImmediateMesh.new()
	var col: Color = Color(1.0, 0.28, 0.22, 0.95) if _active_tool == "carve_box" else Color(1.0, 0.72, 0.2, 0.95)
	var fill_col: Color = Color(col.r, col.g, col.b, 0.24)
	
	if _active_tool == "draw_walls":
		var pts: PackedVector3Array = _wall_points.duplicate()
		if _draw_has_hover:
			pts.append(_draw_hover_pt)
		if pts.size() >= 2:
			var wall_params: Dictionary = dock.get_wall_params() if dock != null else { "height": 3.0, "thickness": 0.25, "closed": false }
			var preview_md: GreyboxMeshData = CSGHelper.create_wall_chain(pts, float(wall_params["height"]), float(wall_params["thickness"]), bool(wall_params["closed"]), 0)
			im.surface_begin(Mesh.PRIMITIVE_LINES)
			im.surface_set_color(col)
			for e in preview_md.get_all_edges():
				im.surface_add_vertex(preview_md.vertices[e.x])
				im.surface_add_vertex(preview_md.vertices[e.y])
			im.surface_end()
		elif _draw_has_hover:
			_draw_crosshair_im(im, _draw_hover_pt, 0.25, col, Vector3.RIGHT, Vector3.BACK, Vector3.UP)
	else:
		if _draw_stage == 0 and _draw_has_hover:
			_draw_crosshair_im(im, _draw_hover_pt + _draw_normal * 0.015, 0.25, col, _draw_u_axis, _draw_v_axis, _draw_normal)
		elif _draw_stage == 1:
			var eps: Vector3 = _draw_normal * 0.015
			if _draw_shape == "polygon":
				var pts: PackedVector3Array = _poly_points.duplicate()
				if _draw_has_hover:
					pts.append(_draw_hover_pt)
				if pts.size() >= 2:
					im.surface_begin(Mesh.PRIMITIVE_LINES)
					im.surface_set_color(col)
					for i in range(pts.size()):
						var a: Vector3 = pts[i] + eps
						var b: Vector3 = pts[(i + 1) % pts.size()] + eps
						im.surface_add_vertex(a)
						im.surface_add_vertex(b)
					im.surface_end()
				if pts.size() >= 3:
					var x_ax: Vector3 = _draw_u_axis.normalized()
					var y_ax: Vector3 = _draw_normal.normalized()
					var z_ax: Vector3 = x_ax.cross(y_ax).normalized()
					var pts2d := PackedVector2Array()
					for p in pts:
						var rel: Vector3 = p - _draw_anchor
						pts2d.append(Vector2(rel.dot(x_ax), rel.dot(z_ax)))
					var tris: PackedInt32Array = Geometry2D.triangulate_polygon(pts2d)
					if not tris.is_empty():
						im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
						im.surface_set_color(fill_col)
						for ti in tris:
							im.surface_add_vertex(pts[ti] + eps)
						im.surface_end()
			elif _draw_shape == "cylinder":
				var r: float = maxf(0.05, _draw_corner.distance_to(_draw_anchor))
				var segs: int = 24
				var ring := PackedVector3Array()
				for i in range(segs):
					var ang: float = TAU * float(i) / float(segs)
					ring.append(_draw_anchor + eps + (_draw_u_axis * cos(ang) + _draw_v_axis * sin(ang)) * r)
				im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				im.surface_set_color(fill_col)
				for i in range(segs):
					im.surface_add_vertex(_draw_anchor + eps)
					im.surface_add_vertex(ring[i])
					im.surface_add_vertex(ring[(i + 1) % segs])
				im.surface_end()
				im.surface_begin(Mesh.PRIMITIVE_LINES)
				im.surface_set_color(col)
				for i in range(segs):
					im.surface_add_vertex(ring[i])
					im.surface_add_vertex(ring[(i + 1) % segs])
				im.surface_end()
			else:
				var c0: Vector3 = _draw_anchor + eps
				var du: Vector3 = _draw_u_axis * (_draw_corner - _draw_anchor).dot(_draw_u_axis)
				var dv: Vector3 = _draw_v_axis * (_draw_corner - _draw_anchor).dot(_draw_v_axis)
				var c1: Vector3 = c0 + du
				var c2: Vector3 = _draw_corner + eps
				var c3: Vector3 = c0 + dv
				im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				im.surface_set_color(fill_col)
				for v_pt in [c0, c1, c2, c0, c2, c3]:
					im.surface_add_vertex(v_pt)
				im.surface_end()
				im.surface_begin(Mesh.PRIMITIVE_LINES)
				im.surface_set_color(col)
				for seg in [[c0, c1], [c1, c2], [c2, c3], [c3, c0]]:
					im.surface_add_vertex(seg[0])
					im.surface_add_vertex(seg[1])
				im.surface_end()
		elif _draw_stage == 2:
			var box_info: Dictionary = _build_active_box_transform_and_data()
			if not box_info.is_empty():
				var xf: Transform3D = box_info["transform"]
				var md: GreyboxMeshData = box_info["mesh_data"]
				im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
				im.surface_set_color(fill_col)
				for f_idx in range(md.get_face_count()):
					var tris: PackedInt32Array = md.get_face_triangles(f_idx)
					for t_idx in tris:
						im.surface_add_vertex(xf * md.vertices[t_idx])
				im.surface_end()
				im.surface_begin(Mesh.PRIMITIVE_LINES)
				im.surface_set_color(col)
				for e in md.get_all_edges():
					im.surface_add_vertex(xf * md.vertices[e.x])
					im.surface_add_vertex(xf * md.vertices[e.y])
				im.surface_end()
	
	pnode.mesh = im

func _draw_crosshair_im(im: ImmediateMesh, p: Vector3, sz: float, col: Color, u: Vector3 = Vector3.RIGHT, v: Vector3 = Vector3.BACK, n: Vector3 = Vector3.UP) -> void:
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_set_color(col)
	for axis in [u, v, n]:
		im.surface_add_vertex(p - axis * sz)
		im.surface_add_vertex(p + axis * sz)
	im.surface_end()

func _sync_draw_status_ui() -> void:
	if viewport_toolbar == null:
		return
	if _active_tool == "draw_walls":
		viewport_toolbar.update_wall_buttons(_wall_points.size())
		if _wall_points.is_empty():
			viewport_toolbar.set_draw_status_text("Walls: Click start pt", "Click grid points to place wall vertices. Hold Shift for free placement.")
		elif _wall_points.size() == 1:
			viewport_toolbar.set_draw_status_text("Walls: 1 pt (Click next)", "Click next point to create a wall segment.")
		else:
			viewport_toolbar.set_draw_status_text("Walls: %d pts (Click last / Enter / Finish)" % _wall_points.size(), "Click the last point again, press Enter/Space, or click 'Finish Wall' for open walls; click start point or 'Close' to enclose.")
	elif _active_tool == "carve_box" or _active_tool == "draw_box":
		var label_prefix: String = "Carve" if _active_tool == "carve_box" else "Draw"
		if _draw_shape == "polygon":
			viewport_toolbar.update_wall_buttons(_poly_points.size())
			if _draw_stage == 0:
				viewport_toolbar.set_draw_status_text("%s Poly: Click 1st point" % label_prefix, "Click irregular polygon vertices on any face/floor (Shift: Free)")
			elif _draw_stage == 1:
				viewport_toolbar.set_draw_status_text("%s Poly: %d pts (Finish / Enter)" % [label_prefix, _poly_points.size()], "Click more points, then click Start/Last point, press Enter/Space, or click 'Finish Shape'")
			elif _draw_stage == 2:
				viewport_toolbar.set_draw_status_text("%s Poly: depth %.2fm (Click)" % [label_prefix, absf(_draw_depth)])
		else:
			if _draw_stage == 0:
				viewport_toolbar.set_draw_status_text("%s (%s): Click & drag" % [label_prefix, _draw_shape.capitalize()], "Click-drag on any face or floor (Shift: Free unsnapped)")
			elif _draw_stage == 1:
				if _draw_shape == "cylinder":
					viewport_toolbar.set_draw_status_text("%s Cyl: r=%.2fm" % [label_prefix, _draw_corner.distance_to(_draw_anchor)])
				else:
					var d: Vector3 = _draw_corner - _draw_anchor
					viewport_toolbar.set_draw_status_text("%s: %.2f × %.2fm" % [label_prefix, absf(d.dot(_draw_u_axis)), absf(d.dot(_draw_v_axis))])
			elif _draw_stage == 2:
				var info: Dictionary = _build_active_box_transform_and_data()
				var sz: Vector3 = info.get("size", Vector3.ZERO)
				viewport_toolbar.set_draw_status_text("%s: %.2f × %.2f × %.2fm (Click)" % [label_prefix, sz.x, sz.z, sz.y])

func _sample_material_under_cursor(viewport_camera: Camera3D, screen_pos: Vector2) -> bool:
	var ray_o: Vector3 = viewport_camera.project_ray_origin(screen_pos)
	var ray_d: Vector3 = viewport_camera.project_ray_normal(screen_pos)
	
	var candidates: Array[GreyboxMesh3D] = []
	if _current_node != null and is_instance_valid(_current_node):
		candidates.append(_current_node)
	elif get_tree().edited_scene_root != null:
		_collect_greybox_nodes(get_tree().edited_scene_root, candidates)
	
	var best_dist: float = INF
	var best_mat: int = -1
	for g in candidates:
		if g.mesh_data == null:
			continue
		var inv: Transform3D = g.global_transform.affine_inverse()
		var hit: Dictionary = g.mesh_data.raycast(inv * ray_o, (inv.basis * ray_d).normalized())
		if hit.get("hit", false):
			var d: float = ray_o.distance_to(g.global_transform * (hit["point"] as Vector3))
			if d < best_dist:
				best_dist = d
				best_mat = g.mesh_data.get_face_material(hit.get("face_idx", -1))
	
	if best_mat >= 0:
		if dock != null:
			dock.set_active_material(best_mat)
		if viewport_toolbar != null:
			viewport_toolbar.set_active_material(best_mat)
		return true
	return false

func _collect_greybox_nodes(root: Node, out_list: Array[GreyboxMesh3D]) -> void:
	if root is GreyboxMesh3D:
		out_list.append(root as GreyboxMesh3D)
	for child in root.get_children():
		_collect_greybox_nodes(child, out_list)

func _transform_aabb(aabb: AABB, xf: Transform3D) -> AABB:
	var corners: Array[Vector3] = [
		aabb.position,
		aabb.position + Vector3(aabb.size.x, 0, 0),
		aabb.position + Vector3(0, aabb.size.y, 0),
		aabb.position + Vector3(0, 0, aabb.size.z),
		aabb.position + Vector3(aabb.size.x, aabb.size.y, 0),
		aabb.position + Vector3(aabb.size.x, 0, aabb.size.z),
		aabb.position + Vector3(0, aabb.size.y, aabb.size.z),
		aabb.position + aabb.size,
	]
	var res := AABB(xf * corners[0], Vector3.ZERO)
	for i in range(1, corners.size()):
		res = res.expand(xf * corners[i])
	return res

func _get_active_step() -> float:
	return viewport_toolbar.current_step if viewport_toolbar != null else 1.0

func _get_draw_snap() -> float:
	if viewport_toolbar != null:
		return viewport_toolbar.get_effective_draw_snap()
	return 0.25

func _get_active_material_id() -> int:
	if viewport_toolbar != null:
		return viewport_toolbar.active_material_id
	if dock != null:
		return dock.selected_material_id
	return 0

# ----------------- Signal Handlers & Undo/Redo -----------------

func _set_selection_mode(new_mode: GreyboxMesh3D.SelectionMode) -> void:
	if _current_node != null:
		_current_node.current_mode = new_mode
		_current_node.update_gizmos()
	if viewport_toolbar != null:
		viewport_toolbar.set_mode_ui(new_mode as int)

func _on_mode_changed(mode_id: int) -> void:
	_set_active_tool("select")
	if _current_node != null:
		_current_node.current_mode = mode_id as GreyboxMesh3D.SelectionMode
		_current_node.update_gizmos()

func _on_active_tool_changed(tool_mode: String) -> void:
	_set_active_tool(tool_mode)

func _on_dock_draw_tool_requested(tool_mode: String, _params: Dictionary) -> void:
	_set_active_tool(tool_mode)

func _on_draw_shape_changed(shape_name: String) -> void:
	_draw_shape = shape_name
	if viewport_toolbar != null:
		viewport_toolbar.set_draw_shape_ui(shape_name)
	if dock != null:
		dock.set_draw_shape_ui(shape_name)
	_reset_draw_state()

func _on_viewport_material_selected(mat_id: int) -> void:
	if dock != null:
		dock.set_active_material(mat_id)

func _on_viewport_material_applied_requested(mat_id: int) -> void:
	_on_dock_material_applied(mat_id, true)

func _on_eyedropper_toggled(active: bool) -> void:
	_eyedropper_active = active

func _on_quick_action_requested(op_name: String, params: Dictionary) -> void:
	match op_name:
		"boolean_subtract":
			_on_dock_boolean_requested("subtract")
		"merge_meshes":
			_on_dock_merge_meshes_requested()
		_:
			_execute_operation(op_name, params)

func _on_wall_action_requested(action_name: String) -> void:
	if _active_tool != "draw_walls" and _draw_shape == "polygon":
		match action_name:
			"finish_open":
				if _draw_stage == 1 and _poly_points.size() >= 3:
					_enter_polygon_depth_stage(get_viewport().get_mouse_position().y if get_viewport() != null else 0.0)
			"undo_point":
				if _draw_stage == 1 and not _poly_points.is_empty():
					_poly_points.remove_at(_poly_points.size() - 1)
					if _poly_points.is_empty():
						_reset_draw_state()
					else:
						_update_draw_preview()
			"cancel":
				if _draw_stage > 0 or not _poly_points.is_empty():
					_reset_draw_state()
				else:
					_set_active_tool("select")
		return
	match action_name:
		"finish_open":
			if _wall_points.size() >= 2:
				_commit_wall_chain(false)
		"finish_closed":
			if _wall_points.size() >= 3:
				_commit_wall_chain(true)
		"undo_point":
			if not _wall_points.is_empty():
				_wall_points.remove_at(_wall_points.size() - 1)
				_update_draw_preview()
		"cancel":
			if not _wall_points.is_empty():
				_reset_draw_state()
			else:
				_set_active_tool("select")

func _on_viewport_tool_triggered(tool_name: String) -> void:
	var step: float = _get_active_step()
	var segs: int = int(dock.spin_bevel_segments.value) if (dock != null and dock.spin_bevel_segments != null) else 1
	match tool_name:
		"push_pull":
			_execute_operation("push_pull", { "distance": step })
		"extrude":
			_execute_operation("extrude", { "distance": step })
		"inset":
			_execute_operation("inset", { "amount": 0.2 })
		"bevel":
			_execute_operation("bevel", { "amount": 0.1, "segments": segs })
		"subdivide":
			_execute_operation("subdivide", {})
		"flip":
			_execute_operation("flip_normal", {})
		"delete":
			_execute_operation("delete_face", {})
		"snap_grid":
			_execute_operation("snap_to_grid", { "grid_size": step })
		"rotate_y_cw":
			_rotate_selected_object(Vector3.UP, 90.0, false)
		"rotate_y_ccw":
			_rotate_selected_object(Vector3.UP, -90.0, false)

func _on_dock_shape_created(shape_data: GreyboxMeshData, shape_name: String, initial_rotation: Vector3 = Vector3.ZERO, spawn_on_face: bool = false) -> void:
	var edited_scene_root: Node = get_tree().edited_scene_root
	if edited_scene_root == null:
		push_warning("Greyboxer: Open or create a 3D scene first to place shapes.")
		return
	
	var new_node: GreyboxMesh3D = GreyboxMesh3D.new()
	new_node.name = shape_name
	new_node.rotation_degrees = initial_rotation
	
	var spawn_pos: Vector3 = Vector3.ZERO
	if spawn_on_face and _current_node != null and is_instance_valid(_current_node) and _current_node.selected_face_index >= 0:
		var f_idx: int = _current_node.selected_face_index
		if f_idx < _current_node.mesh_data.get_face_count():
			var fc: Vector3 = _current_node.mesh_data.get_face_center(f_idx)
			var fn: Vector3 = _current_node.mesh_data.get_face_normal(f_idx)
			var world_c: Vector3 = _current_node.global_transform * fc
			var world_n: Vector3 = (_current_node.global_transform.basis * fn).normalized()
			spawn_pos = world_c + world_n * 0.01
	elif _last_viewport_camera != null and is_instance_valid(_last_viewport_camera):
		var cam_pos: Vector3 = _last_viewport_camera.global_position
		var cam_forward: Vector3 = -_last_viewport_camera.global_transform.basis.z
		spawn_pos = cam_pos + cam_forward * 4.0
		spawn_pos = Vector3(
			snappedf(spawn_pos.x, 0.5),
			maxf(0.0, snappedf(spawn_pos.y, 0.5)),
			snappedf(spawn_pos.z, 0.5)
		)
	
	new_node.position = spawn_pos
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Create " + shape_name)
	ur.add_do_method(edited_scene_root, "add_child", new_node)
	ur.add_do_property(new_node, "owner", edited_scene_root)
	ur.add_do_method(new_node, "set_mesh_data", shape_data)
	ur.add_undo_method(edited_scene_root, "remove_child", new_node)
	ur.commit_action()
	
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(new_node)

func _on_dock_rotate_requested(axis: Vector3, angle_degrees: float, bake_to_geometry: bool) -> void:
	_rotate_selected_object(axis, angle_degrees, bake_to_geometry)

func _rotate_selected_object(axis: Vector3, angle_degrees: float, bake_to_geometry: bool = false) -> void:
	if _current_node == null or not is_instance_valid(_current_node):
		return
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	if bake_to_geometry:
		var old_data: GreyboxMeshData = _current_node.mesh_data.clone()
		var new_data: GreyboxMeshData = _current_node.mesh_data.clone()
		GreyboxMeshOperations.rotate_mesh(new_data, axis, angle_degrees, Vector3.ZERO)
		
		ur.create_action("Greybox: Rotate Geometry %s %d°" % [_current_node.name, int(angle_degrees)])
		ur.add_do_method(_current_node, "set_mesh_data", new_data)
		ur.add_undo_method(_current_node, "set_mesh_data", old_data)
		ur.commit_action()
	else:
		var old_rot: Vector3 = _current_node.rotation_degrees
		var current_basis: Basis = Basis.from_euler(_current_node.rotation)
		var rot_basis: Basis = Basis(axis.normalized(), deg_to_rad(angle_degrees))
		var new_basis: Basis = (rot_basis * current_basis).orthonormalized()
		var new_rot_deg: Vector3 = new_basis.get_euler() * (180.0 / PI)
		new_rot_deg.x = snappedf(new_rot_deg.x, 0.01)
		new_rot_deg.y = snappedf(new_rot_deg.y, 0.01)
		new_rot_deg.z = snappedf(new_rot_deg.z, 0.01)
		
		ur.create_action("Greybox: Rotate Node %s %d°" % [_current_node.name, int(angle_degrees)])
		ur.add_do_property(_current_node, "rotation_degrees", new_rot_deg)
		ur.add_undo_property(_current_node, "rotation_degrees", old_rot)
		ur.commit_action()
	
	_current_node.update_gizmos()

func _on_dock_operation_requested(op_name: String, params: Dictionary) -> void:
	_execute_operation(op_name, params)

func _execute_operation(op_name: String, params: Dictionary) -> void:
	if _current_node == null or _current_node.mesh_data == null:
		return
	
	var old_data: GreyboxMeshData = _current_node.mesh_data.clone()
	var new_data: GreyboxMeshData = _current_node.mesh_data.clone()
	var action_name: String = "Greybox: " + op_name.capitalize()
	
	var old_sel_idx: int = _current_node.selected_face_index
	var old_sel_arr: Array[int] = _current_node.selected_face_indices.duplicate()
	var target_faces: Array[int] = []
	if not old_sel_arr.is_empty():
		target_faces = old_sel_arr.duplicate()
	elif old_sel_idx >= 0:
		target_faces = [old_sel_idx]
	
	var is_delete_op: bool = false
	match op_name:
		"push_pull":
			var p_dist: float = params.get("distance", 1.0)
			GreyboxMeshOperations.push_pull_faces(new_data, target_faces, p_dist)
		"extrude":
			var dist: float = params.get("distance", 1.0)
			if not target_faces.is_empty():
				GreyboxMeshOperations.extrude_faces(new_data, target_faces, dist)
		"inset":
			var amt: float = params.get("amount", 0.2)
			for f_idx in target_faces:
				if f_idx >= 0 and f_idx < new_data.get_face_count():
					GreyboxMeshOperations.inset_face(new_data, f_idx, amt)
		"bevel":
			var b_amt: float = params.get("amount", 0.1)
			var b_segs: int = int(params.get("segments", 1))
			if not target_faces.is_empty():
				GreyboxMeshOperations.bevel_faces(new_data, target_faces, b_amt, b_segs)
		"subdivide":
			for f_idx in target_faces:
				if f_idx >= 0 and f_idx < new_data.get_face_count():
					GreyboxMeshOperations.subdivide_face(new_data, f_idx)
		"bridge":
			if target_faces.size() != 2:
				push_warning("Greyboxer: Select exactly 2 faces to bridge.")
				return
			var bridged: Array[int] = GreyboxMeshOperations.bridge_faces(new_data, target_faces[0], target_faces[1])
			if bridged.is_empty():
				push_warning("Greyboxer: Could not bridge selected faces.")
				return
			is_delete_op = true
		"bevel_edge":
			var edge: Vector2i = _current_node.selected_edge
			if edge.x < 0 or edge.y < 0:
				push_warning("Greyboxer: Select an edge in Edge mode first.")
				return
			var e_amt: float = params.get("amount", 0.15)
			var e_segs: int = int(params.get("segments", 1))
			var chamfer_idx: int = GreyboxMeshOperations.bevel_edge(new_data, edge, e_amt, e_segs)
			if chamfer_idx < 0:
				return
			var ur_edge: EditorUndoRedoManager = get_undo_redo()
			ur_edge.create_action("Greybox: Bevel Edge")
			ur_edge.add_do_method(_current_node, "set_mesh_data", new_data)
			ur_edge.add_do_property(_current_node, "selected_edge", Vector2i(-1, -1))
			ur_edge.add_undo_method(_current_node, "set_mesh_data", old_data)
			ur_edge.add_undo_property(_current_node, "selected_edge", edge)
			ur_edge.add_do_method(_current_node, "update_gizmos")
			ur_edge.add_undo_method(_current_node, "update_gizmos")
			ur_edge.commit_action()
			if viewport_toolbar != null:
				viewport_toolbar.update_status()
			return
		"detach":
			if target_faces.is_empty() or target_faces.size() >= new_data.get_face_count():
				push_warning("Greyboxer: Select a subset of faces to detach.")
				return
			var detached_md: GreyboxMeshData = GreyboxMeshOperations.detach_faces(new_data, target_faces)
			if detached_md.get_face_count() == 0:
				return
			var parent_node: Node = _current_node.get_parent()
			if parent_node == null:
				return
			var detached_node := GreyboxMesh3D.new()
			detached_node.name = _current_node.name + "_Detached"
			detached_node.transform = _current_node.transform
			var empty_sel: Array[int] = []
			var ur_det: EditorUndoRedoManager = get_undo_redo()
			ur_det.create_action("Greybox: Detach Faces")
			ur_det.add_do_method(_current_node, "set_mesh_data", new_data)
			ur_det.add_do_property(_current_node, "selected_face_index", -1)
			ur_det.add_do_property(_current_node, "selected_face_indices", empty_sel)
			ur_det.add_do_method(parent_node, "add_child", detached_node)
			ur_det.add_do_property(detached_node, "owner", _current_node.owner)
			ur_det.add_do_method(detached_node, "set_mesh_data", detached_md)
			ur_det.add_undo_method(parent_node, "remove_child", detached_node)
			ur_det.add_undo_method(_current_node, "set_mesh_data", old_data)
			ur_det.add_undo_property(_current_node, "selected_face_index", old_sel_idx)
			ur_det.add_undo_property(_current_node, "selected_face_indices", old_sel_arr)
			ur_det.add_do_method(_current_node, "update_gizmos")
			ur_det.add_undo_method(_current_node, "update_gizmos")
			ur_det.commit_action()
			EditorInterface.get_selection().clear()
			EditorInterface.get_selection().add_node(detached_node)
			return
		"split_edge":
			if _current_node.selected_edge.x >= 0 and _current_node.selected_edge.y >= 0:
				GreyboxMeshOperations.split_edge(new_data, _current_node.selected_edge)
		"flip_normal":
			for f_idx in target_faces:
				if f_idx >= 0 and f_idx < new_data.get_face_count():
					GreyboxMeshOperations.flip_face_normal(new_data, f_idx)
		"flip_all":
			GreyboxMeshOperations.flip_all_normals(new_data)
		"delete_face":
			if target_faces.is_empty():
				return
			GreyboxMeshOperations.delete_faces(new_data, target_faces)
			is_delete_op = true
		"weld":
			GreyboxMeshOperations.weld_vertices(new_data, 0.001)
		"snap_to_grid":
			var g_size: float = params.get("grid_size", 0.5)
			GreyboxMeshOperations.snap_to_grid(new_data, g_size)
		"select_all":
			_current_node.select_all_faces()
			_current_node.update_gizmos()
			if viewport_toolbar != null:
				viewport_toolbar.update_status()
			return
		"invert_selection":
			_current_node.invert_face_selection()
			_current_node.update_gizmos()
			if viewport_toolbar != null:
				viewport_toolbar.update_status()
			return
		"clear_selection":
			_current_node.clear_selection()
			_current_node.update_gizmos()
			if viewport_toolbar != null:
				viewport_toolbar.update_status()
			return
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action(action_name)
	ur.add_do_method(_current_node, "set_mesh_data", new_data)
	if is_delete_op:
		var empty_sel: Array[int] = []
		ur.add_do_property(_current_node, "selected_face_index", -1)
		ur.add_do_property(_current_node, "selected_face_indices", empty_sel)
	ur.add_undo_method(_current_node, "set_mesh_data", old_data)
	if is_delete_op:
		ur.add_undo_property(_current_node, "selected_face_index", old_sel_idx)
		ur.add_undo_property(_current_node, "selected_face_indices", old_sel_arr)
	ur.add_do_method(_current_node, "update_gizmos")
	ur.add_undo_method(_current_node, "update_gizmos")
	ur.commit_action()
	
	if viewport_toolbar != null:
		viewport_toolbar.update_status()

func _on_dock_boolean_requested(op_name: String) -> void:
	var selected_nodes: Array[Node] = EditorInterface.get_selection().get_selected_nodes()
	var greyboxes: Array[GreyboxMesh3D] = []
	for n in selected_nodes:
		if n is GreyboxMesh3D:
			greyboxes.append(n as GreyboxMesh3D)
	
	if greyboxes.size() < 2:
		push_warning("Greyboxer: Select 2 or more GreyboxMesh3D nodes (Target first, Cutter(s) after).")
		return
	
	var target: GreyboxMesh3D = greyboxes[0]
	var target_inv: Transform3D = target.global_transform.affine_inverse()
	var old_target_data: GreyboxMeshData = target.mesh_data.clone()
	var result_data: GreyboxMeshData = target.mesh_data.clone()
	var cut_mat_id: int = _get_active_material_id()
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	var action_label: String = "Greybox: Subtract Meshes" if op_name == "subtract" else "Greybox: Union Meshes"
	ur.create_action(action_label)
	
	for i in range(1, greyboxes.size()):
		var sec: GreyboxMesh3D = greyboxes[i]
		var rel_xform: Transform3D = target_inv * sec.global_transform
		if op_name == "subtract":
			result_data = CSGHelper.subtract(result_data, sec.mesh_data, rel_xform, cut_mat_id)
		else:
			result_data = CSGHelper.union(result_data, sec.mesh_data, rel_xform)
		
		ur.add_do_method(sec.get_parent(), "remove_child", sec)
		ur.add_undo_method(sec.get_parent(), "add_child", sec)
		ur.add_undo_property(sec, "owner", sec.owner)
	
	ur.add_do_method(target, "set_mesh_data", result_data)
	ur.add_undo_method(target, "set_mesh_data", old_target_data)
	ur.commit_action()
	
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(target)
	target.update_gizmos()

func _on_dock_duplicate_array_requested(count: int, offset: Vector3) -> void:
	if _current_node == null or _current_node.get_parent() == null:
		return
	var parent_node: Node = _current_node.get_parent()
	var clones: Array[GreyboxMesh3D] = []
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Greybox: Array Duplicate (%dx)" % count)
	for i in range(1, count + 1):
		var clone_node := GreyboxMesh3D.new()
		clone_node.name = "%s_%d" % [_current_node.name, i]
		clone_node.transform = _current_node.transform
		clone_node.position += offset * float(i)
		clone_node.collision_type = _current_node.collision_type
		clone_node.is_trigger_volume = _current_node.is_trigger_volume
		clone_node.use_world_grid = _current_node.use_world_grid
		clone_node.grid_scale = _current_node.grid_scale
		var cloned_md: GreyboxMeshData = _current_node.mesh_data.clone()
		ur.add_do_method(parent_node, "add_child", clone_node)
		ur.add_do_property(clone_node, "owner", _current_node.owner)
		ur.add_do_method(clone_node, "set_mesh_data", cloned_md)
		ur.add_undo_method(parent_node, "remove_child", clone_node)
		clones.append(clone_node)
	ur.commit_action()
	
	if not clones.is_empty():
		EditorInterface.get_selection().clear()
		for c in clones:
			EditorInterface.get_selection().add_node(c)

func _on_dock_pivot_requested(pivot_mode: int) -> void:
	if _current_node == null:
		return
	var old_pos: Vector3 = _current_node.global_position
	var old_data: GreyboxMeshData = _current_node.mesh_data.clone()
	
	_current_node.set_pivot(pivot_mode)
	var new_pos: Vector3 = _current_node.global_position
	var new_data: GreyboxMeshData = _current_node.mesh_data.clone()
	
	_current_node.global_position = old_pos
	_current_node.set_mesh_data(old_data)
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Set Pivot")
	ur.add_do_property(_current_node, "global_position", new_pos)
	ur.add_do_method(_current_node, "set_mesh_data", new_data)
	ur.add_undo_property(_current_node, "global_position", old_pos)
	ur.add_undo_method(_current_node, "set_mesh_data", old_data)
	ur.commit_action()

func _on_dock_select_by_material_requested(mat_id: int) -> void:
	if _current_node != null:
		_current_node.select_faces_by_material(mat_id)
		_current_node.update_gizmos()
		if viewport_toolbar != null:
			viewport_toolbar.update_status()

func _on_dock_merge_meshes_requested() -> void:
	var selected_nodes: Array[Node] = EditorInterface.get_selection().get_selected_nodes()
	var greyboxes: Array[GreyboxMesh3D] = []
	for n in selected_nodes:
		if n is GreyboxMesh3D:
			greyboxes.append(n as GreyboxMesh3D)
	
	if greyboxes.size() < 2:
		push_warning("Greyboxer: Select 2 or more GreyboxMesh3D nodes to merge.")
		return
	
	var primary: GreyboxMesh3D = greyboxes[0]
	var primary_xform_inv: Transform3D = primary.global_transform.affine_inverse()
	
	var old_primary_data: GreyboxMeshData = primary.mesh_data.clone()
	var merged_data: GreyboxMeshData = primary.mesh_data.clone()
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Merge Greybox Meshes into " + primary.name)
	
	for i in range(1, greyboxes.size()):
		var sec: GreyboxMesh3D = greyboxes[i]
		var rel_xform: Transform3D = primary_xform_inv * sec.global_transform
		GreyboxMeshOperations.merge_mesh_data(merged_data, sec.mesh_data, rel_xform)
		
		ur.add_do_method(sec.get_parent(), "remove_child", sec)
		ur.add_undo_method(sec.get_parent(), "add_child", sec)
		ur.add_undo_property(sec, "owner", sec.owner)
	
	GreyboxMeshOperations.weld_vertices(merged_data, 0.001)
	
	ur.add_do_method(primary, "set_mesh_data", merged_data)
	ur.add_undo_method(primary, "set_mesh_data", old_primary_data)
	ur.commit_action()
	
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(primary)
	primary.update_gizmos()

func _on_dock_material_applied(mat_id: int, to_selection_only: bool) -> void:
	if _current_node == null or _current_node.mesh_data == null:
		return
	
	var old_data: GreyboxMeshData = _current_node.mesh_data.clone()
	var new_data: GreyboxMeshData = _current_node.mesh_data.clone()
	
	if to_selection_only:
		var target_faces: Array[int] = _current_node.selected_face_indices if not _current_node.selected_face_indices.is_empty() else ([_current_node.selected_face_index] if _current_node.selected_face_index >= 0 else [])
		for f_idx in target_faces:
			if f_idx >= 0 and f_idx < new_data.get_face_count():
				new_data.set_face_material(f_idx, mat_id)
	else:
		for i in range(new_data.get_face_count()):
			new_data.set_face_material(i, mat_id)
	
	var ur: EditorUndoRedoManager = get_undo_redo()
	ur.create_action("Apply Material")
	ur.add_do_method(_current_node, "set_mesh_data", new_data)
	ur.add_undo_method(_current_node, "set_mesh_data", old_data)
	ur.commit_action()
	
	if viewport_toolbar != null:
		viewport_toolbar.update_status()

func _on_dock_bake_requested() -> void:
	if _current_node == null:
		return
	var parent_node: Node = _current_node.get_parent()
	var target_owner: Node = _current_node.owner
	var baked: MeshInstance3D = _current_node.bake_to_static_mesh()
	if baked == null:
		return
	if parent_node != null:
		if baked.get_parent() == parent_node:
			parent_node.remove_child(baked)
		var ur: EditorUndoRedoManager = get_undo_redo()
		ur.create_action("Greybox: Bake Static Mesh")
		ur.add_do_method(parent_node, "add_child", baked)
		ur.add_do_property(baked, "owner", target_owner)
		ur.add_undo_method(parent_node, "remove_child", baked)
		ur.commit_action()
	print("Greyboxer: Baked static mesh '%s' created successfully." % baked.name)

func _on_dock_export_requested(path: String) -> void:
	if _current_node == null:
		return
	var success: bool = _current_node.export_to_obj(ProjectSettings.globalize_path(path))
	if success:
		print("Greyboxer: Successfully exported mesh to: " + path)

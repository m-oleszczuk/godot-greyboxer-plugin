@tool
class_name GreyboxViewportOverlay
extends HBoxContainer

## In-viewport 3D spatial toolbar for instant greybox modeling shortcuts and modes.

signal mode_changed(new_mode: int)
signal tool_triggered(tool_name: String)

var _target_node: GreyboxMesh3D = null

# UI Controls
var mode_group: ButtonGroup = ButtonGroup.new()
var btn_object: Button
var btn_face: Button
var btn_edge: Button
var btn_vertex: Button

var btn_extrude: Button
var btn_inset: Button
var btn_bevel: Button
var btn_subdivide: Button
var btn_flip: Button
var btn_delete: Button
var lbl_status: Label

func _init() -> void:
	add_theme_constant_override("separation", 6)
	_build_ui()

func _build_ui() -> void:
	# Add title tag / branding
	var title_lbl: Label = Label.new()
	title_lbl.text = "Greyboxer:"
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.2))
	add_child(title_lbl)
	
	add_child(VSeparator.new())
	
	# Selection Mode buttons
	btn_object = _create_mode_button("Obj", 0, "res://addons/greyboxer/icons/mode_object.svg", "Object Mode")
	btn_face = _create_mode_button("Face", 1, "res://addons/greyboxer/icons/mode_face.svg", "Face Mode (Select & Extrude faces)")
	btn_edge = _create_mode_button("Edge", 2, "res://addons/greyboxer/icons/mode_edge.svg", "Edge Mode")
	btn_vertex = _create_mode_button("Vert", 3, "res://addons/greyboxer/icons/mode_vertex.svg", "Vertex Mode")
	btn_face.button_pressed = true
	
	add_child(btn_object)
	add_child(btn_face)
	add_child(btn_edge)
	add_child(btn_vertex)
	
	add_child(VSeparator.new())
	
	# Quick Modeling Tools
	btn_extrude = _create_tool_button("Extrude [E]", "extrude", "res://addons/greyboxer/icons/extrude.svg", "Extrude selected face")
	btn_inset = _create_tool_button("Inset [I]", "inset", "res://addons/greyboxer/icons/inset.svg", "Inset selected face")
	btn_bevel = _create_tool_button("Bevel [B]", "bevel", "res://addons/greyboxer/icons/bevel.svg", "Bevel selected face")
	btn_subdivide = _create_tool_button("Subdiv", "subdivide", "res://addons/greyboxer/icons/subdivide.svg", "Subdivide face into 4 quads")
	btn_flip = _create_tool_button("Flip [F]", "flip", "res://addons/greyboxer/icons/flip.svg", "Flip normal")
	btn_delete = _create_tool_button("Del", "delete", "res://addons/greyboxer/icons/delete.svg", "Delete selected face")
	
	add_child(btn_extrude)
	add_child(btn_inset)
	add_child(btn_bevel)
	add_child(btn_subdivide)
	add_child(btn_flip)
	add_child(btn_delete)
	
	add_child(VSeparator.new())
	
	# Status info label
	lbl_status = Label.new()
	lbl_status.text = "No face selected"
	lbl_status.add_theme_color_override("font_color", Color(0.75, 0.8, 0.85))
	add_child(lbl_status)

func _create_mode_button(text: String, mode_id: int, icon_path: String, tooltip: String) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	btn.toggle_mode = true
	btn.button_group = mode_group
	if ResourceLoader.exists(icon_path):
		btn.icon = load(icon_path)
	btn.pressed.connect(func(): mode_changed.emit(mode_id))
	return btn

func _create_tool_button(text: String, tool_id: String, icon_path: String, tooltip: String) -> Button:
	var btn: Button = Button.new()
	btn.text = text
	btn.tooltip_text = tooltip
	if ResourceLoader.exists(icon_path):
		btn.icon = load(icon_path)
	btn.pressed.connect(func(): tool_triggered.emit(tool_id))
	return btn

func set_target_node(node: GreyboxMesh3D) -> void:
	_target_node = node
	update_status()

func update_status() -> void:
	if _target_node == null or _target_node.mesh_data == null:
		lbl_status.text = "Ready"
		return
	
	var md: GreyboxMeshData = _target_node.mesh_data
	var f_idx: int = _target_node.selected_face_index
	if f_idx >= 0 and f_idx < md.get_face_count():
		var norm: Vector3 = md.get_face_normal(f_idx)
		var n_verts: int = md.get_face_indices(f_idx).size()
		lbl_status.text = "Face #%d | Norm: (%.1f, %.1f, %.1f) | %d verts" % [f_idx, norm.x, norm.y, norm.z, n_verts]
	else:
		lbl_status.text = "%d faces, %d verts (Click face to select)" % [md.get_face_count(), md.get_vertex_count()]

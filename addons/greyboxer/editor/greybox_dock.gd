@tool
class_name GreyboxDock
extends Control

## Main Editor Dock for Greyboxer.
## Provides architectural presets, shape generation, Push/Pull & modeling tools,
## vertex/edge utilities, material swatches, pivot centering, and mesh merging.

signal shape_created(shape_data: GreyboxMeshData, shape_name: String, initial_rotation: Vector3, spawn_on_face: bool)
signal operation_requested(op_name: String, params: Dictionary)
signal rotate_requested(axis: Vector3, angle_degrees: float, bake_to_geometry: bool)
signal material_applied(mat_id: int, to_selection_only: bool)
signal select_by_material_requested(mat_id: int)
signal pivot_requested(pivot_mode: int)
signal merge_meshes_requested()
signal bake_requested()
signal export_requested(path: String)
signal boolean_requested(op_name: String)
signal draw_tool_requested(tool_mode: String, params: Dictionary)
signal draw_shape_changed(shape_name: String)
signal duplicate_array_requested(count: int, offset: Vector3)

const DRAW_SHAPES: Array[Dictionary] = [
	{ "label": "Box / Rect", "value": "box" },
	{ "label": "Cylinder / Round", "value": "cylinder" },
	{ "label": "Archway", "value": "arch" },
	{ "label": "Polygon (Irregular)", "value": "polygon" },
]

var _target_node: GreyboxMesh3D = null

# Tabs
var tab_container: TabContainer

# Create Tab Controls (Fast Viewport Drawing + Wall Params)
var opt_draw_shape: OptionButton
var btn_draw_box_tool: Button
var btn_carve_box_tool: Button
var btn_draw_walls_tool: Button
var spin_wall_height: SpinBox
var spin_wall_thickness: SpinBox
var chk_wall_closed: CheckBox

# Create Tab Controls
var opt_shape_type: OptionButton
var spin_width: SpinBox
var spin_height: SpinBox
var spin_depth: SpinBox
var spin_steps: SpinBox
var spin_segments: SpinBox
var spin_radius: SpinBox
var spin_thickness: SpinBox
var spin_angle: SpinBox
var spin_rings: SpinBox
var spin_rot_y: SpinBox
var chk_pivot_bottom: CheckBox
var chk_spawn_on_face: CheckBox
var btn_create_shape: Button

# Edit Tab Controls
var spin_push_dist: SpinBox
var btn_push_pull: Button
var spin_extrude_dist: SpinBox
var btn_extrude: Button
var spin_inset_dist: SpinBox
var btn_inset: Button
var spin_bevel_dist: SpinBox
var spin_bevel_segments: SpinBox
var btn_bevel: Button
var btn_subdivide: Button
var btn_bridge_faces: Button
var btn_detach_faces: Button
var btn_bevel_edge: Button
var btn_flip_normal: Button
var btn_flip_all: Button
var btn_delete_face: Button
var btn_split_edge: Button
var btn_weld: Button

# Duplicate / Linear Array Controls
var spin_array_count: SpinBox
var spin_array_x: SpinBox
var spin_array_y: SpinBox
var spin_array_z: SpinBox
var btn_array_duplicate: Button

# Rotate Controls
var opt_rot_axis: OptionButton
var spin_custom_angle: SpinBox
var chk_bake_rot: CheckBox

# Material Tab Controls
var swatch_container: HFlowContainer
var swatch_buttons: Array[Button] = []
var chk_world_grid: CheckBox
var spin_grid_scale: SpinBox
var selected_material_id: int = 0

# Collision Tab Controls
var chk_collision: CheckBox
var opt_collision_type: OptionButton
var chk_is_trigger: CheckBox

# Export Tab Controls
var btn_boolean_subtract: Button
var btn_boolean_union: Button
var btn_merge_meshes: Button
var btn_bake: Button
var btn_export_obj: Button

func _init() -> void:
	custom_minimum_size = Vector2(210, 300)
	_build_ui()

func _build_ui() -> void:
	var root_vbox: VBoxContainer = VBoxContainer.new()
	root_vbox.set_anchors_preset(PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 6)
	add_child(root_vbox)
	
	# Header
	var header_hbox: HBoxContainer = HBoxContainer.new()
	var icon_tex: TextureRect = TextureRect.new()
	if ResourceLoader.exists("res://addons/greyboxer/icons/icon.svg"):
		icon_tex.texture = load("res://addons/greyboxer/icons/icon.svg")
		icon_tex.custom_minimum_size = Vector2(22, 22)
		icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header_hbox.add_child(icon_tex)
	
	var lbl_title: Label = Label.new()
	lbl_title.text = "GREYBOXER"
	lbl_title.add_theme_color_override("font_color", Color(1.0, 0.65, 0.2))
	lbl_title.add_theme_font_size_override("font_size", 14)
	header_hbox.add_child(lbl_title)
	root_vbox.add_child(header_hbox)
	
	# Tab Container
	tab_container = TabContainer.new()
	tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(tab_container)
	
	# Tab 1: Create Shapes
	_build_create_tab()
	# Tab 2: Edit & Model
	_build_edit_tab()
	# Tab 3: Materials & Grid
	_build_materials_tab()
	# Tab 4: Physics & Collision
	_build_collision_tab()
	# Tab 5: Bake & Export
	_build_export_tab()

# ----------------- TAB 1: CREATE -----------------
func _build_create_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Shapes"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	# Fast Viewport Drawing 
	vbox.add_child(_make_section_header("Fast Viewport Drawing 
	vbox.add_child(_make_helper_label("Draw or Carve Box, Cylinder, Archway, or Irregular Polygon cutouts directly on floors and mesh faces."))
	
	var draw_shape_hbox: HBoxContainer = HBoxContainer.new()
	var lbl_draw_shape: Label = Label.new()
	lbl_draw_shape.text = "Draw / Carve Shape:"
	lbl_draw_shape.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draw_shape_hbox.add_child(lbl_draw_shape)
	
	opt_draw_shape = OptionButton.new()
	opt_draw_shape.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_draw_shape.tooltip_text = "Choose shape for Draw [Shift+B] & Carve [Shift+C]: Box/Rect, Cylinder/Round, Archway, or Irregular Polygon"
	for i in range(DRAW_SHAPES.size()):
		opt_draw_shape.add_item(DRAW_SHAPES[i]["label"], i)
	opt_draw_shape.item_selected.connect(func(idx: int):
		if idx >= 0 and idx < DRAW_SHAPES.size():
			draw_shape_changed.emit(DRAW_SHAPES[idx]["value"])
	)
	draw_shape_hbox.add_child(opt_draw_shape)
	vbox.add_child(draw_shape_hbox)
	
	var draw_hbox: HBoxContainer = HBoxContainer.new()
	draw_hbox.add_theme_constant_override("separation", 4)
	
	btn_draw_box_tool = Button.new()
	btn_draw_box_tool.text = "Draw Shape [Shift+B]"
	btn_draw_box_tool.tooltip_text = "Draw Box, Cylinder, Archway, or click points for an Irregular Polygon on floor/face [Shift+B]"
	btn_draw_box_tool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_draw_box_tool.pressed.connect(func(): draw_tool_requested.emit("draw_box", {}))
	draw_hbox.add_child(btn_draw_box_tool)
	
	btn_carve_box_tool = Button.new()
	btn_carve_box_tool.text = "Carve Cutout [Shift+C]"
	btn_carve_box_tool.tooltip_text = "Carve Box, Round Cylinder, Archway, or Irregular Polygon cutouts through walls/floors [Shift+C]"
	btn_carve_box_tool.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_carve_box_tool.pressed.connect(func(): draw_tool_requested.emit("carve_box", {}))
	draw_hbox.add_child(btn_carve_box_tool)
	vbox.add_child(draw_hbox)
	
	btn_draw_walls_tool = Button.new()
	btn_draw_walls_tool.text = "Draw Walls [Shift+W]"
	btn_draw_walls_tool.tooltip_text = "Click grid points in 3D view to draw continuous walls or rooms"
	btn_draw_walls_tool.pressed.connect(func(): draw_tool_requested.emit("draw_walls", get_wall_params()))
	vbox.add_child(btn_draw_walls_tool)
	
	spin_wall_height = _add_labeled_spin(vbox, "Wall Height:", 3.0, 0.25, 20.0, 0.25)
	spin_wall_height.suffix = "m"
	spin_wall_thickness = _add_labeled_spin(vbox, "Wall Thickness:", 0.25, 0.05, 5.0, 0.05)
	spin_wall_thickness.suffix = "m"
	chk_wall_closed = CheckBox.new()
	chk_wall_closed.text = "Closed Room Loop"
	chk_wall_closed.button_pressed = false
	vbox.add_child(chk_wall_closed)
	
	# 1-Click Architectural Presets
	vbox.add_child(_make_section_header("Quick Architectural Presets"))
	var preset_grid: GridContainer = GridContainer.new()
	preset_grid.columns = 2
	preset_grid.add_theme_constant_override("h_separation", 4)
	preset_grid.add_theme_constant_override("v_separation", 4)
	
	_add_preset_btn(preset_grid, "Wall (4×3×0.2m)", func():
		_set_shape_type(0)
		spin_width.value = 4.0; spin_height.value = 3.0; spin_depth.value = 0.2
	)
	_add_preset_btn(preset_grid, "Floor (4×0.2×4m)", func():
		_set_shape_type(0)
		spin_width.value = 4.0; spin_height.value = 0.2; spin_depth.value = 4.0
	)
	_add_preset_btn(preset_grid, "Doorway Wall", func():
		_set_shape_type(8)
		spin_width.value = 4.0; spin_height.value = 3.0; spin_thickness.value = 0.2
	)
	_add_preset_btn(preset_grid, "Stairs (2m Rise)", func():
		_set_shape_type(1)
		spin_width.value = 1.5; spin_height.value = 2.0; spin_depth.value = 3.0; spin_steps.value = 8
	)
	_add_preset_btn(preset_grid, "Cover Crate (Low)", func():
		_set_shape_type(0)
		spin_width.value = 1.5; spin_height.value = 0.9; spin_depth.value = 0.6
	)
	_add_preset_btn(preset_grid, "Pillar (0.4r×3m)", func():
		_set_shape_type(4)
		spin_radius.value = 0.4; spin_height.value = 3.0; spin_segments.value = 12
	)
	_add_preset_btn(preset_grid, "Ramp (2m Rise)", func():
		_set_shape_type(2)
		spin_width.value = 2.0; spin_height.value = 2.0; spin_depth.value = 4.0
	)
	_add_preset_btn(preset_grid, "Archway Vault", func():
		_set_shape_type(3)
		spin_radius.value = 1.5; spin_thickness.value = 0.4; spin_depth.value = 2.0; spin_segments.value = 12
	)
	vbox.add_child(preset_grid)
	
	vbox.add_child(_make_section_header("Primitive Type"))
	opt_shape_type = OptionButton.new()
	opt_shape_type.add_item("Box / Cube", 0)
	opt_shape_type.add_item("Stairs", 1)
	opt_shape_type.add_item("Ramp / Wedge", 2)
	opt_shape_type.add_item("Arch / Vault", 3)
	opt_shape_type.add_item("Cylinder / Pillar", 4)
	opt_shape_type.add_item("Pipe / Hollow Cylinder", 5)
	opt_shape_type.add_item("Prism / Roof", 6)
	opt_shape_type.add_item("Plane / Floor", 7)
	opt_shape_type.add_item("Doorway Wall", 8)
	opt_shape_type.add_item("Cone", 9)
	opt_shape_type.add_item("Sphere / Dome", 10)
	opt_shape_type.add_item("Torus / Ring", 11)
	opt_shape_type.add_item("Curved / Spiral Stairs", 12)
	opt_shape_type.item_selected.connect(_on_shape_type_selected)
	vbox.add_child(opt_shape_type)
	
	vbox.add_child(_make_section_header("Dimensions (Meters)"))
	spin_width = _add_labeled_spin(vbox, "Width (X):", 2.0, 0.1, 100.0, 0.25)
	spin_height = _add_labeled_spin(vbox, "Height (Y):", 2.0, 0.1, 100.0, 0.25)
	spin_depth = _add_labeled_spin(vbox, "Depth (Z):", 2.0, 0.1, 100.0, 0.25)
	spin_steps = _add_labeled_spin(vbox, "Steps:", 8, 1, 64, 1)
	spin_segments = _add_labeled_spin(vbox, "Segments:", 12, 3, 64, 1)
	spin_radius = _add_labeled_spin(vbox, "Radius:", 1.0, 0.1, 50.0, 0.25)
	spin_thickness = _add_labeled_spin(vbox, "Thickness:", 0.4, 0.05, 10.0, 0.05)
	spin_angle = _add_labeled_spin(vbox, "Angle (Deg):", 180.0, 15.0, 360.0, 15.0)
	spin_rings = _add_labeled_spin(vbox, "Rings:", 8, 2, 64, 1)
	
	chk_pivot_bottom = CheckBox.new()
	chk_pivot_bottom.text = "Pivot at Bottom (Y=0)"
	chk_pivot_bottom.button_pressed = true
	vbox.add_child(chk_pivot_bottom)
	
	chk_spawn_on_face = CheckBox.new()
	chk_spawn_on_face.text = "Spawn on Selected Face (Aligned)"
	chk_spawn_on_face.tooltip_text = "When checked and a face is selected, spawns the shape sitting on top of that face."
	chk_spawn_on_face.button_pressed = true
	vbox.add_child(chk_spawn_on_face)
	
	# Spawn Rotation
	vbox.add_child(_make_section_header("Spawn Rotation"))
	spin_rot_y = _add_labeled_spin(vbox, "Rotation Y (Yaw):", 0.0, -360.0, 360.0, 15.0)
	spin_rot_y.suffix = "°"
	
	var quick_spawn_rot: HBoxContainer = HBoxContainer.new()
	for angle in [0.0, 90.0, 180.0, 270.0]:
		var qbtn: Button = Button.new()
		qbtn.text = "%d°" % int(angle)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.tooltip_text = "Set spawn rotation to %d°" % int(angle)
		qbtn.pressed.connect(func(): spin_rot_y.value = angle)
		quick_spawn_rot.add_child(qbtn)
	vbox.add_child(quick_spawn_rot)
	
	btn_create_shape = Button.new()
	btn_create_shape.text = "+ Create Greybox Mesh"
	btn_create_shape.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
	btn_create_shape.pressed.connect(_on_create_shape_pressed)
	vbox.add_child(btn_create_shape)
	
	_update_shape_params_visibility(0)

# ----------------- TAB 2: EDIT -----------------
func _build_edit_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Modeling"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	# Push / Pull Face (Move Face Vertices)
	vbox.add_child(_make_section_header("Push / Pull Face (Move Vertices)"))
	vbox.add_child(_make_helper_label("Push/Pull: Resize by sliding faces (no new walls)"))
	var push_hbox: HBoxContainer = HBoxContainer.new()
	spin_push_dist = SpinBox.new()
	spin_push_dist.min_value = -50.0
	spin_push_dist.max_value = 50.0
	spin_push_dist.step = 0.25
	spin_push_dist.value = 1.0
	spin_push_dist.suffix = "m"
	spin_push_dist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	push_hbox.add_child(spin_push_dist)
	
	btn_push_pull = Button.new()
	btn_push_pull.text = "Push / Pull [P]"
	btn_push_pull.tooltip_text = "Push/Pull: Resize by sliding faces (no new walls) [P]"
	btn_push_pull.pressed.connect(func(): operation_requested.emit("push_pull", { "distance": spin_push_dist.value }))
	push_hbox.add_child(btn_push_pull)
	vbox.add_child(push_hbox)
	
	var quick_push_hbox: HBoxContainer = HBoxContainer.new()
	for d in [-1.0, -0.5, 0.5, 1.0]:
		var qbtn: Button = Button.new()
		qbtn.text = "%s%sm" % ["+" if d > 0 else "", str(d)]
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.pressed.connect(func(): operation_requested.emit("push_pull", { "distance": d }))
		quick_push_hbox.add_child(qbtn)
	vbox.add_child(quick_push_hbox)
	
	# Extrude Face
	vbox.add_child(_make_section_header("Extrude Face"))
	vbox.add_child(_make_helper_label("Extrude: Add new extruded geometry with side walls"))
	var ext_hbox: HBoxContainer = HBoxContainer.new()
	spin_extrude_dist = SpinBox.new()
	spin_extrude_dist.min_value = -50.0
	spin_extrude_dist.max_value = 50.0
	spin_extrude_dist.step = 0.25
	spin_extrude_dist.value = 1.0
	spin_extrude_dist.suffix = "m"
	spin_extrude_dist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ext_hbox.add_child(spin_extrude_dist)
	
	btn_extrude = Button.new()
	btn_extrude.text = "Extrude [E]"
	btn_extrude.tooltip_text = "Extrude: Add new extruded geometry with side walls [X/E]"
	if ResourceLoader.exists("res://addons/greyboxer/icons/extrude.svg"):
		btn_extrude.icon = load("res://addons/greyboxer/icons/extrude.svg")
	btn_extrude.pressed.connect(func(): operation_requested.emit("extrude", { "distance": spin_extrude_dist.value }))
	ext_hbox.add_child(btn_extrude)
	vbox.add_child(ext_hbox)
	
	var quick_ext_hbox: HBoxContainer = HBoxContainer.new()
	for d in [0.25, 0.5, 1.0, 2.0]:
		var qbtn: Button = Button.new()
		qbtn.text = "+%sm" % str(d)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.pressed.connect(func(): operation_requested.emit("extrude", { "distance": d }))
		quick_ext_hbox.add_child(qbtn)
	vbox.add_child(quick_ext_hbox)
	
	# Inset & Bevel
	vbox.add_child(_make_section_header("Inset & Bevel"))
	vbox.add_child(_make_helper_label("Inset: Uniform inner border face | Bevel: Chamfer/round edges inward (Segments 1-6)"))
	var inset_hbox: HBoxContainer = HBoxContainer.new()
	spin_inset_dist = SpinBox.new()
	spin_inset_dist.min_value = 0.01
	spin_inset_dist.max_value = 10.0
	spin_inset_dist.step = 0.05
	spin_inset_dist.value = 0.2
	spin_inset_dist.suffix = "m"
	spin_inset_dist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inset_hbox.add_child(spin_inset_dist)
	
	btn_inset = Button.new()
	btn_inset.text = "Inset [I]"
	btn_inset.tooltip_text = "Inset: Uniform inner border face (great before Extrude or Bridge) [I]"
	if ResourceLoader.exists("res://addons/greyboxer/icons/inset.svg"):
		btn_inset.icon = load("res://addons/greyboxer/icons/inset.svg")
	btn_inset.pressed.connect(func(): operation_requested.emit("inset", { "amount": spin_inset_dist.value }))
	inset_hbox.add_child(btn_inset)
	vbox.add_child(inset_hbox)
	
	var bevel_hbox: HBoxContainer = HBoxContainer.new()
	spin_bevel_dist = SpinBox.new()
	spin_bevel_dist.min_value = 0.01
	spin_bevel_dist.max_value = 5.0
	spin_bevel_dist.step = 0.05
	spin_bevel_dist.value = 0.1
	spin_bevel_dist.suffix = "m"
	spin_bevel_dist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bevel_hbox.add_child(spin_bevel_dist)
	
	spin_bevel_segments = SpinBox.new()
	spin_bevel_segments.min_value = 1
	spin_bevel_segments.max_value = 6
	spin_bevel_segments.step = 1
	spin_bevel_segments.value = 1
	spin_bevel_segments.prefix = "Seg:"
	spin_bevel_segments.tooltip_text = "Bevel/chamfer segments (1 = flat chamfer, 2-6 = smooth rounded profile)"
	spin_bevel_segments.custom_minimum_size = Vector2(72, 0)
	bevel_hbox.add_child(spin_bevel_segments)
	
	btn_bevel = Button.new()
	btn_bevel.text = "Bevel [B]"
	btn_bevel.tooltip_text = "Bevel: Chamfer/round edges inward (supports Segments 1-6) [B]"
	if ResourceLoader.exists("res://addons/greyboxer/icons/bevel.svg"):
		btn_bevel.icon = load("res://addons/greyboxer/icons/bevel.svg")
	btn_bevel.pressed.connect(func(): operation_requested.emit("bevel", {
		"amount": spin_bevel_dist.value,
		"segments": int(spin_bevel_segments.value)
	}))
	bevel_hbox.add_child(btn_bevel)
	vbox.add_child(bevel_hbox)
	
	# Selection Tools
	vbox.add_child(_make_section_header("Selection Tools"))
	var sel_hbox: HBoxContainer = HBoxContainer.new()
	var btn_sel_all: Button = Button.new()
	btn_sel_all.text = "Select All (Ctrl+A)"
	btn_sel_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_sel_all.pressed.connect(func(): operation_requested.emit("select_all", {}))
	sel_hbox.add_child(btn_sel_all)
	
	var btn_invert: Button = Button.new()
	btn_invert.text = "Invert Selection"
	btn_invert.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_invert.pressed.connect(func(): operation_requested.emit("invert_selection", {}))
	sel_hbox.add_child(btn_invert)
	
	var btn_clear: Button = Button.new()
	btn_clear.text = "Clear (Esc)"
	btn_clear.pressed.connect(func(): operation_requested.emit("clear_selection", {}))
	sel_hbox.add_child(btn_clear)
	vbox.add_child(sel_hbox)
	
	# Mesh Operations
	vbox.add_child(_make_section_header("Face & Edge Operations"))
	btn_subdivide = Button.new()
	btn_subdivide.text = "Subdivide Face (Split into 4)"
	btn_subdivide.pressed.connect(func(): operation_requested.emit("subdivide", {}))
	vbox.add_child(btn_subdivide)
	
	var face_adv_hbox: HBoxContainer = HBoxContainer.new()
	btn_bridge_faces = Button.new()
	btn_bridge_faces.text = "Bridge 2 Faces"
	btn_bridge_faces.tooltip_text = "Bridge: Tunnel through 2 opposite inset faces, or span across 2 faces"
	btn_bridge_faces.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_bridge_faces.pressed.connect(func(): operation_requested.emit("bridge", {}))
	face_adv_hbox.add_child(btn_bridge_faces)
	
	btn_detach_faces = Button.new()
	btn_detach_faces.text = "Detach Selected Faces"
	btn_detach_faces.tooltip_text = "Extracts selected faces into a separate GreyboxMesh3D node"
	btn_detach_faces.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_detach_faces.pressed.connect(func(): operation_requested.emit("detach", {}))
	face_adv_hbox.add_child(btn_detach_faces)
	vbox.add_child(face_adv_hbox)
	vbox.add_child(_make_helper_label("Bridge: Tunnel through 2 opposite inset faces, or span across 2 faces"))
	
	var edge_ops_hbox: HBoxContainer = HBoxContainer.new()
	btn_split_edge = Button.new()
	btn_split_edge.text = "Split Selected Edge (Add Midpoint)"
	btn_split_edge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_split_edge.pressed.connect(func(): operation_requested.emit("split_edge", {}))
	edge_ops_hbox.add_child(btn_split_edge)
	
	btn_bevel_edge = Button.new()
	btn_bevel_edge.text = "Bevel / Chamfer Edge"
	btn_bevel_edge.tooltip_text = "Chamfer/round selected edge using Bevel distance and Segments (1-6) above"
	btn_bevel_edge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_bevel_edge.pressed.connect(func(): operation_requested.emit("bevel_edge", {
		"amount": spin_bevel_dist.value,
		"segments": int(spin_bevel_segments.value)
	}))
	edge_ops_hbox.add_child(btn_bevel_edge)
	vbox.add_child(edge_ops_hbox)
	
	var flip_hbox: HBoxContainer = HBoxContainer.new()
	btn_flip_normal = Button.new()
	btn_flip_normal.text = "Flip Normal [F]"
	btn_flip_normal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_flip_normal.pressed.connect(func(): operation_requested.emit("flip_normal", {}))
	flip_hbox.add_child(btn_flip_normal)
	
	btn_flip_all = Button.new()
	btn_flip_all.text = "Flip All (Room)"
	btn_flip_all.tooltip_text = "Inverts all normals to make an interior room"
	btn_flip_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_flip_all.pressed.connect(func(): operation_requested.emit("flip_all", {}))
	flip_hbox.add_child(btn_flip_all)
	vbox.add_child(flip_hbox)
	
	var del_weld_hbox: HBoxContainer = HBoxContainer.new()
	btn_delete_face = Button.new()
	btn_delete_face.text = "Delete Selected [Del]"
	btn_delete_face.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	btn_delete_face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_delete_face.pressed.connect(func(): operation_requested.emit("delete_face", {}))
	del_weld_hbox.add_child(btn_delete_face)
	
	btn_weld = Button.new()
	btn_weld.text = "Weld Vertices"
	btn_weld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_weld.pressed.connect(func(): operation_requested.emit("weld", {}))
	del_weld_hbox.add_child(btn_weld)
	vbox.add_child(del_weld_hbox)
	
	# Grid Alignment & Pivot Repositioning
	vbox.add_child(_make_section_header("Grid Alignment & Pivot"))
	var snap_grid_hbox: HBoxContainer = HBoxContainer.new()
	for s in [0.25, 0.5, 1.0]:
		var sbtn: Button = Button.new()
		sbtn.text = "Snap %sm Grid" % str(s)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(func(): operation_requested.emit("snap_to_grid", { "grid_size": s }))
		snap_grid_hbox.add_child(sbtn)
	vbox.add_child(snap_grid_hbox)
	
	var pivot_hbox: HBoxContainer = HBoxContainer.new()
	var btn_pivot_bottom: Button = Button.new()
	btn_pivot_bottom.text = "Pivot Bottom (Y=0)"
	btn_pivot_bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_pivot_bottom.pressed.connect(func(): pivot_requested.emit(0))
	pivot_hbox.add_child(btn_pivot_bottom)
	
	var btn_pivot_center: Button = Button.new()
	btn_pivot_center.text = "Pivot Center"
	btn_pivot_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_pivot_center.pressed.connect(func(): pivot_requested.emit(1))
	pivot_hbox.add_child(btn_pivot_center)
	
	var btn_pivot_top: Button = Button.new()
	btn_pivot_top.text = "Pivot Top"
	btn_pivot_top.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_pivot_top.pressed.connect(func(): pivot_requested.emit(2))
	pivot_hbox.add_child(btn_pivot_top)
	vbox.add_child(pivot_hbox)
	
	# Rotate Object / Geometry section
	vbox.add_child(_make_section_header("Rotate Selected"))
	var rot_y_box: HBoxContainer = HBoxContainer.new()
	var btn_rot_y_ccw: Button = Button.new()
	btn_rot_y_ccw.text = "↶ -90° Y [ [ ]"
	btn_rot_y_ccw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rot_y_ccw.pressed.connect(func(): rotate_requested.emit(Vector3.UP, -90.0, chk_bake_rot.button_pressed))
	rot_y_box.add_child(btn_rot_y_ccw)
	
	var btn_rot_y_cw: Button = Button.new()
	btn_rot_y_cw.text = "↷ +90° Y [ ] ]"
	btn_rot_y_cw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rot_y_cw.pressed.connect(func(): rotate_requested.emit(Vector3.UP, 90.0, chk_bake_rot.button_pressed))
	rot_y_box.add_child(btn_rot_y_cw)
	
	var btn_rot_180: Button = Button.new()
	btn_rot_180.text = "↻ 180°"
	btn_rot_180.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rot_180.pressed.connect(func(): rotate_requested.emit(Vector3.UP, 180.0, chk_bake_rot.button_pressed))
	rot_y_box.add_child(btn_rot_180)
	vbox.add_child(rot_y_box)
	
	var rot_xz_box: HBoxContainer = HBoxContainer.new()
	var btn_rot_x: Button = Button.new()
	btn_rot_x.text = "↷ +90° X (Pitch)"
	btn_rot_x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rot_x.pressed.connect(func(): rotate_requested.emit(Vector3.RIGHT, 90.0, chk_bake_rot.button_pressed))
	rot_xz_box.add_child(btn_rot_x)
	
	var btn_rot_z: Button = Button.new()
	btn_rot_z.text = "↷ +90° Z (Roll)"
	btn_rot_z.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_rot_z.pressed.connect(func(): rotate_requested.emit(Vector3.BACK, 90.0, chk_bake_rot.button_pressed))
	rot_xz_box.add_child(btn_rot_z)
	vbox.add_child(rot_xz_box)
	
	var custom_rot_box: HBoxContainer = HBoxContainer.new()
	opt_rot_axis = OptionButton.new()
	opt_rot_axis.add_item("Y (Yaw)", 0)
	opt_rot_axis.add_item("X (Pitch)", 1)
	opt_rot_axis.add_item("Z (Roll)", 2)
	opt_rot_axis.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_rot_box.add_child(opt_rot_axis)
	
	spin_custom_angle = SpinBox.new()
	spin_custom_angle.min_value = -360.0
	spin_custom_angle.max_value = 360.0
	spin_custom_angle.step = 15.0
	spin_custom_angle.value = 45.0
	spin_custom_angle.suffix = "°"
	spin_custom_angle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_rot_box.add_child(spin_custom_angle)
	
	var btn_apply_custom_rot: Button = Button.new()
	btn_apply_custom_rot.text = "Rotate"
	btn_apply_custom_rot.pressed.connect(func():
		var axis: Vector3 = Vector3.UP
		match opt_rot_axis.selected:
			0: axis = Vector3.UP
			1: axis = Vector3.RIGHT
			2: axis = Vector3.BACK
		rotate_requested.emit(axis, spin_custom_angle.value, chk_bake_rot.button_pressed)
	)
	custom_rot_box.add_child(btn_apply_custom_rot)
	vbox.add_child(custom_rot_box)
	
	chk_bake_rot = CheckBox.new()
	chk_bake_rot.text = "Bake into Mesh Geometry (Keep Node Rot 0)"
	chk_bake_rot.tooltip_text = "When enabled, rotates the vertices directly instead of rotating the node."
	chk_bake_rot.button_pressed = false
	vbox.add_child(chk_bake_rot)
	
	# Duplicate / Linear Array
	vbox.add_child(_make_section_header("Duplicate / Linear Array"))
	spin_array_count = _add_labeled_spin(vbox, "Count:", 3, 1, 20, 1)
	
	var arr_off_hbox: HBoxContainer = HBoxContainer.new()
	arr_off_hbox.add_theme_constant_override("separation", 4)
	var lbl_off: Label = Label.new()
	lbl_off.text = "Offset:"
	arr_off_hbox.add_child(lbl_off)
	
	spin_array_x = _make_compact_axis_spin("X:", 0.0)
	spin_array_y = _make_compact_axis_spin("Y:", 0.0)
	spin_array_z = _make_compact_axis_spin("Z:", 2.0)
	arr_off_hbox.add_child(spin_array_x)
	arr_off_hbox.add_child(spin_array_y)
	arr_off_hbox.add_child(spin_array_z)
	vbox.add_child(arr_off_hbox)
	
	btn_array_duplicate = Button.new()
	btn_array_duplicate.text = "+ Array Duplicate"
	btn_array_duplicate.tooltip_text = "Duplicates the selected GreyboxMesh3D N times with the specified XYZ offset"
	btn_array_duplicate.pressed.connect(func():
		duplicate_array_requested.emit(
			int(spin_array_count.value),
			Vector3(spin_array_x.value, spin_array_y.value, spin_array_z.value)
		)
	)
	vbox.add_child(btn_array_duplicate)

# ----------------- TAB 3: MATERIALS -----------------
func _build_materials_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Materials"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	vbox.add_child(_make_section_header("Prototype Color Palette"))
	var note_lbl: Label = Label.new()
	note_lbl.text = "Tip: Alt+Left-Click in 3D view samples face material; M paints."
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(note_lbl)
	
	swatch_container = HFlowContainer.new()
	swatch_container.add_theme_constant_override("h_separation", 6)
	swatch_container.add_theme_constant_override("v_separation", 6)
	vbox.add_child(swatch_container)
	
	swatch_buttons.clear()
	for p in GreyboxMaterials.PRESET_COLORS:
		var s_btn: Button = Button.new()
		s_btn.text = p["name"].split(" ")[0]
		s_btn.custom_minimum_size = Vector2(84, 34)
		s_btn.add_theme_color_override("font_color", Color.WHITE if p["color"].get_luminance() < 0.6 else Color.BLACK)
		
		var s_style: StyleBoxFlat = StyleBoxFlat.new()
		s_style.bg_color = p["color"]
		s_style.set_corner_radius_all(4)
		s_style.border_width_left = 1
		s_style.border_width_top = 1
		s_style.border_width_right = 1
		s_style.border_width_bottom = 1
		s_style.border_color = Color(0.2, 0.2, 0.2, 0.8)
		s_btn.add_theme_stylebox_override("normal", s_style)
		
		var m_id: int = p["id"]
		s_btn.pressed.connect(func():
			set_active_material(m_id)
			material_applied.emit(m_id, true)
		)
		swatch_container.add_child(s_btn)
		swatch_buttons.append(s_btn)
	
	var mat_btns_hbox: HBoxContainer = HBoxContainer.new()
	var btn_apply_face: Button = Button.new()
	btn_apply_face.text = "Apply to Face [M]"
	btn_apply_face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_apply_face.pressed.connect(func(): material_applied.emit(selected_material_id, true))
	mat_btns_hbox.add_child(btn_apply_face)
	
	var btn_apply_all: Button = Button.new()
	btn_apply_all.text = "Apply to Whole Mesh"
	btn_apply_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_apply_all.pressed.connect(func(): material_applied.emit(selected_material_id, false))
	mat_btns_hbox.add_child(btn_apply_all)
	vbox.add_child(mat_btns_hbox)
	
	var btn_sel_by_mat: Button = Button.new()
	btn_sel_by_mat.text = "Select Faces with this Material"
	btn_sel_by_mat.tooltip_text = "Selects all faces in current mesh assigned to the active material"
	btn_sel_by_mat.pressed.connect(func(): select_by_material_requested.emit(selected_material_id))
	vbox.add_child(btn_sel_by_mat)
	
	vbox.add_child(_make_section_header("Triplanar Metric Grid"))
	chk_world_grid = CheckBox.new()
	chk_world_grid.text = "World-Aligned Grid (1m Scale)"
	chk_world_grid.clip_text = true
	chk_world_grid.button_pressed = true
	chk_world_grid.toggled.connect(func(val):
		if _target_node != null:
			_target_node.use_world_grid = val
	)
	vbox.add_child(chk_world_grid)
	
	spin_grid_scale = _add_labeled_spin(vbox, "Grid Unit Scale:", 1.0, 0.1, 10.0, 0.25)
	spin_grid_scale.value_changed.connect(func(val):
		if _target_node != null:
			_target_node.grid_scale = val
	)
	
	set_active_material(0)

# ----------------- TAB 4: COLLISION -----------------
func _build_collision_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Physics"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	vbox.add_child(_make_section_header("Collision Generation"))
	chk_collision = CheckBox.new()
	chk_collision.text = "Generate Collision Body"
	chk_collision.button_pressed = true
	chk_collision.toggled.connect(func(val):
		if _target_node != null:
			_target_node.generate_collision = val
	)
	vbox.add_child(chk_collision)
	
	chk_is_trigger = CheckBox.new()
	chk_is_trigger.text = "Is Trigger Volume (Area3D)"
	chk_is_trigger.tooltip_text = "Generates an Area3D trigger instead of solid StaticBody3D."
	chk_is_trigger.toggled.connect(func(val):
		if _target_node != null:
			_target_node.is_trigger_volume = val
	)
	vbox.add_child(chk_is_trigger)
	
	vbox.add_child(_make_section_header("Collision Type"))
	opt_collision_type = OptionButton.new()
	opt_collision_type.clip_text = true
	opt_collision_type.add_item("Trimesh (Concave)", 0)
	opt_collision_type.add_item("Convex (Fast)", 1)
	opt_collision_type.item_selected.connect(func(idx):
		if _target_node != null:
			_target_node.collision_type = idx as GreyboxMesh3D.CollisionType
	)
	vbox.add_child(opt_collision_type)

# ----------------- TAB 5: BAKE & EXPORT -----------------
func _build_export_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Bake / Export"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	vbox.add_child(_make_section_header("Boolean & CSG Operations"))
	var desc_bool: Label = Label.new()
	desc_bool.text = "Select 2+ GreyboxMesh3D nodes in Scene Tree to carve cutouts or fuse volumes."
	desc_bool.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_bool.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(desc_bool)
	
	btn_boolean_subtract = Button.new()
	btn_boolean_subtract.text = "Subtract / Carve (Last from 1st)"
	btn_boolean_subtract.clip_text = true
	btn_boolean_subtract.add_theme_color_override("font_color", Color(1.0, 0.55, 0.35))
	btn_boolean_subtract.pressed.connect(func(): boolean_requested.emit("subtract"))
	vbox.add_child(btn_boolean_subtract)
	
	btn_boolean_union = Button.new()
	btn_boolean_union.text = "Union / Fuse Selected"
	btn_boolean_union.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	btn_boolean_union.pressed.connect(func(): boolean_requested.emit("union"))
	vbox.add_child(btn_boolean_union)
	
	vbox.add_child(_make_section_header("Level Assembly: Merge Meshes"))
	var desc_merge: Label = Label.new()
	desc_merge.text = "Combines multiple selected GreyboxMesh3D nodes into a single consolidated mesh node."
	desc_merge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_merge.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(desc_merge)
	
	btn_merge_meshes = Button.new()
	btn_merge_meshes.text = "Merge Selected Greybox Meshes"
	btn_merge_meshes.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	btn_merge_meshes.pressed.connect(func(): merge_meshes_requested.emit())
	vbox.add_child(btn_merge_meshes)
	
	vbox.add_child(_make_section_header("Production Baking"))
	var desc_bake: Label = Label.new()
	desc_bake.text = "Converts the interactive GreyboxMesh3D into a permanent static MeshInstance3D node with baked collision for release build performance."
	desc_bake.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_bake.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(desc_bake)
	
	btn_bake = Button.new()
	btn_bake.text = "Bake to Static MeshInstance3D"
	btn_bake.add_theme_color_override("font_color", Color(0.3, 0.9, 0.5))
	btn_bake.pressed.connect(func(): bake_requested.emit())
	vbox.add_child(btn_bake)
	
	vbox.add_child(_make_section_header("Wavefront OBJ Export"))
	var desc_export: Label = Label.new()
	desc_export.text = "Export geometry directly to .OBJ and .MTL for high-poly detailing in Blender, Maya, or DCC tools."
	desc_export.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_export.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	vbox.add_child(desc_export)
	
	btn_export_obj = Button.new()
	btn_export_obj.text = "Export to .OBJ File..."
	btn_export_obj.pressed.connect(_on_export_obj_pressed)
	vbox.add_child(btn_export_obj)

# ----------------- Helpers -----------------
func _make_section_header(title: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
	lbl.add_theme_font_size_override("font_size", 12)
	return lbl

func _make_helper_label(text: String) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	lbl.add_theme_font_size_override("font_size", 11)
	return lbl

## Syncs the Draw / Carve shape dropdown without emitting draw_shape_changed.
func set_draw_shape_ui(shape_name: String) -> void:
	if opt_draw_shape == null:
		return
	var target_idx: int = 0
	for i in range(DRAW_SHAPES.size()):
		if DRAW_SHAPES[i]["value"] == shape_name:
			target_idx = i
			break
	opt_draw_shape.selected = target_idx

func _add_labeled_spin(parent: Node, label: String, default_val: float, min_val: float, max_val: float, step: float) -> SpinBox:
	var hbox: HBoxContainer = HBoxContainer.new()
	var lbl: Label = Label.new()
	lbl.text = label
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(lbl)
	
	var spin: SpinBox = SpinBox.new()
	spin.min_value = min_val
	spin.max_value = max_val
	spin.step = step
	spin.value = default_val
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spin)
	
	parent.add_child(hbox)
	return spin

func _add_preset_btn(parent: GridContainer, label: String, callback: Callable) -> Button:
	var btn: Button = Button.new()
	btn.text = label
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn

func _make_compact_axis_spin(prefix: String, default_val: float) -> SpinBox:
	var spin: SpinBox = SpinBox.new()
	spin.prefix = prefix
	spin.suffix = "m"
	spin.min_value = -100.0
	spin.max_value = 100.0
	spin.step = 0.25
	spin.value = default_val
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spin

## Returns the active Wall Tool parameters from the Shapes tab.
func get_wall_params() -> Dictionary:
	return {
		"height": spin_wall_height.value,
		"thickness": spin_wall_thickness.value,
		"closed": chk_wall_closed.button_pressed
	}

func _set_shape_type(idx: int) -> void:
	opt_shape_type.selected = idx
	_update_shape_params_visibility(idx)

func _on_shape_type_selected(idx: int) -> void:
	_update_shape_params_visibility(idx)

func _update_shape_params_visibility(type_id: int) -> void:
	spin_width.get_parent().visible = type_id in [0, 1, 2, 6, 7, 8, 12]
	spin_height.get_parent().visible = type_id in [0, 1, 2, 4, 5, 6, 8, 9, 12]
	spin_depth.get_parent().visible = type_id in [0, 1, 2, 3, 6, 7]
	spin_steps.get_parent().visible = type_id in [1, 12]
	spin_segments.get_parent().visible = type_id in [3, 4, 5, 9, 10, 11]
	spin_radius.get_parent().visible = type_id in [3, 4, 5, 9, 10, 11, 12]
	spin_thickness.get_parent().visible = type_id in [3, 5, 8, 11]
	spin_angle.get_parent().visible = (type_id == 12)
	spin_rings.get_parent().visible = type_id in [10, 11]
	chk_pivot_bottom.visible = type_id in [0, 4, 5, 9]

func set_active_material(mat_id: int) -> void:
	selected_material_id = clampi(mat_id, 0, swatch_buttons.size() - 1)
	for i in range(swatch_buttons.size()):
		var b: Button = swatch_buttons[i]
		var style: StyleBoxFlat = b.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		if i == selected_material_id:
			style.border_color = Color(1.0, 1.0, 1.0, 1.0)
			style.border_width_left = 3
			style.border_width_top = 3
			style.border_width_right = 3
			style.border_width_bottom = 3
		else:
			style.border_color = Color(0.1, 0.1, 0.1, 0.8)
			style.border_width_left = 1
			style.border_width_top = 1
			style.border_width_right = 1
			style.border_width_bottom = 1
		b.add_theme_stylebox_override("normal", style)

func _on_create_shape_pressed() -> void:
	var shape_id: int = opt_shape_type.selected
	var md: GreyboxMeshData = null
	var shape_name: String = "Greybox"
	var pivot_bottom: bool = chk_pivot_bottom.button_pressed
	
	match shape_id:
		0: # Box
			md = GreyboxShapeGenerator.create_box(Vector3(spin_width.value, spin_height.value, spin_depth.value), pivot_bottom)
			shape_name = "GreyboxBox"
		1: # Stairs
			md = GreyboxShapeGenerator.create_stairs(spin_width.value, spin_height.value, spin_depth.value, int(spin_steps.value))
			shape_name = "GreyboxStairs"
		2: # Ramp
			md = GreyboxShapeGenerator.create_ramp(spin_width.value, spin_height.value, spin_depth.value)
			shape_name = "GreyboxRamp"
		3: # Arch
			md = GreyboxShapeGenerator.create_arch(spin_radius.value, spin_thickness.value, spin_depth.value, 180.0, int(spin_segments.value), 1.5)
			shape_name = "GreyboxArch"
		4: # Cylinder
			md = GreyboxShapeGenerator.create_cylinder(spin_radius.value, spin_height.value, int(spin_segments.value), pivot_bottom)
			shape_name = "GreyboxCylinder"
		5: # Pipe
			md = GreyboxShapeGenerator.create_pipe(spin_radius.value, maxf(0.1, spin_radius.value - spin_thickness.value), spin_height.value, int(spin_segments.value), pivot_bottom)
			shape_name = "GreyboxPipe"
		6: # Prism
			md = GreyboxShapeGenerator.create_prism(spin_width.value, spin_height.value, spin_depth.value)
			shape_name = "GreyboxPrism"
		7: # Plane
			md = GreyboxShapeGenerator.create_plane(spin_width.value, spin_depth.value)
			shape_name = "GreyboxPlane"
		8: # Doorway
			md = GreyboxShapeGenerator.create_doorway_wall(spin_width.value, spin_height.value, spin_thickness.value, 1.2, 2.2)
			shape_name = "GreyboxDoorway"
		9: # Cone
			md = GreyboxShapeGenerator.create_cone(spin_radius.value, spin_height.value, int(spin_segments.value), pivot_bottom)
			shape_name = "GreyboxCone"
		10: # Sphere
			md = GreyboxShapeGenerator.create_sphere(spin_radius.value, int(spin_segments.value), int(spin_rings.value))
			shape_name = "GreyboxSphere"
		11: # Torus
			md = GreyboxShapeGenerator.create_torus(spin_radius.value, spin_thickness.value, int(spin_segments.value), int(spin_rings.value))
			shape_name = "GreyboxTorus"
		12: # Curved Stairs
			md = GreyboxShapeGenerator.create_curved_stairs(spin_radius.value, spin_width.value, spin_height.value, spin_angle.value, int(spin_steps.value))
			shape_name = "GreyboxCurvedStairs"
	
	if md != null:
		var init_rot: Vector3 = Vector3(0.0, spin_rot_y.value, 0.0)
		shape_created.emit(md, shape_name, init_rot, chk_spawn_on_face.button_pressed)

func _on_export_obj_pressed() -> void:
	if _target_node == null:
		return
	var export_dir: String = "res://exports/"
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(export_dir)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(export_dir))
	
	var file_name: String = "%s_%s.obj" % [_target_node.name, Time.get_date_string_from_system()]
	var full_path: String = export_dir + file_name
	export_requested.emit(full_path)

func set_target_node(node: GreyboxMesh3D) -> void:
	_target_node = node
	if _target_node != null:
		chk_collision.button_pressed = _target_node.generate_collision
		chk_is_trigger.button_pressed = _target_node.is_trigger_volume
		opt_collision_type.selected = _target_node.collision_type
		chk_world_grid.button_pressed = _target_node.use_world_grid
		spin_grid_scale.value = _target_node.grid_scale

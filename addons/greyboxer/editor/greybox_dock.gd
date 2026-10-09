@tool
class_name GreyboxDock
extends Control

## Main Editor Dock for Greyboxer.
## Provides shape generation, face/edge/vertex modeling tools, material swatches, collisions, and baking.

signal shape_created(shape_data: GreyboxMeshData, shape_name: String)
signal operation_requested(op_name: String, params: Dictionary)
signal material_applied(mat_id: int, to_selection_only: bool)
signal bake_requested()
signal export_requested(path: String)

var _target_node: GreyboxMesh3D = null

# Tabs
var tab_container: TabContainer

# Create Tab Controls
var opt_shape_type: OptionButton
var spin_width: SpinBox
var spin_height: SpinBox
var spin_depth: SpinBox
var spin_steps: SpinBox
var spin_segments: SpinBox
var spin_radius: SpinBox
var spin_thickness: SpinBox
var chk_pivot_bottom: CheckBox
var btn_create_shape: Button

# Edit Tab Controls
var spin_extrude_dist: SpinBox
var btn_extrude: Button
var spin_inset_dist: SpinBox
var btn_inset: Button
var spin_bevel_dist: SpinBox
var btn_bevel: Button
var btn_subdivide: Button
var btn_flip_normal: Button
var btn_flip_all: Button
var btn_delete_face: Button
var btn_weld: Button

# Material Tab Controls
var swatch_container: HFlowContainer
var chk_world_grid: CheckBox
var spin_grid_scale: SpinBox
var selected_material_id: int = 0

# Collision Tab Controls
var chk_collision: CheckBox
var opt_collision_type: OptionButton

# Export Tab Controls
var btn_bake: Button
var btn_export_obj: Button

func _init() -> void:
	custom_minimum_size = Vector2(280, 400)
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
		icon_tex.custom_minimum_size = Vector2(24, 24)
		icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header_hbox.add_child(icon_tex)
	
	var lbl_title: Label = Label.new()
	lbl_title.text = "GREYBOXER"
	lbl_title.add_theme_color_override("font_color", Color(1.0, 0.65, 0.2))
	lbl_title.add_theme_font_size_override("font_size", 15)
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
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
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
	
	chk_pivot_bottom = CheckBox.new()
	chk_pivot_bottom.text = "Pivot at Bottom (Y=0)"
	chk_pivot_bottom.button_pressed = true
	vbox.add_child(chk_pivot_bottom)
	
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
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	# Extrude
	vbox.add_child(_make_section_header("Extrude"))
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
	btn_extrude.text = "Extrude Face"
	if ResourceLoader.exists("res://addons/greyboxer/icons/extrude.svg"):
		btn_extrude.icon = load("res://addons/greyboxer/icons/extrude.svg")
	btn_extrude.pressed.connect(func(): operation_requested.emit("extrude", { "distance": spin_extrude_dist.value }))
	ext_hbox.add_child(btn_extrude)
	vbox.add_child(ext_hbox)
	
	# Quick Extrude buttons
	var quick_ext_hbox: HBoxContainer = HBoxContainer.new()
	for d in [0.25, 0.5, 1.0, 2.0]:
		var qbtn: Button = Button.new()
		qbtn.text = "+%sm" % str(d)
		qbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qbtn.pressed.connect(func(): operation_requested.emit("extrude", { "distance": d }))
		quick_ext_hbox.add_child(qbtn)
	vbox.add_child(quick_ext_hbox)
	
	# Inset
	vbox.add_child(_make_section_header("Inset"))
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
	btn_inset.text = "Inset Face"
	if ResourceLoader.exists("res://addons/greyboxer/icons/inset.svg"):
		btn_inset.icon = load("res://addons/greyboxer/icons/inset.svg")
	btn_inset.pressed.connect(func(): operation_requested.emit("inset", { "amount": spin_inset_dist.value }))
	inset_hbox.add_child(btn_inset)
	vbox.add_child(inset_hbox)
	
	# Bevel
	vbox.add_child(_make_section_header("Bevel / Chamfer"))
	var bevel_hbox: HBoxContainer = HBoxContainer.new()
	spin_bevel_dist = SpinBox.new()
	spin_bevel_dist.min_value = 0.01
	spin_bevel_dist.max_value = 5.0
	spin_bevel_dist.step = 0.05
	spin_bevel_dist.value = 0.1
	spin_bevel_dist.suffix = "m"
	spin_bevel_dist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bevel_hbox.add_child(spin_bevel_dist)
	
	btn_bevel = Button.new()
	btn_bevel.text = "Bevel Face"
	if ResourceLoader.exists("res://addons/greyboxer/icons/bevel.svg"):
		btn_bevel.icon = load("res://addons/greyboxer/icons/bevel.svg")
	btn_bevel.pressed.connect(func(): operation_requested.emit("bevel", { "amount": spin_bevel_dist.value }))
	bevel_hbox.add_child(btn_bevel)
	vbox.add_child(bevel_hbox)
	
	# Mesh Operations
	vbox.add_child(_make_section_header("Face & Mesh Tools"))
	
	btn_subdivide = Button.new()
	btn_subdivide.text = "Subdivide Face (Split into 4)"
	btn_subdivide.pressed.connect(func(): operation_requested.emit("subdivide", {}))
	vbox.add_child(btn_subdivide)
	
	var flip_hbox: HBoxContainer = HBoxContainer.new()
	btn_flip_normal = Button.new()
	btn_flip_normal.text = "Flip Face Normal"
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
	
	btn_delete_face = Button.new()
	btn_delete_face.text = "Delete Selected Face"
	btn_delete_face.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	btn_delete_face.pressed.connect(func(): operation_requested.emit("delete_face", {}))
	vbox.add_child(btn_delete_face)
	
	btn_weld = Button.new()
	btn_weld.text = "Weld Vertices (Clean Mesh)"
	btn_weld.pressed.connect(func(): operation_requested.emit("weld", {}))
	vbox.add_child(btn_weld)

# ----------------- TAB 3: MATERIALS -----------------
func _build_materials_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Materials"
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	vbox.add_child(_make_section_header("Prototype Color Palette"))
	
	swatch_container = HFlowContainer.new()
	swatch_container.add_theme_constant_override("h_separation", 6)
	swatch_container.add_theme_constant_override("v_separation", 6)
	vbox.add_child(swatch_container)
	
	# Build swatches
	for p in GreyboxMaterials.PRESET_COLORS:
		var s_btn: Button = Button.new()
		s_btn.text = p["name"].split(" ")[0]
		s_btn.custom_minimum_size = Vector2(80, 32)
		s_btn.add_theme_color_override("font_color", Color.WHITE if p["color"].get_luminance() < 0.6 else Color.BLACK)
		
		var s_style: StyleBoxFlat = StyleBoxFlat.new()
		s_style.bg_color = p["color"]
		s_style.set_corner_radius_all(4)
		s_btn.add_theme_stylebox_override("normal", s_style)
		
		var m_id: int = p["id"]
		s_btn.pressed.connect(func():
			selected_material_id = m_id
			material_applied.emit(m_id, true)
		)
		swatch_container.add_child(s_btn)
	
	var mat_btns_hbox: HBoxContainer = HBoxContainer.new()
	var btn_apply_face: Button = Button.new()
	btn_apply_face.text = "Apply to Face"
	btn_apply_face.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_apply_face.pressed.connect(func(): material_applied.emit(selected_material_id, true))
	mat_btns_hbox.add_child(btn_apply_face)
	
	var btn_apply_all: Button = Button.new()
	btn_apply_all.text = "Apply to Whole Mesh"
	btn_apply_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_apply_all.pressed.connect(func(): material_applied.emit(selected_material_id, false))
	mat_btns_hbox.add_child(btn_apply_all)
	vbox.add_child(mat_btns_hbox)
	
	vbox.add_child(_make_section_header("Triplanar Metric Grid"))
	chk_world_grid = CheckBox.new()
	chk_world_grid.text = "World-Aligned Grid (Seamless 1m Scale)"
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

# ----------------- TAB 4: COLLISION -----------------
func _build_collision_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Physics"
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	vbox.add_child(_make_section_header("Collision Generation"))
	chk_collision = CheckBox.new()
	chk_collision.text = "Generate StaticBody3D Collision"
	chk_collision.button_pressed = true
	chk_collision.toggled.connect(func(val):
		if _target_node != null:
			_target_node.generate_collision = val
	)
	vbox.add_child(chk_collision)
	
	vbox.add_child(_make_section_header("Collision Type"))
	opt_collision_type = OptionButton.new()
	opt_collision_type.add_item("Trimesh (Concave - Precise Level Geometry)", 0)
	opt_collision_type.add_item("Convex (Fast - Convex Volumes/Props)", 1)
	opt_collision_type.item_selected.connect(func(idx):
		if _target_node != null:
			_target_node.collision_type = idx as GreyboxMesh3D.CollisionType
	)
	vbox.add_child(opt_collision_type)

# ----------------- TAB 5: BAKE & EXPORT -----------------
func _build_export_tab() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.name = "Bake / Export"
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)
	tab_container.add_child(scroll)
	
	vbox.add_child(_make_section_header("Production Baking"))
	var desc_bake: Label = Label.new()
	desc_bake.text = "Converts the interactive GreyboxMesh3D into a permanent static MeshInstance3D with baked collision for release build optimization."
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

func _on_shape_type_selected(idx: int) -> void:
	_update_shape_params_visibility(idx)

func _update_shape_params_visibility(type_id: int) -> void:
	# Box (0), Stairs (1), Ramp (2), Arch (3), Cylinder (4), Pipe (5), Prism (6), Plane (7), Door (8)
	spin_width.get_parent().visible = type_id in [0, 1, 2, 6, 7, 8]
	spin_height.get_parent().visible = type_id in [0, 1, 2, 4, 5, 6, 8]
	spin_depth.get_parent().visible = type_id in [0, 1, 2, 3, 6, 7]
	spin_steps.get_parent().visible = (type_id == 1)
	spin_segments.get_parent().visible = type_id in [3, 4, 5]
	spin_radius.get_parent().visible = type_id in [3, 4, 5]
	spin_thickness.get_parent().visible = type_id in [3, 5, 8]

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
	
	if md != null:
		shape_created.emit(md, shape_name)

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
		opt_collision_type.selected = _target_node.collision_type
		chk_world_grid.button_pressed = _target_node.use_world_grid
		spin_grid_scale.value = _target_node.grid_scale
